import Foundation

struct PitchTrack: Sendable {
    static let hop = 256
    static let centreOffset = 127.5

    var hz: [Float]
    var confidence: [Float]

    static func time(ofFrame index: Int) -> Double {
        (Double(index * hop) + centreOffset) / Double(SpeechDetector.sampleRate)
    }

    func voiced(minHz: Float, maxHz: Float, minConfidence: Float) -> [Float?] {
        zip(hz, confidence).map { f, c in c >= minConfidence && f >= minHz && f <= maxHz ? f : nil }
    }
}

struct PitchTracker: Sendable {
    let model: ONNXModel

    func track(_ samples: [Float]) throws -> PitchTrack {
        var input = samples
        if input.count < PitchTrack.hop { input += [Float](repeating: 0, count: PitchTrack.hop - input.count) }
        let out = try model.run([("input_audio", .floats(Tensor(input, shape: [1, input.count])))],
                                outputs: ["pitch_hz", "confidence"])
        return PitchTrack(hz: out[0].values, confidence: out[1].values)
    }
}
