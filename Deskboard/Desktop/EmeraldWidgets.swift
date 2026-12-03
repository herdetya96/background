import AppKit
import SwiftData
import SwiftUI

// Widget desktop sesuai desain Figma "shother-2" (frame "Emerald grid background"):
// pomodoro (dial), taskboard, dan photodump. Semua nilai (posisi, ukuran, gradien,
// efek bayangan, path vektor) diambil dari properti node lewat Figma MCP.
// Arah gradien = gradientTransform Figma yang dikonversi ke titik awal/akhir.
// Blur Figma (CSS) ≈ 2× radius shadow SwiftUI. Font Inter diganti font sistem (SF Pro).

enum EmeraldDesign {
    /// Ukuran bingkai tiap widget, termasuk ruang untuk bayangan & stiker label.
    static let pomodoroSize = CGSize(width: 323, height: 333)
    static let taskboardSize = CGSize(width: 290, height: 432)
    static let photodumpSize = CGSize(width: 320, height: 330)
    static let calendarSize = CGSize(width: 465, height: 317)

    /// Bayangan "3D" yang dipakai dial & bingkai foto (CSS: -10px 14px 30px rgba(0,0,0,.25)).
    static let dropShadow = (color: Color.black.opacity(0.25), radius: CGFloat(15), x: CGFloat(-10), y: CGFloat(14))
}

extension DesktopWidgetKind {
    /// Widget yang tampilannya mengikuti desain Figma (gaya/warna aksen tidak berlaku).
    var hasCustomDesign: Bool {
        switch self {
        case .pomodoro, .todo, .photo, .agenda: return true
        default: return false
        }
    }
}

/// Warna dari komponen RGB 0...1 (format Figma).
func fig(_ r: Double, _ g: Double, _ b: Double, _ a: Double = 1) -> Color {
    Color(red: r, green: g, blue: b).opacity(a)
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
            // Stroke putih OUTSIDE 3.59 pt (Figma) — salinan teks putih yang digeser melingkar.
            ForEach(0..<24, id: \.self) { index in
                let radians = Double(index) / 24 * 2 * .pi
                label
                    .foregroundStyle(Color.white)
                    .offset(x: cos(radians) * 3.59, y: sin(radians) * 3.59)
            }
            label.foregroundStyle(LinearGradient(colors: colors, startPoint: .leading, endPoint: .trailing))
        }
        .fixedSize()
        .compositingGroup()
        .rotationEffect(.degrees(angle))
        .allowsHitTesting(false)
    }
}

// MARK: - Pomodoro dial

struct PomodoroDialWidget: View {
    @EnvironmentObject private var pomodoro: PomodoroEngine
    @State private var windowStart = 0

    static let durations = [5, 10, 15, 20, 25, 30, 45, 60]
    /// Rentang sudut 4 chip durasi — Ellipse 8–11 (derajat Figma: 0 = kanan, searah jarum jam).
    static let chipArcs: [(Double, Double)] = [
        (228.651, 248.592), (249.679, 269.62), (271.154, 291.094), (292.088, 312.028)
    ]

    private var selectedMinutes: Int { Int((pomodoro.state.phaseDuration / 60).rounded()) }
    private var start: Int { min(max(windowStart, 0), Self.durations.count - Self.chipArcs.count) }

    /// Gradien gelap strip (Frame 7 / Ellipse 7 / Frame 17).
    private var stripGradient: LinearGradient {
        LinearGradient(colors: [fig(0.024, 0.024, 0.024), fig(0.246, 0.246, 0.246)],
                       startPoint: UnitPoint(x: 0.502, y: 5.028), endPoint: UnitPoint(x: 0.502, y: 0.377))
    }

    /// Border chip terpilih — stroke gradien putih → #999 (INSIDE 1 pt).
    private var selectedBorder: LinearGradient {
        LinearGradient(colors: [fig(1, 1, 1), fig(0.6, 0.6, 0.6)], startPoint: .top, endPoint: .bottom)
    }

