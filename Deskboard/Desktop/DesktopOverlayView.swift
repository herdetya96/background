import SwiftData
import SwiftUI

/// Isi jendela lapisan desktop: widget-widget yang bisa digeser bebas di atas wallpaper.
struct DesktopOverlayView: View {
    @EnvironmentObject private var appState: AppState
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \DesktopWidget.order) private var widgets: [DesktopWidget]

    @State private var draggingID: UUID?
    @State private var dragOffset: CGSize = .zero
    @State private var showAddMenu = false

    static let canvasSpace = "desktopCanvas"
    static let smallSide: CGFloat = 180
    static let spacing: CGFloat = 16

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .top) {
                if appState.isEditingDesktop {
                    // Lapisan tipis supaya terlihat sedang mode atur.
                    Color.black.opacity(0.12)
                        .allowsHitTesting(false)
                    editBar
                        .padding(.top, 12)
                        .zIndex(100)
                }

                ForEach(widgets) { widget in
                    card(for: widget, canvas: geo.size)
                }
            }
            .frame(width: geo.size.width, height: geo.size.height)
            .coordinateSpace(name: Self.canvasSpace)
            .onPreferenceChange(WidgetFramesKey.self) { frames in
                let rects = Array(frames.values)
                Task { @MainActor in DesktopLayerController.shared.updateHitRects(rects) }
            }
        }
        .onAppear(perform: seedIfNeeded)
    }

    // MARK: Card

    @ViewBuilder
    private func card(for widget: DesktopWidget, canvas: CGSize) -> some View {
        let base = Self.cardSize(for: widget.kind)
        let scale = CGFloat(widget.scale)
        let size = CGSize(width: base.width * scale, height: base.height * scale)
        let isDragging = draggingID == widget.id
        let editing = appState.isEditingDesktop

        DesktopWidgetCard(kind: widget.kind)
            .environment(\.widgetAppearance, widget.appearance)
            .frame(width: base.width, height: base.height)
            // Saat mode atur, isi widget dikunci supaya seluruh kartu bisa diseret.
            .allowsHitTesting(!editing)
            .scaleEffect(scale)
            .frame(width: size.width, height: size.height)
            // Laporkan posisi kartu ke controller: hanya area ini yang menangkap klik,
            // sisanya diteruskan ke desktop (ikon & file tetap bisa diklik/digeser).
            .background {
                GeometryReader { proxy in
                    Color.clear.preference(
                        key: WidgetFramesKey.self,
                        value: [widget.id: proxy.frame(in: .named(Self.canvasSpace))]
                    )
                }
            }
            .overlay(alignment: .topLeading) {
                if editing {
                    Button {
                        withAnimation(.spring) { modelContext.delete(widget) }
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.title2)
                            .symbolRenderingMode(.palette)
                            .foregroundStyle(.white, .black.opacity(0.7))
                    }
                    .buttonStyle(.plain)
                    .offset(x: -8, y: -8)
                    .transition(.scale.combined(with: .opacity))
                }
            }
            .overlay {
                if editing {
                    RoundedRectangle(cornerRadius: 22, style: .continuous)
                        .strokeBorder(Color.white.opacity(0.7), style: StrokeStyle(lineWidth: 2, dash: [6, 5]))
                        .allowsHitTesting(false)
                }
            }
            .contentShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
            .gesture(dragGesture(for: widget, size: size, canvas: canvas), including: editing ? GestureMask.all : GestureMask.none)
            .contextMenu { contextMenu(for: widget, editing: editing) }
            .scaleEffect(isDragging ? 1.04 : 1)
            .shadow(color: .black.opacity(isDragging ? 0.35 : 0), radius: 24, y: 12)
            .position(position(for: widget, size: size, canvas: canvas))
            .zIndex(isDragging ? 50 : Double(widget.order) / 100)
            .animation(.spring(duration: 0.3), value: editing)
    }

    @ViewBuilder
    private func contextMenu(for widget: DesktopWidget, editing: Bool) -> some View {
        Button("Buka \(widget.kind.module.title)") { openDeskboard(widget.kind.module) }
        Button(editing ? "Selesai mengatur" : "Atur tata letak") { appState.isEditingDesktop.toggle() }
        Divider()
        Menu("Tampilan") {
            Picker("Gaya", selection: Binding(get: { widget.style }, set: { widget.style = $0 })) {
                ForEach(WidgetStyle.allCases) { Text($0.title).tag($0) }
            }
            Picker("Ukuran", selection: Binding(
                get: { WidgetSize(rawValue: widget.scale) ?? .normal },
                set: { widget.scale = $0.rawValue }
            )) {
                ForEach(WidgetSize.allCases) { Text($0.title).tag($0) }
            }
            Menu("Warna aksen") {
                Button("Bawaan") { widget.accentHex = "" }
                Divider()
                ForEach(WidgetAccent.options, id: \.hex) { option in
                    Button(option.name) { widget.accentHex = option.hex }
                }
            }
        }
        Divider()
        Button("Hapus widget", role: .destructive) { modelContext.delete(widget) }
    }

    private var editBar: some View {
        HStack(spacing: 10) {
            Image(systemName: "hand.draw")
            Text("Geser widget ke posisi yang kamu suka")
                .font(.callout.weight(.medium))
            Divider().frame(height: 18)
            Menu {
                ForEach(DesktopWidgetKind.allCases) { kind in
                    Button {
                        addWidget(kind)
                    } label: {
                        Label(kind.title, systemImage: kind.symbol)
                    }
                }
            } label: {
                Label("Tambah widget", systemImage: "plus")
            }
            .menuStyle(.borderlessButton)
            .fixedSize()
            Button("Reset", action: resetLayout)
            Button("Selesai") { appState.isEditingDesktop = false }
                .keyboardShortcut(.defaultAction)
                .buttonStyle(.borderedProminent)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background {
            VisualEffectBlur(material: .popover).clipShape(Capsule())
        }
        .overlay(Capsule().strokeBorder(Color.white.opacity(0.2)))
        .shadow(radius: 10)
    }

    // MARK: Layout

    /// Ukuran dasar tiap jenis widget (sebelum dikali skala pilihan pengguna).
    static func cardSize(for kind: DesktopWidgetKind) -> CGSize {
        let wide = smallSide * 2 + spacing
        switch kind {
        case .todo: return CGSize(width: wide, height: wide)          // besar: daftar + input
        case .clock, .agenda, .diary: return CGSize(width: wide, height: smallSide)
        case .pomodoro, .focus, .sticky, .photo: return CGSize(width: smallSide, height: smallSide)
        }
    }

    private func position(for widget: DesktopWidget, size: CGSize, canvas: CGSize) -> CGPoint {
        var point = CGPoint(x: widget.centerX * canvas.width, y: widget.centerY * canvas.height)
        if draggingID == widget.id {
            point.x += dragOffset.width
            point.y += dragOffset.height
        }
        return clamp(point, size: size, canvas: canvas)
    }

    private func clamp(_ point: CGPoint, size: CGSize, canvas: CGSize) -> CGPoint {
        let halfW = size.width / 2, halfH = size.height / 2
        return CGPoint(
            x: min(max(point.x, halfW), max(halfW, canvas.width - halfW)),
            y: min(max(point.y, halfH), max(halfH, canvas.height - halfH))
        )
    }

    private func dragGesture(for widget: DesktopWidget, size: CGSize, canvas: CGSize) -> some Gesture {
        DragGesture(minimumDistance: 2, coordinateSpace: .global)
            .onChanged { value in
                if draggingID != widget.id { draggingID = widget.id }
                dragOffset = value.translation
            }
            .onEnded { value in
                var point = clamp(
                    CGPoint(
                        x: widget.centerX * canvas.width + value.translation.width,
                        y: widget.centerY * canvas.height + value.translation.height
                    ),
                    size: size, canvas: canvas
                )
                // Snap ke grid 10pt supaya rapi.
                point.x = (point.x / 10).rounded() * 10
                point.y = (point.y / 10).rounded() * 10
                point = clamp(point, size: size, canvas: canvas)
                Haptics.tap()
                withAnimation(.spring(duration: 0.25)) {
                    widget.centerX = canvas.width > 0 ? point.x / canvas.width : 0.5
                    widget.centerY = canvas.height > 0 ? point.y / canvas.height : 0.5
                    widget.order = (widgets.map(\.order).max() ?? 0) + 1
                    draggingID = nil
                    dragOffset = .zero
                }
            }
    }

    /// Tata letak awal: kolom widget di sisi kanan layar (posisi dalam piksel dari kanan-atas,
    /// dikonversi ke nilai relatif saat pertama kali dibuat).
    private func defaultLayout(canvas: CGSize) -> [(DesktopWidgetKind, Double, Double)] {
        let s = Self.smallSide, gap = Self.spacing, margin: CGFloat = 32
        let wideW = s * 2 + gap
        let rightEdge = canvas.width - margin
        let wideX = rightEdge - wideW / 2
        var y = margin + s / 2
        // Kolom kanan: jam, agenda, tugas (besar).
        var items: [(DesktopWidgetKind, CGFloat, CGFloat)] = []
        items.append((.clock, wideX, y)); y += s + gap
        items.append((.agenda, wideX, y)); y += s + gap
        items.append((.todo, wideX, y + s / 2 + gap / 2))
        // Kolom kedua: pomodoro + fokus, lalu sticky note + diary.
        let colX = rightEdge - wideW - gap - wideW
        var y2 = margin + s / 2
        items.append((.pomodoro, colX + s / 2, y2))
        items.append((.focus, colX + s + gap + s / 2, y2)); y2 += s + gap
        items.append((.sticky, colX + s / 2, y2))
        let w = max(canvas.width, 1), h = max(canvas.height, 1)
        return items.map { ($0.0, Double($0.1 / w), Double($0.2 / h)) }
    }

    private func seedIfNeeded() {
        let flag = "desktop.seeded"
        guard !AppGroup.defaults.bool(forKey: flag) else { return }
        AppGroup.defaults.set(true, forKey: flag)
        guard widgets.isEmpty else { return }
        insertDefaults()
    }

    private func insertDefaults() {
        let canvas = NSScreen.main?.visibleFrame.size ?? CGSize(width: 1440, height: 900)
        for (index, item) in defaultLayout(canvas: canvas).enumerated() {
            modelContext.insert(DesktopWidget(kind: item.0, centerX: item.1, centerY: item.2, order: index))
        }
    }

    private func resetLayout() {
        withAnimation(.spring) {
            widgets.forEach { modelContext.delete($0) }
            insertDefaults()
        }
    }

    private func addWidget(_ kind: DesktopWidgetKind) {
        let order = (widgets.map(\.order).max() ?? 0) + 1
        withAnimation(.spring) {
            modelContext.insert(DesktopWidget(kind: kind, centerX: 0.5, centerY: 0.4, order: order))
        }
    }

}

/// Kumpulan frame kartu widget (koordinat kanvas, origin kiri-atas).
struct WidgetFramesKey: PreferenceKey {
    static var defaultValue: [UUID: CGRect] = [:]

    static func reduce(value: inout [UUID: CGRect], nextValue: () -> [UUID: CGRect]) {
        value.merge(nextValue(), uniquingKeysWith: { $1 })
    }
}
