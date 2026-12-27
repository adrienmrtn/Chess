import SwiftUI

@main
struct PhilidorApp: App {
    @State private var store = Store()

    init() { FontRegistrar.registerAll() }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(store)
                .tint(Palette.blue)
        }
    }
}

struct RootView: View {
    @Environment(Store.self) private var store
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        @Bindable var store = store
        TabView {
            PathView().tabItem { Label("Path", systemImage: "square.grid.2x2") }
            PlayView().tabItem { Label("Play", systemImage: "flag.checkered") }
            ProfileView().tabItem { Label("Profile", systemImage: "person") }
        }
        .fullScreenCover(item: $store.activity) { activity in
            Group {
                switch activity {
                case .practice(let set): PracticeView(block: set)
                case .puzzle(let puzzle): PracticeView(puzzle: puzzle)
                case .lesson(let lesson): LessonView(lesson: lesson)
                case .game(let setup): GameView(setup: setup)
                case .rush: RushView()
                }
            }
            .environment(store)
        }
        .sheet(item: $store.notice) { notice in
            NoticeView(notice: notice).environment(store)
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { store.progress.refreshHearts() }
        }
    }
}
