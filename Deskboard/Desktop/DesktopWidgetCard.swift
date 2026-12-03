import AppKit
import SwiftData
import SwiftUI

/// Isi widget yang tampil di lapisan desktop. Semua widget bisa dipakai langsung
/// (centang, ketik, mulai timer, dst.) tanpa membuka jendela utama.
struct DesktopWidgetCard: View {
    let kind: DesktopWidgetKind

    var body: some View {
        switch kind {
        case .clock: ClockDesktopWidget()
        case .agenda: CalendarDeviceWidget()
        case .todo: TaskboardWidget()
        case .pomodoro: PomodoroDialWidget()
        case .focus: FocusDesktopWidget()
        case .sticky: StickyDesktopWidget()
        case .diary: DiaryDesktopWidget()
        case .photo: PhotodumpWidget()
        }
    }
}

/// Buka jendela utama di fitur tertentu. Lapisan desktop bukan bagian dari Scene SwiftUI,
/// jadi dibuka lewat deep link (onOpenURL di WindowGroup membuat jendela bila belum ada).
@MainActor
func openDeskboard(_ module: AppModule) {
    AppState.shared.open(module)
    NSApp.activate(ignoringOtherApps: true)
    NSWorkspace.shared.open(DeepLink.url(module.rawValue))
}

/// Tombol kecil ↗ di pojok widget untuk membuka fitur lengkapnya.
private struct OpenInAppButton: View {
    let module: AppModule

    var body: some View {
        Button { openDeskboard(module) } label: {
            Image(systemName: "arrow.up.forward.app")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .buttonStyle(.plain)
        .help("Buka \(module.title) di Deskboard")
    }
}

/// Tombol ikon kecil yang konsisten di semua widget.
private struct IconButton: View {
    let symbol: String
    var help: String = ""
    var size: CGFloat = 13
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: size, weight: .semibold))
                .frame(width: 24, height: 24)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(help)
    }
}

// MARK: - Clock

private struct ClockDesktopWidget: View {
    @Environment(\.widgetAppearance) private var look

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
            .foregroundStyle(look.accent ?? .white)
            .shadow(color: .black.opacity(0.35), radius: 8, y: 2)
        }
    }
}

// MARK: - Agenda

private struct AgendaDesktopWidget: View {
    @EnvironmentObject private var calendar: GoogleCalendarService
    @Environment(\.widgetAppearance) private var look
    @Environment(\.openURL) private var openURL
    @State private var isRefreshing = false

    private var accent: Color { look.accent(or: AppModule.calendar.tint) }

