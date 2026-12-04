import Foundation

public enum Skill: String, CaseIterable, Codable, Sendable {
    case pitch, resonance, intonation, carryOver
}

public enum ExerciseTool: Equatable, Codable, Sendable {
    case timed
    case pitch(PitchTarget)
    case timbre
    case resonance
    case reading
    case conversation
}

public enum Measure: String, Codable, Sendable {
    case onTarget
    case timbre
    case brightness
    case flow
    case score
    case completed
}

public struct AttemptMetrics: Codable, Sendable, Equatable {
    public var seconds: Double
    public var onTarget: Double?
    public var timbre: Double?
    public var brightness: Double?
    public var flow: Double?
    public var score: Double?
    public var speakingF0Hz: Double?

    public init(seconds: Double, onTarget: Double? = nil, timbre: Double? = nil, brightness: Double? = nil,
                flow: Double? = nil, score: Double? = nil, speakingF0Hz: Double? = nil) {
        self.seconds = seconds
        self.onTarget = onTarget
        self.timbre = timbre
        self.brightness = brightness
        self.flow = flow
        self.score = score
        self.speakingF0Hz = speakingF0Hz
    }

    public func value(_ measure: Measure, plannedSeconds: Double) -> Double? {
        switch measure {
        case .onTarget: onTarget
        case .timbre: timbre
        case .brightness: brightness
        case .flow: flow
        case .score: score
        case .completed: min(seconds / max(plannedSeconds, 1), 1) * 100
        }
    }
}

public enum Outcome: String, Codable, Sendable {
    case passed, close, missed
    case unmeasured
}

public struct ExerciseGoal: Equatable, Codable, Sendable {
    public var measure: Measure
    public var pass: Double
    public var close: Double

    public func outcome(_ metrics: AttemptMetrics, plannedSeconds: Double) -> Outcome {
        guard let value = metrics.value(measure, plannedSeconds: plannedSeconds) else { return .unmeasured }
        if value >= pass { return .passed }
        return value >= close ? .close : .missed
    }
}

public struct Exercise: Identifiable, Equatable, Sendable {
    public var id: String
    public var key: String
    public var skill: Skill?
    public var level: Int
    public var tool: ExerciseTool
    public var seconds: Double
    public var goal: ExerciseGoal

    public func outcome(_ metrics: AttemptMetrics) -> Outcome { goal.outcome(metrics, plannedSeconds: seconds) }
}
