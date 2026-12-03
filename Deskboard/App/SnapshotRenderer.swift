import AppKit
import SwiftData
import SwiftUI

/// Mode khusus untuk CI: `Deskboard --render-snapshots` merender komposisi desktop
/// (wallpaper + widget desain Figma) seukuran frame desain 1200×800, mencetaknya
/// sebagai base64 ke stdout, lalu keluar. Dipakai untuk membandingkan hasil dengan desain.
@MainActor
enum SnapshotRenderer {
    static var isRequested: Bool { CommandLine.arguments.contains("--render-snapshots") }

    static func run() {
        let schema = Schema(SharedModelContainer.models)
        guard let container = try? ModelContainer(
            for: schema,
            configurations: [ModelConfiguration(schema: schema, isStoredInMemoryOnly: true)]
        ) else {
            print("SNAPSHOT-ERROR container")
            exit(1)
        }
        seed(container.mainContext)

        let scene = ZStack(alignment: .topLeading) {
            EmeraldGridWallpaper()
            CalendarDeviceWidget().offset(x: -3, y: 25)
            PomodoroDialWidget().offset(x: 861, y: 30)
            TaskboardWidget().offset(x: 880, y: 320)
            PhotodumpWidget().offset(x: 15, y: 460)
        }
        .frame(width: 1200, height: 800, alignment: .topLeading)
        .environmentObject(PomodoroEngine.shared)
        .environmentObject(AppState.shared)
        .environmentObject(GoogleCalendarService.shared)
        .environmentObject(WeatherService.shared)
        .modelContainer(container)
        .environment(\.colorScheme, .dark)

        emit("desktop", render(scene, size: CGSize(width: 1200, height: 800)))
        interactionTest(container: container)
        fflush(stdout)
        exit(0)
    }

    /// Jalankan lapisan desktop asli (DesktopOverlayView) di jendela 1200×800, kirim klik
    /// sintetis ke tombol widget, lalu laporkan apakah state berubah.
    private static func interactionTest(container: ModelContainer) {
        AppState.shared.isEditingDesktop = false
        let overlay = DesktopOverlayView()
            .environmentObject(AppState.shared)
            .environmentObject(PomodoroEngine.shared)
            .environmentObject(GoogleCalendarService.shared)
            .environmentObject(WallpaperService.shared)
            .environmentObject(WeatherService.shared)
            .modelContainer(container)
            .environment(\.colorScheme, .dark)

        let size = CGSize(width: 1200, height: 800)
        let hosting = FirstMouseHostingView(rootView: overlay)
        hosting.frame = NSRect(origin: .zero, size: size)
        let window = NSWindow(contentRect: hosting.frame, styleMask: [.borderless], backing: .buffered, defer: false)
        window.contentView = hosting
        window.orderFrontRegardless()
        RunLoop.main.run(until: Date().addingTimeInterval(2))

        let context = container.mainContext
        let widgets = (try? context.fetch(FetchDescriptor<DesktopWidget>())) ?? []
        print("TEST widgets: \(widgets.map { "\($0.kind.rawValue)@(\(Int($0.centerX * 1200)),\(Int($0.centerY * 800)))" })")
        print("TEST hitRects: \(DesktopLayerController.shared.hitRects.map { "(\(Int($0.minX)),\(Int($0.minY)),\(Int($0.width))x\(Int($0.height)))" })")

        // Pomodoro: tombol play di (861+171, 30+212.5).
        let pomodoro = PomodoroEngine.shared
        if pomodoro.isRunning { pomodoro.pause() }
        let before = pomodoro.isRunning
        click(window, at: CGPoint(x: 1032, y: 242.5))
        RunLoop.main.run(until: Date().addingTimeInterval(0.6))
        print("TEST pomodoro-play: isRunning \(before) -> \(pomodoro.isRunning) => \(before != pomodoro.isRunning ? "PASS" : "FAIL")")
        if pomodoro.isRunning { pomodoro.pause() }
        pomodoro.reset()

        // Pomodoro: chip durasi "30" — tidak dicek posisinya, cukup pastikan klik chip tidak crash.

        // Taskboard: checkbox baris pertama ("Desain widget baru", prioritas tinggi) di (880+50.5, 320+74.5).
        let todos = (try? context.fetch(FetchDescriptor<TodoItem>())) ?? []
        let target = todos.first { $0.title == "Desain widget baru" }
        let doneBefore = target?.isDone ?? false
        click(window, at: CGPoint(x: 930.5, y: 394.5))
        RunLoop.main.run(until: Date().addingTimeInterval(0.6))
        let doneAfter = target?.isDone ?? false
        print("TEST taskboard-checkbox: isDone \(doneBefore) -> \(doneAfter) => \(doneBefore != doneAfter ? "PASS" : "FAIL")")

        // Resize: masuk mode atur, seret pegangan ↘ pomodoro (pojok 861+323, 30+333) sejauh +60,+60.
        AppState.shared.isEditingDesktop = true
        RunLoop.main.run(until: Date().addingTimeInterval(0.8))
        let pomodoroWidget = ((try? context.fetch(FetchDescriptor<DesktopWidget>())) ?? []).first { $0.kind == .pomodoro }
        let scaleBefore = pomodoroWidget?.scale ?? 0
        drag(window, from: CGPoint(x: 1184 - 5, y: 363 - 5), by: CGSize(width: 60, height: 60))
        RunLoop.main.run(until: Date().addingTimeInterval(0.6))
        let scaleAfter = pomodoroWidget?.scale ?? 0
        print("TEST resize: scale \(scaleBefore) -> \(scaleAfter) => \(scaleAfter > scaleBefore ? "PASS" : "FAIL")")
        emit("overlay-edit", snapshot(hosting))
        AppState.shared.isEditingDesktop = false
        RunLoop.main.run(until: Date().addingTimeInterval(0.6))

        emit("overlay", snapshot(hosting))
        window.orderOut(nil)
    }

