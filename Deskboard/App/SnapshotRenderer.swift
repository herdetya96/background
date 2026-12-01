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
            PomodoroDialWidget().offset(x: 861, y: 30)
            TaskboardWidget().offset(x: 880, y: 320)
            PhotodumpWidget().offset(x: 15, y: 460)
        }
        .frame(width: 1200, height: 800, alignment: .topLeading)
        .environmentObject(PomodoroEngine.shared)
        .environmentObject(AppState.shared)
        .modelContainer(container)
        .environment(\.colorScheme, .dark)

        emit("desktop", render(scene, size: CGSize(width: 1200, height: 800)))
        fflush(stdout)
        exit(0)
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
        try? context.save()
    }

    /// Foto contoh (gradien biru) supaya bingkai photodump terisi.
    private static func samplePhoto() -> Data? {
        let view = LinearGradient(colors: [Color(hex: "5B7FD6"), Color(hex: "3A57B8")], startPoint: .topLeading, endPoint: .bottomTrailing)
            .overlay(Image(systemName: "person.fill").font(.system(size: 90)).foregroundStyle(Color(hex: "C9F59A")).offset(y: 20))
            .frame(width: 408, height: 258)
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
