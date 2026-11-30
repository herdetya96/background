import AppKit
import SwiftData
import SwiftUI

/// Isi widget yang tampil di lapisan desktop.
struct DesktopWidgetCard: View {
    let kind: DesktopWidgetKind

    var body: some View {
        switch kind {
        case .clock: ClockDesktopWidget()
        case .agenda: AgendaDesktopWidget()
        case .todo: TodoDesktopWidget()
        case .pomodoro: PomodoroDesktopWidget()
        case .focus: FocusDesktopWidget()
        case .sticky: StickyDesktopWidget()
        case .diary: DiaryDesktopWidget()
        case .photo: PhotoDesktopWidget()
        }
    }
}

// MARK: Clock

private struct ClockDesktopWidget: View {
    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            VStack(alignment: .leading, spacing: 2) {
                Text(Fmt.greeting(for: context.date))
                    .font(.headline)
                    .opacity(0.85)
                Text(Fmt.time(context.date))
                    .font(.system(size: 64, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .contentTransition(.numericText())
                Text(Fmt.date(context.date, "EEEE, d MMMM yyyy"))
                    .font(.title3.weight(.medium))
                    .opacity(0.85)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .padding(.horizontal, 8)
            .foregroundStyle(.white)
            .shadow(color: .black.opacity(0.35), radius: 8, y: 2)
        }
    }
}

// MARK: Agenda

private struct AgendaDesktopWidget: View {
    @EnvironmentObject private var calendar: GoogleCalendarService
    @Query(filter: #Predicate<TodoItem> { $0.isDone == false }) private var openTodos: [TodoItem]

    private var upcoming: [CalendarEvent] {
        calendar.upcomingEvents.filter { $0.end > Date() }.prefix(3).map { $0 }
    }

    private var dueToday: Int {
        openTodos.filter { $0.dueDate.map(Calendar.current.isDateInToday) ?? false }.count
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                WidgetHeader(title: "Agenda", symbol: "calendar", tint: AppModule.calendar.tint)
                Spacer()
                if dueToday > 0 {
                    Label("\(dueToday) tugas hari ini", systemImage: "checklist")
                        .font(.caption2.weight(.semibold))
                        .padding(.horizontal, 8).padding(.vertical, 3)
                        .background(Color.green.opacity(0.25), in: Capsule())
                }
            }
            if !calendar.isSignedIn {
                Spacer(minLength: 0)
                Text("Hubungkan Google Calendar di Pengaturan untuk melihat jadwalmu di sini.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                Spacer(minLength: 0)
            } else if upcoming.isEmpty {
                Spacer(minLength: 0)
                Text("Tidak ada acara mendatang ✨").font(.callout).foregroundStyle(.secondary)
                Spacer(minLength: 0)
            } else {
                ForEach(upcoming) { event in
                    HStack(spacing: 10) {
                        RoundedRectangle(cornerRadius: 2)
                            .fill(Color(hex: event.colorHex ?? "FF3B30"))
                            .frame(width: 4)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(event.title).font(.callout.weight(.semibold)).lineLimit(1)
                            Text(event.occurs(on: Date()) ? event.timeText : "\(Fmt.relativeDue(event.start)) · \(event.timeText)")
                                .font(.caption).foregroundStyle(.secondary)
                        }
                    }
                    .frame(height: 32)
                }
                Spacer(minLength: 0)
            }
        }
        .glassCard()
    }
}

// MARK: Todo

private struct TodoDesktopWidget: View {
    @Query(filter: #Predicate<TodoItem> { $0.isDone == false }, sort: \TodoItem.createdAt, order: .reverse)
    private var todos: [TodoItem]

    private var sorted: [TodoItem] {
        todos.sorted { lhs, rhs in
            if lhs.priorityRaw != rhs.priorityRaw { return lhs.priorityRaw > rhs.priorityRaw }
            return (lhs.dueDate ?? .distantFuture) < (rhs.dueDate ?? .distantFuture)
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                WidgetHeader(title: "Tugas", symbol: "checklist", tint: AppModule.todo.tint)
                Spacer()
                Text("\(todos.count) tersisa").font(.caption2).foregroundStyle(.secondary)
            }
            if todos.isEmpty {
                Spacer(minLength: 0)
                Text("Semua beres! 🎉").font(.callout).foregroundStyle(.secondary)
                Spacer(minLength: 0)
            } else {
                ForEach(sorted.prefix(4)) { todo in
                    HStack(spacing: 8) {
                        Button {
                            withAnimation(.snappy) { todo.toggle() }
                            Haptics.success()
                        } label: {
                            Image(systemName: todo.isDone ? "checkmark.circle.fill" : "circle")
                                .font(.title3)
                                .foregroundStyle(todo.priority == .high ? Color.red : AppModule.todo.tint)
                        }
                        .buttonStyle(.plain)
                        Text(todo.title).font(.callout).lineLimit(1)
                        Spacer(minLength: 0)
                        if let due = todo.dueDate {
                            Text(Fmt.relativeDue(due))
                                .font(.caption2)
                                .foregroundStyle(todo.isOverdue ? Color.red : Color.secondary)
                        }
                    }
                }
                Spacer(minLength: 0)
            }
        }
        .glassCard()
    }
}

// MARK: Pomodoro

private struct PomodoroDesktopWidget: View {
    @EnvironmentObject private var pomodoro: PomodoroEngine

