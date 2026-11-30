import SwiftData
import SwiftUI
import WidgetKit

struct RootView: View {
    @EnvironmentObject private var router: AppRouter
    @EnvironmentObject private var pomodoro: PomodoroEngine
    @EnvironmentObject private var calendar: GoogleCalendarService
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.modelContext) private var modelContext

    var body: some View {
        NavigationStack(path: $router.path) {
            DesktopView()
                .navigationDestination(for: AppModule.self) { module in
                    destination(for: module)
                }
        }
        .tint(.accentColor)
        .onChange(of: scenePhase) { _, phase in
            switch phase {
            case .active:
                pomodoro.syncFromStore()
                Task { await calendar.refreshUpcoming() }
            case .background:
                try? modelContext.save()
                WidgetCenter.shared.reloadAllTimelines()
            default:
                break
            }
        }
    }

    @ViewBuilder
    private func destination(for module: AppModule) -> some View {
        switch module {
        case .todo: TodoListView()
        case .calendar: CalendarView()
        case .diary: DiaryListView()
        case .notes: StickyBoardView()
        case .gallery: GalleryView()
        case .pomodoro: PomodoroView()
        case .settings: SettingsView()
        }
    }
}
