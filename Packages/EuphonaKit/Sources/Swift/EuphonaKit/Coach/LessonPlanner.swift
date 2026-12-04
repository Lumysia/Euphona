import Foundation

public struct AttemptSummary: Sendable, Equatable {
    public var date: Date
    public var exerciseID: String
    public var skill: Skill?
    public var level: Int
    public var outcome: Outcome
    public var value: Double?
    public var pass: Double?

    public init(date: Date, exerciseID: String, skill: Skill?, level: Int, outcome: Outcome, value: Double? = nil, pass: Double? = nil) {
        self.date = date
        self.exerciseID = exerciseID
        self.skill = skill
        self.level = level
        self.outcome = outcome
        self.value = value
        self.pass = pass
    }

    var leaped: Bool {
        guard outcome == .passed, let value, let pass else { return false }
        return value >= pass + CoachPlan.leapMargin
    }
}

public struct VoiceBaseline: Sendable, Equatable {
    public var speakingF0Hz: Double?
    public var timbre: Double
    public var flow: Double
    public var score: Double

    public init(speakingF0Hz: Double?, timbre: Double, flow: Double, score: Double) {
        self.speakingF0Hz = speakingF0Hz
        self.timbre = timbre
        self.flow = flow
        self.score = score
    }

    public static let analysesUsed = 3

    public static func median(of latest: [VoiceBaseline]) -> VoiceBaseline? {
        let recent = Array(latest.prefix(analysesUsed))
        guard !recent.isEmpty else { return nil }
        func median(_ values: [Double]) -> Double? {
            guard !values.isEmpty else { return nil }
            let sorted = values.sorted()
            return sorted.count % 2 == 1 ? sorted[sorted.count / 2] : (sorted[sorted.count / 2 - 1] + sorted[sorted.count / 2]) / 2
        }
        return VoiceBaseline(speakingF0Hz: median(recent.compactMap(\.speakingF0Hz)), timbre: median(recent.map(\.timbre))!,
                             flow: median(recent.map(\.flow))!, score: median(recent.map(\.score))!)
    }
}

public struct SkillProgress: Sendable, Equatable {
    public var level: Int
    public var passes: Int
    public var levels: Int
    public var isComplete: Bool

    public var fraction: Double {
        isComplete ? 1 : (Double(level - 1) + Double(passes) / Double(Mastery.passesToLevelUp)) / Double(levels)
    }
}

public enum Mastery {
    public static let passesToLevelUp = 2
    public static let missesToLevelDown = 2

    public static func progress(_ attempts: [AttemptSummary], placement: [Skill: Int] = [:]) -> [Skill: SkillProgress] {
        var result: [Skill: SkillProgress] = [:]
        for skill in Skill.allCases {
            let levels = ExerciseLibrary.levels(of: skill)
            var progress = SkillProgress(level: placement[skill] ?? 1, passes: 0, levels: levels, isComplete: false)
            var misses = 0
            for attempt in attempts.sorted(by: { $0.date < $1.date }) where attempt.skill == skill && attempt.level >= progress.level {
                if attempt.level > progress.level {
                    guard attempt.outcome == .passed, !progress.isComplete else { continue }
                    progress.level = attempt.level
                    progress.passes = 0
                }
                switch attempt.outcome {
                case .passed:
                    misses = 0
                    progress.passes += attempt.leaped ? passesToLevelUp : 1
                    if progress.passes >= passesToLevelUp {
                        if progress.level == levels { progress.isComplete = true; progress.passes = passesToLevelUp }
                        else { progress.level += 1; progress.passes = 0 }
                    }
                case .missed:
                    misses += 1
                    if misses >= missesToLevelDown, progress.level > 1, !progress.isComplete {
                        progress.level -= 1
                        progress.passes = 0
                        misses = 0
                    }
                case .close, .unmeasured:
                    break
                }
            }
            result[skill] = progress
        }
        return result
    }

