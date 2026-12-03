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

/// Isi panel notch — memakai komponen & gaya yang sama dengan widget desain Figma
/// (dial pomodoro, cincin tick oranye, toggle focus/rest, tombol play oranye, kartu taskboard).
struct NotchView: View {
    @ObservedObject var model: NotchModel
    @EnvironmentObject private var pomodoro: PomodoroEngine
    @EnvironmentObject private var calendar: GoogleCalendarService
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \TodoItem.createdAt, order: .reverse) private var allTodos: [TodoItem]

    private let orange = fig(1, 0.349, 0.047)

    private var visibleTodos: [TodoItem] {
        let cal = Calendar.current
        let tomorrow = cal.date(byAdding: .day, value: 1, to: cal.startOfDay(for: Date())) ?? Date()
        return allTodos
            .filter { todo in
                if todo.isDone { return todo.completedAt.map(cal.isDateInToday) ?? false }
                return todo.dueDate.map { $0 < tomorrow } ?? true
            }
            .sorted { lhs, rhs in
                if lhs.isDone != rhs.isDone { return !lhs.isDone }
                if lhs.priorityRaw != rhs.priorityRaw { return lhs.priorityRaw > rhs.priorityRaw }
                return (lhs.dueDate ?? .distantFuture) < (rhs.dueDate ?? .distantFuture)
            }
    }

    private var openCount: Int { visibleTodos.filter { !$0.isDone }.count }

    private var isTimerActive: Bool {
        pomodoro.isRunning || pomodoro.remaining < pomodoro.state.phaseDuration || pomodoro.isAlarmRinging
    }

    private var nextEvent: CalendarEvent? {
        calendar.upcomingEvents.first { $0.end > Date() && $0.occurs(on: Date()) }
    }

    var body: some View {
        let size = model.visibleSize
        ZStack(alignment: .top) {
            NotchShape(bottomRadius: model.isExpanded ? 30 : 11)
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
            // Kiri: cincin tick mini (seperti dial) / lonceng saat alarm / jumlah tugas.
            HStack(spacing: 5) {
                if pomodoro.isAlarmRinging {
                    Image(systemName: "bell.fill")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(orange)
                        .symbolEffect(.bounce, options: .repeating, value: pomodoro.isAlarmRinging)
                } else if isTimerActive {
                    PomodoroTickRing(elapsed: pomodoro.progress, tickLength: 2.5, spacing: 2.6, lineWidth: 1)
                        .frame(width: 16, height: 16)
                } else {
                    Image(systemName: "checklist").font(.system(size: 11, weight: .semibold))
                    Text("\(openCount)").font(.system(size: 12, weight: .semibold)).monospacedDigit()
                }
            }
            .frame(width: NotchModel.sideWidth, alignment: .center)

            Spacer(minLength: model.notchSize.width)

            // Kanan: sisa waktu (oranye, berkedip saat alarm) atau jam.
            Group {
                if isTimerActive {
                    PomodoroTimeText(size: 12)
                        .foregroundStyle(orange)
                } else {
                    TimelineView(.periodic(from: .now, by: 30)) { context in
                        Text(Fmt.date(context.date, "HH:mm", locale: Fmt.english))
                            .font(.system(size: 12, weight: .semibold))
                            .monospacedDigit()
                    }
                }
            }
            .frame(width: NotchModel.sideWidth, alignment: .center)
        }
        .padding(.horizontal, NotchModel.ear)
        .frame(height: model.notchSize.height)
    }

    // MARK: Expanded

    private var expanded: some View {
        VStack(alignment: .leading, spacing: 10) {
            // Baris atas sejajar notch (tengah = kamera).
            HStack {
                if pomodoro.isAlarmRinging {
                    Label("Waktu habis!", systemImage: "bell.fill")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(orange)
                } else {
                    Text(Fmt.date(Date(), "EEE, d MMM", locale: Fmt.english))
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.7))
                }
                Spacer()
                Button { openDeskboard(.todo) } label: {
                    Image(systemName: "macwindow").font(.system(size: 12, weight: .semibold))
                }
                .buttonStyle(.plain)
                .foregroundStyle(.white.opacity(0.7))
                .help("Buka jendela Deskboard")
            }
            .frame(height: max(model.notchSize.height, 24))
            .padding(.horizontal, 32)

            HStack(alignment: .top, spacing: 18) {
                dial
                taskCard
            }
            .padding(.horizontal, 26)
            .padding(.bottom, 18)
        }
    }

    /// Dial pomodoro mini — piringan abu (Ellipse 4), muka gelap (Ellipse 5), cincin tick (Ellipse 12).
    private var dial: some View {
        ZStack {
            Circle().fill(fig(0.851, 0.851, 0.851))
            Circle()
                .fill(
                    LinearGradient(colors: [fig(0.024, 0.024, 0.024), fig(0.246, 0.246, 0.246)], startPoint: .bottom, endPoint: .top)
                        .shadow(.inner(color: .black.opacity(0.25), radius: 7, y: 4))
                )
                .padding(6)
            PomodoroTickRing(elapsed: pomodoro.progress, tickLength: 4, spacing: 6)
                .padding(10)

            VStack(spacing: 6) {
                if pomodoro.isAlarmRinging {
                    Text("waktu habis")
                        .font(.system(size: 10, weight: .semibold))
                        .tracking(-0.4)
                        .foregroundStyle(orange)
                        .frame(height: 22)
                } else {
                    PomodoroModeToggle()
                }
                PomodoroTimeText(size: 32)
                HStack(spacing: 8) {
                    if pomodoro.isAlarmRinging {
                        Button { pomodoro.stopAlarm() } label: {
                            Text("Stop")
                                .font(.system(size: 12, weight: .bold))
                                .foregroundStyle(.white)
                                .frame(width: 66, height: 30)
                                .background(
                                    LinearGradient(colors: [fig(1, 0.349, 0.047), fig(1, 0.837, 0.556)],
                                                   startPoint: UnitPoint(x: 0.5, y: 0.848), endPoint: UnitPoint(x: 0.5, y: 0.021)),
                                    in: Capsule()
                                )
                        }
                        .buttonStyle(.plain)
                        .help("Matikan alarm")
                    } else {
                        PlayPauseButton(isRunning: pomodoro.isRunning) { pomodoro.toggle() }
                            .scaleEffect(0.8)
                            .frame(width: 53, height: 31)
                        Button { pomodoro.reset() } label: {
                            ResetIcon().padding(4).contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .help("Ulang timer")
                    }
                }
            }
        }
        .frame(width: 176, height: 176)
    }

    /// Kartu taskboard — Rectangle 7 (gradien #D9D9D9 → #E5E5E5), baris putih, input add task.
    private var taskCard: some View {
        let width: CGFloat = 340
        return VStack(alignment: .leading, spacing: 5) {
            HStack {
                StickerLabel(text: "taskboard", colors: [fig(0.627, 0.638, 0), fig(1, 0.635, 0.269)], angle: -6)
                    .scaleEffect(0.6, anchor: .leading)
                    .frame(width: 80, height: 20, alignment: .leading)
                Spacer()
                Text(Fmt.date(Date(), "d MMM yyyy", locale: Fmt.english))
                    .font(.system(size: 10))
                    .tracking(-0.4)
                    .foregroundStyle(fig(0.307, 0.307, 0.307))
            }
            .frame(height: 20)

            if let event = nextEvent {
                eventRow(event, width: width - 16)
            }

            ScrollView {
                VStack(spacing: 5) {
                    if visibleTodos.isEmpty {
                        Text("Semua beres 🎉")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(fig(0.45, 0.45, 0.45))
                            .padding(.vertical, 8)
                    }
                    ForEach(visibleTodos.prefix(6)) { todo in
                        TaskboardRow(todo: todo, width: width - 16, compact: true) {
                            withAnimation { modelContext.delete(todo) }
                        }
                    }
                }
            }
            .scrollIndicators(.never)

            AddTaskBar(compact: true)
                .frame(height: 28)
        }
        .padding(8)
        .frame(width: width, height: 176, alignment: .topLeading)
        .background(
            LinearGradient(colors: [fig(0.851, 0.851, 0.851), fig(0.897, 0.897, 0.897)], startPoint: .top, endPoint: .bottom),
            in: RoundedRectangle(cornerRadius: 10, style: .continuous)
        )
        .environment(\.colorScheme, .light)
    }

    /// Baris acara — gaya Frame 22 widget kalender (kartu putih + garis oranye).
    private func eventRow(_ event: CalendarEvent, width: CGFloat) -> some View {
        HStack {
            Text(event.title)
                .font(.system(size: 12, weight: .semibold))
                .tracking(-0.48)
                .foregroundStyle(.black)
                .lineLimit(1)
            Spacer(minLength: 6)
            Text(event.isAllDay ? "all day" : Fmt.date(event.start, "HH:mm", locale: Fmt.english))
                .font(.system(size: 10))
                .tracking(-0.4)
                .foregroundStyle(fig(0.307, 0.307, 0.307))
        }
        .padding(.horizontal, 12)
        .frame(width: width, height: 28)
        .background(Color.white, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        .overlay(alignment: .leading) {
            UnevenRoundedRectangle(bottomTrailingRadius: 10, topTrailingRadius: 10, style: .circular)
                .fill(fig(1, 0.404, 0.067))
                .frame(width: 4, height: 16)
        }
    }
}
