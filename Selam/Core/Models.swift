import Foundation

/// Who a phrase is spoken *to*. Tigrinya marks the listener's gender and number
/// ("how are you" differs for a man, a woman, and elders/groups).
enum Addressee: String, Codable, CaseIterable, Hashable {
    case m, f, pl
}

enum LearnerGender: String, Codable, CaseIterable, Identifiable {
    case m, f
    var id: String { rawValue }
    var label: String { self == .m ? "Man" : "Woman" }
}

/// One entry in the verified phrase bank. This is the ONLY source of
/// Tigrinya text in the app. The AI never generates Ge'ez.
struct Phrase: Codable, Identifiable, Hashable {
    let id: String
    let geez: String
    let translit: String
    let english: String
    let addressee: Addressee?
    let note: String?
    let reviewedBy: String?
    /// Other verified ways to say the same thing, accepted in writing exercises.
    let alternatives: [Alternative]?

    struct Alternative: Codable, Hashable {
        let geez: String
        let translit: String
        /// Short English note shown when the learner uses this form.
        let note: String?
    }

    /// Templates contain a `_` slot, e.g. "ሽመይ _ እዩ" (My name is _).
    var isTemplate: Bool { geez.contains("_") }
    var words: [String] { GeezText.words(geez) }
}

struct PhraseBankFile: Codable {
    let version: Int
    let phrases: [Phrase]
}

struct PhraseBank {
    let phrases: [Phrase]
    private let byId: [String: Phrase]

    init(phrases: [Phrase]) {
        self.phrases = phrases
        self.byId = Dictionary(phrases.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
    }

    subscript(id: String) -> Phrase? { byId[id] }

    func phrases(_ ids: [String]) -> [Phrase] { ids.compactMap { byId[$0] } }

    static func load(from url: URL) throws -> PhraseBank {
        let file = try JSONDecoder().decode(PhraseBankFile.self, from: Data(contentsOf: url))
        return PhraseBank(phrases: file.phrases)
    }
}

// MARK: - Curriculum

struct Lesson: Codable, Identifiable, Hashable {
    let id: String
    let title: String
    let phraseIds: [String]
}

struct Unit: Codable, Identifiable, Hashable {
    let id: String
    let title: String
    let subtitle: String
    let icon: String
    let lessons: [Lesson]
}

struct Curriculum: Codable {
    let units: [Unit]

    var allLessons: [Lesson] { units.flatMap(\.lessons) }

    static func load(from url: URL) throws -> Curriculum {
        try JSONDecoder().decode(Curriculum.self, from: Data(contentsOf: url))
    }
}

// MARK: - Conversation scenarios

struct ScriptStep: Codable, Hashable {
    /// Partner phrase id. `{g}` is replaced with the learner's gender (m/f).
    let partner: String
    /// Learner phrase ids that move the conversation forward.
    let expect: [String]
    /// English hint shown when the learner gets stuck.
    let hint: String
}

struct Scenario: Codable, Identifiable, Hashable {
    let id: String
    let title: String
    let partnerName: String
    let partnerDescription: String
    /// How the learner should address the partner (m / f / pl for elders).
    let partnerAddressee: Addressee
    let icon: String
    let setting: String
    let culturalNote: String
    let steps: [ScriptStep]
    let extraPartnerIds: [String]
    let extraLearnerIds: [String]

    static func resolve(_ id: String, for gender: LearnerGender) -> String {
        id.replacingOccurrences(of: "{g}", with: gender.rawValue)
    }

    func partnerLine(at step: Int, gender: LearnerGender) -> String {
        Scenario.resolve(steps[step].partner, for: gender)
    }

    /// Every phrase id the partner is allowed to say, in order of first use.
    func partnerPhraseIds(for gender: LearnerGender) -> [String] {
        unique(steps.map { Scenario.resolve($0.partner, for: gender) } + extraPartnerIds)
    }

    /// Every phrase id the learner is expected to use in this scenario.
    var learnerPhraseIds: [String] {
        unique(steps.flatMap(\.expect) + extraLearnerIds)
    }

    private func unique(_ ids: [String]) -> [String] {
        var seen = Set<String>()
        return ids.filter { seen.insert($0).inserted }
    }
}

struct ScenarioFile: Codable {
    let scenarios: [Scenario]

    static func load(from url: URL) throws -> [Scenario] {
        try JSONDecoder().decode(ScenarioFile.self, from: Data(contentsOf: url)).scenarios
    }
}