    var body: some View {
        ZStack(alignment: .topLeading) {
            // Piringan bawah — Ellipse 3.
            Circle()
                .fill(LinearGradient(
                    colors: [fig(0.851, 0.851, 0.851), fig(0.451, 0.451, 0.451)],
                    startPoint: UnitPoint(x: 0.484, y: 0.514), endPoint: UnitPoint(x: 0.499, y: 1.724)
                ))
                .emeraldDropShadow()
                .place(40, 26, 263, 263)

            // Piringan atas — Ellipse 4.
            Circle()
                .fill(fig(0.851, 0.851, 0.851))
                .emeraldDropShadow()
                .place(40, 16, 263, 263)

            // Muka gelap — Ellipse 5.
            Circle()
                .fill(
                    LinearGradient(colors: [fig(0.024, 0.024, 0.024), fig(0.246, 0.246, 0.246)], startPoint: .bottom, endPoint: .top)
                        .shadow(.inner(color: .black.opacity(0.25), radius: 7, y: 4))
                )
                .place(48, 24, 247, 247)

            // Jalur chip — Ellipse 7 (arc 225°–315°, inner 0.774, ujung membulat).
            ArcBand(start: 225, end: 315, innerRatio: 0.774)
                .fill(stripGradient)
                .place(67, 43, 209, 209)

            // Chip durasi — Ellipse 8–11 + angka.
            ForEach(0..<Self.chipArcs.count, id: \.self) { slot in
                chip(slot).place(67, 46, 209, 209)
            }

            // Ikon reset — Frame (14×14) di samping tombol play.
            Button { pomodoro.reset() } label: {
                ResetIcon().padding(6).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help("Ulang timer")
            .offset(x: 212 - 6, y: 205 - 6)

            // Cincin tick — Ellipse 12 (stroke 5 pt, dash 1/6). Abu = waktu berjalan, oranye = sisa.
            PomodoroTickRing(elapsed: pomodoro.progress).place(53.5, 29.5, 237, 237)

            PomodoroTimeText(size: 55.4)
                .frame(width: 247, height: 67)
                .offset(x: 48, y: 120)

            PlayPauseButton(isRunning: pomodoro.isRunning) { pomodoro.toggle() }
                .place(138, 193, 66, 39)

            // Toggle focus / rest — Frame 17.
            PomodoroModeToggle(onSelect: revealSelected)
                .offset(x: 129, y: 97)

            // Panah geser pilihan durasi — Vector 3 & 6.
            arrow(left: true) { shiftWindow(-1) }
                .position(x: 99.4, y: 85.8)
            arrow(left: false) { shiftWindow(1) }
                .position(x: 243.4, y: 85.8)

            StickerLabel(text: "pomodoro", colors: [fig(0.003, 0.339, 0.149), fig(0.045, 0.564, 0.054)], angle: -11.27)
                .frame(width: 120.6, height: 52.3)
                .offset(x: 90, y: -7)
        }
        .frame(width: EmeraldDesign.pomodoroSize.width, height: EmeraldDesign.pomodoroSize.height, alignment: .topLeading)
        .onAppear(perform: revealSelected)
    }

    // MARK: Parts

    private func chip(_ slot: Int) -> some View {
        let minutes = Self.durations[start + slot]
        let arc = Self.chipArcs[slot]
        let selected = minutes == selectedMinutes
        let mid = (arc.0 + arc.1) / 2
        let radians = mid * .pi / 180
        let center = CGPoint(x: 104.5 + 95 * cos(radians), y: 104.5 + 95 * sin(radians))
        return ZStack(alignment: .topLeading) {
            if selected {
                ArcBand(start: arc.0, end: arc.1, innerRatio: 0.822).fill(selectedBorder)
                ArcBand(start: arc.0, end: arc.1, innerRatio: 0.822, inset: 1).fill(fig(0.361, 0.361, 0.361))
            } else {
                ArcBand(start: arc.0, end: arc.1, innerRatio: 0.822).fill(fig(0.361, 0.361, 0.361))
            }
            Text("\(minutes)")
                .font(.system(size: 15, weight: .bold))
                .foregroundStyle(.white)
                .fixedSize()
                .rotationEffect(.degrees(mid - 270))
                .position(center)
        }
        .frame(width: 209, height: 209)
        .contentShape(ArcBand(start: arc.0, end: arc.1, innerRatio: 0.822))
        .onTapGesture { setDuration(minutes) }
        .help("\(minutes) menit")
    }

    private func arrow(left: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Triangle(cornerRadius: 1.1)
                .fill(fig(0.393, 0.393, 0.393))
                .frame(width: 7.975, height: 11)
                .scaleEffect(x: 1, y: left ? -1 : 1)
                .rotationEffect(.degrees(left ? 144.25 : 35.75))
                .frame(width: 20, height: 20)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(left ? "Durasi lebih pendek" : "Durasi lebih panjang")
    }

    // MARK: Actions

    private func setDuration(_ minutes: Int) {
        switch pomodoro.phase {
        case .focus: pomodoro.settings.focusMinutes = minutes
        case .shortBreak: pomodoro.settings.shortBreakMinutes = minutes
        case .longBreak: pomodoro.settings.longBreakMinutes = minutes
        }
        if !pomodoro.isRunning { pomodoro.select(pomodoro.phase) }
    }

    private func shiftWindow(_ delta: Int) {
        withAnimation(.snappy) { windowStart = start + delta }
    }

    /// Geser jendela chip supaya durasi aktif terlihat.
    private func revealSelected() {
        guard let index = Self.durations.firstIndex(of: selectedMinutes) else { return }
        if index < start || index >= start + Self.chipArcs.count {
            windowStart = index - 1
        }
    }
}

// MARK: - Komponen pomodoro (dipakai widget & notch)

/// Sisa waktu; berkedip oranye saat alarm berbunyi.
struct PomodoroTimeText: View {
    @EnvironmentObject private var pomodoro: PomodoroEngine
    let size: CGFloat

    var body: some View {
        TimelineView(.periodic(from: .now, by: 0.5)) { context in
            let blinkOff = pomodoro.isAlarmRinging && Int(context.date.timeIntervalSinceReferenceDate * 2) % 2 == 0
            Text(Fmt.duration(pomodoro.remaining))
                .font(.system(size: size, weight: .bold))
                .monospacedDigit()
                .foregroundStyle(pomodoro.isAlarmRinging ? fig(1, 0.349, 0.047) : Color.white)
                .opacity(blinkOff ? 0.35 : 1)
                .contentTransition(.numericText(countsDown: true))
        }
    }
}

/// Cincin tick — Ellipse 12 (stroke 5 pt, dash [1, 6]), mulai dari atas.
/// Abu = waktu yang sudah berjalan, oranye = sisa.
struct PomodoroTickRing: View {
    let elapsed: Double
    var tickLength: CGFloat = 5
    var spacing: CGFloat = 7
    var lineWidth: CGFloat = 1

    var body: some View {
        Canvas { context, size in
            let center = CGPoint(x: size.width / 2, y: size.height / 2)
            let radius = min(size.width, size.height) / 2 - tickLength / 2
            let count = max(12, Int((2 * .pi * radius / spacing).rounded()))
            for index in 0..<count {
                let fraction = Double(index) / Double(count)
                let angle = -Double.pi / 2 + fraction * 2 * .pi
                let dx = cos(angle), dy = sin(angle)
                var tick = Path()
                tick.move(to: CGPoint(x: center.x + dx * (radius - tickLength / 2), y: center.y + dy * (radius - tickLength / 2)))
                tick.addLine(to: CGPoint(x: center.x + dx * (radius + tickLength / 2), y: center.y + dy * (radius + tickLength / 2)))
                let color = fraction < elapsed ? fig(0.231, 0.231, 0.231) : fig(1, 0.349, 0.047)
                context.stroke(tick, with: .color(color), lineWidth: lineWidth)
            }
        }
        .allowsHitTesting(false)
    }
}

/// Toggle focus / rest — Frame 17 (strip gelap, chip #5C5C5C, chip aktif ber-border gradien).
struct PomodoroModeToggle: View {
    @EnvironmentObject private var pomodoro: PomodoroEngine
    var onSelect: () -> Void = {}

