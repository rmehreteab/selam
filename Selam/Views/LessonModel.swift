import Foundation
import Observation

@Observable
final class LessonModel {
    enum Phase: Equatable {
        case answering
        case correct(String?)
        case incorrect(answer: String)
        case outOfHearts
        case finished(xp: Int)
    }

    let lesson: Lesson
    private let bank: PhraseBank
    private(set) var queue: [Exercise]
    private(set) var index = 0
    private(set) var phase: Phase = .answering
    private(set) var mistakes = 0
    private let totalScored: Int
    private(set) var correctCount = 0

    // Answer state for the current exercise.
    var selectedOption: String?
    var placedTiles: [Int] = []
    var written = ""
    private(set) var writeFeedback: WritingFeedback?
    var matchedIds: Set<String> = []
    var matchLeft: String?
    var matchRight: String?
    private(set) var matchWrongFlash = false

    init(lesson: Lesson, bank: PhraseBank) {
        self.lesson = lesson
        self.bank = bank
        let ex = ExerciseGenerator.exercises(for: lesson, bank: bank)
        self.queue = ex
        self.totalScored = ex.filter(\.isScored).count
    }

    var current: Exercise? { queue.indices.contains(index) ? queue[index] : nil }

    var progressFraction: Double {
        guard totalScored > 0 else { return 0 }
        return min(1, Double(correctCount) / Double(totalScored))
    }

    var canCheck: Bool {
        guard let current else { return false }
        switch current.kind {
        case .introduce: return true
        case .chooseMeaning, .chooseGeez: return selectedOption != nil
        case .build: return !placedTiles.isEmpty
        case .match: return false
        case .write: return !GeezText.normalize(written).isEmpty
        }
    }

    // MARK: - Actions

    func check(progress: ProgressStore) {
        guard let current, phase == .answering else { return }
        switch current.kind {
        case .introduce:
            advance(progress: progress)

        case let .chooseMeaning(p, _):
            grade(selectedOption == p.english, answer: p.english, progress: progress)

        case let .chooseGeez(p, _):
            grade(selectedOption == p.id, answer: "\(p.geez)  (\(p.translit))", progress: progress)

        case let .build(p, tiles):
            let words = placedTiles.map { tiles[$0] }
            grade(ExerciseGenerator.isCorrectBuild(words, for: p), answer: "\(p.geez)  (\(p.translit))", progress: progress)

        case let .write(p):
            // Accepts the phrase, its verified alternatives, and its forms for other listeners.
            let result = AnswerKey.grade(written, for: p, in: bank)
            writeFeedback = result.feedback
            if result.isAccepted {
                correctCount += 1
                phase = .correct(result.note ?? (result.isExact ? nil : "Accepted, but check the spelling notes."))
                Haptics.success()
            } else {
                miss(answer: p.geez, progress: progress)
            }

        case .match:
            break
        }
    }

    private func grade(_ ok: Bool, answer: String, progress: ProgressStore) {
        if ok {
            correctCount += 1
            phase = .correct(nil)
            Haptics.success()
        } else {
            miss(answer: answer, progress: progress)
        }
    }

    private func miss(answer: String, progress: ProgressStore) {
        mistakes += 1
        progress.loseHeart()
        Haptics.error()
        if let current { queue.append(current.retry()) }  // try it again later
        phase = .incorrect(answer: answer)
    }

    func advance(progress: ProgressStore) {
        if progress.hearts == 0, case .incorrect = phase {
            phase = .outOfHearts
            return
        }
        resetAnswer()
        index += 1
        if index >= queue.count {
            let xp = 10 + (mistakes == 0 ? 5 : 0)
            progress.completeLesson(lesson.id, xp: xp)
            phase = .finished(xp: xp)
        } else {
            phase = .answering
        }
    }

    private func resetAnswer() {
        selectedOption = nil
        placedTiles = []
        written = ""
        writeFeedback = nil
        matchedIds = []
        matchLeft = nil
        matchRight = nil
    }

    // MARK: - Tiles

    func placeTile(_ i: Int) {
        guard phase == .answering, !placedTiles.contains(i) else { return }
        placedTiles.append(i)
        Haptics.tap()
    }

    func removeTile(_ i: Int) {
        guard phase == .answering else { return }
        placedTiles.removeAll { $0 == i }
    }

    // MARK: - Matching

    func tapMatch(left id: String?, right rid: String?, pairs: [Phrase]) {
        if let id { matchLeft = id }
        if let rid { matchRight = rid }
        guard let l = matchLeft, let r = matchRight else { return }
        if l == r {
            matchedIds.insert(l)
            Haptics.success()
            if matchedIds.count == pairs.count {
                correctCount += 1
                phase = .correct(nil)
            }
        } else {
            mistakes += 1
            matchWrongFlash = true
            Haptics.error()
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { [weak self] in self?.matchWrongFlash = false }
        }
        matchLeft = nil
        matchRight = nil
    }
}
