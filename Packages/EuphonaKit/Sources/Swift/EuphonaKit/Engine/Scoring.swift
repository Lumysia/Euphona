import Foundation

public enum Scoring {
    public static let masculinePitchHz = (85.0 * 155).squareRoot()
    public static let femininePitchHz = (165.0 * 255).squareRoot()
    public static let pitchMidpointHz = (masculinePitchHz * femininePitchHz).squareRoot()

    public static let timbreWeight = 0.6
    public static let pitchWeight = 0.4
    public static let fluentLevel = 80.0
    public static let disfluentLevel = 30.0
    public static let fluencyFloor = 0.8

    public static func pitchProgress(_ hz: Double, goal: ScoreProfile) -> Double {
        guard hz > 0 else { return 0 }
        let feminine = 100 * log2(hz / masculinePitchHz) / log2(femininePitchHz / masculinePitchHz)
        let aligned = goal == .feminization ? feminine : 100 - feminine
        return min(max(aligned, 0), 100)
    }

    public static func fluency(_ level: Double) -> Double {
        let x = min(max((level - disfluentLevel) / (fluentLevel - disfluentLevel), 0), 1)
        return fluencyFloor + (1 - fluencyFloor) * x * x * (3 - 2 * x)
    }

    public static func alignedTimbre(_ timbre: Double, profile: ScoreProfile) -> Double {
        profile == .feminization ? timbre : 100 - timbre
    }

    public static func score(profile: ScoreProfile, timbre: Double, flow: Double, ease: Double, f0Hz: Double?) -> ScoreBreakdown {
        let alignedTimbre = min(max(Self.alignedTimbre(timbre, profile: profile), 0), 100)
        let pitch = f0Hz.flatMap { $0.isFinite && $0 > 0 ? pitchProgress($0, goal: profile) : nil }
        let voice = pitch.map { timbreWeight * alignedTimbre + pitchWeight * $0 } ?? alignedTimbre
        let fluency = fluency(min(flow, ease))
        return ScoreBreakdown(timbre: alignedTimbre, pitch: pitch, flow: flow, ease: ease, voice: voice,
                              fluency: fluency, finalScore: voice * fluency)
    }
}

public struct ScoreBreakdown: Sendable, Equatable {
    public var timbre: Double
    public var pitch: Double?
    public var flow: Double
    public var ease: Double
    public var voice: Double
    public var fluency: Double
    public var finalScore: Double

    public var fluencyMetric: ScoreMetric { ease < flow ? .ease : .flow }

    public var losses: [(metric: ScoreMetric, points: Double)] {
        var out: [(ScoreMetric, Double)] = [(.timbre, (pitch == nil ? 1 : Scoring.timbreWeight) * (100 - timbre) * fluency)]
        if let pitch { out.append((.f0, Scoring.pitchWeight * (100 - pitch) * fluency)) }
        out.append((fluencyMetric, voice * (1 - fluency)))
        return out
    }

    public static let closeToFull = 5.0

    public var bottleneck: ScoreMetric? {
        guard 100 - finalScore >= Self.closeToFull else { return nil }
        return losses.max { $0.points < $1.points }?.metric
    }
}
