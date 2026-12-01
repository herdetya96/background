import AppKit
import SwiftData
import SwiftUI

// Widget desktop sesuai desain Figma "shother-2" (frame "Emerald grid background"):
// pomodoro (dial), taskboard, dan photodump. Ukuran & posisi elemen mengikuti desain
// (satuan point, origin kiri-atas tiap widget). Font Inter di desain diganti font sistem (SF Pro).

enum EmeraldDesign {
    /// Ukuran bingkai tiap widget, termasuk ruang untuk bayangan & stiker label.
    static let pomodoroSize = CGSize(width: 323, height: 333)
    static let taskboardSize = CGSize(width: 290, height: 432)
    static let photodumpSize = CGSize(width: 320, height: 330)

    /// Bayangan "3D" yang dipakai dial & bingkai foto (CSS: -10px 14px 30px rgba(0,0,0,.25)).
    static let dropShadow = (color: Color.black.opacity(0.25), radius: CGFloat(15), x: CGFloat(-10), y: CGFloat(14))
}

extension DesktopWidgetKind {
    /// Widget yang tampilannya mengikuti desain Figma (gaya/warna aksen tidak berlaku).
    var hasCustomDesign: Bool {
        switch self {
        case .pomodoro, .todo, .photo: return true
        default: return false
        }
    }
}

private extension View {
    /// Tempatkan view di posisi absolut (x, y) dengan ukuran tetap, seperti di Figma.
    func place(_ x: CGFloat, _ y: CGFloat, _ width: CGFloat, _ height: CGFloat) -> some View {
        frame(width: width, height: height).offset(x: x, y: y)
    }

    func emeraldDropShadow() -> some View {
        let s = EmeraldDesign.dropShadow
        return shadow(color: s.color, radius: s.radius, x: s.x, y: s.y)
    }
}

// MARK: - Stiker label ("pomodoro", "taskboard", "photodump")

/// Teks tebal bergradien dengan siluet putih seperti stiker, dimiringkan.
struct StickerLabel: View {
    let text: String
    let colors: [Color]
    let angle: Double

    var body: some View {
        let label = Text(text)
            .font(.system(size: 24.5, weight: .bold))
            .tracking(-0.98)
        ZStack {
            // Siluet putih: salinan teks putih yang digeser melingkar.
            ForEach(0..<16, id: \.self) { index in
                let radians = Double(index) / 16 * 2 * .pi
                label
                    .foregroundStyle(Color.white)
                    .offset(x: cos(radians) * 3.5, y: sin(radians) * 3.5)
            }
            label.foregroundStyle(LinearGradient(colors: colors, startPoint: .leading, endPoint: .trailing))
        }
        .fixedSize()
        .compositingGroup()
        .shadow(color: .black.opacity(0.18), radius: 2, y: 1)
        .rotationEffect(.degrees(angle))
        .allowsHitTesting(false)
    }
}

// MARK: - Pomodoro dial

struct PomodoroDialWidget: View {
    @EnvironmentObject private var pomodoro: PomodoroEngine

    static let durations = [5, 10, 15, 20, 25, 30, 45, 60]

    private var selectedMinutes: Int { Int((pomodoro.state.phaseDuration / 60).rounded()) }

