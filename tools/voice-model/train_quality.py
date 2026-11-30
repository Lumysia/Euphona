"""Voice Quality: predicts the CAPE-V overall severity listeners gave in the Perceptual Voice Qualities
Database (PVQD, CC BY 4.0; 296 speakers, 3-4 raters twice each) from voice quality measures,
calibrated on healthy speech.

- Model: ridge regression on the measures, regularization chosen by 5-fold cross-validation.
- Each measure is read as its distance from healthy voices saying the same kind of thing. PVQD is
  clinic recordings of the CAPE-V sentences, which are almost all voiced, while the app records
  whatever someone reads or says; on that speech the same measures read rougher (lower HNR, more
  shimmer, fewer voiced frames). So PVQD is standardized by the median and spread of its voices
  rated below `HEALTHY_RATING` while training, and the exported model by those of healthy FLEURS
  speakers (15 languages, women and men). Standardized on PVQD as a whole instead, healthy FLEURS
  speech read more severe than most clinic voices.
- Calibration, as for Ease: predictions up to the 95th percentile of the healthy FLEURS speakers
  are severity 0, and the median PVQD voice rated 50+ stays at 50.
- Accepted only if healthy women and healthy men each reach the rest line at most `HEALTHY_SHARE` of
  the time, both in the calibration languages and in `HELD_OUT` languages calibration never saw.

PVQD is version 4 of the Mendeley Data archive (sha256 6ca589de…790a70), whose
"Perceptual Voice Qualities Database (PVQD)" folder goes in `.build/voice-model/data/pvqd`;
FLEURS clips are fetched as needed:

    curl -L -o pvqd.zip https://data.mendeley.com/public-api/zip/9dz247gnyb/download/4
    uv run --with openpyxl --with pandas python train_quality.py
"""

import json
import re
from concurrent.futures import ProcessPoolExecutor
from pathlib import Path

import numpy as np
import torch

import voice_quality
from extract import OUT as EXAMPLES
from features import Embedder, load_audio

DATA = EXAMPLES.parent / "pvqd"
TRAINED = EXAMPLES.parent / "trained"
# Measures that describe the voice itself, not who is speaking or how loud the microphone is.
USED = ("hnr_db", "cpps_db", "jitter_local", "jitter_rap", "jitter_ppq5", "shimmer_local", "shimmer_apq3",
        "shimmer_apq5", "f0_cv", "voiced_fraction", "intensity_iqr")
COLUMNS = [voice_quality.NAMES.index(n) for n in USED]
# At or above this severity rest is suggested (`EuphonaAnalyzer.severityLine`); CAPE-V's
# mild-to-moderate boundary.
SEVERITY_LINE = 35.0
SEVERE = 50.0
# PVQD voices rated below this are its healthy reference.
HEALTHY_RATING = 10.0
HEALTHY_REFERENCE = 95
HEALTHY_SHARE = 0.02
# FLEURS languages kept out of calibration, to check it on speakers and languages it never saw.
HELD_OUT = ("it_it", "tr_tr", "nl_nl", "id_id", "ta_in", "pl_pl")
ALPHAS = (0.3, 1, 3, 10, 30, 100)
WORKERS = 4

_tools = {}


def measure(path: Path):
    if not _tools:
        from prosody import Prosody
        _tools["vad"], _tools["f0"] = Embedder(), Prosody()
    samples = load_audio(path)
    segments = _tools["vad"].speech_segments(samples)
    if not segments:
        return path.stem, None
    hz, confidence = (x[0] for x in _tools["f0"].f0.run(None, {"input_audio": samples[None, :]}))
    return path.stem, voice_quality.measures(samples, segments, hz, confidence)


def ratings() -> dict[str, float]:
    import pandas as pd
    sheet = pd.read_excel(DATA / "Ratings Spreadsheets" / "cape_v_severity_only.xlsx")
    return {key(str(r["File"])): float(r["Average Values"]) for _, r in sheet.iterrows()}


