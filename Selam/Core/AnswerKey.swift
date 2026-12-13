import Foundation

/// One way of writing a phrase that the app accepts as correct.
struct AcceptedAnswer: Hashable {
    enum Kind: Hashable {
        /// The phrase itself.
        case main
        /// Another verified way to say the same thing, e.g. ቻው ("ciao") for goodbye.
        case alternative(note: String?)
        /// The same phrase in the form for a different listener, e.g. ደሓን ኩን (to a man)
        /// when the prompt was "Goodbye (to a woman)".
        case otherForm(Addressee)
    }

    let geez: String
    let translit: String
    let kind: Kind
}

/// The result of grading something the learner wrote against every accepted answer.
struct WrittenAnswerResult {
    /// The accepted answer the learner's text was closest to.
    let closest: AcceptedAnswer
    /// Letter-by-letter feedback against `closest`.
    let feedback: WritingFeedback
    /// The phrase's main form, to show as "another way" when they used a different one.
    let main: Phrase
    /// English explanation when the learner used an alternative or another listener's form.
    let note: String?

    var isAccepted: Bool { feedback.isAccepted }
    var isExact: Bool { feedback.isExact }
}

/// Decides which written answers count as correct. Every accepted answer comes from the
/// phrase bank: the phrase, its listed alternatives, and its forms for other listeners.
enum AnswerKey {
    static func answers(for phrase: Phrase, in bank: PhraseBank) -> [AcceptedAnswer] {
        var result = [AcceptedAnswer(geez: phrase.geez, translit: phrase.translit, kind: .main)]
        for alt in phrase.alternatives ?? [] {
            result.append(AcceptedAnswer(geez: alt.geez, translit: alt.translit, kind: .alternative(note: alt.note)))
        }
        for sibling in otherForms(of: phrase, in: bank) {
            guard let to = sibling.addressee else { continue }
            result.append(AcceptedAnswer(geez: sibling.geez, translit: sibling.translit, kind: .otherForm(to)))
        }
        // Drop duplicates (e.g. ቻው listed as an alternative on every form of "goodbye").
        var seen = Set<String>()
        return result.filter { seen.insert(GeezText.normalize($0.geez)).inserted }
    }

    /// The same phrase said to other listeners: how_are_you_m / _f / _pl.
    static func otherForms(of phrase: Phrase, in bank: PhraseBank) -> [Phrase] {
        guard phrase.addressee != nil, let base = baseId(phrase.id) else { return [] }
        return Addressee.allCases.compactMap { bank["\(base)_\($0.rawValue)"] }.filter { $0.id != phrase.id }
    }

    private static func baseId(_ id: String) -> String? {
        for suffix in Addressee.allCases.map({ "_\($0.rawValue)" }) where id.hasSuffix(suffix) {
            return String(id.dropLast(suffix.count))
        }
        return nil
    }

    static func grade(_ input: String, for phrase: Phrase, in bank: PhraseBank) -> WrittenAnswerResult {
        let candidates = answers(for: phrase, in: bank)
        var best = candidates[0]
        var bestFeedback = WritingGrader.grade(input: input, expected: best.geez)
        for candidate in candidates.dropFirst() {
            let fb = WritingGrader.grade(input: input, expected: candidate.geez)
            // Only switch away from the main answer when another one is clearly closer.
            if fb.score > bestFeedback.score + 0.0001 {
                best = candidate
                bestFeedback = fb
            }
        }
        return WrittenAnswerResult(closest: best, feedback: bestFeedback, main: phrase,
                                   note: bestFeedback.isAccepted ? note(for: best, main: phrase) : nil)
    }

    static func note(for answer: AcceptedAnswer, main: Phrase) -> String? {
        switch answer.kind {
        case .main:
            return nil
        case let .alternative(note):
            let extra = note.map { " \($0)" } ?? ""
            return "Also correct!\(extra) The form taught here is \(main.geez) (\(main.translit))."
        case let .otherForm(to):
            let target = main.addressee.map(listener) ?? "this person"
            return "Accepted. That's how you say it \(listener(to)). Speaking \(target), it's \(main.geez) (\(main.translit))."
        }
    }

    static func listener(_ a: Addressee) -> String {
        switch a {
        case .m: "to a man"
        case .f: "to a woman"
        case .pl: "to elders or a group"
        }
    }
}