    var body: some View {
        VStack(spacing: 8) {
            HStack {
                WidgetHeader(title: pomodoro.phase.title, symbol: "timer", tint: pomodoro.phaseColor)
                Spacer(minLength: 0)
            }
            ZStack {
                Circle().stroke(Color.primary.opacity(0.12), lineWidth: 7)
                Circle()
                    .trim(from: 0, to: pomodoro.progress)
                    .stroke(pomodoro.phaseColor, style: StrokeStyle(lineWidth: 7, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .animation(.linear(duration: 1), value: pomodoro.progress)
                Text(Fmt.duration(pomodoro.remaining))
                    .font(.system(.title2, design: .rounded).weight(.bold))
                    .monospacedDigit()
            }
            .padding(.horizontal, 10)
            Button {
                pomodoro.toggle()
            } label: {
                Label(pomodoro.isRunning ? "Jeda" : "Mulai", systemImage: pomodoro.isRunning ? "pause.fill" : "play.fill")
                    .font(.caption.weight(.semibold))
                    .padding(.horizontal, 14).padding(.vertical, 5)
                    .background(pomodoro.phaseColor.opacity(0.3), in: Capsule())
            }
            .buttonStyle(.plain)
        }
        .glassCard()
    }
}

// MARK: Focus stats

private struct FocusDesktopWidget: View {
    @EnvironmentObject private var pomodoro: PomodoroEngine
    @Query(sort: \FocusSession.endedAt, order: .reverse) private var sessions: [FocusSession]
    @Query(filter: #Predicate<TodoItem> { $0.isDone == true }) private var doneTodos: [TodoItem]

    var body: some View {
        let today = PomodoroEngine.focusSeconds(on: Date(), sessions: sessions)
        let count = sessions.filter { Calendar.current.isDateInToday($0.endedAt) }.count
        let doneToday = doneTodos.filter { $0.completedAt.map(Calendar.current.isDateInToday) ?? false }.count
        let goal = max(1, pomodoro.settings.dailyGoal)

        VStack(alignment: .leading, spacing: 6) {
            WidgetHeader(title: "Fokus Hari Ini", symbol: "chart.bar.fill", tint: .orange)
            Text(Fmt.minutesText(today))
                .font(.system(.title, design: .rounded).weight(.bold))
            ProgressView(value: Double(min(count, goal)), total: Double(goal))
                .tint(.orange)
            Text("\(count)/\(goal) pomodoro").font(.caption).foregroundStyle(.secondary)
            Spacer(minLength: 0)
            HStack(spacing: 12) {
                Label("\(doneToday)", systemImage: "checkmark.circle")
                Label("\(PomodoroEngine.streak(sessions: sessions))", systemImage: "flame.fill")
                    .foregroundStyle(.orange)
            }
            .font(.caption.weight(.semibold))
        }
        .glassCard()
    }
}

// MARK: Sticky

private struct StickyDesktopWidget: View {
    @Query(sort: \StickyNote.updatedAt, order: .reverse) private var notes: [StickyNote]

    private var note: StickyNote? { notes.first(where: \.isPinned) ?? notes.first }

    var body: some View {
        let color = note?.color ?? .yellow
        VStack(alignment: .leading, spacing: 6) {
            Image(systemName: "pin.fill").font(.caption).foregroundStyle(.red)
            Text(note?.text.isEmpty == false ? note!.text : "Tulis catatan di menu Sticky Notes…")
                .font(.system(.callout, design: .rounded))
                .foregroundStyle(color.ink.opacity(note == nil ? 0.5 : 1))
                .lineLimit(7)
            Spacer(minLength: 0)
        }
        .padding(14)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(color.fill, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
        .rotationEffect(.degrees(note?.rotation ?? -2))
        .shadow(color: .black.opacity(0.25), radius: 8, y: 4)
    }
}

// MARK: Diary

private struct DiaryDesktopWidget: View {
    @Query(sort: \DiaryEntry.date, order: .reverse) private var entries: [DiaryEntry]

    private var todayEntry: DiaryEntry? {
        entries.first { Calendar.current.isDateInToday($0.date) }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            WidgetHeader(title: "Diary", symbol: "book.closed.fill", tint: AppModule.diary.tint)
            if let entry = todayEntry {
                Text(entry.mood).font(.system(size: 40))
                Text(entry.title.isEmpty ? "Catatan hari ini" : entry.title)
                    .font(.callout.weight(.semibold)).lineLimit(2)
            } else {
                Spacer(minLength: 0)
                Text("Bagaimana harimu?").font(.headline)
                Text("Klik dua kali untuk menulis ✍️").font(.caption).foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
            Text("\(entries.count) catatan").font(.caption2).foregroundStyle(.secondary)
        }
        .glassCard()
    }
}

// MARK: Photo

private struct PhotoDesktopWidget: View {
    @Query(sort: \GalleryPhoto.createdAt, order: .reverse) private var photos: [GalleryPhoto]

    private var photo: GalleryPhoto? { photos.first(where: \.isFavorite) ?? photos.first }

    var body: some View {
        ZStack {
            if let data = photo?.thumbnailData ?? photo?.imageData, let image = NSImage(data: data) {
                Image(nsImage: image)
                    .resizable()
                    .scaledToFill()
            } else {
                VisualEffectBlur()
                VStack(spacing: 6) {
                    Image(systemName: "photo.on.rectangle.angled").font(.largeTitle)
                    Text("Tambah foto di Galeri").font(.caption)
                }
                .foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .strokeBorder(Color.white.opacity(0.7), lineWidth: 5)
        )
        .shadow(color: .black.opacity(0.25), radius: 10, y: 5)
    }
}