def key(name: str) -> str:
    """The participant id at the start of a file name or rating row, such as PT023 or SJ30006."""
    match = re.match(r"\s*([A-Za-z]+\d+)", name)
    return match.group(1).upper() if match else name.strip().upper()


def pvqd_measures(pool):
    cache = DATA / "measures.npz"
    if not cache.exists():
        done = [(s, v) for s, v in pool.map(measure, sorted((DATA / "Audio Files").glob("*.wav"))) if v is not None]
        np.savez(cache, stems=[s for s, _ in done], values=np.stack([v for _, v in done]))
    d = np.load(cache)
    return list(d["stems"]), d["values"]


def healthy_measures(languages, pool):
    """Measures of every FLEURS dev clip in `languages`, and whether each speaker is a woman."""
    import fleurs
    values, women = [], []
    for language in languages:
        cache = fleurs.DATA / language / "quality_measures.npz"
        if not cache.exists():
            clips = fleurs.recordings(language)
            done = [(g, v) for (_, g), (_, v) in zip(clips, pool.map(measure, [p for p, _ in clips], chunksize=4))
                    if v is not None]
            np.savez(cache, values=np.stack([v for _, v in done]), women=[g == "FEMALE" for g, _ in done])
            print(language, len(done), "clips measured", flush=True)
        d = np.load(cache)
        values.append(d["values"]), women.append(d["women"])
    values, women = np.concatenate(values), np.concatenate(women)
    keep = np.all(np.isfinite(values[:, COLUMNS]), 1)
    return values[keep][:, COLUMNS].astype(np.float64), women[keep]


class Health(torch.nn.Module):
    """Voice measures -> severity 0-100."""

    def __init__(self, mean, std, weights, bias, reference, gain):
        super().__init__()
        for name, value in (("mean", mean), ("std", std), ("w", weights)):
            self.register_buffer(name, torch.tensor(value, dtype=torch.float32))
        self.bias, self.reference, self.gain = float(bias), float(reference), float(gain)

    def forward(self, features):
        z = torch.clamp((features - self.mean) / self.std, -6, 6)
        raw = z @ self.w + self.bias
        return torch.clamp((raw - self.reference) * self.gain, 0, 100).unsqueeze(-1)


def ridge(x, y, alpha):
    a = np.c_[x, np.ones(len(x))]
    penalty = alpha * np.eye(a.shape[1]); penalty[-1, -1] = 0
    return np.linalg.solve(a.T @ a + penalty, a.T @ y)