    var body: some View {
        HStack(spacing: 2) {
            chip("focus", selected: pomodoro.phase == .focus) { pomodoro.select(.focus) }
            chip("rest", selected: pomodoro.phase != .focus) {
                pomodoro.select(pomodoro.state.focusCountInCycle >= pomodoro.settings.longBreakEvery ? .longBreak : .shortBreak)
            }
        }
        .padding(2)
        .background(
            LinearGradient(colors: [fig(0.024, 0.024, 0.024), fig(0.246, 0.246, 0.246)],
                           startPoint: UnitPoint(x: 0.502, y: 5.028), endPoint: UnitPoint(x: 0.502, y: 0.377)),
            in: Capsule()
        )
    }

    private func chip(_ label: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button {
            action()
            onSelect()
        } label: {
            Text(label)
                .font(.system(size: 10, weight: .semibold))
                .tracking(-0.4)
                .foregroundStyle(.white)
                .frame(width: 42, height: 18)
                .background(fig(0.361, 0.361, 0.361), in: Capsule())
                .overlay {
                    if selected {
                        Capsule().strokeBorder(
                            LinearGradient(colors: [fig(1, 1, 1), fig(0.6, 0.6, 0.6)], startPoint: .top, endPoint: .bottom),
                            lineWidth: 1
                        )
                    }
                }
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
    }
}

/// Ikon reset — Frame (14×14), stroke #9C9C9C 1.75 pt membulat.
struct ResetIcon: View {
    var body: some View {
        ZStack(alignment: .topLeading) {
            FigmaPath(data: "M 0.329 3.4347 C 1.3253 1.4012 3.416 0 5.8333 0 C 9.2155 0 11.9583 2.7428 11.9583 6.125 C 11.9583 9.5072 9.2155 12.25 5.8333 12.25 C 3.1033 12.25 0.791 10.4638 0 7.9963", offset: CGPoint(x: 1.167, y: 0.875))
                .stroke(fig(0.612, 0.612, 0.612), style: StrokeStyle(lineWidth: 1.75, lineCap: .round, lineJoin: .round))
            FigmaPath(data: "M 2.9167 2.9167 L 0 2.9167 L 0 0", offset: CGPoint(x: 1.458, y: 1.458))
                .stroke(fig(0.612, 0.612, 0.612), style: StrokeStyle(lineWidth: 1.75, lineCap: .round, lineJoin: .round))
        }
        .frame(width: 14, height: 14)
    }
}

/// Pita melengkung (ellipse arc Figma dengan innerRadius) berujung bulat.
/// Sudut dalam derajat Figma: 0 = kanan, bertambah searah jarum jam.
struct ArcBand: Shape {
    var start: Double
    var end: Double
    var innerRatio: CGFloat
    var inset: CGFloat = 0

    func path(in rect: CGRect) -> Path {
        let outer = min(rect.width, rect.height) / 2
        let inner = outer * innerRatio
        let mid = (outer + inner) / 2
        let thickness = max(0.5, outer - inner - inset * 2)
        // Ujung bulat tidak boleh melewati batas sudut aslinya.
        let cap = Double((outer - inner) / 2 / mid) * 180 / .pi
        var arc = Path()
        arc.addArc(
            center: CGPoint(x: rect.midX, y: rect.midY),
            radius: mid,
            startAngle: .degrees(start + cap),
            endAngle: .degrees(end - cap),
            clockwise: false
        )
        return arc.strokedPath(StrokeStyle(lineWidth: thickness, lineCap: .round))
    }
}

/// Path vektor Figma (perintah absolut M/L/C/Q/Z) dengan offset posisi node.
struct FigmaPath: Shape {
    let data: String
    var offset: CGPoint = .zero

    func path(in rect: CGRect) -> Path {
        var path = Path()
        let tokens = data.split(whereSeparator: { $0 == " " || $0 == "," }).map(String.init)
        var index = 0
        func number() -> CGFloat {
            defer { index += 1 }
            return index < tokens.count ? CGFloat(Double(tokens[index]) ?? 0) : 0
        }
        func point() -> CGPoint {
            let x = number(), y = number()
            return CGPoint(x: x + offset.x + rect.minX, y: y + offset.y + rect.minY)
        }
        var command = "M"
        while index < tokens.count {
            if let first = tokens[index].first, first.isLetter {
                command = tokens[index]
                index += 1
                if command == "Z" { path.closeSubpath(); continue }
            }
            switch command {
            case "M": path.move(to: point()); command = "L"
            case "L": path.addLine(to: point())
            case "C":
                let c1 = point(), c2 = point(), end = point()
                path.addCurve(to: end, control1: c1, control2: c2)
            case "Q":
                let c = point(), end = point()
                path.addQuadCurve(to: end, control: c)
            default: index += 1
            }
        }
        return path
    }
}

/// Segitiga "M 0 0 L 0 H L W H/2 Z" (path vektor Figma) dengan sudut membulat.
struct Triangle: Shape {
    var cornerRadius: CGFloat = 0