    public static func focus(_ progress: [Skill: SkillProgress]) -> Skill {
        Skill.allCases.first { progress[$0]?.isComplete != true } ?? .carryOver
    }
}

public enum Placement {
    public static func levels(goal: VoiceGoal, baseline: VoiceBaseline?) -> [Skill: Int] {
        guard let baseline else { return [:] }
        var placement: [Skill: Int] = [:]
        for skill in Skill.allCases {
            let value: Double? = switch skill {
            case .pitch: baseline.speakingF0Hz.map { Scoring.pitchProgress($0, goal: goal.scoreProfile) }
            case .resonance: baseline.timbre
            case .intonation: min(baseline.flow, baseline.score)
            case .carryOver: baseline.score
            }
            guard let value else { continue }
            let levels = ExerciseLibrary.levels(of: skill)
            placement[skill] = min(max(Int(value / 100 * Double(levels)) + 1, 1), levels)
        }
        return placement
    }
}

public struct CheckInSummary: Sendable, Equatable {
    public var comfort: Int
    public var pain: Bool

    public init(comfort: Int, pain: Bool) {
        self.comfort = comfort
        self.pain = pain
    }

    public var needsRest: Bool { pain || comfort <= 1 }
}

public enum Adjustment: String, Codable, Sendable, CaseIterable {
    case again
    case easier
    case harder
    case next
}

public enum LessonStep: Sendable, Equatable {
    case warmUp(String)
    case focus
    case review(Skill)
}

public struct Lesson: Sendable, Equatable {
    public var focus: Skill
    public var steps: [LessonStep]
    public var isRest: Bool
}

public struct CoachPlan: Sendable {
    public let goal: VoiceGoal
    public let baseline: VoiceBaseline?
    public let attempts: [AttemptSummary]
    public let requests: PlanRequests
    public let placement: [Skill: Int]
    public let progress: [Skill: SkillProgress]
    public let exercises: [Exercise]

    public static let closeMargin = 15.0
    public static let leapMargin = 20.0
    public static let stretch = 5.0
    public static let firstStep = 8.0
    public static let perLevel = 5.0
    public static let bandHalfWidth = 2.5

    public init(goal: VoiceGoal, baseline: VoiceBaseline?, attempts: [AttemptSummary], requests: PlanRequests = .none) {
        self.goal = goal
        self.baseline = baseline
        self.attempts = attempts
        self.requests = requests
        placement = Placement.levels(goal: goal, baseline: baseline)
        progress = Mastery.progress(attempts, placement: placement)
        let library = ExerciseLibrary.exercises(for: goal) { Self.band(goal: goal, baseline: baseline, level: $0) }
        exercises = library.map { Self.fitted($0, baseline: baseline, attempts: attempts) }
    }

    public var focus: Skill { requests.focus ?? Mastery.focus(progress) }

    public var focusLevel: Int {
        min(max((progress[focus]?.level ?? 1) + requests.levelShift, 1), ExerciseLibrary.levels(of: focus))
    }

    public func with(_ request: PlanRequest) -> CoachPlan {
        var requests = requests
        requests.apply(request)
        return CoachPlan(goal: goal, baseline: baseline, attempts: attempts, requests: requests)
    }

    public func isChanged(by request: PlanRequest) -> Bool {
        guard baseline != nil else { return false }
        let next = with(request)
        return next.focus != focus || next.focusLevel != focusLevel || next.requests.rest != requests.rest
    }

    public func exercise(_ id: String) -> Exercise? { exercises.first { $0.id == id } }

    public func exercise(_ skill: Skill, level: Int) -> Exercise {
        let ladder = exercises.filter { $0.skill == skill }.sorted { $0.level < $1.level }
        return ladder[min(max(level, 1), ladder.count) - 1]
    }

