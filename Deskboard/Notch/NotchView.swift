import SwiftData
import SwiftUI

/// Bentuk notch: atas rata (menyatu dengan tepi layar), "telinga" melengkung di sudut atas,
/// sudut bawah membulat.
struct NotchShape: Shape {
    var bottomRadius: CGFloat
    var ear: CGFloat = NotchModel.ear

    var animatableData: CGFloat {
        get { bottomRadius }
        set { bottomRadius = newValue }
    }

    func path(in rect: CGRect) -> Path {
        let w = rect.width, h = rect.height, e = ear
        let r = min(bottomRadius, (h - e) / 2, (w - 2 * e) / 2)
        var path = Path()
        path.move(to: CGPoint(x: 0, y: 0))
        path.addQuadCurve(to: CGPoint(x: e, y: e), control: CGPoint(x: e, y: 0))
        path.addLine(to: CGPoint(x: e, y: h - r))
        path.addQuadCurve(to: CGPoint(x: e + r, y: h), control: CGPoint(x: e, y: h))
        path.addLine(to: CGPoint(x: w - e - r, y: h))
        path.addQuadCurve(to: CGPoint(x: w - e, y: h - r), control: CGPoint(x: w - e, y: h))
        path.addLine(to: CGPoint(x: w - e, y: e))
        path.addQuadCurve(to: CGPoint(x: w, y: 0), control: CGPoint(x: w - e, y: 0))
        path.closeSubpath()
        return path
    }
}

