import Foundation

public struct VoiceQualityFeatures: Codable, Sendable, Equatable {
    public var hnrDb: Double
    public var cppsDb: Double
    public var jitterLocal: Double
    public var jitterRap: Double
    public var jitterPpq5: Double
    public var shimmerLocal: Double
    public var shimmerApq3: Double
    public var shimmerApq5: Double
    public var f0Median: Double
    public var f0Iqr: Double
    public var f0Cv: Double
    public var voicedFraction: Double
    public var intensityMedian: Double
    public var intensityIqr: Double

    var modelInputs: [Float] {
        [hnrDb, cppsDb, jitterLocal, jitterRap, jitterPpq5, shimmerLocal, shimmerApq3, shimmerApq5, f0Cv,
         voicedFraction, intensityIqr].map(Float.init)
    }
}

public struct RecordingCheck: Codable, Sendable, Equatable {
    public enum Issue: String, Codable, Sendable, CaseIterable {
        case clipping
        case noisy
        case tooLittleVoice
    }

    public var clippedFraction: Double
    public var signalToNoiseDb: Double
    public var voicedSeconds: Double

    public static let maximumClippedFraction = 0.001
    public static let minimumSignalToNoiseDb = 15.0
    public static let minimumVoicedSeconds = 10.0

    public var issues: [Issue] {
        var issues: [Issue] = []
        if clippedFraction > Self.maximumClippedFraction { issues.append(.clipping) }
        if signalToNoiseDb < Self.minimumSignalToNoiseDb { issues.append(.noisy) }
        if voicedSeconds < Self.minimumVoicedSeconds { issues.append(.tooLittleVoice) }
        return issues
    }

    static func measure(_ samples: [Float], speech segments: [Range<Int>], voicedFraction: Double, sampleRate: Int) -> RecordingCheck {
        var inSpeech = [Bool](repeating: false, count: samples.count)
        for segment in segments { for i in segment.clamped(to: 0..<samples.count) { inSpeech[i] = true } }
        var speechEnergy = 0.0, speechCount = 0, pauseEnergy = 0.0, pauseCount = 0, clipped = 0
        for (index, sample) in samples.enumerated() {
            let value = Double(sample)
            if inSpeech[index] {
                speechEnergy += value * value
                speechCount += 1
                if abs(sample) >= 0.999 { clipped += 1 }
            } else {
                pauseEnergy += value * value
                pauseCount += 1
            }
        }
        let speechRMS = (speechEnergy / Double(max(speechCount, 1))).squareRoot()
        let pauseRMS = pauseCount > sampleRate / 10 ? (pauseEnergy / Double(pauseCount)).squareRoot() : speechRMS / 1_000
        let snr = 20 * log10(max(speechRMS, 1e-9) / max(pauseRMS, 1e-9))
        let speechSeconds = Double(speechCount) / Double(sampleRate)
        return RecordingCheck(clippedFraction: Double(clipped) / Double(max(speechCount, 1)), signalToNoiseDb: snr,
                              voicedSeconds: speechSeconds * voicedFraction)
    }
}

public struct VoiceQualityEstimate: Codable, Sendable, Equatable {
    public var score: Double
    public var threshold: Double
    public var features: VoiceQualityFeatures
    public var check: RecordingCheck

    public var suggestsRest: Bool { score < threshold }
}
