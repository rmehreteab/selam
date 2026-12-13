import SwiftUI

/// The winding lesson path.
struct PathView: View {
    @Environment(AppModel.self) private var app
    @Environment(ProgressStore.self) private var progress
    @State private var activeLesson: Lesson?
    @State private var newLevel: Int?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 32) {
                    ForEach(Array(app.curriculum.units.enumerated()), id: \.element.id) { unitIndex, unit in
                        UnitSection(unit: unit, colorIndex: unitIndex) { lesson in
                            activeLesson = lesson
                        }
                    }
                    Text("More units coming. Ask a family member what to learn next!")
                        .font(.footnote).foregroundStyle(.secondary)
                        .multilineTextAlignment(.center).padding(.bottom, 32)
                }
                .padding(.horizontal)
            }
            .safeAreaInset(edge: .top) { StatsBar().background(.bar) }
            .toolbar(.hidden)
        }
        .fullCover(item: $activeLesson) { lesson in
            LessonView(lesson: lesson)
        }
        .onAppear {
            progress.refreshDay()
            checkLevelUp()
        }
        // Announce a level-up once the finished lesson has closed.
        .onChange(of: activeLesson) { _, lesson in
            if lesson == nil { checkLevelUp() }
        }
        .alert("Level \(newLevel ?? app.level)!", isPresented: Binding(
            get: { newLevel != nil },
            set: { if !$0, let level = newLevel { progress.markLevelAnnounced(level); newLevel = nil } }
        )) {
            Button(app.instructor.text(.continueButton)) {}
        } message: {
            Text(levelUpMessage)
        }
    }

    private func checkLevelUp() {
        if activeLesson == nil, app.level > progress.announcedLevel { newLevel = app.level }
    }

    private var levelUpMessage: String {
        if app.instructor.useTigrinya, newLevel == Instructor.tigrinyaFromLevel {
            let check = app.instructor.line(.check)
            return "You finished a whole unit. From now on, lesson instructions are in Tigrinya: "
                + "“\(check.text)” means “\(check.english)”. Tap any instruction to see it in English."
        }
        return "You finished another unit. Keep going!"
    }
}

struct StatsBar: View {
    @Environment(AppModel.self) private var app
    @Environment(ProgressStore.self) private var progress

    var body: some View {
        HStack(spacing: 18) {
            Text("ትግርኛ").font(Theme.geez(20, weight: .bold)).foregroundStyle(Theme.green)
            Text("Level \(app.level)")
                .font(.caption.weight(.heavy)).foregroundStyle(.white)
                .padding(.horizontal, 8).padding(.vertical, 3)
                .background(Capsule().fill(Theme.sky))
            Spacer()
            stat("flame.fill", "\(progress.streak)", .orange)
            stat("bolt.fill", "\(progress.xp)", Theme.gold)
            stat("heart.fill", "\(progress.hearts)", Theme.clay)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 10)
    }

    private func stat(_ icon: String, _ value: String, _ color: Color) -> some View {
        HStack(spacing: 4) {
            Image(systemName: icon).foregroundStyle(color)
            Text(value).font(.headline.weight(.bold)).foregroundStyle(color)
        }
    }
}

private let unitColors: [(Color, Color)] = [
    (Theme.green, Theme.greenDark), (Theme.sky, Theme.skyDark),
    (Theme.clay, Theme.clayDark), (Theme.goldDark, Color(red: 0.6, green: 0.4, blue: 0.02)),
]

struct UnitSection: View {
    @Environment(AppModel.self) private var app
    @Environment(ProgressStore.self) private var progress
    let unit: Unit
    let colorIndex: Int
    let onSelect: (Lesson) -> Void

    var body: some View {
        let (color, dark) = unitColors[colorIndex % unitColors.count]
        VStack(spacing: 22) {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Unit \(colorIndex + 1)").font(.caption.weight(.heavy)).opacity(0.8)
                    Text(unit.title).font(.title2.weight(.heavy))
                    Text(unit.subtitle).font(.subheadline).opacity(0.9)
                }
                Spacer()
                Image(systemName: unit.icon).font(.system(size: 34))
            }
            .foregroundStyle(.white)
            .padding(18)
            .background(RoundedRectangle(cornerRadius: 18).fill(color).shadow(color: dark, radius: 0, y: 5))

            ForEach(Array(unit.lessons.enumerated()), id: \.element.id) { i, lesson in
                LessonNode(lesson: lesson, color: color, dark: dark,
                           state: state(for: lesson)) { onSelect(lesson) }
                    .offset(x: CGFloat(sin(Double(i) * 1.3)) * 70)
            }
        }
    }

    private func state(for lesson: Lesson) -> LessonNode.NodeState {
        if progress.completed.contains(lesson.id) { return .done }
        if progress.isUnlocked(lesson, in: app.curriculum) { return .current }
        return .locked
    }
}

struct LessonNode: View {
    enum NodeState { case locked, current, done }

    let lesson: Lesson
    let color: Color
    let dark: Color
    let state: NodeState
    let action: () -> Void
    @State private var bounce = false

    var body: some View {
        VStack(spacing: 6) {
            Button(action: action) {
                ZStack {
                    Circle()
                        .fill(fill)
                        .frame(width: 74, height: 70)
                        .shadow(color: ledge, radius: 0, y: 6)
                    Image(systemName: icon)
                        .font(.system(size: 30, weight: .bold))
                        .foregroundStyle(state == .locked ? Color.gray : .white)
                }
            }
            .buttonStyle(.plain)
            .disabled(state == .locked)
            // The looping animation is scoped to the scale alone; applied to the whole
            // view it also animated the node's position, so it drifted around the path.
            .animation(bounce ? .easeInOut(duration: 0.9).repeatForever() : nil) { content in
                content.scaleEffect(bounce ? 1.06 : 1)
            }
            .task(id: state == .current) {
                bounce = false
                guard state == .current else { return }
                // Let the path finish its first layout before the pulse starts.
                try? await Task.sleep(for: .milliseconds(300))
                bounce = true
            }

            Text(lesson.title)
                .font(.caption.weight(.semibold))
                .foregroundStyle(state == .locked ? .secondary : .primary)
        }
    }

    private var fill: Color {
        switch state {
        case .locked: return Theme.locked
        case .current: return color
        case .done: return Theme.gold
        }
    }

    private var ledge: Color {
        switch state {
        case .locked: return Theme.lockedDark
        case .current: return dark
        case .done: return Theme.goldDark
        }
    }

    private var icon: String {
        switch state {
        case .locked: return "lock.fill"
        case .current: return "star.fill"
        case .done: return "checkmark"
        }
    }
}