def main():
    import fleurs
    with ProcessPoolExecutor(WORKERS) as pool:
        stems, values = pvqd_measures(pool)
        healthy, women = healthy_measures(fleurs.LANGUAGES, pool)
        held_out, held_out_women = healthy_measures(HELD_OUT, pool)
    severity = ratings()
    keep = [i for i, s in enumerate(stems) if key(s) in severity and np.all(np.isfinite(values[i, COLUMNS]))]
    x = values[keep][:, COLUMNS].astype(np.float64)
    y = np.array([severity[key(stems[i])] for i in keep])

    # Robust standardization against healthy voices of the same material; clipped so one odd
    # measure cannot dominate.
    def reference(v):
        return np.median(v, 0), np.percentile(v, 75, 0) - np.percentile(v, 25, 0) + 1e-9

    def standardizer(v):
        middle, spread = reference(v)
        return lambda u: np.c_[np.clip((u - middle) / spread, -6, 6), np.ones(len(u))]

    z = standardizer(x[y < HEALTHY_RATING])(x)[:, :-1]
    mean, std = reference(healthy)
    standard = standardizer(healthy)
    folds = np.random.default_rng(0).permutation(len(y)) % 5
    cross = {}
    for alpha in ALPHAS:
        pred = np.zeros(len(y))
        for f in range(5):
            w = ridge(z[folds != f], y[folds != f], alpha)
            pred[folds == f] = np.c_[z[folds == f], np.ones((folds == f).sum())] @ w
        cross[alpha] = (float(np.corrcoef(pred, y)[0, 1]), pred)
    alpha = max(cross, key=lambda a: cross[a][0])
    r, pred = cross[alpha]
    w = ridge(z, y, alpha)
    healthy_raw = standard(healthy) @ w
    zero = float(np.percentile(healthy_raw, HEALTHY_REFERENCE))
    gain = SEVERE / max(float(np.median(pred[y >= SEVERE])) - zero, 1e-6)

    def calibrated(raw):
        return np.clip((raw - zero) * gain, 0, 100)

    def flagged(raw):
        return calibrated(raw) >= SEVERITY_LINE

    held_out_raw = standard(held_out) @ w
    rated = y >= SEVERITY_LINE
    report = {
        "recordings": len(y), "alpha": alpha, "cv_r": r, "cv_r_calibrated": float(np.corrcoef(calibrated(pred), y)[0, 1]),
        "weights": dict(zip(USED, w[:-1].round(3).tolist())), "bias": float(w[-1]), "reference": zero, "gain": gain,
        "pvqd_severity_by_rating": {f"{lo}-{hi}": np.percentile(calibrated(pred[(y >= lo) & (y < hi)]), [10, 50, 90]).round(1).tolist()
                                    for lo, hi in ((0, 10), (10, 25), (25, 50), (50, 101))},
        "pvqd_sensitivity": float(flagged(pred)[rated].mean()), "pvqd_specificity": float(1 - flagged(pred)[~rated].mean()),
        "pvqd_severe_flagged": float(flagged(pred)[y >= SEVERE].mean()),
        "pvqd_auc_against_healthy": auc(pred[rated], held_out_raw),
        "healthy_clips": [len(healthy), len(held_out)],
        "healthy_women_flagged": float(flagged(healthy_raw)[women].mean()),
        "healthy_men_flagged": float(flagged(healthy_raw)[~women].mean()),
        "held_out_women_flagged": float(flagged(held_out_raw)[held_out_women].mean()),
        "held_out_men_flagged": float(flagged(held_out_raw)[~held_out_women].mean()),
        "raw_median_pvqd_healthy_fleurs_women_men": [float(np.median(pred[y < HEALTHY_RATING])), float(np.median(healthy_raw[women])),
                                                     float(np.median(healthy_raw[~women]))],
    }
    report["accepted"] = bool(max(report[f"{group}_{sex}_flagged"] for group in ("healthy", "held_out")
                                  for sex in ("women", "men")) <= HEALTHY_SHARE)
    print(json.dumps(report, indent=1))
    TRAINED.mkdir(parents=True, exist_ok=True)
    (TRAINED / "quality_report.json").write_text(json.dumps(report, indent=1))
    if not report["accepted"]:
        raise SystemExit("voice quality failed the healthy-voice check; not exported")
    model = Health(mean, std, w[:-1], w[-1], zero, gain).eval()
    torch.onnx.export(model, (torch.zeros(1, len(USED)),), str(TRAINED / "VoiceQuality.onnx"),
                      input_names=["features"], output_names=["severity"],
                      dynamic_axes={"features": {0: "batch"}, "severity": {0: "batch"}}, opset_version=17, dynamo=False)
    print("exported", TRAINED / "VoiceQuality.onnx")


def auc(positive, negative):
    """Chance that a voice from `positive` reads more severe than one from `negative`."""
    order = np.argsort(np.r_[positive, negative])
    ranks = np.empty(len(order)); ranks[order] = np.arange(1, len(order) + 1)
    return float((ranks[:len(positive)].sum() - len(positive) * (len(positive) + 1) / 2) / (len(positive) * len(negative)))


if __name__ == "__main__":
    main()
