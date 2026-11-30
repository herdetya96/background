import GoogleSignIn
import SwiftData
import SwiftUI
import WidgetKit

@main
struct DeskboardApp: App {
    @StateObject private var router = AppRouter()
    @StateObject private var pomodoro = PomodoroEngine()
    @StateObject private var calendar = GoogleCalendarService()
    @StateObject private var appearance = AppearanceStore()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(router)
                .environmentObject(pomodoro)
                .environmentObject(calendar)
                .environmentObject(appearance)
                .onOpenURL { url in
                    if url.scheme == DeepLink.scheme {
                        router.open(url)
                    } else if calendar.isConfigured {
                        _ = GIDSignIn.sharedInstance.handle(url)
                    }
                }
                .task { await calendar.restore() }
        }
        .modelContainer(SharedModelContainer.shared)
    }
}

/// Shortcut Siri / Spotlight.
struct DeskboardShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: StartFocusIntent(),
            phrases: ["Mulai fokus di \(.applicationName)", "Start focus in \(.applicationName)"],
            shortTitle: "Mulai Fokus",
            systemImageName: "timer"
        )
        AppShortcut(
            intent: AddTodoIntent(),
            phrases: ["Tambah tugas di \(.applicationName)", "Add a task in \(.applicationName)"],
            shortTitle: "Tambah Tugas",
            systemImageName: "checklist"
        )
    }
}
