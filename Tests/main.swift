// Core logic tests. Run without Xcode:
//   ./Tests/run.sh
import Foundation

var failures = 0
var passes = 0
func check(_ cond: @autoclosure () -> Bool, _ msg: String, line: Int = #line) {
    if cond() { passes += 1 } else { failures += 1; print("FAIL (line \(line)): \(msg)") }
}

let root = URL(fileURLWithPath: CommandLine.arguments[1])
let res = root.appendingPathComponent("Selam/Resources")
let bank = try PhraseBank.load(from: res.appendingPathComponent("phrases.json"))
let curriculum = try Curriculum.load(from: res.appendingPathComponent("curriculum.json"))
let scenarios = try ScenarioFile.load(from: res.appendingPathComponent("scenarios.json"))

// MARK: Data integrity: every id referenced anywhere must exist in the bank.
check(Set(bank.phrases.map(\.id)).count == bank.phrases.count, "duplicate phrase ids")
for lesson in curriculum.allLessons {
    for id in lesson.phraseIds { check(bank[id] != nil, "lesson \(lesson.id) references missing phrase \(id)") }
}
for s in scenarios {
    for g in LearnerGender.allCases {
        for id in s.partnerPhraseIds(for: g) { check(bank[id] != nil, "scenario \(s.id) partner phrase \(id) missing") }
    }
    for id in s.learnerPhraseIds { check(bank[id] != nil, "scenario \(s.id) learner phrase \(id) missing") }
}
for p in bank.phrases {
    check(GeezText.containsEthiopic(p.geez), "\(p.id) has no Ge'ez")
    check(!GeezText.containsEthiopic(p.english), "\(p.id) english contains Ge'ez")
}

// MARK: Fidel decomposition
check(Fidel.syllable("ሰ") == Fidel.Syllable(base: 0x1230, order: 0), "ሰ decomposes")
check(Fidel.syllable("ስ")?.order == 5, "ስ is 6th order")
check(Fidel.family(of: "ሰ").count == 8, "ሰ family has 8 forms")
check(Fidel.family(of: "ሰ").first == "ሰ" && Fidel.family(of: "ሰ")[3] == "ሳ", "ሰ family order")
check(Fidel.areHomophones("ሰ", "ሠ"), "ሰ/ሠ homophones")
check(Fidel.areHomophones("ጹ", "ፁ"), "ጹ/ፁ homophones (same order)")
check(!Fidel.areHomophones("ሰ", "ሡ"), "different order is not homophone")
check(Fidel.areStrokeVariants("ሰ", "ሸ"), "ሰ/ሸ stroke variants")
check(Fidel.areStrokeVariants("ቁ", "ቑ"), "ቁ/ቑ stroke variants")
check(Fidel.transliterate("ሳ") == "sa", "ሳ → sa, got \(Fidel.transliterate("ሳ"))")
check(Fidel.transliterate("ም") == "m", "ም → m")

// MARK: Writing grader
let exact = WritingGrader.grade(input: "ሰላም", expected: "ሰላም")
check(exact.isExact && exact.score == 1, "exact match")

let punct = WritingGrader.grade(input: "ሰላም።", expected: "ሰላም")
check(punct.isExact, "punctuation ignored")

let wordsep = WritingGrader.grade(input: "እወ፡የቐንየለይ", expected: "እወ፡ የቐንየለይ")
check(wordsep.isExact, "Ethiopic word separator treated as space")

let vowel = WritingGrader.grade(input: "ስላም", expected: "ሰላም")
check(!vowel.isAccepted, "wrong vowel not accepted")
check(vowel.chars.first?.status == .wrongVowel, "ስ vs ሰ classified as wrong vowel")
check(vowel.tips.first?.contains("1st form") == true, "tip names the needed form: \(vowel.tips)")

let initialA = WritingGrader.grade(input: "አይፋል", expected: "ኣይፋል")
check(initialA.tips.contains { $0.contains("ኣ") }, "special tip for አ vs ኣ: \(initialA.tips)")

let homo = WritingGrader.grade(input: "ሠላም", expected: "ሰላም")
check(homo.isAccepted && !homo.isExact, "homophone accepted but flagged")

let stroke = WritingGrader.grade(input: "ሸላም", expected: "ሰላም")
check(stroke.chars.first?.status == .strokeVariant, "ሸ vs ሰ stroke variant")

let missing = WritingGrader.grade(input: "ደሓንእየ", expected: "ደሓን እየ")
check(missing.chars.contains { $0.status == .missing && $0.expected == " " }, "missing space detected")
check(missing.tips.contains("Leave a space between words."), "space tip")

let garbage = WritingGrader.grade(input: "ባኒ", expected: "ሰላም")
check(garbage.score < 0.5, "unrelated word scores low (\(garbage.score))")

// MARK: Phrase matcher
let all = bank.phrases
let m1 = PhraseMatcher.bestMatch("ደሓን እየ", in: all)
check(m1?.phrase.id == "im_fine" && m1!.isConfident, "matches im_fine")