    private var upcoming: [CalendarEvent] {
        calendar.upcomingEvents.filter { $0.end > Date() }.prefix(3).map { $0 }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                WidgetHeader(title: "Agenda", symbol: "calendar", tint: accent)
                Spacer()
                if calendar.isSignedIn {
                    IconButton(symbol: "arrow.clockwise", help: "Sinkronkan") {
                        Task {
                            isRefreshing = true
                            await calendar.refreshUpcoming()
                            isRefreshing = false
                        }
                    }
                    .opacity(isRefreshing ? 0.4 : 1)
                }
                OpenInAppButton(module: .calendar)
            }
            if !calendar.isSignedIn {
                Spacer(minLength: 0)
                Text("Hubungkan Google Calendar untuk melihat jadwalmu di sini.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                Button("Masuk dengan Google") { Task { await calendar.signIn() } }
                    .controlSize(.small)
                    .disabled(!calendar.isConfigured)
                Spacer(minLength: 0)
            } else if upcoming.isEmpty {
                Spacer(minLength: 0)
                Text("Tidak ada acara mendatang ✨").font(.callout).foregroundStyle(.secondary)
                Spacer(minLength: 0)
            } else {
                ForEach(upcoming) { event in
                    Button {
                        if let link = event.link, let url = URL(string: link) { openURL(url) }
                    } label: {
                        HStack(spacing: 10) {
                            RoundedRectangle(cornerRadius: 2)
                                .fill(Color(hex: event.colorHex ?? "FF3B30"))
                                .frame(width: 4)
                            VStack(alignment: .leading, spacing: 1) {
                                Text(event.title).font(.callout.weight(.semibold)).lineLimit(1)
                                Text(event.occurs(on: Date()) ? event.timeText : "\(Fmt.relativeDue(event.start)) · \(event.timeText)")
                                    .font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer(minLength: 0)
                        }
                        .frame(height: 32)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .help("Buka di Google Calendar")
                }
                Spacer(minLength: 0)
            }
        }
        .glassCard()
    }
}

// MARK: - Focus stats

private struct FocusDesktopWidget: View {
    @EnvironmentObject private var pomodoro: PomodoroEngine
    @Environment(\.widgetAppearance) private var look
    @Query(sort: \FocusSession.endedAt, order: .reverse) private var sessions: [FocusSession]
    @Query(filter: #Predicate<TodoItem> { $0.isDone == true }) private var doneTodos: [TodoItem]

    var body: some View {
        let accent = look.accent(or: .orange)
        let today = PomodoroEngine.focusSeconds(on: Date(), sessions: sessions)
        let count = sessions.filter { Calendar.current.isDateInToday($0.endedAt) }.count
        let doneToday = doneTodos.filter { $0.completedAt.map(Calendar.current.isDateInToday) ?? false }.count
        let goal = max(1, pomodoro.settings.dailyGoal)

        VStack(alignment: .leading, spacing: 6) {
            HStack {
                WidgetHeader(title: "Fokus Hari Ini", symbol: "chart.bar.fill", tint: accent)
                Spacer(minLength: 0)
                OpenInAppButton(module: .pomodoro)
            }
            Text(Fmt.minutesText(today))
                .font(.system(.title, design: .rounded).weight(.bold))
            ProgressView(value: Double(min(count, goal)), total: Double(goal))
                .tint(accent)
            HStack(spacing: 4) {
                Text("\(count)/\(goal) pomodoro").font(.caption).foregroundStyle(.secondary)
                Spacer(minLength: 0)
                // Atur target harian langsung dari widget.
                IconButton(symbol: "minus", help: "Kurangi target", size: 10) {
                    pomodoro.settings.dailyGoal = max(1, pomodoro.settings.dailyGoal - 1)
                }
                IconButton(symbol: "plus", help: "Tambah target", size: 10) {
                    pomodoro.settings.dailyGoal = min(20, pomodoro.settings.dailyGoal + 1)
                }
            }
            Spacer(minLength: 0)
            HStack(spacing: 12) {
                Label("\(doneToday)", systemImage: "checkmark.circle")
                    .help("Tugas selesai hari ini")
                Label("\(PomodoroEngine.streak(sessions: sessions))", systemImage: "flame.fill")
                    .foregroundStyle(accent)
                    .help("Hari beruntun")
            }
            .font(.caption.weight(.semibold))
        }
        .glassCard()
    }
}

// MARK: - Sticky note

private struct StickyDesktopWidget: View {
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \StickyNote.createdAt, order: .reverse) private var notes: [StickyNote]
    @State private var index = 0

    /// Yang disematkan duluan, lalu yang terbaru. Urutan stabil saat mengetik.
    private var ordered: [StickyNote] {
        notes.filter(\.isPinned) + notes.filter { !$0.isPinned }
    }

    var body: some View {
        let list = ordered
        Group {
            if list.isEmpty {
                VStack(spacing: 8) {
                    Image(systemName: "note.text.badge.plus").font(.largeTitle)
                    Button("Buat catatan", action: addNote)
                        .buttonStyle(.borderedProminent)
                        .controlSize(.small)
                }
                .foregroundStyle(StickyColor.yellow.ink)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(StickyColor.yellow.fill, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
            } else {
                let current = list[min(index, list.count - 1)]
                StickyNoteCard(
                    note: current,
                    position: "\(min(index, list.count - 1) + 1)/\(list.count)",
                    onPrev: { index = (min(index, list.count - 1) - 1 + list.count) % list.count },
                    onNext: { index = (min(index, list.count - 1) + 1) % list.count },
                    onAdd: addNote,
                    onDelete: {
                        modelContext.delete(current)
                        index = 0
                    }
                )
                .id(current.id)
            }
        }
        .shadow(color: .black.opacity(0.25), radius: 8, y: 4)
    }

    private func addNote() {
        let note = StickyNote(text: "", color: StickyColor.allCases.randomElement() ?? .yellow,
                              x: Double.random(in: 0.25...0.75), y: Double.random(in: 0.2...0.7))
        modelContext.insert(note)
        index = ordered.filter(\.isPinned).count // catatan baru (belum disematkan) ada di posisi ini
    }
}

private struct StickyNoteCard: View {
    @Bindable var note: StickyNote
    let position: String
    let onPrev: () -> Void
    let onNext: () -> Void
    let onAdd: () -> Void
    let onDelete: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 2) {
                IconButton(symbol: note.isPinned ? "pin.fill" : "pin", help: note.isPinned ? "Lepas sematan" : "Sematkan", size: 11) {
                    note.isPinned.toggle()
                }
                .foregroundStyle(note.isPinned ? Color.red : note.color.ink.opacity(0.5))
                Spacer(minLength: 0)
                IconButton(symbol: "chevron.left", help: "Catatan sebelumnya", size: 10, action: onPrev)
                Text(position).font(.system(size: 10, weight: .medium)).monospacedDigit()
                IconButton(symbol: "chevron.right", help: "Catatan berikutnya", size: 10, action: onNext)
            }
            .foregroundStyle(note.color.ink.opacity(0.6))