    var body: some View {
        ZStack(alignment: .topLeading) {
            // Piringan bawah (memberi kesan tebal) — Ellipse 3.
            Circle()
                .fill(LinearGradient(
                    stops: [
                        .init(color: Color(hex: "D9D9D9"), location: 0),
                        .init(color: Color(hex: "D9D9D9"), location: 0.5),
                        .init(color: Color(hex: "B0B0B0"), location: 1)
                    ],
                    startPoint: .top, endPoint: .bottom
                ))
                .emeraldDropShadow()
                .place(40, 26, 263, 263)

            // Piringan atas — Ellipse 4.
            Circle()
                .fill(Color(hex: "D9D9D9"))
                .emeraldDropShadow()
                .place(40, 16, 263, 263)

            // Muka gelap — Ellipse 5.
            Circle()
                .fill(LinearGradient(
                    stops: [
                        .init(color: Color(hex: "353535"), location: 0),
                        .init(color: Color(hex: "222222"), location: 0.5),
                        .init(color: Color(hex: "080808"), location: 1)
                    ],
                    startPoint: .top, endPoint: .bottom
                ))
                .place(48, 24, 247, 247)

            ring.place(56, 32, 232, 232)

            durationStrip

            Text(Fmt.duration(pomodoro.remaining))
                .font(.system(size: 55.4, weight: .bold))
                .monospacedDigit()
                .foregroundStyle(.white)
                .contentTransition(.numericText(countsDown: true))
                .frame(width: 247, height: 67)
                .offset(x: 48, y: 114)
                .help(pomodoro.phase.title)

            PlayPauseButton(isRunning: pomodoro.isRunning) { pomodoro.toggle() }
                .place(138, 193, 66, 39)

            StickerLabel(text: "pomodoro", colors: [Color(hex: "015626"), Color(hex: "0B900E")], angle: 12.73)
                .frame(width: 121, height: 55)
                .offset(x: 176, y: 12)
        }
        .frame(width: EmeraldDesign.pomodoroSize.width, height: EmeraldDesign.pomodoroSize.height, alignment: .topLeading)
    }

    /// Cincin oranye — Ellipse 6. Bagian yang menyala = sisa waktu fase ini.
    private var ring: some View {
        let gradient = LinearGradient(
            stops: [
                .init(color: Color(hex: "333333"), location: 0),
                .init(color: Color(hex: "8A3A12"), location: 0.22),
                .init(color: Color(hex: "D44A0A"), location: 0.45),
                .init(color: Color(hex: "D1480A"), location: 1)
            ],
            startPoint: .top, endPoint: .bottom
        )
        return ZStack {
            Circle().inset(by: 2.5).stroke(Color(hex: "333333").opacity(0.55), lineWidth: 5)
            Circle()
                .inset(by: 2.5)
                .trim(from: 0, to: max(0.0001, 1 - pomodoro.progress))
                .rotation(.degrees(-90))
                .stroke(gradient, style: StrokeStyle(lineWidth: 5, lineCap: .round))
                .animation(.linear(duration: 1), value: pomodoro.progress)
        }
    }

    /// Strip pilihan durasi (menit) dengan panah kiri/kanan — Frame 7.
    private var durationStrip: some View {
        ScrollViewReader { proxy in
            ZStack(alignment: .topLeading) {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 1) {
                        ForEach(Self.durations, id: \.self) { minutes in
                            Button { setDuration(minutes) } label: {
                                Text("\(minutes)")
                                    .font(.system(size: 20, weight: .bold))
                                    .foregroundStyle(.white)
                                    .lineLimit(1)
                                    .frame(width: 37, height: 23)
                                    .background(Color(hex: "5C5C5C"), in: Capsule())
                                    .overlay(Capsule().strokeBorder(Color.white, lineWidth: selectedMinutes == minutes ? 1 : 0))
                            }
                            .buttonStyle(.plain)
                            .id(minutes)
                            .help("\(minutes) menit")
                        }
                    }
                    .padding(.horizontal, 2)
                    .padding(.vertical, 1)
                }
                .frame(width: 132, height: 25)
                .background(
                    LinearGradient(colors: [Color(hex: "3F3F3F"), Color(hex: "363636")], startPoint: .top, endPoint: .bottom)
                )
                .clipShape(Capsule())
                .offset(x: 106, y: 79)

                ArrowButton(pointsLeft: true) { step(-1, proxy: proxy) }
                    .place(91, 81, 16, 21)
                ArrowButton(pointsLeft: false) { step(1, proxy: proxy) }
                    .place(237, 81, 16, 21)
            }
            .onAppear { proxy.scrollTo(selectedMinutes, anchor: .center) }
        }
    }

    private func setDuration(_ minutes: Int) {
        switch pomodoro.phase {
        case .focus: pomodoro.settings.focusMinutes = minutes
        case .shortBreak: pomodoro.settings.shortBreakMinutes = minutes
        case .longBreak: pomodoro.settings.longBreakMinutes = minutes
        }
        // Terapkan langsung kalau timer belum berjalan.
        if !pomodoro.isRunning { pomodoro.select(pomodoro.phase) }
    }

    private func step(_ delta: Int, proxy: ScrollViewProxy) {
        let list = Self.durations
        let index = list.firstIndex(of: selectedMinutes) ?? list.firstIndex { $0 > selectedMinutes } ?? 0
        let next = list[min(max(index + delta, 0), list.count - 1)]
        setDuration(next)
        withAnimation { proxy.scrollTo(next, anchor: .center) }
    }
}

