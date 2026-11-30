import SwiftUI

enum AppModule: String, CaseIterable, Identifiable, Hashable {
    case todo, calendar, diary, notes, gallery, pomodoro, settings

    var id: String { rawValue }

    var title: String {
        switch self {
        case .todo: return "Tugas"
        case .calendar: return "Kalender"
        case .diary: return "Diary"
        case .notes: return "Sticky Notes"
        case .gallery: return "Galeri"
        case .pomodoro: return "Pomodoro"
        case .settings: return "Pengaturan"
        }
    }

    var symbol: String {
        switch self {
        case .todo: return "checklist"
        case .calendar: return "calendar"
        case .diary: return "book.closed.fill"
        case .notes: return "note.text"
        case .gallery: return "photo.on.rectangle.angled"
        case .pomodoro: return "timer"
        case .settings: return "gearshape.fill"
        }
    }

    var tint: Color {
        switch self {
        case .todo: return Color(hex: "34C759")
        case .calendar: return Color(hex: "FF3B30")
        case .diary: return Color(hex: "AF52DE")
        case .notes: return Color(hex: "FFCC00")
        case .gallery: return Color(hex: "007AFF")
        case .pomodoro: return Color(hex: "FF6B6B")
        case .settings: return Color(hex: "8E8E93")
        }
    }

    static var dock: [AppModule] { [.todo, .calendar, .pomodoro, .notes, .diary, .gallery] }
}

extension DesktopWidgetKind {
    var module: AppModule {
        switch self {
        case .agenda: return .calendar
        case .todo: return .todo
        case .pomodoro, .focus: return .pomodoro
        case .sticky: return .notes
        case .diary: return .diary
        case .photo: return .gallery
        }
    }
}

@MainActor
final class AppRouter: ObservableObject {
    @Published var path: [AppModule] = []

    func open(_ module: AppModule) {
        if path.last != module { path = [module] }
    }

    /// deskboard://todo, deskboard://pomodoro, dst.
    func open(_ url: URL) {
        guard let host = url.host, let module = AppModule(rawValue: host) else {
            path = []
            return
        }
        open(module)
    }
}
