import SwiftUI

struct WriteView: View {
    enum Mode: String, CaseIterable { case practice = "Practice", chart = "Fidel chart" }
    @State private var mode: Mode = .practice

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                Picker("Mode", selection: $mode) {
                    ForEach(Mode.allCases, id: \.self) { Text($0.rawValue) }
                }
                .pickerStyle(.segmented)
                .padding()
                switch mode {
                case .practice: WritingPracticeView()
                case .chart: FidelChartView()
                }
            }
            .navigationTitle("Write")
            .inlineNavTitle()
        }
    }
}

/// Free writing practice on phrases you've learned. Perfect spelling earns hearts.
struct WritingPracticeView: View {
    @Environment(AppModel.self) private var app
    @Environment(ProgressStore.self) private var progress
    @State private var phrase: Phrase?
    @State private var written = ""
    @State private var result: WrittenAnswerResult?
    @State private var showHint = false

    var body: some View {
        VStack(spacing: 14) {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    if let phrase {
                        HStack {
                            VStack(alignment: .leading, spacing: 4) {
                                Text("Write in Ge'ez").font(.caption.weight(.heavy)).foregroundStyle(.secondary)
                                Text(phrase.english).font(.title2.weight(.bold))
                            }
                            Spacer()
                            Button(showHint ? phrase.translit : "Hint") { showHint.toggle() }
                                .font(.subheadline.weight(.bold))
                        }
                        if let result {
                            WritingFeedbackView(feedback: result.feedback)
                            if let note = result.note {
                                Label(note, systemImage: "checkmark.bubble.fill")
                                    .font(.callout).labelStyle(TipLabelStyle())
                            }
                            if result.isExact {
                                Label(progress.hearts < ProgressStore.maxHearts ? "Perfect! +1 heart" : "Perfect!",
                                      systemImage: "heart.fill")
                                    .font(.headline).foregroundStyle(Theme.clay)
                            }
                        } else {
                            TypedText(text: written)
                                .frame(maxWidth: .infinity, minHeight: 56, alignment: .leading)
                                .padding(.horizontal, 12)
                                .background(RoundedRectangle(cornerRadius: 12).stroke(Theme.sky, lineWidth: 2))
                        }
                    }
                }
                .padding(.horizontal)
            }
            if result == nil {
                Button("Check", action: check)
                    .buttonStyle(ChunkyButtonStyle(enabled: !written.isEmpty))
                    .disabled(written.isEmpty)
                    .padding(.horizontal)
                FidelKeyboard(text: $written)
            } else {
                Button("Next phrase", action: next)
                    .buttonStyle(ChunkyButtonStyle(color: Theme.sky, ledge: Theme.skyDark))
                    .padding()
            }
        }
        .onAppear { if phrase == nil { next() } }
    }

    private func check() {
        guard let phrase else { return }
        // Accepts the phrase, its verified alternatives, and its forms for other listeners.
        let r = AnswerKey.grade(written, for: phrase, in: app.bank)
        result = r
        if r.isExact {
            Haptics.success()
            progress.gainHeart()
            progress.addXP(2)
        } else {
            Haptics.error()
        }
    }

    private func next() {
        let pool = app.learnedPhrases.filter { $0.id != phrase?.id }
        phrase = pool.randomElement() ?? phrase
        written = ""
        result = nil
        showHint = false
    }
}

/// Explore every consonant and its vowel forms.
struct FidelChartView: View {
    @State private var selected: Character = "ሰ"
    private let columns = Array(repeating: GridItem(.flexible(), spacing: 6), count: 6)

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 10) {
                    Text("Each letter has 7 forms, one per vowel. Learn the shape changes once and you can read them all.")
                        .font(.footnote).foregroundStyle(.secondary)
                    HStack(spacing: 6) {
                        ForEach(Array(Fidel.family(of: selected).enumerated()), id: \.offset) { order, ch in
                            VStack(spacing: 2) {
                                Text(String(ch)).font(Theme.geez(30, weight: .bold))
                                Text(Fidel.transliterate(ch)).font(.caption.weight(.semibold))
                                Text(Fidel.orderNames[order]).font(.system(size: 9)).foregroundStyle(.secondary)
                            }
                            .frame(maxWidth: .infinity, minHeight: 80)
                            .background(RoundedRectangle(cornerRadius: 10).fill(Theme.gold.opacity(order == 0 ? 0.4 : 0.18)))
                        }
                    }
                    if let twin = Fidel.strokePairs.first(where: { $0.0 == selected || $0.1 == selected }) {
                        let other = twin.0 == selected ? twin.1 : twin.0
                        Label("Don't confuse with \(String(other)) (\(Fidel.latin(forBase: other) ?? "")). One extra stroke, a different sound.",
                              systemImage: "eye.trianglebadge.exclamationmark")
                            .font(.footnote).labelStyle(TipLabelStyle())
                    }
                }
                .padding()
                .background(RoundedRectangle(cornerRadius: 16).fill(Theme.card))

                LazyVGrid(columns: columns, spacing: 6) {
                    ForEach(Fidel.consonants, id: \.char) { item in
                        Button { withAnimation(.snappy) { selected = item.char } } label: {
                            VStack(spacing: 0) {
                                Text(String(item.char)).font(Theme.geez(26))
                                Text(item.latin).font(.caption2).foregroundStyle(.secondary)
                            }
                            .frame(maxWidth: .infinity, minHeight: 56)
                            .background(RoundedRectangle(cornerRadius: 10)
                                .fill(selected == item.char ? Theme.green.opacity(0.2) : Theme.background))
                            .overlay(RoundedRectangle(cornerRadius: 10)
                                .stroke(selected == item.char ? Theme.green : Color.gray.opacity(0.25), lineWidth: 2))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .padding(.horizontal)
        }
    }
}
