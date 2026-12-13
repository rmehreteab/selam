import SwiftUI

struct LessonView: View {
    @Environment(AppModel.self) private var app
    @Environment(ProgressStore.self) private var progress
    @Environment(\.dismiss) private var dismiss
    let lesson: Lesson
    @State private var model: LessonModel?

    var body: some View {
        Group {
            if let model {
                LessonContent(model: model, close: { dismiss() })
            } else {
                ProgressView()
            }
        }
        .environment(\.instructor, app.instructor)
        .onAppear {
            if model == nil { model = LessonModel(lesson: lesson, bank: app.bank) }
        }
    }
}

private struct LessonContent: View {
    @Environment(ProgressStore.self) private var progress
    @Environment(\.instructor) private var instructor
    @Bindable var model: LessonModel
    let close: () -> Void

    var body: some View {
        switch model.phase {
        case let .finished(xp):
            LessonCompleteView(xp: xp, mistakes: model.mistakes, close: close)
        case .outOfHearts:
            OutOfHeartsView(close: close)
        default:
            VStack(spacing: 0) {
                header
                ScrollView {
                    if let ex = model.current {
                        exerciseView(ex)
                            .padding(20)
                            .id(ex.id)
                            .transition(.asymmetric(insertion: .move(edge: .trailing), removal: .move(edge: .leading)).combined(with: .opacity))
                    }
                }
                .scrollDismissesKeyboard(.interactively)
                footer
            }
            .animation(.snappy, value: model.index)
        }
    }

    private var header: some View {
        HStack(spacing: 14) {
            Button(action: close) {
                Image(systemName: "xmark").font(.title3.weight(.bold)).foregroundStyle(.secondary)
            }
            ProgressView(value: model.progressFraction)
                .tint(Theme.green)
                .scaleEffect(x: 1, y: 2.4)
                .animation(.spring, value: model.progressFraction)
            HStack(spacing: 3) {
                Image(systemName: "heart.fill")
                Text("\(progress.hearts)").fontWeight(.bold)
            }
            .foregroundStyle(Theme.clay)
        }
        .padding()
    }

    @ViewBuilder
    private func exerciseView(_ ex: Exercise) -> some View {
        switch ex.kind {
        case let .introduce(p): IntroduceView(phrase: p)
        case let .chooseMeaning(p, options): ChooseMeaningView(phrase: p, options: options, model: model)
        case let .chooseGeez(p, options): ChooseGeezView(phrase: p, options: options, model: model)
        case let .build(p, tiles): BuildView(phrase: p, tiles: tiles, model: model)
        case let .match(pairs): MatchView(pairs: pairs, model: model)
        case let .write(p): WriteExerciseView(phrase: p, model: model)
        }
    }

    @ViewBuilder
    private var footer: some View {
        switch model.phase {
        case let .correct(message):
            // Varies by exercise, but stays the same while this banner is on screen.
            let praise = InstructionID.praise[model.index % InstructionID.praise.count]
            ResultBanner(correct: true, title: instructor.text(praise),
                         detail: message, feedback: model.writeFeedback) {
                model.advance(progress: progress)
            }
        case let .incorrect(answer):
            ResultBanner(correct: false, title: instructor.text(.correctAnswer), detail: answer, feedback: model.writeFeedback) {
                model.advance(progress: progress)
            }
        default:
            if case .match = model.current?.kind {
                EmptyView()
            } else {
                let isIntro: Bool = { if case .introduce = model.current?.kind { return true }; return false }()
                Button(instructor.text(isIntro ? .continueButton : .check)) { model.check(progress: progress) }
                    .buttonStyle(ChunkyButtonStyle(enabled: model.canCheck))
                    .disabled(!model.canCheck)
                    .padding()
            }
        }
    }
}

// MARK: - Exercise views

struct IntroduceView: View {
    @Environment(\.instructor) private var instructor
    let phrase: Phrase
    @State private var showLetters = false

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Label(instructor.text(.newPhrase), systemImage: "sparkles")
                .font(.subheadline.weight(.heavy)).foregroundStyle(Theme.sky)
            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .center, spacing: 14) {
                    Text(phrase.geez).font(Theme.geez(42, weight: .bold))
                    Spacer(minLength: 0)
                    SpeakerButton(phraseId: phrase.id, size: 24)
                }
                Text(phrase.translit).font(.title3).foregroundStyle(.secondary).italic()
                Text(phrase.english).font(.title3.weight(.semibold))
            }
            .padding(20)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 20).fill(Theme.card))

            if let note = phrase.note {
                Label(note, systemImage: "info.circle.fill").font(.callout).labelStyle(TipLabelStyle())
            }

            Button {
                withAnimation { showLetters.toggle() }
            } label: {
                Label(instructor.text(showLetters ? .hideLetters : .howWritten), systemImage: "character.book.closed.fill")
                    .font(.subheadline.weight(.bold))
            }
            if showLetters {
                LetterBreakdown(text: phrase.geez)
            }
        }
    }
}

