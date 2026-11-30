import SwiftData
import SwiftUI

struct DesktopView: View {
    @EnvironmentObject private var router: AppRouter
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \DesktopWidget.order) private var widgets: [DesktopWidget]

    @State private var isEditing = false
    @State private var showAddWidget = false
    @State private var showExport = false

    var body: some View {
        ZStack {
            WallpaperBackground()

            VStack(spacing: 0) {
                topBar
                ClockHeader()
                    .padding(.top, 4)
                DesktopCanvas(widgets: widgets, isEditing: isEditing) { kind in
                    router.open(kind.module)
                } onDelete: { widget in
                    withAnimation(.spring) { modelContext.delete(widget) }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
                DockView { module in router.open(module) }
                    .padding(.horizontal, 12)
                    .padding(.bottom, 6)
            }
        }
        .toolbar(.hidden, for: .navigationBar)
        .sheet(isPresented: $showAddWidget) {
            AddWidgetSheet(existing: widgets.map(\.kind)) { kind in
                addWidget(kind)
            }
            .presentationDetents([.medium, .large])
        }
        .sheet(isPresented: $showExport) {
            WallpaperExportView()
        }
        .onAppear(perform: seedIfNeeded)
    }

    private var topBar: some View {
        HStack(spacing: 10) {
            if isEditing {
                Button {
                    showAddWidget = true
                } label: {
                    Image(systemName: "plus")
                        .font(.headline)
                        .frame(width: 40, height: 40)
                        .background(.ultraThinMaterial, in: Circle())
                }
                Button("Reset tata letak") { resetLayout() }
                    .font(.subheadline.weight(.medium))
                    .padding(.horizontal, 14)
                    .frame(height: 40)
                    .background(.ultraThinMaterial, in: Capsule())
            }
            Spacer()
            if !isEditing {
                Menu {
                    Button { showExport = true } label: {
                        Label("Buat wallpaper iPhone", systemImage: "iphone.gen3")
                    }
                    Button { router.open(.settings) } label: {
                        Label("Pengaturan", systemImage: "gearshape")
                    }
                } label: {
                    Image(systemName: "ellipsis")
                        .font(.headline)
                        .frame(width: 40, height: 40)
                        .background(.ultraThinMaterial, in: Circle())
                }
            }
            Button {
                withAnimation(.spring(duration: 0.35)) { isEditing.toggle() }
                Haptics.tap()
            } label: {
                Text(isEditing ? "Selesai" : "Atur")
                    .font(.subheadline.weight(.semibold))
                    .padding(.horizontal, 16)
                    .frame(height: 40)
                    .background(.ultraThinMaterial, in: Capsule())
            }
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 16)
        .padding(.top, 4)
        .frame(height: 48)
    }

    // MARK: Layout

    private static let defaultLayout: [(DesktopWidgetKind, Double, Double)] = [
        (.agenda, 0.5, 0.14),
        (.pomodoro, 0.25, 0.44),
        (.focus, 0.75, 0.44),
        (.todo, 0.5, 0.76)
    ]

    private func seedIfNeeded() {
        let flag = "desktop.seeded"
        guard !AppGroup.defaults.bool(forKey: flag) else { return }
        AppGroup.defaults.set(true, forKey: flag)
        guard widgets.isEmpty else { return }
        for (index, item) in Self.defaultLayout.enumerated() {
            modelContext.insert(DesktopWidget(kind: item.0, centerX: item.1, centerY: item.2, order: index))
        }
    }

    private func resetLayout() {
        withAnimation(.spring) {
            widgets.forEach { modelContext.delete($0) }
            for (index, item) in Self.defaultLayout.enumerated() {
                modelContext.insert(DesktopWidget(kind: item.0, centerX: item.1, centerY: item.2, order: index))
            }
        }
    }

    private func addWidget(_ kind: DesktopWidgetKind) {
        let order = (widgets.map(\.order).max() ?? 0) + 1
        withAnimation(.spring) {
            modelContext.insert(DesktopWidget(kind: kind, centerX: 0.5, centerY: 0.5, order: order))
        }
    }
}

// MARK: - Clock

struct ClockHeader: View {
    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            VStack(spacing: 2) {
                Text(Fmt.date(context.date, "EEEE, d MMMM"))
                    .font(.headline)
                    .opacity(0.9)
                Text(Fmt.time(context.date))
                    .font(.system(size: 76, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .contentTransition(.numericText())
                Text(Fmt.greeting(for: context.date))
                    .font(.subheadline)
                    .opacity(0.8)
            }
            .foregroundStyle(.white)
            .shadow(color: .black.opacity(0.25), radius: 8, y: 2)
        }
    }
}

// MARK: - Canvas

/// Area bebas tempat widget bisa digeser-geser seperti ikon di desktop.
struct DesktopCanvas: View {
    let widgets: [DesktopWidget]
    let isEditing: Bool
    let onOpen: (DesktopWidgetKind) -> Void
    let onDelete: (DesktopWidget) -> Void

    @State private var draggingID: UUID?
    @State private var dragOffset: CGSize = .zero

    private let spacing: CGFloat = 14

