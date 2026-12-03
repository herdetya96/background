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
    /// Resize langsung: widget yang sedang diubah ukurannya + skala sementaranya.
    @State private var resizingID: UUID?
    @State private var liveScale: CGFloat = 1

    static let minScale: CGFloat = 0.5
    static let maxScale: CGFloat = 2.0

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
                let labeled = widgets.compactMap { widget in frames[widget.id].map { (widget.kind.rawValue, $0) } }
                Task { @MainActor in DesktopLayerController.shared.updateHitRects(rects, labeled: labeled) }
            }
        }
        .onAppear(perform: seedIfNeeded)
    }

    // MARK: Card

    @ViewBuilder
    private func card(for widget: DesktopWidget, canvas: CGSize) -> some View {
        let base = Self.cardSize(for: widget.kind)
        let scale = resizingID == widget.id ? liveScale : CGFloat(widget.scale)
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
            // Area klik kartu. Dipasang SEBELUM overlay supaya pegangan resize & tombol hapus
            // (yang menonjol di luar sudut) tetap bisa diklik.
            .contentShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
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
            .overlay(alignment: .bottomTrailing) {
                if editing {
                    ResizeHandle()
                        .offset(x: 6, y: 6)
                        .gesture(resizeGesture(for: widget, base: base, canvas: canvas))
                        .help("Seret untuk mengubah ukuran")
                        .transition(.scale.combined(with: .opacity))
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
            // PENTING: `.none` mematikan SEMUA gesture di dalam widget (termasuk tombol).
            // `.subviews` hanya mematikan gesture seret ini, tombol/teks di dalam tetap aktif.
            .gesture(dragGesture(for: widget, size: size, canvas: canvas), including: editing ? GestureMask.all : GestureMask.subviews)
            .contextMenu { contextMenu(for: widget, editing: editing) }
            .scaleEffect(isDragging ? 1.04 : 1)
            .shadow(color: .black.opacity(isDragging ? 0.35 : 0), radius: 24, y: 12)
            .position(position(for: widget, size: size, canvas: canvas))
            .zIndex(isDragging ? 50 : Double(widget.order) / 100)
            .animation(.spring(duration: 0.3), value: editing)
    }

    @ViewBuilder
    private func contextMenu(for widget: DesktopWidget, editing: Bool) -> some View {
        Button(Self.openTitle(for: widget.kind)) { openDeskboard(widget.kind.module) }
        Button(editing ? "Selesai mengatur" : "Atur tata letak") { appState.isEditingDesktop.toggle() }
        Divider()
        if widget.kind == .pomodoro {
            let engine = PomodoroEngine.shared
            Section("Pomodoro") {
                ForEach(PomodoroPhase.allCases) { phase in
                    Button("\(phase.emoji) \(phase.title)") { engine.select(phase) }
                }
                Button("Ulang timer") { engine.reset() }
                Button("Lewati fase") { engine.skip() }
            }
            Divider()
        }
        Menu("Tampilan") {
            if !widget.kind.hasCustomDesign {
                Picker("Gaya", selection: Binding(get: { widget.style }, set: { widget.style = $0 })) {
                    ForEach(WidgetStyle.allCases) { Text($0.title).tag($0) }
                }
            }
            Picker("Ukuran", selection: Binding(
                get: { WidgetSize(rawValue: widget.scale) ?? .normal },
                set: { widget.scale = $0.rawValue }
            )) {
                ForEach(WidgetSize.allCases) { Text($0.title).tag($0) }
            }
            if !widget.kind.hasCustomDesign {
                Menu("Warna aksen") {
                    Button("Bawaan") { widget.accentHex = "" }
                    Divider()
                    ForEach(WidgetAccent.options, id: \.hex) { option in
                        Button(option.name) { widget.accentHex = option.hex }
                    }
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

    /// Label menu untuk membuka halaman lengkap fitur di jendela utama.
    private static func openTitle(for kind: DesktopWidgetKind) -> String {
        switch kind {
        case .pomodoro, .focus: return "Statistik & pengaturan Pomodoro…"
        case .todo: return "Semua tugas…"
        case .photo: return "Buka Galeri…"
        case .agenda: return "Buka Kalender…"
        case .diary: return "Buka Diary…"
        case .sticky: return "Semua sticky notes…"
        case .clock: return "Pengaturan desktop…"
        }
    }

    /// Seret pegangan ↘ untuk mengubah skala widget (proporsi desain tetap terjaga).
    private func resizeGesture(for widget: DesktopWidget, base: CGSize, canvas: CGSize) -> some Gesture {
        DragGesture(minimumDistance: 1, coordinateSpace: .global)
            .onChanged { value in
                let start = CGFloat(widget.scale)
                if resizingID != widget.id {
                    resizingID = widget.id
                    liveScale = start
                }
                // Pakai perubahan diagonal rata-rata supaya terasa natural ke segala arah.
                let grow = (value.translation.width + value.translation.height) / 2
                let reference = (base.width + base.height) / 2
                liveScale = min(max(start + grow / reference, Self.minScale), Self.maxScale)
            }
            .onEnded { _ in
                let old = CGFloat(widget.scale)
                let new = liveScale
                // Geser titik tengah supaya pojok kiri-atas tidak berpindah.
                let dx = base.width * (new - old) / 2
                let dy = base.height * (new - old) / 2
                if canvas.width > 0, canvas.height > 0 {
                    widget.centerX += Double(dx / canvas.width)
                    widget.centerY += Double(dy / canvas.height)
                }
                widget.scale = Double((new * 100).rounded() / 100)
                resizingID = nil
                Haptics.tap()
            }
    }

    /// Ukuran dasar tiap jenis widget (sebelum dikali skala pilihan pengguna).
    static func cardSize(for kind: DesktopWidgetKind) -> CGSize {
        let wide = smallSide * 2 + spacing
        switch kind {
        // Desain Figma (termasuk ruang bayangan & stiker).
        case .pomodoro: return EmeraldDesign.pomodoroSize
        case .todo: return EmeraldDesign.taskboardSize
        case .photo: return EmeraldDesign.photodumpSize
        case .agenda: return EmeraldDesign.calendarSize
        case .clock, .diary: return CGSize(width: wide, height: smallSide)
        case .focus, .sticky: return CGSize(width: smallSide, height: smallSide)
        }
    }

    private func position(for widget: DesktopWidget, size: CGSize, canvas: CGSize) -> CGPoint {
        var point = CGPoint(x: widget.centerX * canvas.width, y: widget.centerY * canvas.height)
        if resizingID == widget.id {
            // Saat resize, pojok kiri-atas tetap di tempat.
            let base = Self.cardSize(for: widget.kind)
            let old = CGFloat(widget.scale)
            point.x += (size.width - base.width * old) / 2
            point.y += (size.height - base.height * old) / 2
        }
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

    /// Tata letak awal mengikuti desain Figma (frame 1200×800): pomodoro kanan-atas,
    /// taskboard di bawahnya, photodump kiri-bawah. Posisi = titik tengah relatif.
    private func defaultLayout(canvas: CGSize) -> [(DesktopWidgetKind, Double, Double)] {
        func center(_ x: CGFloat, _ y: CGFloat, _ size: CGSize) -> (Double, Double) {
            (Double((x + size.width / 2) / 1200), Double((y + size.height / 2) / 800))
        }
        let pomodoro = center(861, 30, EmeraldDesign.pomodoroSize)
        let taskboard = center(880, 320, EmeraldDesign.taskboardSize)
        let photodump = center(15, 460, EmeraldDesign.photodumpSize)
        let calendar = center(-3, 25, EmeraldDesign.calendarSize)
        return [
            (.agenda, calendar.0, calendar.1),
            (.pomodoro, pomodoro.0, pomodoro.1),
            (.todo, taskboard.0, taskboard.1),
            (.photo, photodump.0, photodump.1)
        ]
    }

    /// Versi tata letak bawaan. Naikkan untuk menerapkan tata letak baru sekali ke pengguna lama.
    private static let layoutVersion = 3

    private func seedIfNeeded() {
        let key = "desktop.layoutVersion"
        guard AppGroup.defaults.integer(forKey: key) < Self.layoutVersion else { return }
        AppGroup.defaults.set(Self.layoutVersion, forKey: key)
        // Tata letak desain Figma menggantikan tata letak lama.
        widgets.forEach { modelContext.delete($0) }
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

/// Pegangan resize di pojok kanan-bawah (mode atur).
private struct ResizeHandle: View {
    var body: some View {
        Image(systemName: "arrow.up.left.and.arrow.down.right")
            .font(.system(size: 10, weight: .bold))
            .foregroundStyle(.black.opacity(0.75))
            .frame(width: 22, height: 22)
            .background(Color.white, in: Circle())
            .shadow(color: .black.opacity(0.3), radius: 3, y: 1)
            .contentShape(Circle().inset(by: -6))
    }
}
