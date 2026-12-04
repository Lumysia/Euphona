import Foundation

public enum PitchTarget: Sendable, Equatable, Codable {
    case band(low: Double, high: Double)
    case glide(low: Double, high: Double, period: Double, toleranceSemitones: Double)

    public static func typicalBand(for goal: VoiceGoal) -> PitchTarget {
        switch goal {
        case .feminine: .band(low: 165, high: 255)
        case .masculine: .band(low: 85, high: 155)
        }
    }

    public func range(at time: Double) -> ClosedRange<Double> {
        switch self {
        case let .band(low, high):
            return low...high
        case let .glide(low, high, period, tolerance):
            let phase = (time / period).truncatingRemainder(dividingBy: 1)
            let rise = phase < 0.5 ? phase * 2 : (1 - phase) * 2
            let center = low * pow(high / low, rise)
            let factor = pow(2, tolerance / 12)
            return center / factor...center * factor
        }
    }

    public func contains(_ hz: Double, at time: Double) -> Bool { range(at: time).contains(hz) }

    public var bounds: ClosedRange<Double> {
        switch self {
        case let .band(low, high): low...high
        case let .glide(low, high, _, tolerance): low / pow(2, tolerance / 12)...high * pow(2, tolerance / 12)
        }
    }

    public static func share(_ samples: [(time: Double, hz: Double)], on target: PitchTarget) -> Double? {
        guard !samples.isEmpty else { return nil }
        return Double(samples.filter { target.contains($0.hz, at: $0.time) }.count) / Double(samples.count)
    }
}
