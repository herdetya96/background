import SwiftUI

struct MainView: View {
    @EnvironmentObject private var appState: AppState

    var body: some View {
        NavigationSplitView {
            List(selection: $appState.selection) {
                Section("Produktivitas") {
                    ForEach([AppModule.todo, .calendar, .pomodoro]) { row($0) }
                }
                Section("Catatan") {
                    ForEach([AppModule.diary, .notes, .gallery]) { row($0) }
                }
                Section("Tampilan") {
                    row(.desktop)
                }
            }
            .navigationSplitViewColumnWidth(min: 200, ideal: 220)
        } detail: {
            NavigationStack {
                switch appState.selection ?? .todo {
                case .todo: TodoListView()
                case .calendar: CalendarView()
                case .pomodoro: PomodoroView()
                case .diary: DiaryView()
                case .notes: StickyBoardView()
                case .gallery: GalleryView()
                case .desktop: DesktopSettingsView()
                }
            }
        }
        .onAppear { DockPolicy.mainWindowAppeared() }
        .onDisappear { DockPolicy.mainWindowDisappeared() }
    }

    private func row(_ module: AppModule) -> some View {
        Label {
            Text(module.title)
        } icon: {
            Image(systemName: module.symbol)
                .foregroundStyle(module.tint)
        }
        .tag(module)
    }
}
