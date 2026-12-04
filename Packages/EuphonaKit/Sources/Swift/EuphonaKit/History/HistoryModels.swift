import Foundation
import SwiftData

@Model
public final class AnalysisRecord {
    public var date: Date = Date.now
    public var finalScore: Double = 0
    public var timbreScore: Double = 0
    public var flowScore: Double = 0
    public var easeScore: Double = 0
    public var speakingF0Hz: Double?
    public var f0VariationHz: Double?
    public var inputSeconds: Double = 0
    public var pinned: Bool = false
    public var scoreProfileRaw: String = ScoreProfile.feminization.rawValue
    @Attribute(.externalStorage) public var resultJSON: Data?
    @Attribute(.externalStorage) public var audio: Data?
    public var audioFormat: String?

    public init(result: EuphonaResult, date: Date = .now, audio: Data?, audioFormat: String?) {
        self.date = date
        self.audio = audio
        self.audioFormat = audioFormat
        refresh(from: result)
    }

    @discardableResult
    public func refresh(from result: EuphonaResult) -> Bool {
        let before = (finalScore, timbreScore, flowScore, easeScore, speakingF0Hz, f0VariationHz)
        finalScore = result.composite.finalScore
        timbreScore = result.timbre.score
        flowScore = result.flow.score
        easeScore = result.ease
        speakingF0Hz = result.f0.speakingHz
        f0VariationHz = result.f0.standardDeviationHz
        inputSeconds = result.inputSeconds
        scoreProfileRaw = result.scoreProfile.rawValue
        if self.result != result { resultJSON = try? result.encodedJSON() }
        return before != (finalScore, timbreScore, flowScore, easeScore, speakingF0Hz, f0VariationHz)
    }

    public var scoreProfile: ScoreProfile { ScoreProfile(rawValue: scoreProfileRaw) ?? .feminization }
    public var alignedTimbreScore: Double { Scoring.alignedTimbre(timbreScore, profile: scoreProfile) }

    public var result: EuphonaResult? { resultJSON.flatMap { try? EuphonaResult(json: $0) } }
}

@Model
public final class PitchSession {
    public var date: Date = Date.now
    public var meanF0Hz: Double = 0

    public init(date: Date = .now, meanF0Hz: Double) {
        self.date = date
        self.meanF0Hz = meanF0Hz
    }
}

@Model
public final class OpenedDay {
    public var day: Date = Date.now

    public init(day: Date) { self.day = day }
}

@Model
public final class AverageF0Reset {
    public var date: Date = Date.now

    public init(date: Date = .now) { self.date = date }
}

public enum HistorySchema {
    public static let models: [any PersistentModel.Type] = [
        AnalysisRecord.self, PitchSession.self, OpenedDay.self, AverageF0Reset.self,
        CoachAttempt.self, VoiceCheckIn.self, CoachNote.self, CompletedLesson.self, CoachRequest.self,
    ]
    public static let maximumEntries = 100
}
