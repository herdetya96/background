import AppKit
import SwiftData
import SwiftUI

/// State panel notch (Dynamic Island ala Mac).
@MainActor
final class NotchModel: ObservableObject {
    @Published var isExpanded = false
    /// Ukuran notch fisik (atau "notch" buatan di Mac tanpa notch).
    @Published var notchSize = CGSize(width: 190, height: 32)
    @Published var hasNotch = false

    static let expandedSize = CGSize(width: 600, height: 248)
    static let sideWidth: CGFloat = 64
    /// Notch "telinga" kecil di sudut atas supaya menyatu dengan menu bar.
    static let ear: CGFloat = 8

    var collapsedSize: CGSize {
        CGSize(width: notchSize.width + Self.sideWidth * 2 + Self.ear * 2, height: notchSize.height)
    }

    var visibleSize: CGSize { isExpanded ? Self.expandedSize : collapsedSize }
}

/// Panel hitam di notch: kecil menampilkan timer, melebar saat kursor diarahkan.
@MainActor
final class NotchController {
    static let shared = NotchController()

    /// Ukuran jendela (cukup untuk keadaan melebar). Area di luar bentuk notch meneruskan klik.
    static let canvas = CGSize(width: 680, height: 300)

    let model = NotchModel()
    private var window: DesktopWindow?
    private var timer: Timer?
    private var outsideSince: Date?
    private var screenObserver: NSObjectProtocol?

    private init() {}

    func start() {
        if screenObserver == nil {
            screenObserver = NotificationCenter.default.addObserver(
                forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main
            ) { _ in
                Task { @MainActor in NotchController.shared.refresh() }
            }
        }
        refresh()
    }

    func refresh() {
        guard AppState.shared.showNotch else {
            stopTracking()
            window?.orderOut(nil)
            return
        }
        let window = self.window ?? makeWindow()
        self.window = window

        let screen = Self.targetScreen()
        model.hasNotch = screen.safeAreaInsets.top > 0
        if model.hasNotch,
           let left = screen.auxiliaryTopLeftArea,
           let right = screen.auxiliaryTopRightArea {
            model.notchSize = CGSize(width: screen.frame.width - left.width - right.width, height: screen.safeAreaInsets.top)
        } else {
            let menuBar = screen.frame.maxY - screen.visibleFrame.maxY
            model.notchSize = CGSize(width: 150, height: menuBar > 10 ? menuBar : 24)
        }

        let frame = NSRect(
            x: screen.frame.midX - Self.canvas.width / 2,
            y: screen.frame.maxY - Self.canvas.height,
            width: Self.canvas.width,
            height: Self.canvas.height
        )
        window.setFrame(frame, display: true)
        window.orderFrontRegardless()
        startTracking()

        if let main = NSScreen.screens.first {
            let collapsed = visibleRect(expanded: false)
            E2E.log("notch rect \(Int(frame.minX + collapsed.minX)) \(Int(main.frame.maxY - frame.maxY + collapsed.minY)) \(Int(collapsed.width)) \(Int(collapsed.height)) hasNotch=\(model.hasNotch)")
        }
    }

    func setExpanded(_ expanded: Bool) {
        guard model.isExpanded != expanded else { return }
        model.isExpanded = expanded
        outsideSince = nil
        E2E.log("notch expanded=\(expanded)")
    }

    // MARK: Window

    private func makeWindow() -> DesktopWindow {
        let window = DesktopWindow(
            contentRect: NSRect(origin: .zero, size: Self.canvas),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        window.hidesOnDeactivate = false
        window.isFloatingPanel = true
        window.becomesKeyOnlyIfNeeded = false
        window.isOpaque = false
        window.backgroundColor = .clear
        window.hasShadow = false
        window.isReleasedWhenClosed = false
        // Di atas menu bar, ikut semua Space & app layar penuh.
        window.level = NSWindow.Level(rawValue: NSWindow.Level.statusBar.rawValue + 1)
        window.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenAuxiliary]
        window.appearance = NSAppearance(named: .darkAqua)
        window.ignoresMouseEvents = true
        window.contentView = FirstMouseHostingView(
            rootView: NotchView(model: model)
                .withDeskboardEnvironment()
                .environment(\.colorScheme, .dark)
        )
        return window
    }

    private static func targetScreen() -> NSScreen {
        NSScreen.screens.first { $0.safeAreaInsets.top > 0 } ?? NSScreen.main ?? NSScreen.screens[0]
    }

    /// Area bentuk notch di koordinat jendela (origin kiri-atas).
    private func visibleRect(expanded: Bool) -> CGRect {
        let size = expanded ? NotchModel.expandedSize : model.collapsedSize
        return CGRect(x: (Self.canvas.width - size.width) / 2, y: 0, width: size.width, height: size.height)
    }

    // MARK: Hover & klik tembus

    private func startTracking() {
        guard timer == nil else { return }
        let timer = Timer(timeInterval: 1.0 / 30.0, repeats: true) { _ in
            MainActor.assumeIsolated { NotchController.shared.tick() }
        }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    private func stopTracking() {
        timer?.invalidate()
        timer = nil
    }

    private func tick() {
        guard let window else { return }
        let mouse = NSEvent.mouseLocation
        let frame = window.frame
        let point = CGPoint(x: mouse.x - frame.minX, y: frame.maxY - mouse.y)

        // Alarm berbunyi → buka notch & tahan terbuka sampai alarm dimatikan.
        let alarm = PomodoroEngine.shared.isAlarmRinging
        if alarm && !model.isExpanded { setExpanded(true) }

        if !model.isExpanded {
            // Arahkan kursor ke notch → melebar.
            if visibleRect(expanded: false).insetBy(dx: -4, dy: -2).contains(point) {
                setExpanded(true)
            }
        } else if visibleRect(expanded: true).insetBy(dx: -12, dy: -12).contains(point) {
            outsideSince = nil
        } else {
            // Jangan menutup selagi sedang mengetik di panel.
            let isTyping = window.isKeyWindow && window.firstResponder is NSTextView
            if !isTyping && !alarm {
                if let since = outsideSince {
                    if Date().timeIntervalSince(since) > 0.45 { setExpanded(false) }
                } else {
                    outsideSince = Date()
                }
            }
        }

        let inside = visibleRect(expanded: model.isExpanded).contains(point)
        if window.ignoresMouseEvents == inside {
            window.ignoresMouseEvents = !inside
        }
    }
}
