import Foundation

public struct PitchBalance: Sendable {
    public static let span = 6 * log2(Scoring.femininePitchHz / Scoring.masculinePitchHz)
    public static let smoothing = 0.28
    public static let holdSeconds = 0.8
    public static let relaxSeconds = 1.2
    public static let medianFrames = 5

    private var recent: [Double] = []
    private var semitones: Double?
    private var lastVoiced = -Double.infinity

    public init() {}

    public static func balance(hz: Double) -> Double {
        guard hz > 0 else { return 0.5 }
        return Scoring.pitchProgress(hz, goal: .feminization) / 100
    }

    public mutating func ingest(_ frames: [F0Frame]) {
        for frame in frames where frame.voiced && frame.f0Hz > 0 {
            recent.append(12 * log2(Double(frame.f0Hz) / Scoring.pitchMidpointHz))
            if recent.count > Self.medianFrames { recent.removeFirst() }
            let value = recent.sorted()[recent.count / 2]
            semitones = semitones.map { $0 + (value - $0) * Self.smoothing } ?? value
            lastVoiced = max(lastVoiced, frame.timestamp)
        }
    }

    public func balance(at time: Double, resting: Double) -> Double {
        guard let semitones else { return resting }
        let live = min(max(0.5 + semitones / (2 * Self.span), 0), 1)
        let silent = time - lastVoiced - Self.holdSeconds
        guard silent > 0 else { return live }
        let progress = min(silent / Self.relaxSeconds, 1)
        let eased = progress * progress * (3 - 2 * progress)
        return live + (resting - live) * eased
    }
}
