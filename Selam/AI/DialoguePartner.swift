import Foundation

/// One line in a practice conversation.
struct Turn: Identifiable, Hashable {
    enum Speaker: Hashable { case partner, learner }

    let id = UUID()
    let speaker: Speaker
    /// Partner turns always carry a bank phrase. Learner turns carry the match (if any).
    let phrase: Phrase?
    let text: String
    var match: MatchResult? = nil
    var coachNote: String? = nil
}

struct DialogueContext {
    let scenario: Scenario
    let gender: LearnerGender
    let bank: PhraseBank
    let history: [Turn]
    let stepIndex: Int
    let lastMatch: MatchResult?
}

/// What the partner does next. Only phrase *ids*: the Tigrinya comes from the bank.
struct PartnerMove {
    var replyPhraseId: String?
    var coachNote: String?
    var suggestedLearnerIds: [String]
    var isComplete: Bool
}

protocol DialoguePartner {
    func nextMove(_ ctx: DialogueContext) async throws -> PartnerMove
}

/// Offline partner that follows the scenario script. Also the safety net
/// whenever the AI is unavailable or returns something invalid.
struct ScriptedPartner: DialoguePartner {
    func nextMove(_ ctx: DialogueContext) async throws -> PartnerMove {
        let steps = ctx.scenario.steps
        let step = steps[min(ctx.stepIndex, steps.count - 1)]

        guard let match = ctx.lastMatch, match.isConfident, step.expect.contains(match.phrase.id) else {
            // Not what we expected: repeat the question and give a hint.
            let heard = ctx.lastMatch.flatMap { $0.isConfident ? $0.phrase.english : nil }
            let note = heard.map { "I understood “\($0)”, but try answering the question. \(step.hint)" } ?? step.hint
            return PartnerMove(replyPhraseId: ctx.scenario.partnerLine(at: ctx.stepIndex, gender: ctx.gender),
                               coachNote: note,
                               suggestedLearnerIds: step.expect,
                               isComplete: false)
        }

        let next = ctx.stepIndex + 1
        if next >= steps.count {
            return PartnerMove(replyPhraseId: nil,
                               coachNote: "You finished the whole conversation. Great work!",
                               suggestedLearnerIds: [], isComplete: true)
        }
        return PartnerMove(replyPhraseId: ctx.scenario.partnerLine(at: next, gender: ctx.gender),
                           coachNote: nil,
                           suggestedLearnerIds: steps[next].expect,
                           isComplete: false)
    }
}