/// Segitiga kecil abu (Vector 2/3).
private struct ArrowButton: View {
    let pointsLeft: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Triangle()
                .fill(Color(hex: "646464"))
                .frame(width: 7, height: 9)
                .rotationEffect(.degrees(pointsLeft ? 180 : 0))
                .frame(width: 16, height: 21)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

private struct Triangle: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.midY))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
        path.closeSubpath()
        return path
    }
}

/// Tombol play/pause oranye — Frame 8.
private struct PlayPauseButton: View {
    let isRunning: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            ZStack {
                Capsule()
                    .fill(LinearGradient(
                        stops: [
                            .init(color: Color(hex: "FECF87"), location: 0),
                            .init(color: Color(hex: "FFB067"), location: 0.25),
                            .init(color: Color(hex: "FE8A3F"), location: 0.5),
                            .init(color: Color(hex: "FE6A1F"), location: 0.72),
                            .init(color: Color(hex: "DF672F"), location: 1)
                        ],
                        startPoint: .top, endPoint: .bottom
                    ))
                    .shadow(color: .black.opacity(0.35), radius: 9, y: 9)
                if isRunning {
                    HStack(spacing: 4) {
                        RoundedRectangle(cornerRadius: 1.5).frame(width: 4.5, height: 16)
                        RoundedRectangle(cornerRadius: 1.5).frame(width: 4.5, height: 16)
                    }
                    .foregroundStyle(Color(hex: "F6F6F6"))
                } else {
                    Triangle()
                        .fill(Color(hex: "F6F6F6"))
                        .frame(width: 14.5, height: 20)
                        .offset(x: 1.5)
                }
            }
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .help(isRunning ? "Jeda" : "Mulai")
    }
}

// MARK: - Taskboard

