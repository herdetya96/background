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

// MARK: - Todo

private struct TodoDesktopWidget: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.widgetAppearance) private var look
    @Query(sort: \TodoItem.createdAt, order: .reverse) private var todos: [TodoItem]

    @State private var newTitle = ""
    @State private var showAll = false

    private var accent: Color { look.accent(or: AppModule.todo.tint) }

    /// Belum selesai (hari ini/terlambat/tanpa tanggal, atau semua) + yang selesai hari ini.
    private var visible: [TodoItem] {
        let cal = Calendar.current
        let tomorrow = cal.date(byAdding: .day, value: 1, to: cal.startOfDay(for: Date())) ?? Date()
        return todos
            .filter { todo in
                if todo.isDone { return todo.completedAt.map(cal.isDateInToday) ?? false }
                if showAll { return true }
                return todo.dueDate.map { $0 < tomorrow } ?? true
            }
            .sorted { lhs, rhs in
                if lhs.isDone != rhs.isDone { return !lhs.isDone }
                if lhs.priorityRaw != rhs.priorityRaw { return lhs.priorityRaw > rhs.priorityRaw }
                return (lhs.dueDate ?? .distantFuture) < (rhs.dueDate ?? .distantFuture)
            }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                WidgetHeader(title: "Tugas", symbol: "checklist", tint: accent)
                Spacer()
                Picker("", selection: $showAll) {
                    Text("Hari ini").tag(false)
                    Text("Semua").tag(true)
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .controlSize(.mini)
                .fixedSize()
                OpenInAppButton(module: .todo)
            }

            if visible.isEmpty {
                Spacer(minLength: 0)
                Text(showAll ? "Belum ada tugas. Tulis di bawah ✍️" : "Tidak ada tugas hari ini 🎉")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity)
                Spacer(minLength: 0)
            } else {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 2) {
                        ForEach(visible) { todo in
                            DesktopTodoRow(todo: todo, accent: accent) {
                                withAnimation { modelContext.delete(todo) }
                            }
                        }
                    }
                }
                .scrollIndicators(.never)
            }

            HStack(spacing: 8) {
                Image(systemName: "plus.circle.fill").foregroundStyle(accent)
                TextField("Tambah tugas… (Enter)", text: $newTitle)
                    .textFieldStyle(.plain)
                    .onSubmit(add)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .background(Color.primary.opacity(0.08), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        }
        .glassCard()
    }

    private func add() {
        let title = newTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty else { return }
        let due: Date? = showAll ? nil : Calendar.current.startOfDay(for: Date())
        withAnimation { modelContext.insert(TodoItem(title: title, dueDate: due)) }
        newTitle = ""
    }
}

private struct DesktopTodoRow: View {
    @Bindable var todo: TodoItem
    let accent: Color
    let onDelete: () -> Void

    var body: some View {
        HStack(spacing: 8) {
            Button {
                withAnimation(.snappy) { todo.toggle() }
                if todo.isDone { Haptics.success() }
            } label: {
                Image(systemName: todo.isDone ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 16))
                    .foregroundStyle(todo.priority == .high && !todo.isDone ? Color.red : accent)
            }
            .buttonStyle(.plain)

            // Judul bisa langsung diedit; kosongkan + Enter untuk menghapus.
            TextField("Tugas", text: $todo.title)
                .textFieldStyle(.plain)
                .font(.callout)
                .foregroundStyle(todo.isDone ? Color.secondary : Color.primary)
                .onSubmit {
                    if todo.title.trimmingCharacters(in: .whitespaces).isEmpty { onDelete() }
                }

            if let due = todo.dueDate, !todo.isDone {
                Text(Fmt.relativeDue(due))
                    .font(.caption2)
                    .foregroundStyle(todo.isOverdue ? Color.red : Color.secondary)
            }

            Menu {
                Section("Tenggat") {
                    Button("Hari ini") { todo.dueDate = Calendar.current.startOfDay(for: Date()) }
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
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .frame(width: 18, height: 18)
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()
        }
        .padding(.vertical, 3)
        .opacity(todo.isDone ? 0.6 : 1)
    }

    private static func day(offset: Int) -> Date? {
        let cal = Calendar.current
        return cal.date(byAdding: .day, value: offset, to: cal.startOfDay(for: Date()))
    }
}

// MARK: - Pomodoro

private struct PomodoroDesktopWidget: View {
    @EnvironmentObject private var pomodoro: PomodoroEngine
    @Environment(\.widgetAppearance) private var look