/// Isi panel notch.
struct NotchView: View {
    @ObservedObject var model: NotchModel
    @EnvironmentObject private var pomodoro: PomodoroEngine
    @EnvironmentObject private var calendar: GoogleCalendarService
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \TodoItem.createdAt, order: .reverse) private var allTodos: [TodoItem]
    @State private var newTask = ""

    /// Warna aksen dari desain Figma (tombol play pomodoro).
    private let orange = LinearGradient(
        colors: [Color(red: 1, green: 0.349, blue: 0.047), Color(red: 1, green: 0.837, blue: 0.556)],
        startPoint: .bottom, endPoint: .top
    )
    private let orangeSolid = Color(red: 1, green: 0.42, blue: 0.12)

    private var todayTodos: [TodoItem] {
        let cal = Calendar.current
        let tomorrow = cal.date(byAdding: .day, value: 1, to: cal.startOfDay(for: Date())) ?? Date()
        return allTodos
            .filter { !$0.isDone && ($0.dueDate.map { $0 < tomorrow } ?? true) }
            .sorted { lhs, rhs in
                if lhs.priorityRaw != rhs.priorityRaw { return lhs.priorityRaw > rhs.priorityRaw }
                return (lhs.dueDate ?? .distantFuture) < (rhs.dueDate ?? .distantFuture)
            }
    }

    private var isTimerActive: Bool {
        pomodoro.isRunning || pomodoro.remaining < pomodoro.state.phaseDuration
    }

    var body: some View {
        let size = model.visibleSize
        ZStack(alignment: .top) {
            NotchShape(bottomRadius: model.isExpanded ? 28 : 11)
                .fill(Color.black)
                .shadow(color: .black.opacity(model.isExpanded ? 0.45 : 0), radius: 18, y: 10)

            if model.isExpanded {
                expanded
                    .transition(.opacity.combined(with: .scale(scale: 0.96, anchor: .top)))
            } else {
                collapsed
                    .transition(.opacity)
            }
        }
        .frame(width: size.width, height: size.height)
        .contentShape(NotchShape(bottomRadius: 20))
        .onTapGesture { NotchController.shared.setExpanded(!model.isExpanded) }
        .frame(width: NotchController.canvas.width, height: NotchController.canvas.height, alignment: .top)
        .animation(.spring(response: 0.36, dampingFraction: 0.82), value: model.isExpanded)
        .foregroundStyle(.white)
    }

    // MARK: Collapsed

    private var collapsed: some View {
        HStack(spacing: 0) {
            // Kiri: progres pomodoro atau jumlah tugas.
            HStack(spacing: 5) {
                if isTimerActive {
                    ZStack {
                        Circle().stroke(Color.white.opacity(0.15), lineWidth: 2.5)
                        Circle()
                            .trim(from: 0, to: max(0.001, 1 - pomodoro.progress))
                            .stroke(orangeSolid, style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
                            .rotationEffect(.degrees(-90))
                    }
                    .frame(width: 13, height: 13)
                } else {
                    Image(systemName: "checklist").font(.system(size: 11, weight: .semibold))
                    Text("\(todayTodos.count)").font(.system(size: 12, weight: .semibold)).monospacedDigit()
                }
            }
            .frame(width: NotchModel.sideWidth, alignment: .center)

            Spacer(minLength: model.notchSize.width)

            // Kanan: sisa waktu pomodoro atau jam.
            Group {
                if isTimerActive {
                    Text(Fmt.duration(pomodoro.remaining))
                        .foregroundStyle(orangeSolid)
                } else {
                    TimelineView(.periodic(from: .now, by: 30)) { context in
                        Text(Fmt.time(context.date))
                    }
                }
            }
            .font(.system(size: 12, weight: .semibold))
            .monospacedDigit()
            .frame(width: NotchModel.sideWidth, alignment: .center)
        }
        .padding(.horizontal, NotchModel.ear)
        .frame(height: model.notchSize.height)
    }

    // MARK: Expanded

    private var expanded: some View {
        VStack(alignment: .leading, spacing: 10) {
            // Baris atas sejajar notch: tanggal di kiri, tombol di kanan (tengah = kamera).
            HStack {
                Text(Fmt.date(Date(), "EEEE, d MMM"))
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.7))
                Spacer()
                Button { openDeskboard(.todo) } label: {
                    Image(systemName: "macwindow").font(.system(size: 12, weight: .semibold))
                }
                .buttonStyle(.plain)
                .foregroundStyle(.white.opacity(0.7))
                .help("Buka jendela Deskboard")
            }
            .frame(height: max(model.notchSize.height, 24))
            .padding(.horizontal, 30)

            HStack(alignment: .top, spacing: 18) {
                pomodoroPanel
                Rectangle().fill(Color.white.opacity(0.1)).frame(width: 1)
                tasksPanel
            }
            .padding(.horizontal, 30)
            .padding(.bottom, 16)
        }
    }

    private var pomodoroPanel: some View {
        VStack(spacing: 10) {
            ZStack {
                Circle().stroke(Color.white.opacity(0.1), lineWidth: 6)
                Circle()
                    .trim(from: 0, to: max(0.001, 1 - pomodoro.progress))
                    .stroke(orange, style: StrokeStyle(lineWidth: 6, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .animation(.linear(duration: 1), value: pomodoro.progress)
                VStack(spacing: 0) {
                    Text(Fmt.duration(pomodoro.remaining))
                        .font(.system(size: 22, weight: .bold))
                        .monospacedDigit()
                    Text(pomodoro.phase.title)
                        .font(.system(size: 9, weight: .medium))
                        .foregroundStyle(.white.opacity(0.6))
                }
            }
            .frame(width: 96, height: 96)

            HStack(spacing: 12) {
                notchIconButton("arrow.counterclockwise", help: "Ulang") { pomodoro.reset() }
                Button { pomodoro.toggle() } label: {
                    Image(systemName: pomodoro.isRunning ? "pause.fill" : "play.fill")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(.white)
                        .frame(width: 44, height: 28)
                        .background(orange, in: Capsule())
                }
                .buttonStyle(.plain)
                .help(pomodoro.isRunning ? "Jeda" : "Mulai")
                notchIconButton("forward.end.fill", help: "Lewati fase") { pomodoro.skip() }
            }
        }
        .frame(width: 150)
    }

    private var tasksPanel: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Tugas hari ini")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(.white.opacity(0.6))

            if todayTodos.isEmpty {
                Text("Semua beres 🎉")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(.white.opacity(0.8))
                    .padding(.vertical, 4)
            }
            ForEach(todayTodos.prefix(3)) { todo in
                HStack(spacing: 8) {
                    Button {
                        withAnimation(.snappy) { todo.toggle() }
                    } label: {
                        Circle()
                            .strokeBorder(todo.priority == .high ? orangeSolid : Color.white.opacity(0.45), lineWidth: 1.5)
                            .frame(width: 14, height: 14)
                    }
                    .buttonStyle(.plain)
                    Text(todo.title)
                        .font(.system(size: 13, weight: .medium))
                        .lineLimit(1)
                }
            }

            Spacer(minLength: 0)

            HStack(spacing: 6) {
                Image(systemName: "plus").font(.system(size: 10, weight: .bold)).foregroundStyle(orangeSolid)
                TextField("Tambah tugas… (Enter)", text: $newTask)
                    .textFieldStyle(.plain)
                    .font(.system(size: 12))
                    .onSubmit(addTask)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(Color.white.opacity(0.08), in: Capsule())

            if let event = calendar.upcomingEvents.first(where: { $0.end > Date() }) {
                Label("\(event.title) · \(event.occurs(on: Date()) ? event.timeText : Fmt.relativeDue(event.start))", systemImage: "calendar")
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(.white.opacity(0.6))
                    .lineLimit(1)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func notchIconButton(_ symbol: String, help: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 11, weight: .semibold))
                .frame(width: 28, height: 28)
                .background(Color.white.opacity(0.1), in: Circle())
        }
        .buttonStyle(.plain)
        .help(help)
    }

    private func addTask() {
        let title = newTask.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty else { return }
        modelContext.insert(TodoItem(title: title, dueDate: Calendar.current.startOfDay(for: Date())))
        E2E.log("notch todo added \(title)")
        newTask = ""
    }
}