    func path(in rect: CGRect) -> Path {
        let a = CGPoint(x: rect.minX, y: rect.minY)
        let b = CGPoint(x: rect.minX, y: rect.maxY)
        let c = CGPoint(x: rect.maxX, y: rect.midY)
        var path = Path()
        guard cornerRadius > 0 else {
            path.move(to: a); path.addLine(to: b); path.addLine(to: c); path.closeSubpath()
            return path
        }
        // Mulai di tengah sisi a→b supaya ketiga sudut dibulatkan.
        path.move(to: CGPoint(x: a.x, y: (a.y + b.y) / 2))
        path.addArc(tangent1End: b, tangent2End: c, radius: cornerRadius)
        path.addArc(tangent1End: c, tangent2End: a, radius: cornerRadius)
        path.addArc(tangent1End: a, tangent2End: b, radius: cornerRadius)
        path.closeSubpath()
        return path
    }
}

/// Tombol play/pause oranye — Frame 8 (66×39, radius 20).
struct PlayPauseButton: View {
    let isRunning: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            ZStack {
                Capsule()
                    .fill(
                        LinearGradient(
                            colors: [fig(1, 0.349, 0.047), fig(1, 0.837, 0.556)],
                            startPoint: UnitPoint(x: 0.5, y: 0.848), endPoint: UnitPoint(x: 0.5, y: 0.021)
                        )
                        .shadow(.inner(color: fig(0.434, 0.153, 0.002, 0.25), radius: 1.5, y: -6))
                        .shadow(.inner(color: fig(1, 1, 1, 0.25), radius: 2, y: -3))
                    )
                    .overlay(Capsule().strokeBorder(Color.white.opacity(0.1), lineWidth: 1))
                    .shadow(color: fig(1, 0.424, 0.125, 0.1), radius: 7, y: 4)
                    .shadow(color: .black.opacity(0.55), radius: 7, y: 14)
                    .shadow(color: fig(1, 0.406, 0.363, 0.05), radius: 7, y: 5)

                // Ikon — Vector 1 (14.5×20, radius 2, gradien putih → #EEEEEE).
                let iconFill = LinearGradient(colors: [fig(1, 1, 1), fig(0.936, 0.936, 0.936)], startPoint: .top, endPoint: .bottom)
                if isRunning {
                    HStack(spacing: 4.5) {
                        RoundedRectangle(cornerRadius: 2).fill(iconFill).frame(width: 5, height: 18)
                        RoundedRectangle(cornerRadius: 2).fill(iconFill).frame(width: 5, height: 18)
                    }
                } else {
                    Triangle(cornerRadius: 2)
                        .fill(iconFill)
                        .frame(width: 14.5, height: 20)
                        .position(x: 27.5 + 7.25, y: 9 + 10)
                }
            }
            .frame(width: 66, height: 39)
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
                .fill(LinearGradient(colors: [fig(0.851, 0.851, 0.851), fig(0.897, 0.897, 0.897)], startPoint: .top, endPoint: .bottom))
                .place(16, 18, 271, 412)

            Text(Fmt.date(Date(), "d MMM yyyy", locale: Fmt.english))
                .font(.system(size: 10))
                .tracking(-0.4)
                .foregroundStyle(fig(0.307, 0.307, 0.307))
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

            AddTaskBar().place(24, 387, 257, 32)

            StickerLabel(text: "taskboard", colors: [fig(0.627, 0.638, 0), fig(1, 0.635, 0.269)], angle: -11.82)
                .frame(width: 118, height: 53)
                .offset(x: 5, y: 7)
        }
        .frame(width: EmeraldDesign.taskboardSize.width, height: EmeraldDesign.taskboardSize.height, alignment: .topLeading)
        .environment(\.colorScheme, .light)
    }

}

/// Input "apa yang mau kamu lakukan hari ini?" + tombol add task — Frame 11.
struct AddTaskBar: View {
    @Environment(\.modelContext) private var modelContext
    @State private var title = ""
    var compact = false

    var body: some View {
        HStack(spacing: 8) {
            ZStack(alignment: .leading) {
                if title.isEmpty {
                    Text("apa yang mau kamu lakukan hari ini?")
                        .font(.system(size: 10))
                        .tracking(-0.4)
                        .foregroundStyle(fig(0.659, 0.659, 0.659))
                        .lineLimit(1)
                        .allowsHitTesting(false)
                }
                TextField("", text: $title)
                    .textFieldStyle(.plain)
                    .font(.system(size: 11))
                    .foregroundStyle(Color.black)
                    .onSubmit(add)
            }
            // Tombol "add task" — Frame 9.
            Button(action: add) {
                Text("add task")
                    .font(.system(size: 8, weight: .medium))
                    .tracking(-0.32)
                    .foregroundStyle(.white)
                    .padding(.horizontal, 12)
                    .padding(.vertical, compact ? 5 : 6)
                    .background {
                        Capsule()
                            .fill(
                                LinearGradient(
                                    colors: [fig(0, 0, 0), fig(0.279, 0.279, 0.279)],
                                    startPoint: UnitPoint(x: 0.5, y: 0.848), endPoint: UnitPoint(x: 0.5, y: 0.021)
                                )
                                .shadow(.inner(color: fig(0.333, 0.308, 0.295, 0.25), radius: 1.5, y: -6))
                                .shadow(.inner(color: fig(1, 1, 1, 0.25), radius: 2, y: -3))
                            )
                            .overlay(Capsule().strokeBorder(Color.white.opacity(0.1), lineWidth: 1))
                            .shadow(color: .black.opacity(0.25), radius: 5, y: 4)
                            .shadow(color: fig(1, 0.406, 0.363, 0.05), radius: 7, y: 5)
                    }
            }
            .buttonStyle(.plain)
        }
        .padding(.leading, 14)
        .padding(.trailing, 4)
        .padding(.vertical, 4)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .background(Color.white, in: Capsule())
        .environment(\.colorScheme, .light)
    }

    private func add() {
        let text = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        withAnimation { modelContext.insert(TodoItem(title: text, dueDate: Calendar.current.startOfDay(for: Date()))) }
        E2E.log("todo added \(text)")
        title = ""
    }
}

/// Satu baris tugas — Frame 10.
struct TaskboardRow: View {
    @Bindable var todo: TodoItem
    var width: CGFloat = 241
    var compact = false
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
                        Circle().strokeBorder(todo.priority == .high ? Color(hex: "FF6B5D") : fig(0.851, 0.851, 0.851), lineWidth: 1)
                    }
                }
                .frame(width: 15, height: 15)
                .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .help(todo.isDone ? "Tandai belum selesai" : "Tandai selesai")

            TextField("", text: $todo.title)
                .textFieldStyle(.plain)
                .font(.system(size: compact ? 12 : 14, weight: .semibold))
                .tracking(compact ? -0.48 : -0.56)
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
                // Label Menu macOS hanya menggambar Image/Text, jadi ikon vektor dirender ke gambar dulu.
                Image(nsImage: KebabIcon.image)
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()
        }
        .padding(compact ? 8 : 12)
        .frame(width: width, alignment: .leading)
        .background(Color.white, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
    }

    private static func day(offset: Int) -> Date? {
        let cal = Calendar.current
        return cal.date(byAdding: .day, value: offset, to: cal.startOfDay(for: Date()))
    }
}

