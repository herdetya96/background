import AppIntents
import SwiftUI

enum AppModule: String, CaseIterable, Identifiable, Hashable {
    case todo, calendar, pomodoro, diary, notes, gallery, desktop

    var id: String { rawValue }

    var title: String {
        switch self {
        case .todo: return "Tugas"
        case .calendar: return "Kalender"
        case .pomodoro: return "Pomodoro"
        case .diary: return "Diary"
        case .notes: return "Sticky Notes"
        case .gallery: return "Galeri"
        case .desktop: return "Desktop & Wallpaper"
        }
    }

    var symbol: String {
        switch self {
        case .todo: return "checklist"
        case .calendar: return "calendar"
        case .pomodoro: return "timer"
        case .diary: return "book.closed.fill"
        case .notes: return "note.text"
        case .gallery: return "photo.on.rectangle.angled"
        case .desktop: return "macwindow.on.rectangle"
        }
    }

    var tint: Color {
        switch self {
        case .todo: return Color(hex: "34C759")
        case .calendar: return Color(hex: "FF3B30")
        case .pomodoro: return Color(hex: "FF6B6B")
        case .diary: return Color(hex: "AF52DE")
        case .notes: return Color(hex: "FFB800")
        case .gallery: return Color(hex: "007AFF")
        case .desktop: return Color(hex: "5E5CE6")
        }
    }
}

extension DesktopWidgetKind {
    var module: AppModule {
        switch self {
        case .clock: return .desktop
        case .agenda: return .calendar
        case .todo: return .todo
        case .pomodoro, .focus: return .pomodoro
        case .sticky: return .notes
        case .diary: return .diary
        case .photo: return .gallery
        }
    }
}

/// Posisi lapisan widget relatif terhadap ikon desktop Finder.
enum DesktopLayerMode: String, CaseIterable, Identifiable {
    case aboveIcons, behindIcons

    var id: String { rawValue }

    var title: String {
        switch self {
        case .aboveIcons: return "Di atas ikon (bisa diklik)"
        case .behindIcons: return "Di belakang ikon (hanya tampilan)"
        }
    }
}

/// State global app: navigasi jendela utama + pengaturan lapisan desktop.
@MainActor
final class AppState: ObservableObject {
    static let shared = AppState()
    static let mainWindowID = "main"

    @Published var selection: AppModule? = .todo

    @Published var showDesktopWidgets: Bool {
        didSet { AppGroup.defaults.set(showDesktopWidgets, forKey: "desktop.show"); DesktopLayerController.shared.refresh() }
    }

    @Published var isEditingDesktop = false {
        didSet { DesktopLayerController.shared.refresh() }
    }

    @Published var layerMode: DesktopLayerMode {
        didSet { AppGroup.defaults.set(layerMode.rawValue, forKey: "desktop.layer"); DesktopLayerController.shared.refresh() }
    }

    /// Panel notch (Dynamic Island ala Mac) di tengah atas layar.
    @Published var showNotch: Bool {
        didSet { AppGroup.defaults.set(showNotch, forKey: "notch.show"); NotchController.shared.refresh() }
    }

    /// Sembunyikan ikon Dock saat jendela utama ditutup (app tetap jalan di latar belakang).
    @Published var hideDockWhenClosed: Bool {
        didSet { AppGroup.defaults.set(hideDockWhenClosed, forKey: "dock.hideWhenClosed"); DockPolicy.update() }
    }

    /// Indeks layar tempat widget desktop ditampilkan (0 = layar utama).
    @Published var screenIndex: Int {
        didSet { AppGroup.defaults.set(screenIndex, forKey: "desktop.screen"); DesktopLayerController.shared.refresh() }
    }

    private init() {
        let defaults = AppGroup.defaults
        showDesktopWidgets = defaults.object(forKey: "desktop.show") as? Bool ?? true
        layerMode = DesktopLayerMode(rawValue: defaults.string(forKey: "desktop.layer") ?? "") ?? .aboveIcons
        screenIndex = defaults.integer(forKey: "desktop.screen")
        showNotch = defaults.object(forKey: "notch.show") as? Bool ?? true
        hideDockWhenClosed = defaults.object(forKey: "dock.hideWhenClosed") as? Bool ?? true
    }

    func open(_ module: AppModule) {
        selection = module
    }

    /// deskboard://todo, deskboard://pomodoro, dst.
    func open(_ url: URL) {
        if let host = url.host, let module = AppModule(rawValue: host) {
            selection = module
        }
    }
}