struct ChooseMeaningView: View {
    let phrase: Phrase
    let options: [String]
    @Bindable var model: LessonModel

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            InstructionText(id: .whatDoesThisMean)
            HStack(spacing: 14) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(phrase.geez).font(Theme.geez(38, weight: .bold))
                    Text(phrase.translit).foregroundStyle(.secondary).italic()
                }
                Spacer(minLength: 0)
                SpeakerButton(phraseId: phrase.id, size: 20)
            }
            .padding(.vertical, 8)
            ForEach(options, id: \.self) { option in
                Button { model.selectedOption = option } label: {
                    Text(option).font(.body.weight(.semibold)).foregroundStyle(.primary)
                }
                .buttonStyle(OptionTileStyle(selected: model.selectedOption == option))
                .disabled(model.phase != .answering)
            }
        }
    }
}

struct ChooseGeezView: View {
    let phrase: Phrase
    let options: [Phrase]
    @Bindable var model: LessonModel

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            InstructionText(id: .whichMeans, x: phrase.english)
            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 14) {
                ForEach(options) { option in
                    Button { model.selectedOption = option.id } label: {
                        Text(option.geez).font(Theme.geez(28)).foregroundStyle(.primary)
                            .frame(minHeight: 70)
                    }
                    .buttonStyle(OptionTileStyle(selected: model.selectedOption == option.id))
                    .disabled(model.phase != .answering)
                }
            }
        }
    }
}

struct BuildView: View {
    let phrase: Phrase
    let tiles: [String]
    @Bindable var model: LessonModel

    var body: some View {
        VStack(alignment: .leading, spacing: 22) {
            InstructionText(id: .buildSentence)
            Text(phrase.english).font(.title3.weight(.semibold))
                .padding(14)
                .background(RoundedRectangle(cornerRadius: 14).fill(Theme.card))

            // Answer line
            FlowLayout(spacing: 8) {
                ForEach(model.placedTiles, id: \.self) { i in
                    tile(tiles[i]) { model.removeTile(i) }
                }
            }
            .frame(maxWidth: .infinity, minHeight: 60)
            .overlay(alignment: .bottom) { Rectangle().fill(Color.gray.opacity(0.3)).frame(height: 2) }

            // Word bank
            FlowLayout(spacing: 8) {
                ForEach(tiles.indices, id: \.self) { i in
                    let used = model.placedTiles.contains(i)
                    tile(tiles[i]) { model.placeTile(i) }
                        .opacity(used ? 0.15 : 1)
                        .disabled(used)
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.top, 10)
        }
    }

    private func tile(_ word: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 0) {
                Text(word).font(Theme.geez(22))
            }
            .padding(.horizontal, 14).padding(.vertical, 10)
            .background(RoundedRectangle(cornerRadius: 12).fill(Theme.background)
                .shadow(color: Color.gray.opacity(0.35), radius: 0, y: 3))
            .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.gray.opacity(0.35), lineWidth: 2))
        }
        .buttonStyle(.plain)
        .foregroundStyle(.primary)
    }
}

struct MatchView: View {
    let pairs: [Phrase]
    @Bindable var model: LessonModel
    @State private var leftOrder: [Phrase] = []
    @State private var rightOrder: [Phrase] = []

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            InstructionText(id: .matchPairs)
            HStack(alignment: .top, spacing: 14) {
                VStack(spacing: 12) {
                    ForEach(leftOrder) { p in
                        cell(Text(p.geez).font(Theme.geez(22)), id: p.id, selected: model.matchLeft == p.id) {
                            model.tapMatch(left: p.id, right: nil, pairs: pairs)
                        }
                    }
                }
                VStack(spacing: 12) {
                    ForEach(rightOrder) { p in
                        cell(Text(p.english).font(.subheadline.weight(.semibold)), id: p.id, selected: model.matchRight == p.id) {
                            model.tapMatch(left: nil, right: p.id, pairs: pairs)
                        }
                    }
                }
            }
            .modifier(Shake(animatableData: model.matchWrongFlash ? 1 : 0))
            .animation(.default, value: model.matchWrongFlash)
        }
        .onAppear {
            if leftOrder.isEmpty {
                leftOrder = pairs.shuffled()
                rightOrder = pairs.shuffled()
            }
        }
    }

    private func cell<Label: View>(_ label: Label, id: String, selected: Bool, action: @escaping () -> Void) -> some View {
        let done = model.matchedIds.contains(id)
        return Button(action: action) {
            label.foregroundStyle(done ? Color.secondary : Color.primary)
                .frame(maxWidth: .infinity, minHeight: 44)
        }
        .buttonStyle(OptionTileStyle(selected: selected))
        .opacity(done ? 0.35 : 1)
        .disabled(done || model.phase != .answering)
    }
}

struct Shake: GeometryEffect {
    var animatableData: CGFloat
    func effectValue(size: CGSize) -> ProjectionTransform {
        ProjectionTransform(CGAffineTransform(translationX: 8 * sin(animatableData * .pi * 4), y: 0))
    }
}

