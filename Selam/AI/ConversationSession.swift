import Foundation
import Observation

@MainActor
@Observable
final class ConversationSession {
    let scenario: Scenario
    let bank: PhraseBank
    let gender: LearnerGender
    private let partner: DialoguePartner
    private let fallback = ScriptedPartner()
    let usesAI: Bool

    private(set) var turns: [Turn] = []
    private(set) var suggestions: [Phrase] = []
    private(set) var stepIndex = 0
    private(set) var isThinking = false
    private(set) var isComplete = false
    private(set) var notice: String?
    private(set) var perfectTurns = 0

    init(scenario: Scenario, bank: PhraseBank, gender: LearnerGender, apiKey: String?) {
        self.scenario = scenario
        self.bank = bank
        self.gender = gender
        if let apiKey, !apiKey.isEmpty {
            partner = ClaudePartner(apiKey: apiKey)
            usesAI = true
        } else {
            partner = ScriptedPartner()
            usesAI = false
        }
    }

    /// The partner always opens with the first scripted line.
    func start() {
        guard turns.isEmpty else { return }
        let id = scenario.partnerLine(at: 0, gender: gender)
        appendPartner(id)
        suggestions = bank.phrases(scenario.steps[0].expect)
    }

    func send(_ text: String) async {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !isThinking, !isComplete else { return }

        let preferred = bank.phrases(scenario.learnerPhraseIds)
        let match = PhraseMatcher.bestMatch(trimmed, preferred: preferred, all: bank.phrases)
        if match?.isConfident == true, match?.feedback?.isExact == true { perfectTurns += 1 }
        turns.append(Turn(speaker: .learner, phrase: match?.isConfident == true ? match?.phrase : nil,
                          text: trimmed, match: match))

        isThinking = true
        defer { isThinking = false }

        let ctx = DialogueContext(scenario: scenario, gender: gender, bank: bank,
                                  history: turns, stepIndex: stepIndex, lastMatch: match)
        var move: PartnerMove
        do {
            move = try await partner.nextMove(ctx)
            notice = nil
        } catch {
            notice = "AI partner unavailable, so this turn used the script. (\(error.localizedDescription))"
            move = (try? await fallback.nextMove(ctx)) ?? PartnerMove(replyPhraseId: nil, coachNote: nil,
                                                                      suggestedLearnerIds: [], isComplete: false)
        }

        // Advance the scripted position (keeps AI and offline mode in sync).
        if let match, match.isConfident, scenario.steps[safe: stepIndex]?.expect.contains(match.phrase.id) == true {
            stepIndex = min(stepIndex + 1, scenario.steps.count)
        }

        if let note = move.coachNote, !note.isEmpty, let last = turns.indices.last {
            turns[last].coachNote = note
        }
        if let reply = move.replyPhraseId { appendPartner(reply) }
        suggestions = bank.phrases(move.suggestedLearnerIds)
        if move.isComplete || stepIndex >= scenario.steps.count {
            isComplete = true
            suggestions = []
        }
    }

    private func appendPartner(_ id: String) {
        guard let phrase = bank[id] else { return }
        turns.append(Turn(speaker: .partner, phrase: phrase, text: phrase.geez))
    }
}

extension Array {
    subscript(safe index: Int) -> Element? { indices.contains(index) ? self[index] : nil }
}
