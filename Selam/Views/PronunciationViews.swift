import SwiftUI

/// Plays a phrase's native-speaker recording. Shown next to every new word.
/// With no recording yet, it says so (and where to add one) instead of faking a voice.
struct SpeakerButton: View {
    @Environment(PronunciationStore.self) private var audio
    let phraseId: String
    var size: CGFloat = 22
    @State private var showMissing = false

    var body: some View {
        let has = audio.hasAudio(phraseId)
        let playing = audio.playingId == phraseId
        Button {
            if has { audio.play(phraseId) } else { showMissing = true }
        } label: {
            Image(systemName: has ? "speaker.wave.2.fill" : "speaker.slash.fill")
                .font(.system(size: size, weight: .semibold))
                .symbolEffect(.variableColor.iterative, isActive: playing)
                .foregroundStyle(has ? Theme.sky : Color.secondary.opacity(0.6))
                .frame(width: size * 2, height: size * 2)
                .background(Circle().fill(has ? Theme.sky.opacity(0.14) : Color.gray.opacity(0.1)))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(has ? "Play pronunciation" : "No pronunciation recorded yet")
        .popover(isPresented: $showMissing) {
            Text("No recording yet. A native speaker can record this phrase in Me → Pronunciations.")
                .font(.footnote)
                .padding()
                .frame(width: 260)
                .presentationCompactAdaptation(.popover)
        }
    }
}

/// Lets a native speaker record every phrase on this phone.
struct PronunciationsView: View {
    @Environment(AppModel.self) private var app
    @Environment(PronunciationStore.self) private var audio

    var body: some View {
        let sections = phraseSections
        let total = sections.reduce(0) { $0 + $1.phrases.count }
        let done = sections.reduce(0) { $0 + $1.phrases.filter { audio.hasAudio($0.id) }.count }
        List {
            Section {
                VStack(alignment: .leading, spacing: 8) {
                    Label("\(done) of \(total) phrases have audio", systemImage: "waveform")
                        .font(.headline)
                    Text("iOS has no Tigrinya voice, and a computer voice would get sounds like ቀ, ጠ and ሐ wrong. So every pronunciation in Selam is a real person. Ask a parent, grandparent or friend who speaks Tigrinya to tap the microphone, say the phrase, and tap again to stop.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
                .padding(.vertical, 4)
                if audio.micDenied {
                    Label("Microphone access is off. Turn it on in Settings → Privacy & Security → Microphone → Selam.",
                          systemImage: "mic.slash.fill")
                        .font(.footnote).foregroundStyle(Theme.clay)
                }
            }
            ForEach(Array(sections.enumerated()), id: \.offset) { _, section in
                Section(section.title) {
                    ForEach(section.phrases) { phrase in
                        row(phrase)
                    }
                }
            }
        }
        .navigationTitle("Pronunciations")
        .inlineNavTitle()
        .toolbar {
            if !audio.recordingURLs.isEmpty {
                ToolbarItem(placement: .primaryAction) {
                    ShareLink(items: audio.recordingURLs) {
                        Label("Share recordings", systemImage: "square.and.arrow.up")
                    }
                }
            }
        }
        .onDisappear { audio.stopRecording() }
    }

    private func row(_ phrase: Phrase) -> some View {
        let recording = audio.recordingId == phrase.id
        return HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(phrase.geez).font(Theme.geez(20, weight: .semibold))
                Text("\(phrase.translit) · \(phrase.english)")
                    .font(.caption).foregroundStyle(.secondary).lineLimit(2)
                if audio.isBundled(phrase.id) {
                    Label("Included with the app", systemImage: "checkmark.seal.fill")
                        .font(.caption2).foregroundStyle(Theme.green)
                }
            }
            Spacer()
            if audio.hasAudio(phrase.id), !recording {
                SpeakerButton(phraseId: phrase.id, size: 16)
            }
            Button {
                if recording {
                    audio.stopRecording()
                } else {
                    Task { await audio.startRecording(phrase.id) }
                }
            } label: {
                Image(systemName: recording ? "stop.circle.fill" : "mic.circle.fill")
                    .font(.system(size: 34))
                    .symbolEffect(.pulse, isActive: recording)
                    .foregroundStyle(recording ? Theme.clay : Theme.green)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(recording ? "Stop recording" : "Record \(phrase.english)")
        }
        .swipeActions {
            if audio.recordedIds.contains(phrase.id) {
                Button("Delete", role: .destructive) { audio.deleteRecording(phrase.id) }
            }
        }
    }

    /// Phrases grouped by lesson, then any used only in conversations.
    private var phraseSections: [(title: String, phrases: [Phrase])] {
        var seen = Set<String>()
        var result: [(title: String, phrases: [Phrase])] = []
        for lesson in app.curriculum.allLessons {
            let phrases = app.bank.phrases(lesson.phraseIds).filter { !$0.isTemplate && seen.insert($0.id).inserted }
            if !phrases.isEmpty { result.append((lesson.title, phrases)) }
        }
        let rest = app.bank.phrases.filter { !$0.isTemplate && !seen.contains($0.id) }
        if !rest.isEmpty { result.append(("Used in conversations", rest)) }
        return result
    }
}
