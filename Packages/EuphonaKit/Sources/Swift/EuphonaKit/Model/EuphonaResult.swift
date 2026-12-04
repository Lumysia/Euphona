import Foundation

public struct EuphonaResult: Codable, Sendable, Equatable {
    public var modelVersion: String
    public var scoreProfile: ScoreProfile
    public var inputSeconds: Double
    public var speech: Speech
    public var f0: F0Metrics
    public var timbre: ScoreTrack
    public var flow: Flow
    public var ease: Double
    public var hnrDb: Double?

    public struct Speech: Codable, Sendable, Equatable {
        public var seconds: Double
        public var segments: [SpeechSegment]
    }

    public struct Flow: Codable, Sendable, Equatable {
        public var score: Double
        public var articulationRate: Double
        public var pauseShare: Double

        public init(score: Double, articulationRate: Double, pauseShare: Double) {
            self.score = score
            self.articulationRate = articulationRate
            self.pauseShare = pauseShare
        }
    }

    public struct SpeechSegment: Codable, Sendable, Equatable {
        public var startSeconds: Double
        public var endSeconds: Double
        public var speechStartSeconds: Double
        public var speechEndSeconds: Double
    }

    public struct F0Metrics: Codable, Sendable, Equatable {
        public var standardDeviationHz: Double?
        public var windows: [F0Window]

        public init(standardDeviationHz: Double?, windows: [F0Window]) {
            self.standardDeviationHz = standardDeviationHz
            self.windows = windows
        }

        public var speakingHz: Double? { Self.median(windows.compactMap(\.f0Hz)) }

        public static func median(_ values: [Double]) -> Double? {
            guard !values.isEmpty else { return nil }
            let sorted = values.sorted(), middle = sorted.count / 2
            return sorted.count.isMultiple(of: 2) ? (sorted[middle - 1] + sorted[middle]) / 2 : sorted[middle]
        }
    }

    public struct F0Window: Codable, Sendable, Equatable {
        public var startSeconds: Double
        public var endSeconds: Double
        public var f0Hz: Double?
    }

    public struct ScoreTrack: Codable, Sendable, Equatable {
        public var score: Double
        public var windows: [ScoredWindow]
    }

    public struct ScoredWindow: Codable, Sendable, Equatable {
        public var startSeconds: Double
        public var endSeconds: Double
        public var score: Double
    }
}

extension EuphonaResult {
    public var composite: ScoreBreakdown {
        Scoring.score(profile: scoreProfile, timbre: timbre.score, flow: flow.score, ease: ease, f0Hz: f0.speakingHz)
    }

    public init(json: Data) throws {
        self = try JSONDecoder().decode(Self.self, from: json)
    }

    public func encodedJSON() throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        return try encoder.encode(self)
    }
}