/// Ikon tiga titik — Frame (12×12): titik Ø0.667 + stroke 1 pt round, warna #686868.
private struct KebabIcon: View {
    var body: some View {
        Canvas { context, _ in
            let color = fig(0.408, 0.408, 0.408)
            for centerY in [2.1667, 6.0, 9.8333] {
                let d = 0.6667 + 1.0
                context.fill(Path(ellipseIn: CGRect(x: 6 - d / 2, y: centerY - d / 2, width: d, height: d)), with: .color(color))
            }
        }
        .frame(width: 12, height: 12)
        .contentShape(Rectangle())
    }

    /// Versi gambar (2×) untuk dipakai sebagai label Menu.
    @MainActor static let image: NSImage = {
        let renderer = ImageRenderer(content: KebabIcon())
        renderer.scale = 2
        let image = renderer.nsImage ?? NSImage(size: NSSize(width: 12, height: 12))
        image.size = NSSize(width: 12, height: 12)
        return image
    }()
}

// MARK: - Photodump

struct PhotodumpWidget: View {
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \GalleryPhoto.createdAt, order: .reverse) private var photos: [GalleryPhoto]
    @State private var index = 0
    @State private var isDropTargeted = false
    @State private var slideshow = false

    /// Favorit duluan, lalu yang terbaru.
    private var ordered: [GalleryPhoto] {
        photos.filter(\.isFavorite) + photos.filter { !$0.isFavorite }
    }

    private var current: Int { ordered.isEmpty ? 0 : min(index, ordered.count - 1) }

    var body: some View {
        let list = ordered
        let photo = list.isEmpty ? nil : list[current]

        ZStack(alignment: .topLeading) {
            // Slider samping — Rectangle 19 / 43 / 20 (di belakang bingkai).
            slider(count: list.count)
                .offset(x: 278, y: 100)

            // Lapisan bawah (ketebalan bingkai) — Rectangle 11.
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .fill(LinearGradient(
                    colors: [fig(0.851, 0.851, 0.851), fig(0.451, 0.451, 0.451)],
                    startPoint: UnitPoint(x: 0.552, y: 1.097), endPoint: UnitPoint(x: 0.463, y: 0.175)
                ))
                .emeraldDropShadow()
                .place(30, 39, 248, 242)

            // Bingkai — Rectangle 12.
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .fill(fig(0.851, 0.851, 0.851))
                .emeraldDropShadow()
                .place(30, 29, 248, 238)

            // Layar gelap — Rectangle 13 (keempat sudut 18, dua inner shadow).
            RoundedRectangle(cornerRadius: 18, style: .circular)
                .fill(
                    LinearGradient(colors: [fig(0.024, 0.024, 0.024), fig(0.246, 0.246, 0.246)], startPoint: .bottom, endPoint: .top)
                        .shadow(.inner(color: .black.opacity(0.25), radius: 7, y: 4))
                        .shadow(.inner(color: .black.opacity(0.25), radius: 7, y: 4))
                )
                .place(33, 32, 242, 187)

            // Foto — Rectangle 48 (sudut 8, alas #D9D9D9). Ukurannya mengikuti rasio foto
            // (utuh, tidak terpotong), maksimal sebesar area layar, di tengah layar.
            photoView(photo)
                .contentShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                .onTapGesture { openDeskboard(.gallery) }
                .help("Buka Galeri")
                .position(x: 33 + 121, y: 32 + 93.5)
                .animation(.snappy, value: photo?.id)

            // Pantulan cahaya — Vector 4 & 5.
            GlareBand(points: [(0, 186), (122.5, 0), (161, 0), (41, 186)])
                .place(60, 33, 161, 186)
                .allowsHitTesting(false)
            GlareBand(points: [(0, 186), (122.5, 0), (141, 0), (21, 186)])
                .place(114, 33, 141, 186)
                .allowsHitTesting(false)

            if isDropTargeted {
                RoundedRectangle(cornerRadius: 18, style: .circular)
                    .strokeBorder(Color(hex: "FFA245"), style: StrokeStyle(lineWidth: 3, dash: [7, 5]))
                    .place(33, 32, 242, 187)
                    .allowsHitTesting(false)
            }

            // Tombol ◀ ▶ — Rectangle 16/17 + ikon (Frame 12×12).
            PhotoButton(size: CGSize(width: 31, height: 31), orange: false, help: "Foto sebelumnya") {
                step(-1, count: list.count)
            } icon: {
                FigmaPath(data: Self.triangleIcon, offset: CGPoint(x: 2.0, y: 1.483)) // dibalik → x 2.385…10 seperti desain
                    .fill(LinearGradient(colors: [fig(1, 1, 1), fig(0.6, 0.6, 0.6)], startPoint: .top, endPoint: .bottom))
                    .scaleEffect(x: -1, y: 1)
            }
            .offset(x: 41, y: 225)

            PhotoButton(size: CGSize(width: 30, height: 31), orange: false, help: "Foto berikutnya") {
                step(1, count: list.count)
            } icon: {
                FigmaPath(data: Self.triangleIcon, offset: CGPoint(x: 2.667, y: 1.483))
                    .fill(LinearGradient(colors: [fig(1, 1, 1), fig(0.6, 0.6, 0.6)], startPoint: .top, endPoint: .bottom))
            }
            .offset(x: 74, y: 225)

            // Tombol oranye — slideshow otomatis (ikon loop).
            PhotoButton(size: CGSize(width: 30, height: 31), orange: true, help: slideshow ? "Hentikan slideshow" : "Putar slideshow") {
                slideshow.toggle()
            } icon: {
                LoopIcon()
                    .rotationEffect(.degrees(slideshow ? 360 : 0))
                    .animation(slideshow ? .linear(duration: 2.5).repeatForever(autoreverses: false) : .default, value: slideshow)
            }
            .offset(x: 237, y: 225)

            StickerLabel(text: "photodump", colors: [fig(0.627, 0.638, 0), fig(1, 0.635, 0.269)], angle: 7.08)
                .frame(width: 135, height: 46)
                .offset(x: 152, y: 11)
        }
        .frame(width: EmeraldDesign.photodumpSize.width, height: EmeraldDesign.photodumpSize.height, alignment: .topLeading)
        .dropDestination(for: Data.self) { items, _ in
            Task { await importPhotos(items) }
            return true
        } isTargeted: { isDropTargeted = $0 }
        .task(id: slideshow) {
            guard slideshow else { return }
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 5_000_000_000)
                if Task.isCancelled { break }
                step(1, count: ordered.count)
            }
        }
    }

    /// Area maksimum foto di dalam layar (layar 242×187, sisa tepi ±15 pt).
    static let maxPhotoSize = CGSize(width: 212, height: 157)

    @ViewBuilder
    private func photoView(_ photo: GalleryPhoto?) -> some View {
        if let photo, let image = NSImage(data: photo.thumbnailData ?? photo.imageData), image.size.width > 0, image.size.height > 0 {
            let size = Self.fittedSize(for: image.size)
            Image(nsImage: image)
                .resizable()
                .aspectRatio(contentMode: .fit)
                .frame(width: size.width, height: size.height)
                .background(fig(0.851, 0.851, 0.851))
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        } else {
            VStack(spacing: 6) {
                Image(systemName: "photo.badge.plus").font(.system(size: 22))
                Text("Seret foto ke sini").font(.system(size: 11, weight: .medium))
            }
            .foregroundStyle(fig(0.35, 0.35, 0.35))
            .frame(width: 212, height: 143)
            .background(fig(0.851, 0.851, 0.851))
            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        }
    }

    /// Ukuran foto yang pas di area maksimum dengan rasio aslinya.
    static func fittedSize(for imageSize: CGSize) -> CGSize {
        let box = maxPhotoSize
        let aspect = imageSize.width / imageSize.height
        if aspect >= box.width / box.height {
            return CGSize(width: box.width, height: (box.width / aspect).rounded())
        }
        return CGSize(width: (box.height * aspect).rounded(), height: box.height)
    }

    /// Segitiga membulat (path vektor ikon tombol, 7.615×9.033).
    static let triangleIcon = "M 7.074 3.5314 L 1.7913 0.1814 C 1.4313 -0.0466 0.976 -0.0606 0.604 0.1447 C 0.2313 0.3501 0 0.7414 0 1.1667 L 0 7.8661 C 0 8.2914 0.2313 8.6834 0.604 8.8881 C 0.7793 8.9847 0.9733 9.0327 1.1667 9.0327 C 1.384 9.0327 1.6013 8.9721 1.792 8.8514 L 7.074 5.5021 C 7.4133 5.2867 7.6153 4.9187 7.6153 4.5167 C 7.6153 4.1147 7.4127 3.7467 7.074 3.5314 Z"

    private func step(_ delta: Int, count: Int) {
        guard count > 0 else { return }
        withAnimation(.snappy) { index = (current + delta + count) % count }
    }

    /// Slider oranye di sisi kanan bingkai: tutup oranye menunjukkan posisi foto, seret untuk menggulir.
    private func slider(count: Int) -> some View {
        let height: CGFloat = 102
        let thumbY = count > 1 ? (height - 4) * CGFloat(current) / CGFloat(count - 1) : 0
        return ZStack(alignment: .topLeading) {
            UnevenRoundedRectangle(bottomTrailingRadius: 4, topTrailingRadius: 2, style: .circular)
                .fill(
                    LinearGradient(
                        colors: [fig(1, 0.349, 0.047), fig(1, 0.837, 0.556)],
                        startPoint: UnitPoint(x: 0.5, y: 0.848), endPoint: UnitPoint(x: 0.5, y: 0.021)
                    )
                    .shadow(.inner(color: fig(0.434, 0.153, 0.002, 0.25), radius: 1.5, y: -6))
                    .shadow(.inner(color: fig(1, 1, 1, 0.25), radius: 2, y: -3))
                )
                .overlay(
                    UnevenRoundedRectangle(bottomTrailingRadius: 4, topTrailingRadius: 2, style: .circular)
                        .strokeBorder(Color.white.opacity(0.1), lineWidth: 1)
                )
                .frame(width: 15, height: height)
            // Rectangle 20 — bayangan tipis di tepi kiri.
            Rectangle()
                .fill(Color.black.opacity(0.08).shadow(.inner(color: fig(0.434, 0.153, 0.002, 0.25), radius: 1.5, y: -6)))
                .frame(width: 3, height: height)
            // Rectangle 43 — tutup oranye (penanda posisi).
            UnevenRoundedRectangle(bottomTrailingRadius: 2, topTrailingRadius: 2, style: .circular)
                .fill(fig(0.988, 0.362, 0.093))
                .frame(width: 15, height: 4)
                .offset(y: thumbY)
                .animation(.snappy, value: thumbY)
        }
        .frame(width: 15, height: height, alignment: .topLeading)
        .contentShape(Rectangle())
        .gesture(
            DragGesture(minimumDistance: 0)
                .onChanged { value in
                    guard count > 1 else { return }
                    let fraction = min(max(value.location.y / height, 0), 1)
                    index = Int((fraction * CGFloat(count - 1)).rounded())
                }
        )
        .help(count > 1 ? "Geser untuk menelusuri foto (\(current + 1)/\(count))" : "Galeri")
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

/// Tombol bulat photodump — gradien gelap (atau oranye) dengan inner shadow & bayangan (Rectangle 16/17).
private struct PhotoButton<Icon: View>: View {
    let size: CGSize
    let orange: Bool
    let help: String
    let action: () -> Void
    @ViewBuilder let icon: () -> Icon

    var body: some View {
        Button(action: action) {
            ZStack(alignment: .topLeading) {
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: orange
                                ? [fig(0.511, 0.214, 0.106), fig(1, 0.349, 0.047)]
                                : [fig(0, 0, 0), fig(0.279, 0.279, 0.279)],
                            startPoint: UnitPoint(x: 0.5, y: 0.848), endPoint: UnitPoint(x: 0.5, y: 0.021)
                        )
                        .shadow(.inner(color: orange ? fig(0.95, 0.794, 0.525, 0.25) : fig(0.333, 0.308, 0.295, 0.25), radius: 1.5, y: -6))
                        .shadow(.inner(color: fig(1, 1, 1, 0.25), radius: 2, y: -3))
                    )
                    .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(Color.white.opacity(0.1), lineWidth: 1))
                    .shadow(color: .black.opacity(0.25), radius: 5, y: 4)
                    .shadow(color: fig(1, 0.406, 0.363, 0.05), radius: 7, y: 5)
                    .frame(width: size.width, height: size.height)
                icon()
                    .frame(width: 12, height: 12)
                    .offset(x: (size.width - 12) / 2 + (size.width == 31 ? -0.5 : 0), y: 10)
            }
            .frame(width: size.width, height: size.height, alignment: .topLeading)
            .contentShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        }
        .buttonStyle(.plain)
        .help(help)
    }
}

