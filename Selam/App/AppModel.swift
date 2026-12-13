import Foundation
import Observation

@Observable
final class AppModel {
    let bank: PhraseBank
    let curriculum: Curriculum
    let scenarios: [Scenario]
    let instructions: InstructionBank
    let progress = ProgressStore()
    private(set) var apiKey: String?

    init(bundle: Bundle = .main) {
        func url(_ name: String) -> URL {
            guard let u = bundle.url(forResource: name, withExtension: "json") else {
                fatalError("Missing \(name).json in app bundle")
            }
            return u
        }
        do {
            bank = try PhraseBank.load(from: url("phrases"))
            curriculum = try Curriculum.load(from: url("curriculum"))
            scenarios = try ScenarioFile.load(from: url("scenarios"))
            instructions = try InstructionBank.load(from: url("instructions"))
        } catch {
            fatalError("Could not load content: \(error)")
        }
        apiKey = KeychainStore.load()
    }

    /// Level 1 to start; each finished unit adds one.
    var level: Int { curriculum.level(completed: progress.completed) }

    /// Lesson instructions: English at Level 1, Tigrinya from Level 2 (unless turned off in Me).
    var instructor: Instructor {
        Instructor(bank: instructions, level: level, enabled: progress.tigrinyaInstructions, gender: progress.gender)
    }

    var hasAI: Bool { !(apiKey ?? "").isEmpty }

    func setAPIKey(_ key: String?) {
        let trimmed = key?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if trimmed.isEmpty {
            KeychainStore.delete()
            apiKey = nil
        } else {
            KeychainStore.save(trimmed)
            apiKey = trimmed
        }
    }

    /// Phrases from lessons the learner has finished, used for free writing practice.
    var learnedPhrases: [Phrase] {
        let ids = curriculum.allLessons.filter { progress.completed.contains($0.id) }.flatMap(\.phraseIds)
        let phrases = bank.phrases(Array(Set(ids))).filter { !$0.isTemplate }
        return phrases.isEmpty ? bank.phrases(curriculum.allLessons.first?.phraseIds ?? []) : phrases
    }
}
