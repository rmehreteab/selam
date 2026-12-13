import SwiftUI

struct PracticeListView: View {
    @Environment(AppModel.self) private var app
    @Environment(ProgressStore.self) private var progress

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    modeBanner
                    ForEach(app.scenarios) { s in
                        NavigationLink(value: s) { ScenarioCard(scenario: s, done: progress.conversationsDone.contains(s.id)) }
                            .buttonStyle(.plain)
                    }
                }
                .padding()
            }
            .navigationTitle("Talk")
            .navigationDestination(for: Scenario.self) { s in
                ChatView(scenario: s)
            }
        }
    }

    private var modeBanner: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: app.hasAI ? "sparkles" : "text.bubble.fill")
                .font(.title2).foregroundStyle(app.hasAI ? Theme.sky : Theme.goldDark)
            VStack(alignment: .leading, spacing: 4) {
                Text(app.hasAI ? "AI partner on" : "Scripted partner").font(.headline)
                Text(app.hasAI
                     ? "Claude reacts to what you write and coaches you. Everything it says in Tigrinya comes from the verified phrase bank."
                     : "Add a Claude API key in Me to get an AI partner that reacts to you. Scripted mode works offline.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
        }
        .padding()
        .background(RoundedRectangle(cornerRadius: 16).fill(Theme.card))
    }
}

struct ScenarioCard: View {
    let scenario: Scenario
    let done: Bool

    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: scenario.icon)
                .font(.title)
                .foregroundStyle(.white)
                .frame(width: 58, height: 58)
                .background(RoundedRectangle(cornerRadius: 14).fill(Theme.green))
            VStack(alignment: .leading, spacing: 4) {
                Text(scenario.title).font(.headline)
                Text("with \(scenario.partnerName)").font(.subheadline).foregroundStyle(.secondary)
            }
            Spacer()
            Image(systemName: done ? "checkmark.seal.fill" : "chevron.right")
                .foregroundStyle(done ? Theme.gold : .secondary)
        }
        .padding()
        .background(RoundedRectangle(cornerRadius: 18).stroke(Color.gray.opacity(0.25), lineWidth: 2))
        .contentShape(Rectangle())
    }
}

struct ChatView: View {
    @Environment(AppModel.self) private var app
    @Environment(ProgressStore.self) private var progress
    let scenario: Scenario
    @State private var session: ConversationSession?

    var body: some View {
        Group {
            if let session {
                ChatContent(session: session)
            } else {
                ProgressView()
            }
        }
        .navigationTitle(scenario.partnerName)
        .inlineNavTitle()
        .hidesTabBar()
        .onAppear {
            if session == nil {
                let s = ConversationSession(scenario: scenario, bank: app.bank,
                                            gender: progress.gender, apiKey: app.apiKey)
                s.start()
                session = s
            }
        }
    }
}

private struct ChatContent: View {
    @Environment(ProgressStore.self) private var progress
    let session: ConversationSession
    @State private var input = ""
    @State private var useFidel = true
    @State private var showEnglish = true
    @State private var rewarded = false

