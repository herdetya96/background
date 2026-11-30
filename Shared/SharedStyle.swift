import SwiftUI

extension Color {
    init(hex: String) {
        var value = hex.trimmingCharacters(in: .whitespacesAndNewlines)
        if value.hasPrefix("#") { value.removeFirst() }
        var rgb: UInt64 = 0
        Scanner(string: value).scanHexInt64(&rgb)
        let r, g, b: Double
        if value.count == 6 {
            r = Double((rgb >> 16) & 0xFF) / 255
            g = Double((rgb >> 8) & 0xFF) / 255
            b = Double(rgb & 0xFF) / 255
        } else {
            r = 0.5; g = 0.5; b = 0.5
        }
        self.init(red: r, green: g, blue: b)
    }
}

extension StickyColor {
    var fill: Color {
        switch self {
        case .yellow: return Color(hex: "FFE58F")
        case .pink: return Color(hex: "FFC4D6")
        case .blue: return Color(hex: "BDE0FE")
        case .green: return Color(hex: "C7F0BD")
        case .purple: return Color(hex: "DCCBFF")
        case .orange: return Color(hex: "FFD3A8")
        }
    }

    var ink: Color { Color(hex: "2B2B2B") }

    var title: String {
        switch self {
        case .yellow: return "Kuning"
        case .pink: return "Merah muda"
        case .blue: return "Biru"
        case .green: return "Hijau"
        case .purple: return "Ungu"
        case .orange: return "Oranye"
        }
    }
}

/// Wallpaper bawaan berupa gradien.
enum WallpaperPreset: String, CaseIterable, Identifiable {
    case sunset, ocean, forest, lavender, midnight, peach, matcha, mono

    var id: String { rawValue }

    var title: String {
        switch self {
        case .sunset: return "Senja"
        case .ocean: return "Samudra"
        case .forest: return "Hutan"
        case .lavender: return "Lavender"
        case .midnight: return "Tengah Malam"
        case .peach: return "Persik"
        case .matcha: return "Matcha"
        case .mono: return "Monokrom"
        }
    }

    var colors: [Color] {
        switch self {
        case .sunset: return [Color(hex: "FF7E5F"), Color(hex: "FEB47B"), Color(hex: "6A3093")]
        case .ocean: return [Color(hex: "2193B0"), Color(hex: "6DD5ED"), Color(hex: "0F2027")]
        case .forest: return [Color(hex: "134E5E"), Color(hex: "71B280"), Color(hex: "0B2B26")]
        case .lavender: return [Color(hex: "B993D6"), Color(hex: "8CA6DB"), Color(hex: "3A1C71")]
        case .midnight: return [Color(hex: "0F0C29"), Color(hex: "302B63"), Color(hex: "24243E")]
        case .peach: return [Color(hex: "FFDDE1"), Color(hex: "EE9CA7"), Color(hex: "A1687A")]
        case .matcha: return [Color(hex: "DCE35B"), Color(hex: "45B649"), Color(hex: "1E3C2A")]
        case .mono: return [Color(hex: "3E3E3E"), Color(hex: "1C1C1E"), Color(hex: "000000")]
        }
    }

    var gradient: LinearGradient {
        LinearGradient(colors: colors, startPoint: .topLeading, endPoint: .bottomTrailing)
    }
}

/// Pilihan wallpaper yang disimpan di App Group (dibaca juga oleh widget).
enum WallpaperSetting {
    static let key = "wallpaper.choice"
    static let customValue = "custom"

    static var current: String {
        AppGroup.defaults.string(forKey: key) ?? WallpaperPreset.sunset.rawValue
    }

    static var preset: WallpaperPreset {
        WallpaperPreset(rawValue: current) ?? .sunset
    }

    static var isCustom: Bool { current == customValue }
}