/// Ikon loop tombol oranye — 6 path vektor (stroke 1 pt, gradien putih → #BABABA).
private struct LoopIcon: View {
    private static let parts: [(String, CGPoint)] = [
        ("M 2.2347 0 L 1.9627 1.9633 L 0 1.692", CGPoint(x: 8.517, y: 2.203)),
        ("M 0 1.8187 C 0.2767 1.26 0.4473 0.6447 0.4893 0", CGPoint(x: 10.334, y: 6.322)),
        ("M 0 0.9467 C 0.624 0.742 1.1867 0.4167 1.664 0", CGPoint(x: 7.51, y: 9.645)),
        ("M 0.9327 1.636 C 0.524 1.1653 0.2033 0.6127 0 0", CGPoint(x: 1.415, y: 7.53)),
        ("M 1.8493 0.4953 C 1.194 0.4553 0.5673 0.282 0 0", CGPoint(x: 3.85, y: 10.329)),
        ("M 0 4.4893 C 0.1767 1.9807 2.2673 0 4.8213 0 C 6.842 0 8.5727 1.24 9.2947 3", CGPoint(x: 1.179, y: 1.167))
    ]

    var body: some View {
        ZStack(alignment: .topLeading) {
            ForEach(0..<Self.parts.count, id: \.self) { index in
                FigmaPath(data: Self.parts[index].0, offset: Self.parts[index].1)
                    .stroke(
                        LinearGradient(colors: [fig(1, 1, 1), fig(0.727, 0.727, 0.727)], startPoint: .top, endPoint: .bottom),
                        style: StrokeStyle(lineWidth: 1, lineCap: .round, lineJoin: .round)
                    )
            }
        }
        .frame(width: 12, height: 12)
    }
}

