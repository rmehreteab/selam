import SwiftUI

struct ProfileView: View {
    @Environment(AppModel.self) private var app
    @Environment(ProgressStore.self) private var progress
    @State private var keyDraft = ""
    @State private var confirmReset = false

    var body: some View {
        NavigationStack {
            Form {
                Section("Progress") {
                    LabeledContent("Total XP", value: "\(progress.xp)")
                    LabeledContent("Day streak", value: "\(progress.streak)")
                    LabeledContent("Lessons finished", value: "\(progress.completed.count) of \(app.curriculum.allLessons.count)")
                    LabeledContent("Conversations", value: "\(progress.conversationsDone.count) of \(app.scenarios.count)")
                }

                Section {
                    Picker("I'm learning as a", selection: Binding(get: { progress.gender },
                                                                   set: { progress.setGender($0) })) {
                        ForEach(LearnerGender.allCases) { Text($0.label).tag($0) }
                    }
                } header: {
                    Text("How people address you")
                } footer: {
                    Text("Tigrinya changes words depending on who you're talking to: “How are you?” is ከመይ ኣለኻ to a man and ከመይ ኣለኺ to a woman. Conversation partners use the right form for you.")
                }

                Section {
                    NavigationLink {
                        PronunciationsView()
                    } label: {
                        Label("Pronunciations", systemImage: "waveform")
                    }
                } footer: {
                    Text("Record a native speaker saying each phrase, so learners can hear it.")
                }

                Section {
                    LabeledContent("Your level", value: "\(app.level)")
                    Toggle("Tigrinya instructions from Level \(Instructor.tigrinyaFromLevel)",
                           isOn: Binding(get: { progress.tigrinyaInstructions },
                                         set: { progress.setTigrinyaInstructions($0) }))
                } header: {
                    Text("Lesson instructions")
                } footer: {
                    Text("Finishing a unit raises your level. From Level \(Instructor.tigrinyaFromLevel), lesson instructions like “Check” and “What does this mean?” appear in Ge'ez. Tap any instruction to see it in English.")
                }

                Section {
                    if app.hasAI {
                        Label("AI partner is on", systemImage: "checkmark.circle.fill").foregroundStyle(Theme.green)
                        Button("Remove API key", role: .destructive) { app.setAPIKey(nil) }
                    } else {
                        SecureField("Anthropic API key", text: $keyDraft)
                            .autocorrectionDisabled()
                        Button("Save key") {
                            app.setAPIKey(keyDraft)
                            keyDraft = ""
                        }
                        .disabled(keyDraft.isEmpty)
                    }
                } header: {
                    Text("AI conversation partner")
                } footer: {
                    Text("Stored in the iOS Keychain on this device. Prototype only: a released app should send requests through its own server instead.")
                }

                Section("How this app uses AI") {
                    VStack(alignment: .leading, spacing: 10) {
                        designPoint("checkmark.seal.fill", Theme.green,
                                    "Every Tigrinya word you see comes from a phrase bank checked by native speakers (\(app.bank.phrases.count) phrases).")
                        designPoint("function", Theme.sky,
                                    "Your spelling is graded by the app, letter by letter, using how the Ge'ez script is built. No AI guesswork.")
                        designPoint("sparkles", Theme.goldDark,
                                    "The AI only decides which verified phrase to say next and coaches you in English. It can't make up Tigrinya.")
                    }
                    .padding(.vertical, 4)
                }

                Section {
                    Button("Reset progress", role: .destructive) { confirmReset = true }
                }
            }
            .navigationTitle("Me")
            .confirmationDialog("Reset all progress?", isPresented: $confirmReset) {
                Button("Reset", role: .destructive) { progress.resetAll() }
            }
        }
    }

    private func designPoint(_ icon: String, _ color: Color, _ text: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: icon).foregroundStyle(color).frame(width: 22)
            Text(text).font(.footnote)
        }
    }
}