    private static func click(_ window: NSWindow, at point: CGPoint) {
        // Koordinat jendela AppKit: origin kiri-bawah.
        let location = NSPoint(x: point.x, y: window.frame.height - point.y)
        for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
            if let event = NSEvent.mouseEvent(
                with: type,
                location: location,
                modifierFlags: [],
                timestamp: ProcessInfo.processInfo.systemUptime,
                windowNumber: window.windowNumber,
                context: nil,
                eventNumber: 0,
                clickCount: 1,
                pressure: 1
            ) {
                window.sendEvent(event)
            }
            RunLoop.main.run(until: Date().addingTimeInterval(0.05))
        }
    }

    private static func drag(_ window: NSWindow, from start: CGPoint, by delta: CGSize) {
        func event(_ type: NSEvent.EventType, _ point: CGPoint) -> NSEvent? {
            NSEvent.mouseEvent(
                with: type,
                location: NSPoint(x: point.x, y: window.frame.height - point.y),
                modifierFlags: [],
                timestamp: ProcessInfo.processInfo.systemUptime,
                windowNumber: window.windowNumber,
                context: nil,
                eventNumber: 0,
                clickCount: 1,
                pressure: 1
            )
        }
        if let down = event(.leftMouseDown, start) { window.sendEvent(down) }
        RunLoop.main.run(until: Date().addingTimeInterval(0.05))
        for step in 1...10 {
            let t = CGFloat(step) / 10
            let p = CGPoint(x: start.x + delta.width * t, y: start.y + delta.height * t)
            if let moved = event(.leftMouseDragged, p) { window.sendEvent(moved) }
            RunLoop.main.run(until: Date().addingTimeInterval(0.03))
        }
        let end = CGPoint(x: start.x + delta.width, y: start.y + delta.height)
        if let up = event(.leftMouseUp, end) { window.sendEvent(up) }
        RunLoop.main.run(until: Date().addingTimeInterval(0.05))
    }

    private static func snapshot(_ view: NSView) -> Data? {
        guard let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return nil }
        view.cacheDisplay(in: view.bounds, to: rep)
        return rep.representation(using: .png, properties: [:])
    }

    private static func seed(_ context: ModelContext) {
        let cal = Calendar.current
        context.insert(TodoItem(title: "Reply email", dueDate: cal.startOfDay(for: Date())))
        context.insert(TodoItem(title: "Desain widget baru", dueDate: cal.date(byAdding: .day, value: 1, to: Date()), priority: .high))
        let done = TodoItem(title: "Beli kopi")
        done.toggle()
        context.insert(done)
        if let photo = samplePhoto() {
            context.insert(GalleryPhoto(imageData: photo, thumbnailData: photo))
        }
        // Foto portrait (favorit → tampil pertama) untuk memeriksa ukuran foto yang fleksibel.
        if let portrait = samplePhoto(size: CGSize(width: 240, height: 320)) {
            let favorite = GalleryPhoto(imageData: portrait, thumbnailData: portrait)
            favorite.isFavorite = true
            context.insert(favorite)
        }
        try? context.save()
    }

    /// Foto contoh (gradien biru) supaya bingkai photodump terisi.
    private static func samplePhoto(size: CGSize = CGSize(width: 408, height: 258)) -> Data? {
        let view = LinearGradient(colors: [Color(hex: "5B7FD6"), Color(hex: "3A57B8")], startPoint: .topLeading, endPoint: .bottomTrailing)
            .overlay(Image(systemName: "person.fill").font(.system(size: 90)).foregroundStyle(Color(hex: "C9F59A")).offset(y: 20))
            .frame(width: size.width, height: size.height)
        let renderer = ImageRenderer(content: view)
        renderer.scale = 1
        guard let image = renderer.cgImage else { return nil }
        return ImageTools.jpegData(image)
    }

    private static func render<V: View>(_ view: V, size: CGSize) -> Data? {
        let hosting = NSHostingView(rootView: view)
        hosting.frame = NSRect(origin: .zero, size: size)
        let window = NSWindow(contentRect: hosting.frame, styleMask: [.borderless], backing: .buffered, defer: false)
        window.appearance = NSAppearance(named: .darkAqua)
        window.contentView = hosting
        window.orderFrontRegardless()
        hosting.layoutSubtreeIfNeeded()
        // Beri waktu SwiftUI memuat @Query & menggambar.
        RunLoop.main.run(until: Date().addingTimeInterval(1.5))
        guard let rep = hosting.bitmapImageRepForCachingDisplay(in: hosting.bounds) else { return nil }
        hosting.cacheDisplay(in: hosting.bounds, to: rep)
        window.orderOut(nil)
        return rep.representation(using: .png, properties: [:])
    }

    private static func emit(_ name: String, _ data: Data?) {
        guard let data else {
            print("SNAPSHOT-ERROR \(name)")
            return
        }
        print("SNAPSHOT-BEGIN \(name)")
        let base64 = data.base64EncodedString()
        var index = base64.startIndex
        while index < base64.endIndex {
            let end = base64.index(index, offsetBy: 2000, limitedBy: base64.endIndex) ?? base64.endIndex
            print(base64[index..<end])
            index = end
        }
        print("SNAPSHOT-END \(name)")
    }
}
