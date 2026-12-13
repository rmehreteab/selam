import SwiftUI

private struct InstructorKey: EnvironmentKey {
    static let defaultValue = Instructor.english
}

extension EnvironmentValues {
    /// Which language lesson instructions are shown in. Set by LessonView from the learner's level.
    var instructor: Instructor {
        get { self[InstructorKey.self] }
        set { self[InstructorKey.self] = newValue }
    }
}

/// An instruction heading. In Tigrinya mode it shows Ge'ez, and tapping it reveals the
/// transliteration and English, so learners are never stuck.
struct InstructionText: View {
    @Environment(\.instructor) private var instructor
    let id: InstructionID
    var x: String? = nil
    var font: Font = .title2.weight(.heavy)
    var geezSize: CGFloat = 24
    @State private var showEnglish = false

    var body: some View {
        let line = instructor.line(id, x)
        if line.isGeez {
            Button {
                withAnimation(.snappy) { showEnglish.toggle() }
            } label: {
                VStack(alignment: .leading, spacing: 4) {
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text(line.text).font(Theme.geez(geezSize, weight: .bold))
                        Image(systemName: "character.bubble")
                            .font(.subheadline).foregroundStyle(Theme.sky)
                            .accessibilityHidden(true)
                    }
                    if showEnglish {
                        Text("\(line.translit ?? "") · \(line.english)")
                            .font(.subheadline).foregroundStyle(.secondary)
                            .transition(.opacity.combined(with: .move(edge: .top)))
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .foregroundStyle(.primary)
            .accessibilityLabel(line.english)
            .accessibilityHint("Shows the English translation")
        } else {
            Text(line.text).font(font).frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}