    var body: some View {
        VStack(spacing: 0) {
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(spacing: 14) {
                        intro
                        ForEach(session.turns) { turn in
                            TurnView(turn: turn, partnerName: session.scenario.partnerName, showEnglish: showEnglish)
                                .id(turn.id)
                        }
                        if session.isThinking {
                            HStack {
                                ProgressView()
                                Text("\(session.scenario.partnerName) is thinking…").font(.footnote).foregroundStyle(.secondary)
                                Spacer()
                            }
                            .id("thinking")
                        }
                        if let notice = session.notice {
                            Text(notice).font(.caption).foregroundStyle(.secondary).multilineTextAlignment(.center)
                        }
                        if session.isComplete { completeCard }
                    }
                    .padding()
                }
                .onChange(of: session.turns.count) {
                    withAnimation { proxy.scrollTo(session.turns.last?.id, anchor: .bottom) }
                }
            }
            if !session.isComplete { inputArea }
        }
        .toolbar {
            ToolbarItem {
                Button { showEnglish.toggle() } label: {
                    Image(systemName: showEnglish ? "captions.bubble.fill" : "captions.bubble")
                }
            }
        }
    }

    private var intro: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(session.scenario.setting).font(.subheadline)
            Label(session.scenario.culturalNote, systemImage: "globe.africa.fill")
                .font(.footnote).labelStyle(TipLabelStyle())
            HStack {
                Label(session.usesAI ? "AI partner" : "Scripted", systemImage: session.usesAI ? "sparkles" : "text.bubble")
                Spacer()
                VerifiedBadge()
            }
            .font(.caption2.weight(.semibold)).foregroundStyle(.secondary)
        }
        .padding()
        .background(RoundedRectangle(cornerRadius: 16).fill(Theme.card))
    }

    private var completeCard: some View {
        VStack(spacing: 10) {
            Image(systemName: "party.popper.fill").font(.system(size: 44)).foregroundStyle(Theme.gold)
            Text("Conversation complete!").font(.title2.weight(.heavy))
            Text("+20 XP · \(session.perfectTurns) perfectly spelled lines").foregroundStyle(.secondary)
        }
        .padding(24)
        .frame(maxWidth: .infinity)
        .background(RoundedRectangle(cornerRadius: 20).fill(Theme.gold.opacity(0.15)))
        .onAppear {
            guard !rewarded else { return }
            rewarded = true
            progress.completeConversation(session.scenario.id, xp: 20)
            Haptics.success()
        }
    }

    private var inputArea: some View {
        VStack(spacing: 8) {
            if !session.suggestions.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        Text("Try:").font(.caption.weight(.bold)).foregroundStyle(.secondary)
                        ForEach(session.suggestions) { p in
                            Button {
                                input = p.isTemplate ? p.geez.replacingOccurrences(of: "_", with: "") : p.geez
                            } label: {
                                Text(p.english).font(.footnote.weight(.semibold))
                                    .padding(.horizontal, 12).padding(.vertical, 7)
                                    .background(Capsule().fill(Theme.sky.opacity(0.15)))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal)
                }
            }
            HStack(spacing: 10) {
                Button { useFidel.toggle() } label: {
                    Text(useFidel ? "ABC" : "ፊደል").font(.footnote.weight(.bold))
                        .frame(width: 48, height: 40)
                        .background(RoundedRectangle(cornerRadius: 10).fill(Theme.card))
                }
                .buttonStyle(.plain)

                if useFidel {
                    Text(input.isEmpty ? "Write in Ge'ez…" : input)
                        .font(Theme.geez(20))
                        .foregroundStyle(input.isEmpty ? .secondary : .primary)
                        .frame(maxWidth: .infinity, minHeight: 40, alignment: .leading)
                        .padding(.horizontal, 10)
                        .background(RoundedRectangle(cornerRadius: 10).stroke(Color.gray.opacity(0.3)))
                } else {
                    TextField("Ge'ez or Latin letters…", text: $input)
                        .textFieldStyle(.roundedBorder)
                        .autocorrectionDisabled()
                        .onSubmit(send)
                }

                Button(action: send) {
                    Image(systemName: "arrow.up.circle.fill").font(.system(size: 34))
                }
                .disabled(input.trimmingCharacters(in: .whitespaces).isEmpty || session.isThinking)
            }
            .padding(.horizontal)
            if useFidel {
                FidelKeyboard(text: $input)
            }
        }
        .padding(.top, 8)
        .background(.bar)
    }

    private func send() {
        let text = input
        input = ""
        Task { await session.send(text) }
    }
}

struct TurnView: View {
    let turn: Turn
    let partnerName: String
    let showEnglish: Bool

    var body: some View {
        VStack(alignment: turn.speaker == .partner ? .leading : .trailing, spacing: 6) {
            switch turn.speaker {
            case .partner: partnerBubble
            case .learner: learnerBubble
            }
            if let note = turn.coachNote {
                Label(note, systemImage: "lightbulb.fill")
                    .font(.footnote)
                    .labelStyle(TipLabelStyle())
                    .padding(12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(RoundedRectangle(cornerRadius: 12).fill(Theme.gold.opacity(0.14)))
            }
        }
        .frame(maxWidth: .infinity, alignment: turn.speaker == .partner ? .leading : .trailing)
    }

    @ViewBuilder private var partnerBubble: some View {
        if let p = turn.phrase {
            VStack(alignment: .leading, spacing: 4) {
                Text(partnerName).font(.caption.weight(.bold)).foregroundStyle(Theme.green)
                HStack(spacing: 10) {
                    Text(p.geez).font(Theme.geez(26, weight: .bold))
                    SpeakerButton(phraseId: p.id, size: 14)
                }
                Text(p.translit).font(.subheadline).italic().foregroundStyle(.secondary)
                if showEnglish { Text(p.english).font(.subheadline) }
            }
            .padding(14)
            .background(RoundedRectangle(cornerRadius: 18).fill(Theme.card))
            .frame(maxWidth: 300, alignment: .leading)
        }
    }

    @ViewBuilder private var learnerBubble: some View {
        VStack(alignment: .trailing, spacing: 6) {
            Text(turn.text)
                .font(Theme.geez(22, weight: .medium))
                .foregroundStyle(.white)
                .padding(.horizontal, 14).padding(.vertical, 10)
                .background(RoundedRectangle(cornerRadius: 18).fill(Theme.sky))

            if let m = turn.match, m.isConfident {
                VStack(alignment: .leading, spacing: 6) {
                    Label("Understood as “\(m.phrase.english)”", systemImage: "checkmark.circle.fill")
                        .font(.caption.weight(.semibold)).foregroundStyle(Theme.green)
                    if m.usedLatin {
                        Text("Try writing it in Ge'ez next time: \(m.expectedText)")
                            .font(.caption).foregroundStyle(.secondary)
                    } else if let fb = m.feedback, !fb.isExact {
                        WritingFeedbackView(feedback: fb)
                    }
                }
                .padding(10)
                .background(RoundedRectangle(cornerRadius: 12).stroke(Color.gray.opacity(0.25)))
                .frame(maxWidth: 300, alignment: .trailing)
            } else {
                Label("Not recognised, so nobody will guess what you meant. Try a suggestion below.",
                      systemImage: "questionmark.circle")
                    .font(.caption).foregroundStyle(.secondary)
                    .frame(maxWidth: 280, alignment: .trailing)
            }
        }
    }
}
