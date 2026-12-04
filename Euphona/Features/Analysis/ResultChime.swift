@preconcurrency import AVFAudio

@MainActor
final class ResultChime {
    static let scale: [Int] = (0..<3).flatMap { octave in [0, 2, 4, 7, 9].map { 60 + 12 * octave + $0 } } + [96]
    private static let voices = 10
    private static let sampleRate = 44_100.0
    private static let noteSeconds = 1.6

    private var engine: AVAudioEngine?
    private var players: [AVAudioPlayerNode] = []
    private var next = 0
    private var notes: [Int: AVAudioPCMBuffer] = [:]
    private let format = AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 2)!
    private var reconfigured: NSObjectProtocol?

    private func running() -> AVAudioEngine? {
        if let engine, engine.isRunning { return engine }
        #if os(iOS)
        try? AVAudioSession.sharedInstance().setCategory(.ambient)
        #endif
        let engine = AVAudioEngine()
        let reverb = AVAudioUnitReverb()
        reverb.loadFactoryPreset(.smallRoom)
        reverb.wetDryMix = 18
        let voices = AVAudioMixerNode()
        engine.attach(reverb)
        engine.attach(voices)
        engine.connect(voices, to: reverb, format: format)
        engine.connect(reverb, to: engine.mainMixerNode, format: format)
        players = (0..<Self.voices).map { bus in
            let player = AVAudioPlayerNode()
            engine.attach(player)
            engine.connect(player, to: voices, fromBus: 0, toBus: bus, format: format)
            return player
        }
        guard (try? engine.start()) != nil else { return nil }
        if let reconfigured { NotificationCenter.default.removeObserver(reconfigured) }
        reconfigured = NotificationCenter.default.addObserver(forName: .AVAudioEngineConfigurationChange, object: engine, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.engine = nil }
        }
        self.engine = engine
        return engine
    }

    static func step(_ value: Double) -> Int {
        Int((min(max(value, 0), 100) / 100 * Double(scale.count - 1)).rounded())
    }

    func play(step: Int, loudness: Double = 0.8) {
        play(midi: Self.scale[min(max(step, 0), Self.scale.count - 1)], loudness: loudness)
    }

    func land(step: Int) {
        let midi = Self.scale[min(max(step, 0), Self.scale.count - 1)]
        play(midi: midi, loudness: 0.75)
        play(midi: midi + 7, loudness: 0.3)
        play(midi: midi + 12, loudness: 0.25)
    }

    func stop() {
        players.forEach { $0.stop() }
        engine?.stop()
        engine = nil
        if let reconfigured { NotificationCenter.default.removeObserver(reconfigured) }
        reconfigured = nil
    }

    private func play(midi: Int, loudness: Double) {
        guard running() != nil, !players.isEmpty else { return }
        let buffer = notes[midi] ?? Self.render(midi: midi, format: format)
        notes[midi] = buffer
        let player = players[next]
        next = (next + 1) % players.count
        player.stop()
        player.volume = Float(min(max(loudness, 0), 1))
        player.scheduleBuffer(buffer)
        player.play()
    }

    private static func render(midi: Int, format: AVAudioFormat) -> AVAudioPCMBuffer {
        let frames = AVAudioFrameCount(noteSeconds * sampleRate)
        let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frames)!
        buffer.frameLength = frames
        let left = buffer.floatChannelData![0], right = buffer.floatChannelData![1]
        let f0 = 440 * pow(2, Double(midi - 69) / 12)
        let amplitudes = [1.0, 0.42, 0.24, 0.12, 0.07, 0.04]
        let stretch = 0.0004
        let ring = 1.1 * pow(2, -Double(midi - 60) / 36)
        for frame in 0..<Int(frames) {
            let t = Double(frame) / sampleRate
            var sample = 0.0
            for (index, amplitude) in amplitudes.enumerated() {
                let k = Double(index + 1)
                let frequency = k * f0 * (1 + stretch * k * k).squareRoot()
                guard frequency < sampleRate / 2 else { break }
                sample += amplitude * exp(-t / (ring / (1 + 0.7 * (k - 1)))) * sin(2 * .pi * frequency * t)
            }
            let attack = min(t / 0.003, 1)
            let tail = min((noteSeconds - t) / 0.05, 1)
            let value = Float(0.32 * sample * attack * tail)
            left[frame] = value
            right[frame] = value
        }
        return buffer
    }
}