    public func lesson(checkIn: CheckInSummary?, day: Date = .now) -> Lesson {
        if checkIn?.needsRest == true || requests.rest { return Lesson(focus: focus, steps: [.warmUp("hum")], isRest: true) }
        let warmUps = ["straw", "lip_trill"]
        let dayNumber = Calendar(identifier: .gregorian).ordinality(of: .day, in: .era, for: day) ?? 0
        var steps: [LessonStep] = [.warmUp(warmUps[dayNumber % warmUps.count]), .focus, .focus]
        if let review = Skill.allCases.prefix(while: { $0 != focus }).last { steps.append(.review(review)) }
        return Lesson(focus: focus, steps: steps, isRest: false)
    }

    public func exercise(for step: LessonStep) -> Exercise {
        switch step {
        case .warmUp(let id): exercise(id)!
        case .focus: exercise(focus, level: focusLevel)
        case .review(let skill): exercise(skill, level: progress[skill]?.levels ?? 1)
        }
    }

    public func adjustment(after outcome: Outcome, exercise: Exercise, value: Double?, tries: Int) -> Adjustment {
        switch outcome {
        case .passed:
            let leaps = exercise.skill != nil && (value ?? 0) >= exercise.goal.pass + Self.leapMargin
                && exercise.level < ExerciseLibrary.levels(of: exercise.skill!)
            return leaps ? .harder : .next
        case .close: return tries < 2 ? .again : .next
        case .missed:
            if exercise.level > 1, tries >= 2 { return .easier }
            return tries < 3 ? .again : .next
        case .unmeasured: return tries < 3 ? .again : .next
        }
    }

    public func apply(_ adjustment: Adjustment, to exercise: Exercise) -> Exercise? {
        guard let skill = exercise.skill else { return adjustment == .again ? self.exercise(exercise.id) : nil }
        switch adjustment {
        case .again: return self.exercise(exercise.id)
        case .easier: return self.exercise(skill, level: exercise.level - 1)
        case .harder: return self.exercise(skill, level: exercise.level + 1)
        case .next: return nil
        }
    }

    static func band(goal: VoiceGoal, baseline: VoiceBaseline?, level: Int) -> PitchTarget {
        let typical = PitchTarget.typicalBand(for: goal).range(at: 0)
        let typicalCenter = (typical.lowerBound * typical.upperBound).squareRoot()
        guard let own = baseline?.speakingF0Hz, own > 0 else { return .typicalBand(for: goal) }
        let up = goal == .feminine
        guard up ? own < typicalCenter : own > typicalCenter else { return .typicalBand(for: goal) }
        let stepped = own * pow(2, (up ? 1 : -1) * Double(level) / 12)
        let center = up ? min(stepped, typicalCenter) : max(stepped, typicalCenter)
        let half = pow(2, bandHalfWidth / 12)
        return .band(low: center / half, high: center * half)
    }

    static func fitted(_ exercise: Exercise, baseline: VoiceBaseline?, attempts: [AttemptSummary]) -> Exercise {
        guard exercise.tool != .timed else { return exercise }
        var fitted = exercise
        var pass = exercise.goal.pass
        let start: Double? = switch exercise.goal.measure {
        case .timbre: baseline?.timbre
        case .flow: baseline?.flow
        case .score: baseline?.score
        case .onTarget, .brightness, .completed: nil
        }
        if let start {
            let personal = start + firstStep + perLevel * Double(exercise.level - 1)
            pass = min(pass, max(personal, 30))
        }
        let recent = attempts.filter { $0.exerciseID == exercise.id }.sorted { $0.date > $1.date }.compactMap(\.value).prefix(3)
        if recent.count >= 2 {
            let median = recent.sorted()[recent.count / 2]
            pass = max(pass, min(median + stretch, 95))
        }
        fitted.goal = ExerciseGoal(measure: exercise.goal.measure, pass: pass.rounded(), close: max(pass - closeMargin, 0).rounded())
        return fitted
    }
}
