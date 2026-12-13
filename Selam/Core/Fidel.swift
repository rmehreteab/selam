import Foundation

/// Knowledge about the Ge'ez script (ፊደል, fidel) as used for Tigrinya.
///
/// The Unicode Ethiopic block lays most syllables out in rows of 8:
/// base consonant + vowel order 0...7. That lets us tell a learner
/// "right consonant, wrong vowel" instead of just "wrong".
enum Fidel {
    /// Rows that don't follow the regular 8-order pattern (labiovelars like ቈ ኰ).
    static let irregularRows: Set<UInt32> = [0x1248, 0x1258, 0x1288, 0x12B0, 0x12C0, 0x1310]

    static let vowelNames = ["ä", "u", "i", "a", "e", "ə", "o", "wa"]
    static let orderNames = ["1st", "2nd", "3rd", "4th", "5th", "6th", "7th", "8th"]

    /// Consonants used in Tigrinya, in traditional order, with a Latin hint.
    static let consonants: [(char: Character, latin: String)] = [
        ("ሀ", "h"), ("ለ", "l"), ("ሐ", "H"), ("መ", "m"), ("ረ", "r"), ("ሰ", "s"),
        ("ሸ", "sh"), ("ቀ", "q"), ("ቐ", "qh"), ("በ", "b"), ("ቨ", "v"), ("ተ", "t"),
        ("ቸ", "ch"), ("ነ", "n"), ("ኘ", "ny"), ("አ", "'a"), ("ከ", "k"), ("ኸ", "kh"),
        ("ወ", "w"), ("ዐ", "'"), ("ዘ", "z"), ("ዠ", "zh"), ("የ", "y"), ("ደ", "d"),
        ("ጀ", "j"), ("ገ", "g"), ("ጠ", "T"), ("ጨ", "Ch"), ("ጰ", "P"), ("ጸ", "ts"),
        ("ፀ", "ts²"), ("ፈ", "f"), ("ፐ", "p"),
    ]

    /// Letters that sound identical in Tigrinya; spelling differs by convention.
    static let homophoneGroups: [[Character]] = [["ሰ", "ሠ"], ["ጸ", "ፀ"], ["ሀ", "ኀ"]]

    /// Letters that differ by a single stroke but are *different sounds*.
    static let strokePairs: [(Character, Character)] = [
        ("ሰ", "ሸ"), ("ተ", "ቸ"), ("ነ", "ኘ"), ("ዘ", "ዠ"), ("በ", "ቨ"),
        ("ከ", "ኸ"), ("ቀ", "ቐ"), ("ደ", "ጀ"), ("ጠ", "ጨ"),
    ]

    struct Syllable: Equatable {
        let base: UInt32
        let order: Int
    }

    static func scalar(_ c: Character) -> Unicode.Scalar? {
        c.unicodeScalars.count == 1 ? c.unicodeScalars.first : nil
    }

    static func isEthiopic(_ c: Character) -> Bool {
        guard let s = scalar(c) else { return false }
        return (0x1200...0x137F).contains(s.value)
    }

    static func syllable(_ c: Character) -> Syllable? {
        guard let s = scalar(c), (0x1200...0x135A).contains(s.value) else { return nil }
        let base = s.value & ~UInt32(7)
        guard !irregularRows.contains(base) else { return nil }
        return Syllable(base: base, order: Int(s.value & 7))
    }

    static func character(base: UInt32, order: Int) -> Character? {
        guard let s = Unicode.Scalar(base + UInt32(order)),
              s.properties.generalCategory != .unassigned else { return nil }
        return Character(s)
    }

    /// All assigned forms of a consonant: ሰ → [ሰ ሱ ሲ ሳ ሴ ስ ሶ ሷ]
    static func family(of c: Character) -> [Character] {
        guard let syl = syllable(c) else { return [c] }
        return (0..<8).compactMap { character(base: syl.base, order: $0) }
    }

