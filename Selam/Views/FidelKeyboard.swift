import SwiftUI

/// In-app Ge'ez keyboard: tap a consonant, then pick its vowel form.
/// iOS has no built-in Tigrinya keyboard, so learners need this.
struct FidelKeyboard: View {
    @Binding var text: String
    @State private var activeBase: Character?

    private let columns = Array(repeating: GridItem(.flexible(), spacing: 4), count: 8)

    var body: some View {
        VStack(spacing: 6) {
            familyRow
            LazyVGrid(columns: columns, spacing: 4) {
                ForEach(Fidel.consonants, id: \.char) { item in
                    Button {
                        Haptics.tap()
                        activeBase = activeBase == item.char ? nil : item.char
                    } label: {
                        VStack(spacing: 0) {
                            Text(String(item.char)).font(Theme.geez(20))
                            Text(item.latin).font(.system(size: 9)).foregroundStyle(.secondary)
                        }
                        .frame(maxWidth: .infinity, minHeight: 40)
                        .background(RoundedRectangle(cornerRadius: 8)
                            .fill(activeBase == item.char ? Theme.gold.opacity(0.35) : Theme.background))
                        .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.gray.opacity(0.25)))
                    }
                    .buttonStyle(.plain)
                }
            }
            HStack(spacing: 4) {
                key("space", width: nil) { text.append(" ") }
                key("?", width: 44) { text.append("?") }
                key("።", width: 44) { text.append("።") }
                key("⌫", width: 64) {
                    if !text.isEmpty { text.removeLast() }
                }
            }
        }
        .padding(8)
        .background(Theme.card)
    }

    /// The 7–8 vowel forms of the selected consonant. Shown big, with sounds.
    @ViewBuilder private var familyRow: some View {
        if let base = activeBase {
            HStack(spacing: 4) {
                ForEach(Array(Fidel.family(of: base).enumerated()), id: \.offset) { order, ch in
                    Button {
                        Haptics.tap()
                        text.append(ch)
                        activeBase = nil
                    } label: {
                        VStack(spacing: 1) {
                            Text(String(ch)).font(Theme.geez(26))
                            Text(Fidel.transliterate(ch)).font(.system(size: 10, weight: .medium))
                                .foregroundStyle(.secondary)
                        }
                        .frame(maxWidth: .infinity, minHeight: 54)
                        .background(RoundedRectangle(cornerRadius: 10).fill(Theme.gold.opacity(order == 0 ? 0.45 : 0.25)))
                    }
                    .buttonStyle(.plain)
                }
            }
            .transition(.move(edge: .bottom).combined(with: .opacity))
        } else {
            Text("Tap a letter, then choose its vowel")
                .font(.caption).foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, minHeight: 54)
        }
    }

    private func key(_ label: String, width: CGFloat?, action: @escaping () -> Void) -> some View {
        Button {
            Haptics.tap()
            action()
        } label: {
            Text(label)
                .font(.subheadline.weight(.semibold))
                .frame(maxWidth: width ?? .infinity, minHeight: 40)
                .frame(width: width)
                .background(RoundedRectangle(cornerRadius: 8).fill(Theme.background))
                .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.gray.opacity(0.25)))
        }
        .buttonStyle(.plain)
    }
}

/// Shows what the learner wrote, letter by letter, coloured by the grader.
struct WritingFeedbackView: View {
    let feedback: WritingFeedback
    var showTips = true

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            FlowLayout(spacing: 2) {
                ForEach(feedback.chars) { c in
                    letter(c)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if !feedback.isExact {
                HStack(spacing: 4) {
                    Text("Correct:").font(.caption).foregroundStyle(.secondary)
                    Text(GeezText.normalize(feedback.expected)).font(Theme.geez(16))
                }
            }
            if showTips {
                ForEach(feedback.tips, id: \.self) { tip in
                    Label(tip, systemImage: "lightbulb.fill")
                        .font(.footnote)
                        .labelStyle(TipLabelStyle())
                }
            }
        }
    }

    @ViewBuilder
    private func letter(_ c: CharFeedback) -> some View {
        let (color, strike): (Color, Bool) = {
            switch c.status {
            case .correct: return (Theme.green, false)
            case .homophone: return (Theme.goldDark, false)
            case .wrongVowel, .strokeVariant: return (.orange, false)
            case .wrong: return (Theme.clay, false)
            case .missing: return (.gray, false)
            case .extra: return (Theme.clay, true)
            }
        }()
        let shown = c.status == .missing ? (c.expected == " " ? "␣" : String(c.expected ?? " ")) : String(c.display)
        Text(shown)
            .font(Theme.geez(26))
            .foregroundStyle(color.opacity(c.status == .missing ? 0.5 : 1))
            .strikethrough(strike, color: Theme.clay)
            .padding(.horizontal, 2)
            .background(alignment: .bottom) {
                if c.status != .correct {
                    Rectangle().fill(color).frame(height: 2)
                }
            }
    }
}

struct TipLabelStyle: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            configuration.icon.foregroundStyle(Theme.gold)
            configuration.title.fixedSize(horizontal: false, vertical: true)
        }
    }
}

/// Breaks a phrase into letters with sounds underneath: great for learners
/// who can speak but never learned to read the fidel.
struct LetterBreakdown: View {
    let text: String

    var body: some View {
        FlowLayout(spacing: 6) {
            ForEach(Array(text.enumerated()), id: \.offset) { _, ch in
                if Fidel.isEthiopic(ch) && ch != "፡" {
                    VStack(spacing: 2) {
                        Text(String(ch)).font(Theme.geez(22))
                        Text(Fidel.transliterate(ch)).font(.caption2).foregroundStyle(.secondary)
                    }
                    .padding(.horizontal, 6).padding(.vertical, 4)
                    .background(RoundedRectangle(cornerRadius: 8).fill(Theme.card))
                } else if ch == " " {
                    Spacer().frame(width: 10, height: 1)
                }
            }
        }
    }
}

struct VerifiedBadge: View {
    var body: some View {
        Label("Phrase bank", systemImage: "checkmark.seal.fill")
            .font(.caption2.weight(.semibold))
            .foregroundStyle(Theme.green)
    }
}

/// What the learner has typed with the Ge'ez keyboard. Each space shows as a faint ␣, so it's
/// clear a space was typed, and a blinking cursor marks where the next letter goes.
struct TypedText: View {
    let text: String
    var size: CGFloat = 32

    var body: some View {
        TimelineView(.periodic(from: .now, by: 0.55)) { context in
            let blinkOn = Int(context.date.timeIntervalSinceReferenceDate / 0.55) % 2 == 0
            (rendered + Text("|").foregroundStyle(blinkOn ? Theme.sky : .clear))
                .font(Theme.geez(size))
        }
        .accessibilityElement()
        .accessibilityLabel(text.isEmpty ? "Nothing typed yet" : text)
    }

    private var rendered: Text {
        text.reduce(Text("")) { result, ch in
            ch == " "
                ? result + Text("␣").foregroundStyle(Theme.sky.opacity(0.55))
                : result + Text(String(ch))
        }
    }
}
