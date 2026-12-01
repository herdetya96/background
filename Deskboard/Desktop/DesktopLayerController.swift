import AppKit
import SwiftUI

/// Panel transparan tanpa bingkai yang "menempel" di desktop (di atas wallpaper),
/// ikut di semua Space, dan tidak muncul di Mission Control / ⌘-Tab.
/// Non-activating: bisa menerima ketikan (tambah tugas, sticky note) tanpa
/// mengaktifkan app atau memunculkan jendela utama.
final class DesktopWindow: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    override func sendEvent(_ event: NSEvent) {
        // Klik kiri di jendela non-key dianggap "first mouse" dan view internal SwiftUI
        // (mis. penangan context menu) menolaknya → tombol tidak bereaksi. Jadikan panel
        // key lebih dulu (tanpa mengaktifkan app karena non-activating) supaya klik diteruskan.
        if event.type == .leftMouseDown, !isKeyWindow {
            makeKey()
        }
        if E2E.enabled, [.leftMouseDown, .leftMouseUp, .keyDown].contains(event.type) {
            E2E.log("window received \(event.type == .keyDown ? "keyDown" : event.type == .leftMouseDown ? "mouseDown" : "mouseUp") at \(event.locationInWindow) key=\(isKeyWindow)")
        }
        super.sendEvent(event)
    }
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

    /// Area kartu widget (koordinat jendela, origin kiri-atas).
    private(set) var hitRects: [CGRect] = []
    /// Memantau posisi kursor supaya klik di luar widget tembus ke desktop.
    private var mouseTimer: Timer?

    private init() {}

    func start() {
        guard window == nil else { refresh(); return }

        let window = DesktopWindow(
            contentRect: targetFrame(),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        window.hidesOnDeactivate = false
        window.isFloatingPanel = false
        window.becomesKeyOnlyIfNeeded = false
        window.acceptsMouseMovedEvents = true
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
            // Saat mengatur tata letak: seluruh lapisan bisa diklik (ikon desktop sementara tertutup).
            window.level = NSWindow.Level(rawValue: iconLevel + 1)
            stopMouseTracking()
            window.ignoresMouseEvents = false
        } else {
            switch state.layerMode {
            case .aboveIcons:
                // Di atas ikon, tapi hanya area widget yang menangkap klik.
                window.level = NSWindow.Level(rawValue: iconLevel + 1)
                startMouseTracking()
                updatePassthrough()
            case .behindIcons:
                window.level = NSWindow.Level(rawValue: desktopLevel + 1)
                stopMouseTracking()
                window.ignoresMouseEvents = true
            }
        }

        E2E.log("refresh frame=\(window.frame) level=\(window.level.rawValue) ignores=\(window.ignoresMouseEvents) mode=\(state.layerMode.rawValue) editing=\(state.isEditingDesktop)")
        if state.showDesktopWidgets || state.isEditingDesktop {
            window.orderFrontRegardless()
        } else {
            stopMouseTracking()
            window.orderOut(nil)
        }
    }

    func updateHitRects(_ rects: [CGRect], labeled: [(String, CGRect)] = []) {
        hitRects = rects
        updatePassthrough()
        E2E.log("hitRects count=\(rects.count) labeled=\(labeled.count)")
        if E2E.enabled, let window, let screen = NSScreen.screens.first {
            // Koordinat global CG (origin kiri-atas layar utama) untuk skrip CGEvent.
            let top = screen.frame.maxY - window.frame.maxY
            for (name, rect) in labeled {
                E2E.log("rect \(name) \(Int(window.frame.minX + rect.minX)) \(Int(top + rect.minY)) \(Int(rect.width)) \(Int(rect.height))")
            }
        }
    }

    // MARK: Klik tembus

    private func startMouseTracking() {
        guard mouseTimer == nil else { return }
        let timer = Timer(timeInterval: 1.0 / 30.0, repeats: true) { _ in
            MainActor.assumeIsolated { DesktopLayerController.shared.updatePassthrough() }
        }
        RunLoop.main.add(timer, forMode: .common)
        mouseTimer = timer
    }

    private func stopMouseTracking() {
        mouseTimer?.invalidate()
        mouseTimer = nil
    }

    /// Jendela hanya menerima mouse kalau kursor ada di atas sebuah widget.
    private func updatePassthrough() {
        guard let window, mouseTimer != nil else { return }
        let mouse = NSEvent.mouseLocation          // koordinat layar, origin kiri-bawah
        let frame = window.frame
        let point = CGPoint(x: mouse.x - frame.minX, y: frame.maxY - mouse.y)
        // Sedikit kelonggaran untuk tombol hapus & bayangan.
        let overWidget = hitRects.contains { $0.insetBy(dx: -10, dy: -10).contains(point) }
        if window.ignoresMouseEvents == overWidget {
            window.ignoresMouseEvents = !overWidget
            E2E.log("passthrough ignoresMouseEvents=\(!overWidget) mouse=\(mouse) local=\(point)")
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