            TextEditor(text: $note.text)
                .font(.system(size: 13, design: .rounded))
                .foregroundStyle(note.color.ink)
                .scrollContentBackground(.hidden)
                .scrollIndicators(.never)
                .overlay(alignment: .topLeading) {
                    if note.text.isEmpty {
                        Text("Tulis sesuatu…")
                            .font(.system(size: 13, design: .rounded))
                            .foregroundStyle(note.color.ink.opacity(0.4))
                            .padding(.leading, 5)
                            .allowsHitTesting(false)
                    }
                }

            HStack(spacing: 5) {
                ForEach(StickyColor.allCases) { color in
                    Circle()
                        .fill(color.fill)
                        .overlay(Circle().strokeBorder(Color.black.opacity(note.color == color ? 0.6 : 0.15), lineWidth: 1.5))
                        .frame(width: 12, height: 12)
                        .onTapGesture { note.color = color }
                        .help(color.title)
                }
                Spacer(minLength: 0)
                IconButton(symbol: "plus", help: "Catatan baru", size: 11, action: onAdd)
                IconButton(symbol: "trash", help: "Hapus catatan", size: 11, action: onDelete)
            }
            .foregroundStyle(note.color.ink.opacity(0.6))
        }
        .padding(10)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(note.color.fill, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
        .environment(\.colorScheme, .light)
        .onChange(of: note.text) { _, _ in note.updatedAt = Date() }
    }
}

// MARK: - Diary

private struct DiaryDesktopWidget: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.widgetAppearance) private var look
    @Query(sort: \DiaryEntry.date, order: .reverse) private var entries: [DiaryEntry]
    @State private var draft = ""

    private var accent: Color { look.accent(or: AppModule.diary.tint) }

    private var todayEntry: DiaryEntry? {
        entries.first { Calendar.current.isDateInToday($0.date) }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                WidgetHeader(title: "Diary · \(Fmt.date(Date(), "d MMM"))", symbol: "book.closed.fill", tint: accent)
                Spacer(minLength: 0)
                Text("\(entries.count) catatan").font(.caption2).foregroundStyle(.secondary)
                OpenInAppButton(module: .diary)
            }

            HStack(spacing: 2) {
                ForEach(Mood.all, id: \.emoji) { item in
                    Button {
                        entryForToday().mood = item.emoji
                    } label: {
                        Text(item.emoji)
                            .font(.title3)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 2)
                            .background(
                                todayEntry?.mood == item.emoji ? accent.opacity(0.3) : Color.clear,
                                in: RoundedRectangle(cornerRadius: 8)
                            )
                    }
                    .buttonStyle(.plain)
                    .help(item.label)
                }
            }

            if let entry = todayEntry {
                DiaryQuickText(entry: entry)
            } else {
                TextField("Ceritakan harimu… (Enter untuk simpan)", text: $draft, axis: .vertical)
                    .textFieldStyle(.plain)
                    .lineLimit(2...3)
                    .onSubmit {
                        let text = draft.trimmingCharacters(in: .whitespacesAndNewlines)
                        guard !text.isEmpty else { return }
                        entryForToday().body = text
                        draft = ""
                    }
            }
            Spacer(minLength: 0)
        }
        .glassCard()
    }

    /// Ambil catatan hari ini, atau buat baru.
    private func entryForToday() -> DiaryEntry {
        if let entry = todayEntry { return entry }
        let entry = DiaryEntry(date: Date())
        modelContext.insert(entry)
        return entry
    }
}

private struct DiaryQuickText: View {
    @Bindable var entry: DiaryEntry

    var body: some View {
        TextField("Ceritakan harimu…", text: $entry.body, axis: .vertical)
            .textFieldStyle(.plain)
            .lineLimit(2...3)
            .onChange(of: entry.body) { _, _ in entry.updatedAt = Date() }
    }
}
