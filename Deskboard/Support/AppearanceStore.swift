import SwiftUI
import UIKit
import WidgetKit

/// Mengelola wallpaper desktop (preset gradien atau foto dari galeri).
@MainActor
final class AppearanceStore: ObservableObject {
    @Published private(set) var choice: String = WallpaperSetting.current
    @Published private(set) var customImage: UIImage?
    @Published var dimAmount: Double {
        didSet { AppGroup.defaults.set(dimAmount, forKey: "wallpaper.dim") }
    }

    init() {
        let storedDim = AppGroup.defaults.object(forKey: "wallpaper.dim") as? Double
        dimAmount = storedDim ?? 0.15
        if WallpaperSetting.isCustom {
            customImage = UIImage(contentsOfFile: AppGroup.wallpaperURL.path)
        }
    }

    var preset: WallpaperPreset { WallpaperPreset(rawValue: choice) ?? .sunset }
    var isCustom: Bool { choice == WallpaperSetting.customValue && customImage != nil }

    func usePreset(_ preset: WallpaperPreset) {
        choice = preset.rawValue
        AppGroup.defaults.set(preset.rawValue, forKey: WallpaperSetting.key)
        WidgetCenter.shared.reloadAllTimelines()
    }

    func useImage(data: Data) {
        guard let image = UIImage(data: data) else { return }
        let resized = ImageTools.downscaled(image, maxDimension: 2400)
        guard let jpeg = resized.jpegData(compressionQuality: 0.88) else { return }
        try? jpeg.write(to: AppGroup.wallpaperURL, options: .atomic)
        let small = ImageTools.downscaled(resized, maxDimension: 700)
        try? small.jpegData(compressionQuality: 0.8)?.write(to: AppGroup.widgetWallpaperURL, options: .atomic)
        customImage = resized
        choice = WallpaperSetting.customValue
        AppGroup.defaults.set(WallpaperSetting.customValue, forKey: WallpaperSetting.key)
        WidgetCenter.shared.reloadAllTimelines()
    }
}

/// Latar desktop: foto kustom atau gradien preset, dengan sedikit peredupan supaya teks terbaca.
struct WallpaperBackground: View {
    @EnvironmentObject private var appearance: AppearanceStore

    var body: some View {
        GeometryReader { geo in
            ZStack {
                if appearance.isCustom, let image = appearance.customImage {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFill()
                        .frame(width: geo.size.width, height: geo.size.height)
                        .clipped()
                } else {
                    appearance.preset.gradient
                }
                Color.black.opacity(appearance.dimAmount)
            }
        }
        .ignoresSafeArea()
    }
}