struct TaskboardWidget: View {
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \TodoItem.createdAt, order: .reverse) private var todos: [TodoItem]
    @State private var newTitle = ""

    /// Belum selesai + yang diselesaikan hari ini (dicoret).
    private var visible: [TodoItem] {
        todos
            .filter { !$0.isDone || ($0.completedAt.map(Calendar.current.isDateInToday) ?? false) }
            .sorted { lhs, rhs in
                if lhs.isDone != rhs.isDone { return !lhs.isDone }
                if lhs.priorityRaw != rhs.priorityRaw { return lhs.priorityRaw > rhs.priorityRaw }
                return (lhs.dueDate ?? .distantFuture) < (rhs.dueDate ?? .distantFuture)
            }
    }

    var body: some View {
        ZStack(alignment: .topLeading) {
            // Kartu — Rectangle 7.
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(LinearGradient(colors: [Color(hex: "D9D9D9"), Color(hex: "E5E5E5")], startPoint: .top, endPoint: .bottom))
                .place(16, 18, 271, 412)

            Text(Fmt.date(Date(), "d MMM yyyy"))
                .font(.system(size: 10))
                .tracking(-0.4)
                .foregroundStyle(Color(hex: "4E4E4E"))
                .frame(width: 120, alignment: .trailing)
                .offset(x: 154, y: 32)

            ScrollView {
                LazyVStack(spacing: 6) {
                    ForEach(visible) { todo in
                        TaskboardRow(todo: todo) {
                            withAnimation { modelContext.delete(todo) }
                        }
                    }
                    if visible.isEmpty {
                        Text("Belum ada tugas. Tulis di bawah ✍️")
                            .font(.system(size: 12))
                            .foregroundStyle(Color(hex: "8A8A8A"))
                            .padding(.top, 20)
                    }
                }
                .padding(.bottom, 8)
            }
            .scrollIndicators(.never)
            .place(31, 54, 241, 325)

            inputBar.place(24, 387, 257, 32)

            StickerLabel(text: "taskboard", colors: [Color(hex: "A0A300"), Color(hex: "FFA245")], angle: -11.82)
                .frame(width: 118, height: 53)
                .offset(x: 5, y: 7)
        }
        .frame(width: EmeraldDesign.taskboardSize.width, height: EmeraldDesign.taskboardSize.height, alignment: .topLeading)
        .environment(\.colorScheme, .light)
    }

    /// Input "apa yang mau kamu lakukan hari ini?" + tombol add task — Frame 11.
    private var inputBar: some View {
        HStack(spacing: 8) {
            ZStack(alignment: .leading) {
                if newTitle.isEmpty {
                    Text("apa yang mau kamu lakukan hari ini?")
                        .font(.system(size: 10))
                        .tracking(-0.4)
                        .foregroundStyle(Color(hex: "A8A8A8"))
                        .allowsHitTesting(false)
                }
                TextField("", text: $newTitle)
                    .textFieldStyle(.plain)
                    .font(.system(size: 11))
                    .foregroundStyle(Color.black)
                    .onSubmit(add)
            }
            Button(action: add) {
                Text("add task")
                    .font(.system(size: 8, weight: .medium))
                    .tracking(-0.32)
                    .foregroundStyle(.white)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background {
                        Capsule().fill(LinearGradient(
                            stops: [.init(color: Color(hex: "474747"), location: 0.02), .init(color: .black, location: 0.85)],
                            startPoint: .top, endPoint: .bottom
                        ))
                    }
                    .overlay {
                        // Kilau dalam (inset shadow) di sisi bawah.
                        Capsule()
                            .fill(LinearGradient(colors: [.clear, Color.white.opacity(0.18)], startPoint: .center, endPoint: .bottom))
                            .allowsHitTesting(false)
                    }
                    .overlay(Capsule().strokeBorder(Color.white.opacity(0.1), lineWidth: 1))
                    .shadow(color: Color(hex: "FF675D").opacity(0.05), radius: 7, y: 5)
                    .shadow(color: .black.opacity(0.25), radius: 5, y: 4)
            }
            .buttonStyle(.plain)
        }
        .padding(.leading, 14)
        .padding(.trailing, 4)
        .padding(.vertical, 4)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .background(Color.white, in: Capsule())
    }

    private func add() {
        let title = newTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty else { return }
        withAnimation { modelContext.insert(TodoItem(title: title, dueDate: Calendar.current.startOfDay(for: Date()))) }
        newTitle = ""
    }
}

/// Satu baris tugas — Frame 10.
private struct TaskboardRow: View {
    @Bindable var todo: TodoItem
    let onDelete: () -> Void