/// Pita cahaya diagonal — path vektor Figma, isi gradien putih (α1) → #3F3F3F (α0), opacity 10%.
private struct GlareBand: View {
    let points: [(CGFloat, CGFloat)]

    var body: some View {
        Path { path in
            guard let first = points.first else { return }
            path.move(to: CGPoint(x: first.0, y: first.1))
            for point in points.dropFirst() { path.addLine(to: CGPoint(x: point.0, y: point.1)) }
            path.closeSubpath()
        }
        .fill(LinearGradient(colors: [fig(1, 1, 1), fig(0.247, 0.247, 0.247, 0)], startPoint: .top, endPoint: .bottom))
        .opacity(0.1)
    }
}

// MARK: - Calendar

/// Widget kalender — perangkat abu dengan panel hitam→oranye (jam, hari, cuaca, tanggal)
/// dan daftar acara Google Calendar di sisi kanan. Origin = (-3, 25) pada frame desain.
struct CalendarDeviceWidget: View {
    @EnvironmentObject private var calendar: GoogleCalendarService
    @EnvironmentObject private var weather: WeatherService
    @Environment(\.openURL) private var openURL

    private var events: [CalendarEvent] {
        calendar.upcomingEvents.filter { $0.end > Date() }.prefix(4).map { $0 }
    }

    var body: some View {
        ZStack(alignment: .topLeading) {
            // Badan bawah (ketebalan) — Rectangle 20.
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .fill(fig(0.851, 0.851, 0.851))
                .emeraldDropShadow()
                .place(40, 51, 405, 222)
            // Badan atas — Rectangle 21.
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .fill(fig(0.851, 0.851, 0.851))
                .emeraldDropShadow()
                .place(40, 35, 405, 222)

            // "Kaki" kecil di sisi bawah — Rectangle 45/47/46.
            ForEach([CGFloat(64), 95, 393], id: \.self) { x in
                Capsule()
                    .fill(
                        LinearGradient(
                            colors: [fig(0.851, 0.851, 0.851), fig(0.451, 0.451, 0.451)],
                            startPoint: UnitPoint(x: 0.5, y: 2.221), endPoint: UnitPoint(x: 0.5, y: -0.612)
                        )
                        .shadow(.inner(color: .black.opacity(0.15), radius: 1.5, y: 2))
                    )
                    .place(x, 260, 28, 9)
            }

            panel.offset(x: 44, y: 39)

            // Daftar acara — Frame 22 + Rectangle 44.
            VStack(alignment: .leading, spacing: 6) {
                if !calendar.isSignedIn {
                    eventRow(title: calendar.isConfigured ? "Connect Google" : "Google belum diatur", time: "") {
                        Task { await calendar.signIn() }
                    }
                } else if events.isEmpty {
                    eventRow(title: "No events", time: "") { openDeskboard(.calendar) }
                } else {
                    ForEach(events) { event in
                        eventRow(title: event.title, time: timeLabel(event)) {
                            if let link = event.link, let url = URL(string: link) { openURL(url) }
                        }
                    }
                }
            }
            .frame(width: 172, alignment: .topLeading)
            .offset(x: 261, y: 48)

            StickerLabel(text: "calendar", colors: [fig(0.627, 0.638, 0), fig(1, 0.635, 0.269)], angle: -3.39)
                .frame(width: 100.6, height: 35.8)
                .offset(x: 206, y: 12)
        }
        .frame(width: EmeraldDesign.calendarSize.width, height: EmeraldDesign.calendarSize.height, alignment: .topLeading)
        .onAppear { weather.refreshIfNeeded() }
    }