    private var accent: Color { look.accent(or: pomodoro.phaseColor) }

    var body: some View {
        VStack(spacing: 6) {
            HStack(spacing: 4) {
                Menu {
                    Section("Fase") {
                        ForEach(PomodoroPhase.allCases) { phase in
                            Button("\(phase.emoji) \(phase.title)") { pomodoro.select(phase) }
                        }
                    }
                    Section("Durasi fokus") {
                        ForEach([15, 20, 25, 30, 45, 50, 60], id: \.self) { minutes in
                            Button {
                                pomodoro.settings.focusMinutes = minutes
                            } label: {
                                if pomodoro.settings.focusMinutes == minutes {
                                    Label("\(minutes) menit", systemImage: "checkmark")
                                } else {
                                    Text("\(minutes) menit")
                                }
                            }
                        }
                    }
                    Section("Istirahat") {
                        ForEach([3, 5, 10], id: \.self) { minutes in
                            Button("\(minutes) menit") { pomodoro.settings.shortBreakMinutes = minutes }
                        }
                    }
                } label: {
                    Text("\(pomodoro.phase.emoji) \(pomodoro.phase.title)")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(accent)
                        .lineLimit(1)
                }
                .menuStyle(.borderlessButton)
                .menuIndicator(.visible)
                .fixedSize()
                .help("Ganti fase atau durasi")
                Spacer(minLength: 0)
                OpenInAppButton(module: .pomodoro)
            }

            ZStack {
                Circle().stroke(Color.primary.opacity(0.12), lineWidth: 6)
                Circle()
                    .trim(from: 0, to: pomodoro.progress)
                    .stroke(accent, style: StrokeStyle(lineWidth: 6, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .animation(.linear(duration: 1), value: pomodoro.progress)
                Text(Fmt.duration(pomodoro.remaining))
                    .font(.system(.title3, design: .rounded).weight(.bold))
                    .monospacedDigit()
            }
            .padding(.horizontal, 18)

            HStack(spacing: 14) {
                IconButton(symbol: "arrow.counterclockwise", help: "Ulang") { pomodoro.reset() }
                    .foregroundStyle(.secondary)
                Button {
                    pomodoro.toggle()
                } label: {
                    Image(systemName: pomodoro.isRunning ? "pause.fill" : "play.fill")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(.white)
                        .frame(width: 34, height: 34)
                        .background(accent, in: Circle())
                }
                .buttonStyle(.plain)
                .help(pomodoro.isRunning ? "Jeda" : "Mulai")
                IconButton(symbol: "forward.end.fill", help: "Lewati fase") { pomodoro.skip() }
                    .foregroundStyle(.secondary)
            }
        }
        .glassCard(padding: 12)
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

// MARK: - Photo

private struct PhotoDesktopWidget: View {
    @Query(sort: \GalleryPhoto.createdAt, order: .reverse) private var photos: [GalleryPhoto]
    @State private var index = 0

    /// Favorit duluan, lalu yang terbaru.
    private var ordered: [GalleryPhoto] {
        photos.filter(\.isFavorite) + photos.filter { !$0.isFavorite }
    }

    var body: some View {
        let list = ordered
        let photo = list.isEmpty ? nil : list[min(index, list.count - 1)]
        ZStack(alignment: .bottom) {
            if let photo, let image = NSImage(data: photo.thumbnailData ?? photo.imageData) {
                Image(nsImage: image)
                    .resizable()
                    .scaledToFill()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .clipped()
            } else {
                VisualEffectBlur()
                VStack(spacing: 6) {
                    Image(systemName: "photo.on.rectangle.angled").font(.largeTitle)
                    Button("Tambah foto") { openDeskboard(.gallery) }
                        .controlSize(.small)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .foregroundStyle(.secondary)
            }

            if list.count > 1 {
                HStack {
                    IconButton(symbol: "chevron.left", help: "Foto sebelumnya") {
                        index = (min(index, list.count - 1) - 1 + list.count) % list.count
                    }
                    Spacer()
                    IconButton(symbol: "chevron.right", help: "Foto berikutnya") {
                        index = (min(index, list.count - 1) + 1) % list.count
                    }
                }
                .foregroundStyle(.white)
                .shadow(radius: 3)
                .padding(6)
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