    var body: some View {
        HStack(spacing: 4) {
            Button {
                withAnimation(.snappy) { todo.toggle() }
                if todo.isDone { Haptics.success() }
            } label: {
                ZStack {
                    if todo.isDone {
                        Circle().fill(Color(hex: "1C1C1C"))
                        Image(systemName: "checkmark")
                            .font(.system(size: 7, weight: .heavy))
                            .foregroundStyle(.white)
                    } else {
                        Circle().strokeBorder(Color(hex: todo.priority == .high ? "FF6B5D" : "D9D9D9"), lineWidth: 1)
                    }
                }
                .frame(width: 15, height: 15)
                .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .help(todo.isDone ? "Tandai belum selesai" : "Tandai selesai")

            TextField("", text: $todo.title)
                .textFieldStyle(.plain)
                .font(.system(size: 14, weight: .semibold))
                .tracking(-0.56)
                .foregroundStyle(todo.isDone ? Color(hex: "9A9A9A") : Color.black)
                .strikethrough(todo.isDone, color: Color(hex: "9A9A9A"))
                .onSubmit {
                    if todo.title.trimmingCharacters(in: .whitespaces).isEmpty { onDelete() }
                }

            if let due = todo.dueDate, !todo.isDone, !Calendar.current.isDateInToday(due) {
                Text(Fmt.relativeDue(due))
                    .font(.system(size: 9, weight: .medium))
                    .foregroundStyle(todo.isOverdue ? Color(hex: "E0483B") : Color(hex: "8A8A8A"))
            }

            Menu {
                Section("Tenggat") {
                    Button("Hari ini") { todo.dueDate = Self.day(offset: 0) }
                    Button("Besok") { todo.dueDate = Self.day(offset: 1) }
                    Button("Minggu depan") { todo.dueDate = Self.day(offset: 7) }
                    Button("Tanpa tenggat") { todo.dueDate = nil }
                }
                Section("Prioritas") {
                    ForEach(TodoPriority.allCases) { priority in
                        Button {
                            todo.priority = priority
                        } label: {
                            if todo.priority == priority {
                                Label(priority.title, systemImage: "checkmark")
                            } else {
                                Text(priority.title)
                            }
                        }
                    }
                }
                Divider()
                Button("Hapus tugas", role: .destructive, action: onDelete)
            } label: {
                Image(systemName: "ellipsis")
                    .rotationEffect(.degrees(90))
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(Color(hex: "676767").opacity(0.75))
                    .frame(width: 12, height: 12)
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()
        }
        .padding(12)
        .frame(width: 241, alignment: .leading)
        .background(Color.white, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
    }

    private static func day(offset: Int) -> Date? {
        let cal = Calendar.current
        return cal.date(byAdding: .day, value: offset, to: cal.startOfDay(for: Date()))
    }
}

// MARK: - Photodump

struct PhotodumpWidget: View {
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \GalleryPhoto.createdAt, order: .reverse) private var photos: [GalleryPhoto]
    @State private var index = 0
    @State private var isDropTargeted = false

    /// Favorit duluan, lalu yang terbaru.
    private var ordered: [GalleryPhoto] {
        photos.filter(\.isFavorite) + photos.filter { !$0.isFavorite }
    }

    var body: some View {
        let list = ordered
        let photo = list.isEmpty ? nil : list[min(index, list.count - 1)]

        ZStack(alignment: .topLeading) {
            // Lapisan bawah (ketebalan bingkai) — Rectangle 11.
            RoundedRectangle(cornerRadius: 30, style: .continuous)
                .fill(LinearGradient(
                    stops: [
                        .init(color: Color(hex: "D9D9D9"), location: 0.047),
                        .init(color: Color(hex: "737373"), location: 0.798)
                    ],
                    startPoint: UnitPoint(x: 0.55, y: 1), endPoint: UnitPoint(x: 0.45, y: 0)
                ))
                .emeraldDropShadow()
                .place(30, 39, 248, 242)

            // Bingkai — Rectangle 12.
            RoundedRectangle(cornerRadius: 30, style: .continuous)
                .fill(Color(hex: "D9D9D9"))
                .emeraldDropShadow()
                .place(30, 29, 248, 238)

            // Layar gelap — Rectangle 13.
            UnevenRoundedRectangle(topLeadingRadius: 27, topTrailingRadius: 27, style: .continuous)
                .fill(LinearGradient(
                    stops: [
                        .init(color: Color(hex: "2C2C2C"), location: 0),
                        .init(color: Color(hex: "232323"), location: 0.48),
                        .init(color: Color(hex: "060606"), location: 1)
                    ],
                    startPoint: .top, endPoint: .bottom
                ))
                .place(33, 32, 242, 187)

            // Foto miring — Rectangle 15 (isi dari Galeri).
            Group {
                if let photo, let image = NSImage(data: photo.thumbnailData ?? photo.imageData) {
                    Image(nsImage: image)
                        .resizable()
                        .scaledToFill()
                        .frame(width: 204, height: 129)
                        .clipped()
                } else {
                    VStack(spacing: 6) {
                        Image(systemName: "photo.badge.plus").font(.system(size: 22))
                        Text("Seret foto ke sini").font(.system(size: 11, weight: .medium))
                    }
                    .foregroundStyle(Color.white.opacity(0.75))
                    .frame(width: 204, height: 129)
                    .background(Color.white.opacity(0.08))
                }
            }
            .rotationEffect(.degrees(-4.69))
            .frame(width: 213.9, height: 145.3)
            .offset(x: 48, y: 53)

            // Pantulan cahaya — Vector 4 & 5.
            GlareBand(topLeft: 119, topRight: 157, slope: 0.63)
                .place(60, 33, 158, 186)
                .allowsHitTesting(false)
            GlareBand(topLeft: 119, topRight: 137, slope: 0.63)
                .place(115, 33, 138, 186)
                .allowsHitTesting(false)

            if isDropTargeted {
                UnevenRoundedRectangle(topLeadingRadius: 27, topTrailingRadius: 27, style: .continuous)
                    .strokeBorder(Color(hex: "FFA245"), style: StrokeStyle(lineWidth: 3, dash: [7, 5]))
                    .place(33, 32, 242, 187)
                    .allowsHitTesting(false)
            }

            StickerLabel(text: "photodump", colors: [Color(hex: "A0A300"), Color(hex: "FFA245")], angle: 7.08)
                .frame(width: 135, height: 46)
                .offset(x: 152, y: 11)
        }
        .frame(width: EmeraldDesign.photodumpSize.width, height: EmeraldDesign.photodumpSize.height, alignment: .topLeading)
        .contentShape(Rectangle())
        .onTapGesture {
            if list.isEmpty {
                openDeskboard(.gallery)
            } else {
                withAnimation(.snappy) { index = (min(index, list.count - 1) + 1) % list.count }
            }
        }
        .help(list.isEmpty ? "Klik untuk membuka Galeri, atau seret foto ke sini" : "Klik untuk foto berikutnya (\(min(index, list.count - 1) + 1)/\(list.count))")
        .dropDestination(for: Data.self) { items, _ in
            Task { await importPhotos(items) }
            return true
        } isTargeted: { isDropTargeted = $0 }
    }

    @MainActor
    private func importPhotos(_ items: [Data]) async {
        for data in items {
            let prepared = await Task.detached(priority: .userInitiated) { ImageTools.prepare(data) }.value
            guard let prepared else { continue }
            modelContext.insert(GalleryPhoto(imageData: prepared.full, thumbnailData: prepared.thumb))
        }
        index = 0
    }
}

/// Pita cahaya diagonal tipis di atas foto (memudar ke bawah).
private struct GlareBand: View {
    /// Posisi x tepi kiri & kanan pita di baris paling atas.
    let topLeft: CGFloat
    let topRight: CGFloat
    /// Pergeseran x per 1 pt turun.
    let slope: CGFloat

    var body: some View {
        GeometryReader { geo in
            let h = geo.size.height
            Path { path in
                path.move(to: CGPoint(x: topLeft, y: 0))
                path.addLine(to: CGPoint(x: topRight, y: 0))
                path.addLine(to: CGPoint(x: topRight - slope * h, y: h))
                path.addLine(to: CGPoint(x: topLeft - slope * h, y: h))
                path.closeSubpath()
            }
            .fill(LinearGradient(colors: [Color.white.opacity(0.11), Color.white.opacity(0)], startPoint: .top, endPoint: .bottom))
        }
    }
}

// MARK: - Wallpaper "Emerald grid"

/// Wallpaper hijau zamrud bergaris grid. Proporsi mengikuti desain 1200×800,
/// grid besar menyesuaikan ukuran layar supaya selalu pas.
struct EmeraldGridWallpaper: View {
    var body: some View {
        GeometryReader { geo in
            let size = geo.size
            let sx = size.width / 1200, sy = size.height / 800
            ZStack(alignment: .topLeading) {
                LinearGradient(
                    stops: [
                        .init(color: Color(hex: "288A6B"), location: 0),
                        .init(color: Color(hex: "17674F"), location: 0.52),
                        .init(color: Color(hex: "062C21"), location: 1)
                    ],
                    startPoint: .top, endPoint: .bottom
                )

                // Soft tones (gradien radial lembut).
                softTone(-180, -160, 900, 760, Color(red: 123 / 255, green: 212 / 255, blue: 179 / 255).opacity(0.24), sx, sy)
                softTone(450, -260, 850, 800, Color(red: 69 / 255, green: 184 / 255, blue: 150 / 255).opacity(0.20), sx, sy)
                softTone(-120, 280, 640, 620, Color(red: 69 / 255, green: 186 / 255, blue: 152 / 255).opacity(0.18), sx, sy)
                softTone(550, 310, 650, 560, Color(red: 1 / 255, green: 15 / 255, blue: 11 / 255).opacity(0.36), sx, sy)
                softTone(180, 100, 600, 500, Color(red: 0, green: 60 / 255, blue: 40 / 255).opacity(0.30), sx, sy)
                softTone(770, 40, 620, 500, Color(red: 71 / 255, green: 179 / 255, blue: 142 / 255).opacity(0.14), sx, sy)

                grid(in: size)

                // Lower edge shade.
                LinearGradient(
                    stops: [
                        .init(color: Color(red: 0, green: 27 / 255, blue: 18 / 255).opacity(0), location: 0.58),
                        .init(color: Color(red: 0, green: 27 / 255, blue: 18 / 255).opacity(0.48), location: 1)
                    ],
                    startPoint: .top, endPoint: .bottom
                )
            }
        }
    }

    private func softTone(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ color: Color, _ sx: CGFloat, _ sy: CGFloat) -> some View {
        Rectangle()
            .fill(EllipticalGradient(colors: [color, color.opacity(0)], center: .center))
            .frame(width: w * sx, height: h * sy)
            .offset(x: x * sx, y: y * sy)
    }

    private func grid(in size: CGSize) -> some View {
        Canvas { context, canvasSize in
            let fineColor = Color(red: 229 / 255, green: 233 / 255, blue: 213 / 255).opacity(0.19)
            let majorColor = Color(red: 229 / 255, green: 233 / 255, blue: 213 / 255).opacity(0.88)
            // Area grid besar: margin 24 kiri/kanan, 40 atas/bawah (seperti desain).
            let left: CGFloat = 24, top: CGFloat = 40
            let areaW = canvasSize.width - left * 2, areaH = canvasSize.height - top * 2
            let cols = max(1, Int((areaW / 144).rounded())), rows = max(1, Int((areaH / 144).rounded()))
            let cellW = areaW / CGFloat(cols), cellH = areaH / CGFloat(rows)

            // Grid halus: 4 garis per sel, menutupi seluruh layar.
            var x = (left - 0.5).truncatingRemainder(dividingBy: cellW / 4)
            while x < canvasSize.width {
                context.fill(Path(CGRect(x: x, y: 0, width: 1, height: canvasSize.height)), with: .color(fineColor))
                x += cellW / 4
            }
            var y = (top - 0.5).truncatingRemainder(dividingBy: cellH / 4)
            while y < canvasSize.height {
                context.fill(Path(CGRect(x: 0, y: y, width: canvasSize.width, height: 1)), with: .color(fineColor))
                y += cellH / 4
            }

            // Grid besar.
            for c in 0...cols {
                let gx = left + CGFloat(c) * cellW - 1
                context.fill(Path(CGRect(x: gx, y: top, width: 2, height: areaH)), with: .color(majorColor))
            }
            for r in 0...rows {
                let gy = top + CGFloat(r) * cellH - 1
                context.fill(Path(CGRect(x: left, y: gy, width: areaW, height: 2)), with: .color(majorColor))
            }
        }
        .frame(width: size.width, height: size.height)
    }
}