struct WriteExerciseView: View {
    @Environment(\.instructor) private var instructor
    let phrase: Phrase
    @Bindable var model: LessonModel
    @State private var showHint = false

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            InstructionText(id: .writeInGeez)
            HStack {
                Text(phrase.english).font(.title3.weight(.semibold))
                Spacer()
                Button(showHint ? phrase.translit : instructor.text(.hint)) { showHint.toggle() }
                    .font(.subheadline.weight(.bold))
            }
            .padding(14)
            .background(RoundedRectangle(cornerRadius: 14).fill(Theme.card))

            if let fb = model.writeFeedback {
                WritingFeedbackView(feedback: fb, showTips: false)
            } else {
                TypedText(text: model.written)
                    .frame(maxWidth: .infinity, minHeight: 56, alignment: .leading)
                    .padding(.horizontal, 12)
                    .background(RoundedRectangle(cornerRadius: 12).stroke(Theme.sky, lineWidth: 2))
            }
            FidelKeyboard(text: $model.written)
                .clipShape(RoundedRectangle(cornerRadius: 14))
                .disabled(model.phase != .answering)
        }
    }
}

// MARK: - Result & end screens

struct ResultBanner: View {
    @Environment(\.instructor) private var instructor
    let correct: Bool
    let title: String
    let detail: String?
    let feedback: WritingFeedback?
    let onContinue: () -> Void

    var body: some View {
        let color = correct ? Theme.green : Theme.clay
        VStack(alignment: .leading, spacing: 10) {
            Label(title, systemImage: correct ? "checkmark.circle.fill" : "xmark.circle.fill")
                .font(.title3.weight(.heavy))
                .foregroundStyle(color)
            if let detail {
                Text(detail).font(Theme.geez(18, weight: .medium)).foregroundStyle(color)
            }
            if let feedback, !feedback.tips.isEmpty {
                ForEach(feedback.tips, id: \.self) { tip in
                    Label(tip, systemImage: "lightbulb.fill").font(.footnote).labelStyle(TipLabelStyle())
                }
            }
            Button(instructor.text(.continueButton), action: onContinue)
                .buttonStyle(ChunkyButtonStyle(color: color, ledge: correct ? Theme.greenDark : Theme.clayDark))
                .padding(.top, 4)
        }
        .padding()
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(color.opacity(0.12))
        .transition(.move(edge: .bottom))
    }
}

struct LessonCompleteView: View {
    @Environment(\.instructor) private var instructor
    let xp: Int
    let mistakes: Int
    let close: () -> Void
    @State private var appear = false

    var body: some View {
        VStack(spacing: 24) {
            Spacer()
            Image(systemName: "cup.and.saucer.fill")
                .font(.system(size: 84))
                .foregroundStyle(Theme.gold)
                .scaleEffect(appear ? 1 : 0.3)
                .rotationEffect(.degrees(appear ? 0 : -30))
            Text(instructor.text(.lessonComplete)).font(.largeTitle.weight(.heavy)).foregroundStyle(Theme.green)
            HStack(spacing: 16) {
                statCard("Total XP", "\(xp)", "bolt.fill", Theme.gold)
                statCard("Accuracy", mistakes == 0 ? "100%" : "\(mistakes) slip\(mistakes == 1 ? "" : "s")", "target", Theme.green)
            }
            Spacer()
            Button(instructor.text(.continueButton), action: close).buttonStyle(ChunkyButtonStyle()).padding()
        }
        .padding()
        .onAppear {
            Haptics.success()
            withAnimation(.spring(response: 0.5, dampingFraction: 0.5)) { appear = true }
        }
    }

    private func statCard(_ title: String, _ value: String, _ icon: String, _ color: Color) -> some View {
        VStack(spacing: 6) {
            Text(title).font(.caption.weight(.heavy)).foregroundStyle(.white)
            Label(value, systemImage: icon).font(.title3.weight(.heavy)).foregroundStyle(color)
                .frame(maxWidth: .infinity, minHeight: 50)
                .background(RoundedRectangle(cornerRadius: 10).fill(Theme.background))
        }
        .padding(4)
        .background(RoundedRectangle(cornerRadius: 14).fill(color))
    }
}

struct OutOfHeartsView: View {
    @Environment(\.instructor) private var instructor
    let close: () -> Void
    var body: some View {
        VStack(spacing: 20) {
            Spacer()
            Image(systemName: "heart.slash.fill").font(.system(size: 72)).foregroundStyle(Theme.clay)
            Text(instructor.text(.outOfHearts)).font(.largeTitle.weight(.heavy))
            Text("Hearts refill tomorrow. Or go to the Write tab: every phrase you spell perfectly earns a heart back.")
                .multilineTextAlignment(.center).foregroundStyle(.secondary)
            Spacer()
            Button(instructor.text(.gotIt), action: close).buttonStyle(ChunkyButtonStyle(color: Theme.clay, ledge: Theme.clayDark)).padding()
        }
        .padding()
    }
}