let m2 = PhraseMatcher.bestMatch("ከመይ ኣለኺ", in: all)
check(m2?.phrase.id == "how_are_you_f", "gender form matched exactly: \(m2?.phrase.id ?? "nil")")

let m3 = PhraseMatcher.bestMatch("ደሓን እዩ", in: all)  // typo
check(m3?.phrase.id == "im_fine" && m3!.isConfident && m3!.feedback?.isExact == false, "typo still matched, with feedback")

let m4 = PhraseMatcher.bestMatch("ሽመይ ሩት እዩ", in: all)
check(m4?.phrase.id == "my_name_is" || m4?.phrase.id == "my_name_is_saba", "name template matched: \(m4?.phrase.id ?? "nil")")
let tmpl = PhraseMatcher.matchGeez("ሽመይ ሩት እዩ", bank["my_name_is"]!)
check(tmpl.slotValue == "ሩት" && tmpl.feedback!.isExact, "template slot extracted: \(tmpl.slotValue ?? "nil")")

let m5 = PhraseMatcher.bestMatch("dehan iye", in: all)
check(m5?.phrase.id == "im_fine" && m5!.usedLatin, "latin transliteration matched")

let m6 = PhraseMatcher.bestMatch("ዝኾነ ነገር ብዙሕ", in: scenarios[0].learnerPhraseIds.compactMap { bank[$0] })
check(m6.map { !$0.isConfident } ?? true, "nonsense not confidently matched")

// MARK: AI output guard
check(GeezText.strippingEthiopic("Great job! You said ሰላም perfectly.") == "Great job! You said perfectly.", "Ge'ez stripped from coach note")

// MARK: Exercise generation
for lesson in curriculum.allLessons {
    let ex = ExerciseGenerator.exercises(for: lesson, bank: bank)
    check(ex.count >= lesson.phraseIds.count * 2, "lesson \(lesson.id) has enough exercises")
    for e in ex {
        switch e.kind {
        case .chooseMeaning(let p, let options):
            check(options.contains(p.english) && Set(options).count == options.count, "meaning options valid for \(p.id)")
        case .chooseGeez(let p, let options):
            check(options.contains(p), "geez options contain answer for \(p.id)")
        case .build(let p, let tiles):
            check(p.words.allSatisfy { tiles.contains($0) }, "tiles contain answer words for \(p.id)")
        default: break
        }
    }
}

// MARK: Scenario gender resolution
let wedding = scenarios.first { $0.id == "wedding" }!
check(wedding.partnerLine(at: 1, gender: .f) == "how_are_you_f", "partner addresses female learner")
check(wedding.partnerLine(at: 1, gender: .m) == "how_are_you_m", "partner addresses male learner")

// MARK: Full scripted conversation (offline mode), learner is a woman
let session = ConversationSession(scenario: wedding, bank: bank, gender: .f, apiKey: nil)
session.start()
check(session.turns.last?.phrase?.id == "selam", "partner opens with selam")
await session.send("ሰላም")
check(session.turns.last?.phrase?.id == "how_are_you_f", "partner asks female form: \(session.turns.last?.phrase?.id ?? "nil")")
await session.send("ባኒ")  // off-topic: should repeat question with a hint
check(session.turns.last?.phrase?.id == "how_are_you_f", "off-topic answer repeats question")
check(session.turns[session.turns.count - 2].coachNote != nil, "hint given after off-topic answer")
await session.send("ደሓን እዩ")  // small typo still accepted
check(session.turns.last?.phrase?.id == "your_name_f", "typo accepted, moves to name question")
await session.send("ሽመይ ሩት እዩ")
check(session.turns.last?.phrase?.id == "where_from_f", "name template accepted")
await session.send("kab amerika iye")  // Latin input
check(session.turns.last?.phrase?.id == "bye_f", "latin input accepted")
await session.send("ደሓን ኩን")
check(session.isComplete, "conversation completes after goodbye")

// MARK: Claude request shape (no network)
let claude = ClaudePartner(apiKey: "test")
let ctx = DialogueContext(scenario: wedding, gender: .f, bank: bank, history: session.turns, stepIndex: 2,
                          lastMatch: session.turns.last(where: { $0.speaker == .learner })?.match)
let replyIds = wedding.partnerPhraseIds(for: .f)
let body = claude.body(ctx, replyIds: replyIds, learnerIds: wedding.learnerPhraseIds)
check(JSONSerialization.isValidJSONObject(body), "request body is valid JSON")
check(!replyIds.contains { $0.hasSuffix("_m") && $0 != "bye_m" }, "female learner: no masculine partner lines: \(replyIds)")
let msg = claude.userMessage(ctx, replyIds: replyIds, learnerIds: wedding.learnerPhraseIds)
check(!msg.contains("ሩት"), "learner's name is not sent to the API")
let schemaEnum = ((((body["output_config"] as! [String: Any])["format"] as! [String: Any])["schema"] as! [String: Any])["properties"] as! [String: Any])["reply_phrase_id"] as! [String: Any]
check((schemaEnum["enum"] as! [String]).count == replyIds.count + 1, "reply enum = allowed ids + none")

