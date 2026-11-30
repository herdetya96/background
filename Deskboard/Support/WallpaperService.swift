import AppKit
import SwiftUI
import WidgetKit

/// Memasang wallpaper macOS sungguhan (semua layar) dari preset gradien, foto galeri,
/// atau komposisi kalender + tugas buatan Deskboard.
@MainActor
final class WallpaperService: ObservableObject {
    static let shared = WallpaperService()

    @Published private(set) var choice: String = WallpaperSetting.current
    @Published var lastError: String?

    private init() {}

    private var folder: URL {
        let url = AppGroup.containerURL.appendingPathComponent("Wallpapers", isDirectory: true)
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    /// Ukuran piksel layar terbesar (untuk render wallpaper yang tajam).
    var targetPixelSize: CGSize {
        let screen = NSScreen.screens.max { $0.frame.width < $1.frame.width } ?? NSScreen.main
        let size = screen?.frame.size ?? CGSize(width: 1512, height: 982)
        let scale = screen?.backingScaleFactor ?? 2
        return CGSize(width: size.width * scale, height: size.height * scale)
    }

    var pointSize: CGSize {
        (NSScreen.main ?? NSScreen.screens.first)?.frame.size ?? CGSize(width: 1512, height: 982)
    }

    // MARK: Public API

    func applyPreset(_ preset: WallpaperPreset) {
        let view = preset.gradient.frame(width: pointSize.width, height: pointSize.height)
        guard let image = render(view) else { return }
        apply(cgImage: image, tag: preset.rawValue, widgetChoice: preset.rawValue)
    }

    func applyPhoto(data: Data) {
        guard let image = ImageTools.downscaledCGImage(from: data, maxDimension: max(targetPixelSize.width, targetPixelSize.height)) else {
            lastError = "Foto tidak bisa dibaca."
            return
        }
        apply(cgImage: image, tag: "photo", widgetChoice: WallpaperSetting.customValue)
    }

    /// Render tampilan SwiftUI apa pun (mis. komposisi kalender) lalu pasang sebagai wallpaper.
    func applyComposition<V: View>(_ view: V) {
        guard let image = render(view.frame(width: pointSize.width, height: pointSize.height)) else { return }
        apply(cgImage: image, tag: "composed", widgetChoice: WallpaperSetting.customValue)
    }

    func render<V: View>(_ view: V) -> CGImage? {
        let renderer = ImageRenderer(content: view)
        renderer.scale = (NSScreen.main ?? NSScreen.screens.first)?.backingScaleFactor ?? 2
        guard let image = renderer.cgImage else {
            lastError = "Gagal membuat gambar wallpaper."
            return nil
        }
        return image
    }

    // MARK: Internals

    private func apply(cgImage: CGImage, tag: String, widgetChoice: String) {
        guard let data = ImageTools.jpegData(cgImage, quality: 0.92) else { return }
        // Nama file unik: macOS meng-cache wallpaper berdasarkan path.
        let url = folder.appendingPathComponent("deskboard-\(tag)-\(Int(Date().timeIntervalSince1970)).jpg")
        do {
            try data.write(to: url, options: .atomic)
            for screen in NSScreen.screens {
                try NSWorkspace.shared.setDesktopImageURL(url, for: screen, options: [
                    .imageScaling: NSImageScaling.scaleProportionallyUpOrDown.rawValue,
                    .allowClipping: true
                ])
            }
            lastError = nil
        } catch {
            lastError = "Gagal memasang wallpaper: \(error.localizedDescription)"
            return
        }

        // Versi kecil untuk latar widget WidgetKit.
        if let data = ImageTools.jpegData(cgImage, quality: 0.85),
           let small = ImageTools.downscaledCGImage(from: data, maxDimension: 800),
           let smallData = ImageTools.jpegData(small, quality: 0.8) {
            try? smallData.write(to: AppGroup.widgetWallpaperURL, options: .atomic)
        }
        choice = widgetChoice
        AppGroup.defaults.set(widgetChoice, forKey: WallpaperSetting.key)
        WidgetCenter.shared.reloadAllTimelines()
        cleanUp(keeping: url)
    }

    /// Hapus file wallpaper lama, sisakan 3 terbaru.
    private func cleanUp(keeping current: URL) {
        let fm = FileManager.default
        guard let files = try? fm.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.creationDateKey]) else { return }
        let sorted = files.sorted {
            let a = (try? $0.resourceValues(forKeys: [.creationDateKey]).creationDate) ?? .distantPast
            let b = (try? $1.resourceValues(forKeys: [.creationDateKey]).creationDate) ?? .distantPast
            return a > b
        }
        for file in sorted.dropFirst(3) where file != current {
            try? fm.removeItem(at: file)
        }
    }
}
