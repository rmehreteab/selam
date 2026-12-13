import Foundation

struct MatchResult: Hashable {
    let phrase: Phrase
    /// What the learner's text was graded against (a template's slot filled in).
    let expectedText: String
    let feedback: WritingFeedback?
    let similarity: Double
    /// The learner typed Latin letters instead of Ge'ez.
    let usedLatin: Bool
    /// For templates like "My name is _": the value they put in the slot.
    let slotValue: String?

    var isConfident: Bool { similarity >= PhraseMatcher.acceptThreshold }
}

/// Maps free text from the learner onto the verified phrase bank.
/// The AI partner is only ever told *which bank phrase* the learner meant;
/// it never has to understand raw Tigrinya.
enum PhraseMatcher {
    static let acceptThreshold = 0.7

    static func bestMatch(_ input: String, in candidates: [Phrase]) -> MatchResult? {
        let trimmed = GeezText.normalize(input)
        guard !trimmed.isEmpty else { return nil }
        let results: [MatchResult]
        if GeezText.containsEthiopic(trimmed) {
            results = candidates.map { matchGeez(trimmed, $0) }
        } else {
            results = candidates.compactMap { matchLatin(trimmed, $0) }
        }
        return results.max { $0.similarity < $1.similarity }
    }

    /// Prefer the scenario's own phrases, fall back to the whole bank.
    static func bestMatch(_ input: String, preferred: [Phrase], all: [Phrase]) -> MatchResult? {
        if let m = bestMatch(input, in: preferred), m.isConfident { return m }
        let fallback = bestMatch(input, in: all)
        let primary = bestMatch(input, in: preferred)
        switch (primary, fallback) {
        case let (p?, f?): return f.similarity > p.similarity + 0.05 ? f : p
        case let (p?, nil): return p
        case let (nil, f?): return f
        default: return nil
        }
    }

    static func matchGeez(_ input: String, _ phrase: Phrase) -> MatchResult {
        var expected = GeezText.normalize(phrase.geez)
        var slot: String?
        if phrase.isTemplate {
            let template = GeezText.words(phrase.geez)
            let words = GeezText.words(input)
            if let slotIndex = template.firstIndex(of: "_") {
                let suffixCount = template.count - slotIndex - 1
                if words.count >= template.count {
                    let filled = Array(words[slotIndex..<(words.count - suffixCount)])
                    slot = filled.joined(separator: " ")
                } else {
                    slot = "…"
                }
                var t = template
                t[slotIndex] = slot ?? "…"
                expected = t.joined(separator: " ")
            }
        }
        var fb = WritingGrader.grade(input: input, expected: expected)
        // A verified alternative (e.g. ቻው for goodbye) counts as meaning this phrase too.
        for alt in phrase.alternatives ?? [] {
            let altFb = WritingGrader.grade(input: input, expected: alt.geez)
            if altFb.score > fb.score {
                fb = altFb
                expected = GeezText.normalize(alt.geez)
            }
        }
        return MatchResult(phrase: phrase, expectedText: expected, feedback: fb,
                           similarity: fb.score, usedLatin: false, slotValue: slot)
    }

    static func matchLatin(_ input: String, _ phrase: Phrase) -> MatchResult? {
        let key = GeezText.latinKey(input)
        guard !key.isEmpty else { return nil }
        var target = GeezText.latinKey(phrase.translit)
        var slot: String?
        if phrase.isTemplate {
            let tWords = phrase.translit.split(separator: " ").map(String.init)
            let iWords = key.split(separator: " ").map(String.init)
            if let slotIndex = tWords.firstIndex(of: "_"), iWords.count >= tWords.count {
                let suffixCount = tWords.count - slotIndex - 1
                slot = iWords[slotIndex..<(iWords.count - suffixCount)].joined(separator: " ")
                var t = tWords
                t[slotIndex] = slot!
                target = GeezText.latinKey(t.joined(separator: " "))
            }
        }
        var sim = similarity(Array(key), Array(target))
        for alt in phrase.alternatives ?? [] {
            sim = max(sim, similarity(Array(key), Array(GeezText.latinKey(alt.translit))))
        }
        return MatchResult(phrase: phrase, expectedText: phrase.geez, feedback: nil,
                           similarity: sim, usedLatin: true, slotValue: slot)
    }

    static func similarity(_ a: [Character], _ b: [Character]) -> Double {
        let n = a.count, m = b.count
        if n == 0 && m == 0 { return 1 }
        var prev = Array(0...m)
        var cur = Array(repeating: 0, count: m + 1)
        for i in 1...max(n, 1) where n > 0 {
            cur[0] = i
            if m > 0 {
                for j in 1...m {
                    cur[j] = min(prev[j] + 1, cur[j - 1] + 1, prev[j - 1] + (a[i - 1] == b[j - 1] ? 0 : 1))
                }
            }
            swap(&prev, &cur)
        }
        let dist = n == 0 ? m : prev[m]
        return max(0, 1 - Double(dist) / Double(max(n, m)))
    }
}
