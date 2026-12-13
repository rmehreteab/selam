import Foundation
import Observation

/// XP, streak, hearts and finished lessons, saved to UserDefaults.
@Observable
final class ProgressStore {
    static let maxHearts = 5

    private(set) var xp = 0
    private(set) var streak = 0
    private(set) var hearts = ProgressStore.maxHearts
    private(set) var completed: Set<String> = []
    private(set) var gender: LearnerGender = .f
    private(set) var conversationsDone: Set<String> = []
    /// From Level 2, lesson instructions are shown in Tigrinya unless the learner turns this off.
    private(set) var tigrinyaInstructions = true
    /// The highest level the learner has been told about, so each level-up is announced once.
    private(set) var announcedLevel = 1
    private var lastActiveDay: String?
    private var heartsDay: String?

    private let defaults: UserDefaults
    private let key = "selam.progress.v1"

    private struct Snapshot: Codable {
        var xp: Int, streak: Int, hearts: Int
        var completed: Set<String>, gender: LearnerGender, conversationsDone: Set<String>
        var lastActiveDay: String?, heartsDay: String?
        // Optional so progress saved by older versions still loads.
        var tigrinyaInstructions: Bool?, announcedLevel: Int?
    }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        if let data = defaults.data(forKey: key),
           let s = try? JSONDecoder().decode(Snapshot.self, from: data) {
            xp = s.xp; streak = s.streak; hearts = s.hearts
            completed = s.completed; gender = s.gender; conversationsDone = s.conversationsDone
            lastActiveDay = s.lastActiveDay; heartsDay = s.heartsDay
            tigrinyaInstructions = s.tigrinyaInstructions ?? true
            announcedLevel = s.announcedLevel ?? 1
        }
        refreshDay()
    }

    private func save() {
        let s = Snapshot(xp: xp, streak: streak, hearts: hearts, completed: completed, gender: gender,
                         conversationsDone: conversationsDone, lastActiveDay: lastActiveDay, heartsDay: heartsDay,
                         tigrinyaInstructions: tigrinyaInstructions, announcedLevel: announcedLevel)
        if let data = try? JSONEncoder().encode(s) { defaults.set(data, forKey: key) }
    }

    private static func dayString(_ date: Date = .now) -> String {
        let f = DateFormatter()
        f.calendar = Calendar(identifier: .gregorian)
        f.dateFormat = "yyyy-MM-dd"
        return f.string(from: date)
    }

    /// Hearts refill each day; a streak breaks if you skip a day.
    func refreshDay() {
        let today = Self.dayString()
        if heartsDay != today { hearts = Self.maxHearts; heartsDay = today }
        if let last = lastActiveDay, last != today,
           let yesterday = Calendar.current.date(byAdding: .day, value: -1, to: .now),
           last != Self.dayString(yesterday) {
            streak = 0
        }
        save()
    }

    private func markActive() {
        let today = Self.dayString()
        if lastActiveDay != today {
            streak += 1
            lastActiveDay = today
        }
    }

    func loseHeart() {
        hearts = max(0, hearts - 1)
        save()
    }

    func gainHeart() {
        hearts = min(Self.maxHearts, hearts + 1)
        save()
    }

    func addXP(_ amount: Int) {
        xp += amount
        markActive()
        save()
    }

    func completeLesson(_ id: String, xp amount: Int) {
        completed.insert(id)
        addXP(amount)
    }

    func completeConversation(_ id: String, xp amount: Int) {
        conversationsDone.insert(id)
        addXP(amount)
    }

    func setGender(_ g: LearnerGender) {
        gender = g
        save()
    }

    func setTigrinyaInstructions(_ on: Bool) {
        tigrinyaInstructions = on
        save()
    }

    func markLevelAnnounced(_ level: Int) {
        announcedLevel = max(announcedLevel, level)
        save()
    }

    func isUnlocked(_ lesson: Lesson, in curriculum: Curriculum) -> Bool {
        let all = curriculum.allLessons
        guard let i = all.firstIndex(of: lesson) else { return false }
        return i == 0 || completed.contains(all[i - 1].id) || completed.contains(lesson.id)
    }

    func resetAll() {
        xp = 0; streak = 0; hearts = Self.maxHearts; completed = []; conversationsDone = []
        lastActiveDay = nil
        announcedLevel = 1
        save()
    }
}
