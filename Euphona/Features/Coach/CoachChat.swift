import Foundation
import FoundationModels
import EuphonaKit
import Synchronization

enum CoachChat {
    static let contextMessages = 8

    struct Answer {
        var text: String
        var suggestion: PlanRequest?
    }

    static func answer(_ message: String, plan: CoachPlan, snapshot: LanguageCoach.Snapshot, choice: CoachModelChoice) async -> Answer? {
        let calls = CallCounter()
        let suggestion = Suggestion(plan)
        let tools = LanguageCoach.lookUps(snapshot, calls: calls) + [SuggestChange(suggestion: suggestion, calls: calls)]
        let prompt = """
        Recent conversation:
        \(snapshot.notes)

        Today's plan:
        \(snapshot.skillProgress)

        The learner now says: \(message)
        """
        for _ in 0..<2 {
            guard let session = LanguageCoach.session(choice, tools: tools, instructions: instructions) else { return nil }
            calls.reset()
            suggestion.reset()
            if let text = try? await session.respond(to: prompt, options: LanguageCoach.options).content
                .trimmingCharacters(in: .whitespacesAndNewlines), !text.isEmpty {
                return Answer(text: text, suggestion: suggestion.request)
            }
        }
        return nil
    }

    private static var instructions: String {
        """
        You are the voice coach in Euphona, an app for people training their voice toward a more \
        feminine or more masculine sound, often trans and gender-diverse people. The learner is talking \
        to you between lessons. Answer what they actually said in one to three short, warm, plain \
        sentences; small talk, jokes and anything unclear get a friendly reply and nothing else. Only \
        when they clearly ask to change their training (easier, harder, rest, practise a skill, or back \
        to the plan), or say their voice is tired or hurts, call suggestChange once: it puts a button \
        under your answer, so ask whether they want it and never say it is done. The skills are: \
        pitch (speaking pitch), resonance (the brightness of the voice), intonation (melody and flow) \
        and carryOver (using the voice in everyday speech). Use only Euphona's own lessons and tools, \
        never invent exercises, never diagnose or give medical advice, and never comment on the \
        learner's identity. If they mention pain, tell them to rest and suggest rest. You may call tools at most \
        \(LanguageCoach.toolCallLimit) times in total. Write in \(LanguageCoach.languageName).
        """
    }
}

private struct SuggestChange: Tool {
    let name = "suggestChange"
    let description = "Suggests a change to today's training (easier, harder, rest, focus on one skill, or back to the plan) as a button the learner can tap."
    let suggestion: Suggestion
    let calls: CallCounter

    @Generable
    struct Arguments {
        @Guide(description: "The change the learner asked for.")
        var change: Change
        @Guide(description: "For focus, the skill to practise today; otherwise ignored.", .anyOf(Skill.allCases.map(\.rawValue)))
        var skill: String
    }

    @Generable
    enum Change {
        case easier, harder, rest, focus, backToPlan
    }

    func call(arguments: Arguments) async throws -> String {
        guard calls.next() <= LanguageCoach.toolCallLimit else { return "No more suggestions now." }
        let request: PlanRequest = switch arguments.change {
        case .easier: PlanRequest(.easier)
        case .harder: PlanRequest(.harder)
        case .rest: PlanRequest(.rest)
        case .focus: PlanRequest(.focus, skill: Skill(rawValue: arguments.skill) ?? .pitch)
        case .backToPlan: PlanRequest(.reset)
        }
        guard suggestion.offer(request) else {
            return "Nothing to suggest: today's lesson already works that way (no level beyond the top or below the first)."
        }
        return "Suggested. A button under your answer lets the learner confirm; ask them, and don't say it is done."
    }
}

private nonisolated final class Suggestion: Sendable {
    private let plan: CoachPlan
    private let state = Mutex<PlanRequest?>(nil)

    init(_ plan: CoachPlan) { self.plan = plan }

    func offer(_ request: PlanRequest) -> Bool {
        guard plan.isChanged(by: request) else { return false }
        state.withLock { $0 = request }
        return true
    }

    func reset() { state.withLock { $0 = nil } }
    var request: PlanRequest? { state.withLock { $0 } }
}
