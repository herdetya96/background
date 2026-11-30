import Foundation

/// Lokasi data yang dibagi antara app utama dan widget extension.
enum AppGroup {
    static let identifier: String = {
        if let id = Bundle.main.object(forInfoDictionaryKey: "AppGroupID") as? String,
           !id.isEmpty, !id.contains("$(") {
            return id
        }
        return "group.com.example.deskboard"
    }()

    static let defaults: UserDefaults = UserDefaults(suiteName: identifier) ?? .standard

    static var containerURL: URL {
        if let url = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: identifier) {
            return url
        }
        let fallback = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        try? FileManager.default.createDirectory(at: fallback, withIntermediateDirectories: true)
        return fallback
    }

    static var wallpaperURL: URL { containerURL.appendingPathComponent("wallpaper.jpg") }
    /// Versi kecil wallpaper untuk latar widget (widget punya batas memori ketat).
    static var widgetWallpaperURL: URL { containerURL.appendingPathComponent("wallpaper-widget.jpg") }
    static var eventsCacheURL: URL { containerURL.appendingPathComponent("events-cache.json") }
}

enum DeepLink {
    static let scheme = "deskboard"

    static func url(_ host: String) -> URL {
        URL(string: "\(scheme)://\(host)")!
    }
}
