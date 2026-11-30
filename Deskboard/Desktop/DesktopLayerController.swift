import AppKit
import SwiftUI

/// Jendela transparan tanpa bingkai yang "menempel" di desktop (di atas wallpaper),
/// ikut di semua Space, dan tidak muncul di Mission Control / ⌘-Tab.
final class DesktopWindow: NSWindow {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
}

/// Hosting view yang menerima klik pertama walau app tidak aktif,
/// jadi tombol widget langsung bereaksi tanpa klik dua kali.
final class FirstMouseHostingView<Content: View>: NSHostingView<Content> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

@MainActor
final class DesktopLayerController {
    static let shared = DesktopLayerController()

    private var window: DesktopWindow?
    private var screenObserver: NSObjectProtocol?

    private init() {}

    func start() {
        guard window == nil else { refresh(); return }

        let window = DesktopWindow(
            contentRect: targetFrame(),
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        window.isOpaque = false
        window.backgroundColor = .clear
        window.hasShadow = false
        window.isReleasedWhenClosed = false
        window.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenNone]
        // Widget desktop selalu bergaya gelap supaya terbaca di atas wallpaper apa pun.
        window.appearance = NSAppearance(named: .darkAqua)
        window.contentView = FirstMouseHostingView(
            rootView: DesktopOverlayView()
                .withDeskboardEnvironment()
                .environment(\.colorScheme, .dark)
        )
        self.window = window

        screenObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification,
            object: nil,
            queue: .main
        ) { _ in
            Task { @MainActor in DesktopLayerController.shared.refresh() }
        }

        refresh()
    }

    /// Terapkan ulang ukuran, level, dan visibilitas sesuai AppState.
    func refresh() {
        guard let window else { return }
        let state = AppState.shared

        window.setFrame(targetFrame(), display: true)

        let iconLevel = Int(CGWindowLevelForKey(.desktopIconWindow))
        let desktopLevel = Int(CGWindowLevelForKey(.desktopWindow))

        if state.isEditingDesktop {
            // Saat mengatur tata letak: di atas ikon & bisa diklik.
            window.level = NSWindow.Level(rawValue: iconLevel + 1)
            window.ignoresMouseEvents = false
        } else {
            switch state.layerMode {
            case .aboveIcons:
                window.level = NSWindow.Level(rawValue: iconLevel + 1)
                window.ignoresMouseEvents = false
            case .behindIcons:
                window.level = NSWindow.Level(rawValue: desktopLevel + 1)
                window.ignoresMouseEvents = true
            }
        }

        if state.showDesktopWidgets || state.isEditingDesktop {
            window.orderFrontRegardless()
        } else {
            window.orderOut(nil)
        }
    }

    private func targetFrame() -> NSRect {
        let screens = NSScreen.screens
        let index = AppState.shared.screenIndex
        let screen = screens.indices.contains(index) ? screens[index] : (NSScreen.main ?? screens.first)
        // visibleFrame = tanpa menu bar & Dock.
        return screen?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
    }
}