// MARK: Instructions (Tigrinya from Level 2)
let ibank = try InstructionBank.load(from: res.appendingPathComponent("instructions.json"))
check(Set(ibank.instructions.map(\.id)).count == ibank.instructions.count, "duplicate instruction ids")
for id in InstructionID.allCases {
    guard let e = ibank[id] else { check(false, "instruction \(id.rawValue) missing from instructions.json"); continue }
    check(e.english == id.english, "\(id.rawValue): JSON english matches app english")
    for form in [e.m, e.f].compactMap({ $0 }) {
        check(GeezText.containsEthiopic(form.geez), "\(id.rawValue) has Ge'ez")
        check(!GeezText.containsEthiopic(form.translit), "\(id.rawValue) transliteration is Latin")
        check(form.geez.contains("{x}") == id.english.contains("{x}"), "\(id.rawValue) keeps the {x} slot")
    }
}

check(curriculum.level(completed: []) == 1, "new learner is Level 1")
let unit1 = Set(curriculum.units[0].lessons.map(\.id))
check(curriculum.level(completed: unit1.subtracting([curriculum.units[0].lessons[0].id])) == 1, "unfinished unit stays Level 1")
check(curriculum.level(completed: unit1) == 2, "finishing Unit 1 reaches Level 2")

let lvl1 = Instructor(bank: ibank, level: 1, enabled: true, gender: .f)
check(lvl1.text(.check) == "Check" && !lvl1.line(.check).isGeez, "Level 1 instructions are English")
let lvl2f = Instructor(bank: ibank, level: 2, enabled: true, gender: .f)
let lvl2m = Instructor(bank: ibank, level: 2, enabled: true, gender: .m)
check(lvl2f.line(.whatDoesThisMean).isGeez, "Level 2 instructions are Tigrinya")
check(lvl2f.line(.check).english == "Check", "Tigrinya line keeps its English for tap-to-translate")
check(lvl2f.text(.check) != lvl2m.text(.check), "commands use the learner's gender form")
check(lvl2f.text(.hint) == lvl2m.text(.hint), "non-gendered words are shared")
check(lvl2m.text(.whichMeans, "Hello").contains("Hello") && !lvl2m.text(.whichMeans, "Hello").contains("{x}"), "template filled")
check(!Instructor(bank: ibank, level: 3, enabled: false, gender: .f).line(.check).isGeez, "setting off keeps English")
check(Instructor.english.text(.continueButton) == "Continue", "default instructor is English")

// MARK: Accepted answers (alternatives and other listeners' forms)
let byeF = bank["bye_f"]!
let byeAnswers = AnswerKey.answers(for: byeF, in: bank).map(\.geez)
check(byeAnswers.first == "ደሓን ኩኒ", "main answer comes first")
check(byeAnswers.contains("ቻው") && byeAnswers.contains("ደሓን ኩን"), "goodbye accepts ciao and the masculine form: \(byeAnswers)")
check(Set(byeAnswers).count == byeAnswers.count, "no duplicate answers")
check(!(bank["bye_pl"]!.alternatives ?? []).contains { $0.geez == "ቻው" }, "casual ቻው not offered for elders")

let ciao = AnswerKey.grade("ቻው", for: byeF, in: bank)
check(ciao.isAccepted && ciao.isExact, "ቻው accepted for goodbye")
check(ciao.note?.contains("Also correct") == true, "ciao gets an 'also correct' note: \(ciao.note ?? "nil")")
let masc = AnswerKey.grade("ደሓን ኩን", for: byeF, in: bank)
check(masc.isAccepted, "masculine goodbye accepted for the feminine prompt")
check(masc.note?.contains("to a man") == true && masc.note?.contains("ደሓን ኩኒ") == true, "note explains who each form is for: \(masc.note ?? "nil")")
let mainBye = AnswerKey.grade("ደሓን ኩኒ", for: byeF, in: bank)
check(mainBye.isExact && mainBye.note == nil, "main form needs no note")
check(!AnswerKey.grade("ሰላም", for: byeF, in: bank).isAccepted, "a different phrase is still wrong")
check(AnswerKey.answers(for: bank["selam"]!, in: bank).count == 1, "phrase with no variants has one answer")
let typoBye = AnswerKey.grade("ደሓን ኩና", for: byeF, in: bank)
check(typoBye.closest.geez == "ደሓን ኩኒ" || typoBye.closest.geez == "ደሓን ኩኑ" || typoBye.closest.geez == "ደሓን ኩን", "typo graded against nearest form")
check(PhraseMatcher.bestMatch("ቻው", in: bank.phrases).map { $0.phrase.id.hasPrefix("bye_") } == true, "chat understands ቻው as goodbye")
check(PhraseMatcher.bestMatch("chaw", in: bank.phrases).map { $0.phrase.id.hasPrefix("bye_") } == true, "chat understands Latin 'chaw' as goodbye")

print("\(passes) passed, \(failures) failed")
exit(failures == 0 ? 0 : 1)
