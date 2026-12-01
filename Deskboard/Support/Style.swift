import AppKit
import SwiftUI

/// Blur asli macOS yang mengambil warna dari wallpaper di belakang jendela.
struct VisualEffectBlur: NSViewRepresentable {
    var material: NSVisualEffectView.Material = .hudWindow
    var blending: NSVisualEffectView.BlendingMode = .behindWindow
    /// nil = ikut tampilan jendela; `.aqua` = terang, `.darkAqua` = gelap.
    var appearance: NSAppearance.Name? = nil

    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.state = .active
        updateNSView(view, context: context)
        return view
    }

    func updateNSView(_ view: NSVisualEffectView, context: Context) {
        view.material = material
        view.blendingMode = blending
        view.appearance = appearance.flatMap { NSAppearance(named: $0) }
    }
}

// MARK: - Tampilan widget desktop (bisa diatur per widget)

enum WidgetStyle: String, CaseIterable, Identifiable {
    case darkGlass, lightGlass, solid

    var id: String { rawValue }

    var title: String {
        switch self {
        case .darkGlass: return "Kaca gelap"
        case .lightGlass: return "Kaca terang"
        case .solid: return "Warna solid"
        }
    }
}

enum WidgetSize: Double, CaseIterable, Identifiable {
    case compact = 0.85, normal = 1.0, large = 1.2

    var id: Double { rawValue }

    var title: String {
        switch self {
        case .compact: return "Kecil"
        case .normal: return "Normal"
        case .large: return "Besar"
        }
    }
}

/// Pilihan warna aksen widget.
enum WidgetAccent {
    static let options: [(name: String, hex: String)] = [
        ("Merah", "FF6B6B"), ("Oranye", "FF9F43"), ("Kuning", "FECA57"), ("Hijau", "34C759"),
        ("Toska", "1DD1A1"), ("Biru", "54A0FF"), ("Ungu", "A55EEA"), ("Merah muda", "FF7EB6")
    ]
}

struct WidgetAppearance {
    var style: WidgetStyle = .darkGlass
    var accent: Color? = nil

    /// Warna aksen widget, atau warna bawaan fitur kalau pengguna belum memilih.
    func accent(or fallback: Color) -> Color { accent ?? fallback }
}

private struct WidgetAppearanceKey: EnvironmentKey {
    static let defaultValue = WidgetAppearance()
}

extension EnvironmentValues {
    var widgetAppearance: WidgetAppearance {
        get { self[WidgetAppearanceKey.self] }
        set { self[WidgetAppearanceKey.self] = newValue }
    }
}

extension DesktopWidget {
    var style: WidgetStyle {
        get { WidgetStyle(rawValue: styleRaw) ?? .darkGlass }
        set { styleRaw = newValue.rawValue }
    }

    var appearance: WidgetAppearance {
        WidgetAppearance(style: style, accent: accentHex.isEmpty ? nil : Color(hex: accentHex))
    }
}

/// Kartu widget di desktop — gayanya mengikuti `widgetAppearance`.
struct GlassCard: ViewModifier {
    var cornerRadius: CGFloat = 22
    var padding: CGFloat = 14
    @Environment(\.widgetAppearance) private var look

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        return content
            .padding(padding)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .environment(\.colorScheme, look.style == .lightGlass ? .light : .dark)
            .background {
                switch look.style {
                case .darkGlass:
                    VisualEffectBlur(material: .hudWindow, appearance: .darkAqua).clipShape(shape)
                case .lightGlass:
                    VisualEffectBlur(material: .popover, appearance: .aqua).clipShape(shape)
                case .solid:
                    shape.fill((look.accent ?? Color(hex: "2C2C2E")).gradient)
                }
            }
            .overlay(shape.strokeBorder(Color.white.opacity(look.style == .lightGlass ? 0.5 : 0.18), lineWidth: 1))
            .shadow(color: .black.opacity(0.18), radius: 10, y: 4)
    }
}

/// Kartu biasa di dalam jendela utama.
struct PanelCard: ViewModifier {
    func body(content: Content) -> some View {
        content
            .padding(16)
            .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(Color.primary.opacity(0.06), lineWidth: 1)
            )
    }
}

extension View {
    func glassCard(cornerRadius: CGFloat = 22, padding: CGFloat = 14) -> some View {
        modifier(GlassCard(cornerRadius: cornerRadius, padding: padding))
    }

    func panelCard() -> some View {
        modifier(PanelCard())
    }
}

struct WidgetHeader: View {
    let title: String
    let symbol: String
    var tint: Color = .primary

    var body: some View {
        Label(title, systemImage: symbol)
            .font(.caption.weight(.semibold))
            .foregroundStyle(tint)
            .lineLimit(1)
    }
}

enum Haptics {
    /// Umpan balik trackpad Force Touch (diabaikan kalau tidak didukung).
    static func tap() {
        NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
    }

    static func success() {
        NSHapticFeedbackManager.defaultPerformer.perform(.levelChange, performanceTime: .now)
    }
}

struct EmptyStateView: View {
    let symbol: String
    let title: String
    let message: String

    var body: some View {
        ContentUnavailableView {
            Label(title, systemImage: symbol)
        } description: {
            Text(message)
        }
    }
}