    /// Panel kiri — Rectangle 41/42 (gradien hitam → oranye, dua inner shadow) + teks overlay.
    private var panel: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            ZStack(alignment: .topLeading) {
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(
                        LinearGradient(
                            stops: [
                                .init(color: .black, location: 0),
                                .init(color: .black, location: 0.4065),
                                .init(color: fig(0.7, 0.244, 0.033), location: 1)
                            ],
                            startPoint: .bottom, endPoint: .top
                        )
                        .shadow(.inner(color: .black.opacity(0.25), radius: 7, y: 4))
                        .shadow(.inner(color: .black.opacity(0.25), radius: 7, y: 4))
                    )
                    .frame(width: 204, height: 214)

                // Cuaca (blend overlay) — Frame ikon awan, "cloudy", "29°C".
                Group {
                    weatherIcon.offset(x: 10, y: 14)
                    Text(weather.condition ?? (weather.isAuthorized ? "…" : "weather"))
                        .font(.system(size: 14.53, weight: .semibold))
                        .tracking(-0.58)
                        .offset(x: 10, y: 25)
                    Text(weather.temperature.map { "\(Int($0.rounded()))°C" } ?? "--°C")
                        .font(.system(size: 14.53, weight: .semibold))
                        .tracking(-0.58)
                        .offset(x: 10, y: 40)
                    // Jam & hari — rata kanan.
                    VStack(alignment: .trailing, spacing: -9) {
                        Text(Fmt.date(context.date, "HH:mm", locale: Fmt.english))
                        Text(Fmt.date(context.date, "EEE", locale: Fmt.english).lowercased())
                    }
                    .font(.system(size: 24.53, weight: .semibold))
                    .tracking(-0.98)
                    .frame(width: 100, alignment: .trailing)
                    .offset(x: 95, y: 10)
                }
                .foregroundStyle(.white)
                .blendMode(.overlay)

                // Tanggal besar — "02" & "DEC".
                Text(Fmt.date(context.date, "dd", locale: Fmt.english))
                    .font(.system(size: 64.59, weight: .bold))
                    .tracking(-3.23)
                    .foregroundStyle(.white)
                    .fixedSize()
                    .offset(x: 6, y: 104)
                Text(Fmt.date(context.date, "MMM", locale: Fmt.english).uppercased())
                    .font(.system(size: 37.26, weight: .bold))
                    .tracking(-1.86)
                    .foregroundStyle(fig(0.352, 0.352, 0.352))
                    .fixedSize()
                    .offset(x: 10, y: 165)
            }
            .frame(width: 204, height: 214, alignment: .topLeading)
            .compositingGroup()
            .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        }
        .contentShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .onTapGesture { weather.refreshIfNeeded(force: true) }
        .help(weather.isAuthorized ? "Klik untuk memperbarui cuaca" : "Klik untuk mengizinkan lokasi (cuaca)")
    }

    @ViewBuilder
    private var weatherIcon: some View {
        if weather.symbol == "cloud.fill" {
            // Ikon awan asli dari desain (path vektor Figma).
            FigmaPath(data: "M 10.2323 3.3647 C 9.047 2.8964 7.55 3.1111 6.3185 4.1967 C 6.513 3.2083 8.0972 1.949 9.7392 2.0284 C 9.0291 0.8143 7.7162 0 6.2439 0 C 4 0 2.1753 1.8317 2.1753 4.0833 C 2.1753 4.1806 2.1792 4.2778 2.1878 4.3766 C 0.9083 4.7017 -0.0281 5.8808 0.0006 7.2598 C 0.017 8.0376 0.3343 8.7617 0.8935 9.3007 C 1.438 9.8249 2.1481 10.1111 2.8885 10.1111 L 8.956 10.1111 C 10.8794 10.1111 12.4435 8.5416 12.4435 6.6103 C 12.4412 5.1644 11.5639 3.8912 10.2323 3.3647 Z", offset: CGPoint(x: 0.779, y: 1.556))
                .fill(Color.white)
                .frame(width: 14, height: 14)
        } else {
            Image(systemName: weather.symbol)
                .font(.system(size: 12, weight: .semibold))
                .frame(width: 14, height: 14)
        }
    }

    private func eventRow(title: String, time: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack {
                Text(title)
                    .font(.system(size: 12, weight: .semibold))
                    .tracking(-0.48)
                    .foregroundStyle(.black)
                    .lineLimit(1)
                Spacer(minLength: 6)
                Text(time)
                    .font(.system(size: 10))
                    .tracking(-0.4)
                    .foregroundStyle(fig(0.307, 0.307, 0.307))
            }
            .padding(12)
            .frame(width: 172, height: 39)
            .background(Color.white, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            .overlay(alignment: .topLeading) {
                UnevenRoundedRectangle(bottomTrailingRadius: 10, topTrailingRadius: 10, style: .circular)
                    .fill(fig(1, 0.404, 0.067))
                    .frame(width: 4, height: 20)
                    .offset(y: 10)
            }
            .contentShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        }
        .buttonStyle(.plain)
    }

    private func timeLabel(_ event: CalendarEvent) -> String {
        if event.isAllDay { return "all day" }
        if Calendar.current.isDateInToday(event.start) { return Fmt.date(event.start, "HH:mm", locale: Fmt.english) }
        return Fmt.date(event.start, "EEE HH:mm", locale: Fmt.english).lowercased()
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
