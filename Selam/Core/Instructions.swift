import Foundation

/// Lesson instructions ("What does this mean?", "Check", ...).
///
/// At Level 1 they're in English. From Level 2 they switch to Tigrinya, so learners read Ge'ez
/// for the parts of the screen they already understand. Like every other Tigrinya string in the
/// app, the wording comes from a reviewed file (`instructions.json`), never from AI.
enum InstructionID: String, CaseIterable {
    case newPhrase = "new_phrase"
    case howWritten = "how_written"
    case hideLetters = "hide_letters"
    case whatDoesThisMean = "what_does_this_mean"
    case whichMeans = "which_means"          // template: {x} is the English meaning
    case buildSentence = "build_sentence"
    case matchPairs = "match_pairs"
    case writeInGeez = "write_in_geez"
    case hint
    case check
    case continueButton = "continue"
    case correctAnswer = "correct_answer"
    case praise1 = "praise_1", praise2 = "praise_2", praise3 = "praise_3", praise4 = "praise_4"
    case lessonComplete = "lesson_complete"
    case outOfHearts = "out_of_hearts"
    case gotIt = "got_it"

    /// The English wording, used at Level 1 and as the tap-to-translate gloss.
    var english: String {
        switch self {
        case .newPhrase: "New phrase"
        case .howWritten: "How is this written?"
        case .hideLetters: "Hide letters"
        case .whatDoesThisMean: "What does this mean?"
        case .whichMeans: "Which one means “{x}”?"
        case .buildSentence: "Write this in Tigrinya"
        case .matchPairs: "Tap the matching pairs"
        case .writeInGeez: "Write it in Ge'ez"
        case .hint: "Hint"
        case .check: "Check"
        case .continueButton: "Continue"
        case .correctAnswer: "Correct answer:"
        case .praise1: "Nice!"
        case .praise2: "Great job!"
        case .praise3: "Correct!"
        case .praise4: "Well done!"
        case .lessonComplete: "Lesson complete!"
        case .outOfHearts: "Out of hearts"
        case .gotIt: "Got it"
        }
    }

    static let praise: [InstructionID] = [.praise1, .praise2, .praise3, .praise4]
}

struct InstructionBank: Codable {
    struct Form: Codable, Hashable {
        let geez: String
        let translit: String
    }

    struct Entry: Codable, Hashable {
        let id: String
        let english: String
        /// Wording for a male learner, or for everyone when `f` is absent.
        let m: Form
        /// Wording for a female learner, only where Tigrinya changes it (commands like "Check").
        let f: Form?
        let reviewedBy: String?

        func form(for gender: LearnerGender) -> Form { gender == .f ? (f ?? m) : m }
    }

    let instructions: [Entry]

    subscript(id: InstructionID) -> Entry? { instructions.first { $0.id == id.rawValue } }

    static func load(from url: URL) throws -> InstructionBank {
        try JSONDecoder().decode(InstructionBank.self, from: Data(contentsOf: url))
    }
}

/// One instruction ready to show: the text to display and, when that text is Tigrinya, the English
/// to reveal on tap.
struct InstructionLine: Hashable {
    let text: String
    let isGeez: Bool
    let translit: String?
    let english: String
}

/// Decides which language instructions appear in.
struct Instructor {
    /// Instructions switch to Tigrinya once the learner reaches this level.
    static let tigrinyaFromLevel = 2

    var bank: InstructionBank?
    var useTigrinya: Bool
    var gender: LearnerGender

    static let english = Instructor(bank: nil, useTigrinya: false, gender: .f)

    init(bank: InstructionBank?, useTigrinya: Bool, gender: LearnerGender) {
        self.bank = bank
        self.useTigrinya = useTigrinya
        self.gender = gender
    }

    init(bank: InstructionBank?, level: Int, enabled: Bool, gender: LearnerGender) {
        self.init(bank: bank, useTigrinya: enabled && level >= Self.tigrinyaFromLevel, gender: gender)
    }

    func line(_ id: InstructionID, _ x: String? = nil) -> InstructionLine {
        let english = Self.fill(id.english, x)
        // Falls back to English if a Tigrinya entry is missing, rather than showing nothing.
        guard useTigrinya, let form = bank?[id]?.form(for: gender) else {
            return InstructionLine(text: english, isGeez: false, translit: nil, english: english)
        }
        return InstructionLine(text: Self.fill(form.geez, x), isGeez: true,
                               translit: Self.fill(form.translit, x), english: english)
    }

    func text(_ id: InstructionID, _ x: String? = nil) -> String { line(id, x).text }

    private static func fill(_ s: String, _ x: String?) -> String {
        guard let x else { return s }
        return s.replacingOccurrences(of: "{x}", with: x)
    }
}

extension Curriculum {
    /// Level 1 to start; each fully finished unit adds a level.
    func level(completed: Set<String>) -> Int {
        1 + units.filter { unit in unit.lessons.allSatisfy { completed.contains($0.id) } }.count
    }
}
