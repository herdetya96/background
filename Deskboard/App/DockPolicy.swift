import AppKit

/// Mode latar belakang: ikon Dock hanya muncul selagi jendela utama terbuka.
/// Saat jendela ditutup app tetap berjalan (widget desktop, notch, menu bar).
@MainActor
enum DockPolicy {
    private static var mainWindowCount = 0

    static func mainWindowAppeared() {
        mainWindowCount += 1
        update()
    }

    static func mainWindowDisappeared() {
        mainWindowCount = max(0, mainWindowCount - 1)
        update()
    }

    static func update() {
        let showDock = mainWindowCount > 0 || !AppState.shared.hideDockWhenClosed
        let policy: NSApplication.ActivationPolicy = showDock ? .regular : .accessory
        guard NSApp.activationPolicy() != policy else { return }
        NSApp.setActivationPolicy(policy)
        if policy == .regular { NSApp.activate(ignoringOtherApps: true) }
        E2E.log("activationPolicy=\(policy == .regular ? "regular" : "accessory")")
    }
}
