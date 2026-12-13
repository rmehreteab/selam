import Foundation

/// Per-character feedback on something the learner wrote in Ge'ez.
struct CharFeedback: Identifiable, Hashable {
    enum Status: Hashable {
        case correct
        case homophone       // same sound, conventional spelling differs (accepted)
        case wrongVowel      // right consonant, wrong vowel order: ሰ vs ስ
        case strokeVariant   // one-stroke look-alike, different sound: ሰ vs ሸ
        case wrong
        case missing
        case extra
    }

    let id: Int
    let status: Status
    let expected: Character?
    let got: Character?

    var display: Character { got ?? expected ?? " " }
}

struct WritingFeedback: Hashable {
    let expected: String
    let input: String
    let chars: [CharFeedback]
    /// 0...1, where 1 is a perfect match.
    let score: Double
    let tips: [String]

    var isExact: Bool { chars.allSatisfy { $0.status == .correct } }
    var isAccepted: Bool { chars.allSatisfy { $0.status == .correct || $0.status == .homophone } }
    var problemCount: Int { chars.filter { $0.status != .correct && $0.status != .homophone }.count }
}

/// Deterministic, script-aware grading. No AI involved: an LLM can't be
/// trusted to judge Tigrinya spelling, but the structure of the fidel can.
enum WritingGrader {

    static func grade(input: String, expected: String) -> WritingFeedback {
        let e = Array(GeezText.normalize(expected))
        let g = Array(GeezText.normalize(input))
        let n = e.count, m = g.count

        // Weighted edit distance.
        var dp = Array(repeating: Array(repeating: 0.0, count: m + 1), count: n + 1)
        for i in 0...n { dp[i][0] = Double(i) }
        for j in 0...m { dp[0][j] = Double(j) }
        if n > 0 && m > 0 {
            for i in 1...n {
                for j in 1...m {
                    let sub = dp[i - 1][j - 1] + cost(e[i - 1], g[j - 1])
                    dp[i][j] = min(sub, dp[i - 1][j] + 1, dp[i][j - 1] + 1)
                }
            }
        }

        // Backtrace into an alignment.
        var ops: [(CharFeedback.Status, Character?, Character?)] = []
        var i = n, j = m
        while i > 0 || j > 0 {
            if i > 0 && j > 0 && abs(dp[i][j] - (dp[i - 1][j - 1] + cost(e[i - 1], g[j - 1]))) < 1e-9 {
                ops.append((classify(expected: e[i - 1], got: g[j - 1]), e[i - 1], g[j - 1]))
                i -= 1; j -= 1
            } else if i > 0 && abs(dp[i][j] - (dp[i - 1][j] + 1)) < 1e-9 {
                ops.append((.missing, e[i - 1], nil))
                i -= 1
            } else {
                ops.append((.extra, nil, g[j - 1]))
                j -= 1
            }
        }
        ops.reverse()

        let chars = ops.enumerated().map { idx, op in
            CharFeedback(id: idx, status: op.0, expected: op.1, got: op.2)
        }
        let denom = Double(max(n, m, 1))
        let score = max(0, 1 - dp[n][m] / denom)
        return WritingFeedback(expected: expected, input: input, chars: chars,
                               score: score, tips: tips(for: chars))
    }

    static func cost(_ expected: Character, _ got: Character) -> Double {
        switch classify(expected: expected, got: got) {
        case .correct: return 0
        case .homophone: return 0.1
        case .wrongVowel, .strokeVariant: return 0.5
        default: return 1
        }
    }

    static func classify(expected: Character, got: Character) -> CharFeedback.Status {
        if expected == got { return .correct }
        if Fidel.areHomophones(expected, got) { return .homophone }
        if Fidel.sameConsonantDifferentVowel(expected, got) { return .wrongVowel }
        if Fidel.areStrokeVariants(expected, got) { return .strokeVariant }
        return .wrong
    }

    // MARK: - Human-readable tips

    static func tips(for chars: [CharFeedback]) -> [String] {
        var tips: [String] = []
        func add(_ t: String) { if !tips.contains(t) { tips.append(t) } }

        for c in chars {
            switch c.status {
            case .wrongVowel:
                guard let e = c.expected, let g = c.got,
                      let se = Fidel.syllable(e), let sg = Fidel.syllable(g) else { continue }
                if e == "ኣ" && g == "አ" {
                    add("Tigrinya writes a word-initial “a” with ኣ (4th form), not አ.")
                } else {
                    add("\(g) → \(e): right consonant, but you need the \(Fidel.describeOrder(se.order)) instead of the \(Fidel.describeOrder(sg.order)).")
                }
            case .strokeVariant:
                guard let e = c.expected, let g = c.got else { continue }
                add("\(g) and \(e) look alike but sound different (\(Fidel.transliterate(g)) vs \(Fidel.transliterate(e))). Check the small mark on top.")
            case .homophone:
                guard let e = c.expected, let g = c.got else { continue }
                add("\(g) and \(e) sound the same. Accepted, but the usual spelling here is \(e).")
            case .missing:
                if c.expected == " " { add("Leave a space between words.") }
                else if let e = c.expected { add("Missing \(e) (\(Fidel.transliterate(e))).") }
            case .extra:
                if c.got == " " { add("There's an extra space.") }
                else if let g = c.got { add("Extra letter \(g) (\(Fidel.transliterate(g))).") }
            case .wrong:
                if let e = c.expected, let g = c.got {
                    add("\(g) (\(Fidel.transliterate(g))) should be \(e) (\(Fidel.transliterate(e))).")
                }
            case .correct:
                break
            }
        }
        return Array(tips.prefix(4))
    }
}
