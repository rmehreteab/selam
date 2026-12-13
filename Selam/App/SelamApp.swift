import SwiftUI

@main
struct SelamApp: App {
    @State private var app = AppModel()
    @State private var audio = PronunciationStore()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(app)
                .environment(app.progress)
                .environment(audio)
                .tint(Theme.green)
        }
    }
}

struct RootView: View {
    var body: some View {
        TabView {
            PathView()
                .tabItem { Label("Learn", systemImage: "map.fill") }
            PracticeListView()
                .tabItem { Label("Talk", systemImage: "bubble.left.and.bubble.right.fill") }
            WriteView()
                .tabItem { Label("Write", systemImage: "pencil.and.scribble") }
            ProfileView()
                .tabItem { Label("Me", systemImage: "person.crop.circle.fill") }
        }
    }
}
