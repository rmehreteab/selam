import Foundation

struct Exercise: Identifiable {
    enum Kind {
        case introduce(Phrase)
        case chooseMeaning(Phrase, options: [String])
        case chooseGeez(Phrase, options: [Phrase])
        case build(Phrase, tiles: [String])
        case match([Phrase])
        case write(Phrase)
    }

    let id = UUID()
    let kind: Kind

    /// The exercise again, with a fresh id, for re-queueing after a mistake.
    func retry() -> Exercise { Exercise(kind: kind) }

    var isScored: Bool {
        if case .introduce = kind { return false }
        return true
    }
}

/// Builds a Duolingo-style lesson sequence from bank phrases.
enum ExerciseGenerator {

    static func exercises(for lesson: Lesson, bank: PhraseBank) -> [Exercise] {
        var rng = SystemRandomNumberGenerator()
        return exercises(for: lesson, bank: bank, using: &rng)
    }

    static func exercises<G: RandomNumberGenerator>(for lesson: Lesson, bank: PhraseBank, using rng: inout G) -> [Exercise] {
        let phrases = bank.phrases(lesson.phraseIds).filter { !$0.isTemplate }
        guard !phrases.isEmpty else { return [] }
        let pool = bank.phrases.filter { !$0.isTemplate }

        var out: [Exercise] = []

        // 1. Introduce each phrase, then immediately check recognition.
        for p in phrases {
            out.append(Exercise(kind: .introduce(p)))
            out.append(Exercise(kind: .chooseMeaning(p, options: meaningOptions(for: p, pool: pool, using: &rng))))
        }

        // 2. Recall: build multi-word phrases from tiles, pick single words.
        for p in phrases.shuffled(using: &rng) {
            if p.words.count >= 2 {
                out.append(Exercise(kind: .build(p, tiles: tiles(for: p, pool: pool, using: &rng))))
            } else {
                out.append(Exercise(kind: .chooseGeez(p, options: geezOptions(for: p, pool: pool, using: &rng))))
            }
        }

        // 3. Match pairs.
        if phrases.count >= 3 {
            out.append(Exercise(kind: .match(Array(phrases.shuffled(using: &rng).prefix(4)))))
        }

        // 4. Write in Ge'ez: the two shortest phrases (writing is hard!).
        for p in phrases.sorted(by: { $0.geez.count < $1.geez.count }).prefix(2) {
            out.append(Exercise(kind: .write(p)))
        }
        return out
    }

    static func meaningOptions<G: RandomNumberGenerator>(for p: Phrase, pool: [Phrase], using rng: inout G) -> [String] {
        let distractors = pool.filter { $0.english != p.english && $0.id != p.id }
            .shuffled(using: &rng).prefix(3).map(\.english)
        return ([p.english] + distractors).shuffled(using: &rng)
    }

    static func geezOptions<G: RandomNumberGenerator>(for p: Phrase, pool: [Phrase], using rng: inout G) -> [Phrase] {
        // Prefer distractors that look similar (share a first letter) to make it a real test.
        let others = pool.filter { $0.geez != p.geez && $0.english != p.english }
        let similar = others.filter { $0.geez.first == p.geez.first }.shuffled(using: &rng)
        let rest = others.shuffled(using: &rng)
        var picked: [Phrase] = []
        for o in similar + rest where !picked.contains(o) && picked.count < 3 { picked.append(o) }
        return ([p] + picked).shuffled(using: &rng)
    }

    static func tiles<G: RandomNumberGenerator>(for p: Phrase, pool: [Phrase], using rng: inout G) -> [String] {
        let answer = p.words
        let distractorWords = Set(pool.flatMap(\.words)).subtracting(answer)
        let distractors = Array(distractorWords).shuffled(using: &rng).prefix(max(2, 5 - answer.count))
        return (answer + distractors).shuffled(using: &rng)
    }

    static func isCorrectBuild(_ placed: [String], for p: Phrase) -> Bool {
        placed == p.words
    }
}
