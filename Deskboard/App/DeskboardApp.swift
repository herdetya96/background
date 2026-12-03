import AppIntents
import AppKit
import GoogleSignIn
import SwiftData
import SwiftUI

@main
struct DeskboardApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @ObservedObject private var appState = AppState.shared
    @ObservedObject private var pomodoro = PomodoroEngine.shared

    var body: some Scene {
        WindowGroup("Deskboard", id: AppState.mainWindowID) {
            MainView()
                .withDeskboardEnvironment()
                .frame(minWidth: 900, minHeight: 600)
                .onOpenURL { url in
                    if url.scheme == DeepLink.scheme {
                        appState.open(url)
                    } else if GoogleCalendarService.shared.isConfigured {
                        _ = GIDSignIn.sharedInstance.handle(url)
                    }
                }
        }
        .defaultSize(width: 1100, height: 720)
        .commands { DeskboardCommands() }

        MenuBarExtra {
            MenuBarView()
                .withDeskboardEnvironment()
        } label: {
            MenuBarLabel(engine: pomodoro)
        }
        .menuBarExtraStyle(.window)

        Settings {
            SettingsView()
                .withDeskboardEnvironment()
                .frame(width: 520, height: 560)
        }
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        if SnapshotRenderer.isRequested {
            MainActor.assumeIsolated { SnapshotRenderer.run() }
            return
        }
        Task { @MainActor in
            if E2E.enabled {
                // Tes CI: mulai dari tata letak bawaan (langkah snapshot sebelumnya menandai sudah dibuat).
                AppGroup.defaults.removeObject(forKey: "desktop.layoutVersion")
                // Tutup jendela utama supaya widget desktop terlihat & bisa diklik.
                try? await Task.sleep(nanoseconds: 1_500_000_000)
                NSApp.windows
                    .filter { $0.isVisible && !($0 is DesktopWindow) && $0.styleMask.contains(.titled) }
                    .forEach { $0.close() }
                E2E.log("main windows closed")
                // Picu alarm ±30 detik setelah mulai untuk menguji alarm & notch.
                Task { @MainActor in
                    try? await Task.sleep(nanoseconds: 30_000_000_000)
                    PomodoroEngine.shared.debugFinishNow()
                }
            }
            DesktopLayerController.shared.start()
            NotchController.shared.start()
            await GoogleCalendarService.shared.restore()
        }
    }

    /// Widget desktop tetap hidup walau jendela utama ditutup.
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }

    func applicationDidBecomeActive(_ notification: Notification) {
        Task { @MainActor in
            PomodoroEngine.shared.syncFromStore()
            await GoogleCalendarService.shared.refreshUpcoming()
        }
    }
}

extension View {
    /// Menyuntikkan semua store bersama + SwiftData container.
    @MainActor
    func withDeskboardEnvironment() -> some View {
        self
            .environmentObject(AppState.shared)
            .environmentObject(PomodoroEngine.shared)
            .environmentObject(GoogleCalendarService.shared)
            .environmentObject(WallpaperService.shared)
            .environmentObject(WeatherService.shared)
            .modelContainer(SharedModelContainer.shared)
    }
}

struct DeskboardCommands: Commands {
    @ObservedObject private var appState = AppState.shared
    @ObservedObject private var pomodoro = PomodoroEngine.shared

    var body: some Commands {
        CommandMenu("Desktop") {
            Toggle("Tampilkan widget di desktop", isOn: $appState.showDesktopWidgets)
                .keyboardShortcut("d", modifiers: [.command, .shift])
            Toggle("Atur tata letak widget", isOn: $appState.isEditingDesktop)
                .keyboardShortcut("e", modifiers: [.command, .shift])
            Divider()
            Button(pomodoro.isRunning ? "Jeda Pomodoro" : "Mulai Pomodoro") { pomodoro.toggle() }
                .keyboardShortcut("p", modifiers: [.command, .shift])
        }
    }
}

/// Shortcut Siri / Spotlight / app Shortcuts.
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