    var body: some View {
        GeometryReader { geo in
            ZStack {
                ForEach(widgets) { widget in
                    let size = cardSize(for: widget.kind, in: geo.size)
                    let isDragging = draggingID == widget.id
                    DesktopWidgetCard(kind: widget.kind)
                        .frame(width: size.width, height: size.height)
                        .overlay(alignment: .topLeading) {
                            if isEditing {
                                Button {
                                    onDelete(widget)
                                } label: {
                                    Image(systemName: "minus.circle.fill")
                                        .font(.title2)
                                        .symbolRenderingMode(.palette)
                                        .foregroundStyle(.white, .red)
                                }
                                .offset(x: -8, y: -8)
                                .transition(.scale.combined(with: .opacity))
                            }
                        }
                        .contentShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
                        .onTapGesture {
                            if !isEditing { onOpen(widget.kind) }
                        }
                        .gesture(dragGesture(for: widget, size: size, canvas: geo.size), including: isEditing ? GestureMask.all : GestureMask.none)
                        .scaleEffect(isDragging ? 1.05 : (isEditing ? 0.97 : 1))
                        .rotationEffect(.degrees(isEditing && !isDragging ? wiggle(for: widget) : 0))
                        .shadow(color: .black.opacity(isDragging ? 0.3 : 0), radius: 20, y: 10)
                        .animation(.spring(duration: 0.3), value: isEditing)
                        .position(position(for: widget, size: size, in: geo.size))
                        .zIndex(isDragging ? 10 : Double(widget.order) / 100)
                }
            }
            .frame(width: geo.size.width, height: geo.size.height)
        }
    }

    private func cardSize(for kind: DesktopWidgetKind, in canvas: CGSize) -> CGSize {
        let small = min((canvas.width - spacing) / 2, 190)
        if kind.isWide {
            return CGSize(width: canvas.width, height: small)
        }
        return CGSize(width: small, height: small)
    }

    private func position(for widget: DesktopWidget, size: CGSize, in canvas: CGSize) -> CGPoint {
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
        // Koordinat global: kartu ikut bergerak saat digeser, jadi ruang lokal tidak stabil.
        DragGesture(minimumDistance: 2, coordinateSpace: .global)
            .onChanged { value in
                if draggingID != widget.id {
                    draggingID = widget.id
                    Haptics.tap()
                }
                dragOffset = value.translation
            }
            .onEnded { value in
                var point = CGPoint(
                    x: widget.centerX * canvas.width + value.translation.width,
                    y: widget.centerY * canvas.height + value.translation.height
                )
                point = clamp(point, size: size, canvas: canvas)
                // Snap ke grid 8pt supaya rapi.
                point.x = (point.x / 8).rounded() * 8
                point.y = (point.y / 8).rounded() * 8
                point = clamp(point, size: size, canvas: canvas)
                withAnimation(.spring(duration: 0.25)) {
                    widget.centerX = canvas.width > 0 ? point.x / canvas.width : 0.5
                    widget.centerY = canvas.height > 0 ? point.y / canvas.height : 0.5
                    widget.order = (widgets.map(\.order).max() ?? 0) + 1
                    draggingID = nil
                    dragOffset = .zero
                }
            }
    }

    private func wiggle(for widget: DesktopWidget) -> Double {
        widget.id.hashValue.isMultiple(of: 2) ? 0.8 : -0.8
    }
}

// MARK: - Dock

struct DockView: View {
    let onOpen: (AppModule) -> Void

    var body: some View {
        HStack(spacing: 0) {
            ForEach(AppModule.dock) { module in
                Button {
                    Haptics.tap()
                    onOpen(module)
                } label: {
                    VStack(spacing: 4) {
                        Image(systemName: module.symbol)
                            .font(.system(size: 20, weight: .semibold))
                            .foregroundStyle(.white)
                            .frame(width: 46, height: 46)
                            .background(
                                LinearGradient(
                                    colors: [module.tint, module.tint.opacity(0.75)],
                                    startPoint: .top, endPoint: .bottom
                                ),
                                in: RoundedRectangle(cornerRadius: 13, style: .continuous)
                            )
                        Text(module.title)
                            .font(.system(size: 10, weight: .medium))
                            .foregroundStyle(.white.opacity(0.9))
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                    }
                    .frame(maxWidth: .infinity)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(module.title)
            }
        }
        .padding(.vertical, 10)
        .padding(.horizontal, 6)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 30, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 30, style: .continuous)
                .strokeBorder(.white.opacity(0.25), lineWidth: 1)
        )
    }
}

// MARK: - Add widget

struct AddWidgetSheet: View {
    let existing: [DesktopWidgetKind]
    let onAdd: (DesktopWidgetKind) -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List(DesktopWidgetKind.allCases) { kind in
                Button {
                    onAdd(kind)
                    dismiss()
                } label: {
                    HStack(spacing: 14) {
                        Image(systemName: kind.symbol)
                            .font(.title3)
                            .foregroundStyle(kind.module.tint)
                            .frame(width: 36)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(kind.title).font(.body.weight(.medium))
                            Text(kind.isWide ? "Ukuran lebar" : "Ukuran kecil")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        if existing.contains(kind) {
                            Text("Sudah ada").font(.caption).foregroundStyle(.secondary)
                        }
                        Image(systemName: "plus.circle.fill").foregroundStyle(.tint)
                    }
                }
                .foregroundStyle(.primary)
            }
            .navigationTitle("Tambah Widget")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Tutup") { dismiss() }
                }
            }
        }
    }
}