    static func baseCharacter(_ c: Character) -> Character? {
        guard let syl = syllable(c) else { return nil }
        return character(base: syl.base, order: 0)
    }

    static func latin(forBase base: Character) -> String? {
        consonants.first { $0.char == base }?.latin
    }

    /// Rough syllable transliteration for teaching displays: ሳ → "sa", ስ → "s".
    static func transliterate(_ c: Character) -> String {
        guard let syl = syllable(c), let base = baseCharacter(c),
              let consonant = latin(forBase: base) ?? fallbackLatin(base) else {
            return String(c)
        }
        let vowel: String
        switch syl.order {
        case 5: vowel = ""          // 6th order is usually vowelless
        case 0: vowel = "e"
        default: vowel = vowelNames[syl.order]
        }
        return consonant + vowel
    }

    private static func fallbackLatin(_ base: Character) -> String? {
        // Homophone letters borrow their twin's sound.
        for group in homophoneGroups where group.contains(base) {
            return latin(forBase: group[0])
        }
        return nil
    }

    static func areHomophones(_ a: Character, _ b: Character) -> Bool {
        guard a != b, let sa = syllable(a), let sb = syllable(b), sa.order == sb.order,
              let ba = baseCharacter(a), let bb = baseCharacter(b) else { return false }
        return homophoneGroups.contains { $0.contains(ba) && $0.contains(bb) }
    }

    static func areStrokeVariants(_ a: Character, _ b: Character) -> Bool {
        guard let sa = syllable(a), let sb = syllable(b), sa.order == sb.order,
              let ba = baseCharacter(a), let bb = baseCharacter(b) else { return false }
        return strokePairs.contains { ($0.0 == ba && $0.1 == bb) || ($0.0 == bb && $0.1 == ba) }
    }

    static func sameConsonantDifferentVowel(_ a: Character, _ b: Character) -> Bool {
        guard a != b, let sa = syllable(a), let sb = syllable(b) else { return false }
        return sa.base == sb.base
    }

    static func describeOrder(_ order: Int) -> String {
        guard (0..<8).contains(order) else { return "?" }
        return "\(orderNames[order]) form, “\(vowelNames[order])”"
    }
}

/// Normalisation of Tigrinya text for comparison.
enum GeezText {
    static let punctuation: Set<Character> = [
        "።", "፧", "?", "!", ".", "፣", ",", "፤", ";", "፥", "፦", "\"", "“", "”", "¿", "¡",
    ]

    /// Treats the Ethiopic word separator ፡ as a space, drops punctuation,
    /// and collapses whitespace.
    static func normalize(_ s: String) -> String {
        var out = ""
        for ch in s {
            if ch == "፡" || punctuation.contains(ch) { out.append(" ") } else { out.append(ch) }
        }
        return out.split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }

    static func words(_ s: String) -> [String] {
        normalize(s).split(separator: " ").map(String.init)
    }

    static func containsEthiopic(_ s: String) -> Bool {
        s.contains { Fidel.isEthiopic($0) }
    }

    /// Lowercased Latin letters only, for matching transliterated input.
    static func latinKey(_ s: String) -> String {
        let lowered = s.lowercased()
        var out = ""
        for ch in lowered {
            if ch.isLetter && ch.isASCII { out.append(ch) } else if ch.isWhitespace { out.append(" ") }
        }
        return out.split(separator: " ").joined(separator: " ")
    }

    /// Removes every Ethiopic character. Used as a guard on AI output so that
    /// the model can never show the learner unverified Tigrinya.
    static func strippingEthiopic(_ s: String) -> String {
        let kept = s.filter { !Fidel.isEthiopic($0) && $0 != "፡" }
        return kept.replacingOccurrences(of: "  ", with: " ")
            .replacingOccurrences(of: "“”", with: "")
            .replacingOccurrences(of: "\"\"", with: "")
            .replacingOccurrences(of: "()", with: "")
            .trimmingCharacters(in: .whitespaces)
    }
}
