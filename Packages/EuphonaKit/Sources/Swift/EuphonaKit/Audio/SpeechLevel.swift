import Foundation

public struct SpeechLevel: Sendable {
    public static let target: Float = 0.25
    public static let maximumGain: Float = 30
    public static let noiseFloor: Float = 0.002

    private var reference: Float = 0

    public init() {}

    public var gain: Float {
        guard reference >= Self.noiseFloor else { return 1 }
        return min(max(Self.target / reference, 1), Self.maximumGain)
    }

    public mutating func observe(_ samples: [Float]) {
        reference = max(reference, Self.loudLevel(samples))
    }

    public static func loudLevel(_ samples: [Float]) -> Float {
        guard !samples.isEmpty else { return 0 }
        let magnitudes = samples.map(abs).sorted()
        return magnitudes[min(magnitudes.count - 1, Int(Double(magnitudes.count) * 0.99))]
    }

    public static func apply(_ gain: Float, to samples: [Float]) -> [Float] {
        gain == 1 ? samples : samples.map { min(max($0 * gain, -1), 1) }
    }
}
