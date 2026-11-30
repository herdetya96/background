import SwiftData
import SwiftUI

struct CalendarView: View {
    @EnvironmentObject private var google: GoogleCalendarService
    @Query private var todos: [TodoItem]

    @State private var month: Date = Calendar.deskboard.startOfMonth(for: Date())
    @State private var selectedDay: Date = Calendar.current.startOfDay(for: Date())
    @State private var monthEvents: [CalendarEvent] = []
    @State private var showNewEvent = false
    @State private var selectedEvent: CalendarEvent?

    private let cal = Calendar.deskboard

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                if !google.isSignedIn {
                    ConnectGoogleCard()
                }
                MonthGridView(
                    month: month,
                    selectedDay: $selectedDay,
                    eventDays: eventDays,
                    todoDays: todoDays,
                    onPrev: { changeMonth(by: -1) },
                    onNext: { changeMonth(by: 1) }
                )
                .padding(14)
                .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 22, style: .continuous))

                dayAgenda
            }
            .padding(16)
        }
        .background(Color(.systemGroupedBackground))
        .navigationTitle("Kalender")
        .toolbar {
            ToolbarItemGroup(placement: .primaryAction) {
                if google.isLoading {
                    ProgressView()
                } else if google.isSignedIn {
                    Button { Task { await reload() } } label: { Image(systemName: "arrow.clockwise") }
                }
                Button { showNewEvent = true } label: { Image(systemName: "plus.circle.fill") }
                    .disabled(!google.isSignedIn)
            }
        }
        .task(id: month) { await reload() }
        .onChange(of: google.isSignedIn) { _, _ in Task { await reload() } }
        .refreshable { await reload() }
        .sheet(isPresented: $showNewEvent, onDismiss: { Task { await reload() } }) {
            EventEditorView(initialDate: selectedDay)
        }
        .sheet(item: $selectedEvent) { event in
            EventDetailView(event: event) { Task { await reload() } }
                .presentationDetents([.medium, .large])
        }
        .alert("Google Calendar", isPresented: Binding(
            get: { google.errorMessage != nil },
            set: { if !$0 { google.errorMessage = nil } }
        )) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(google.errorMessage ?? "")
        }
    }

    // MARK: Day agenda

    private var dayEvents: [CalendarEvent] {
        monthEvents.filter { $0.occurs(on: selectedDay) }
            .sorted { lhs, rhs in
                if lhs.isAllDay != rhs.isAllDay { return lhs.isAllDay }
                return lhs.start < rhs.start
            }
    }

    private var dayTodos: [TodoItem] {
        todos.filter { $0.dueDate.map { cal.isDate($0, inSameDayAs: selectedDay) } ?? false }
            .sorted { ($0.dueDate ?? .distantFuture) < ($1.dueDate ?? .distantFuture) }
    }

    private var dayAgenda: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(Fmt.date(selectedDay, "EEEE, d MMMM yyyy"))
                .font(.title3.weight(.bold))

            if dayEvents.isEmpty && dayTodos.isEmpty {
                Text(google.isSignedIn ? "Tidak ada acara atau tugas." : "Tidak ada tugas di hari ini.")
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding()
                    .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 16))
            }

            ForEach(dayEvents) { event in
                Button { selectedEvent = event } label: {
                    EventRow(event: event)
                }
                .buttonStyle(.plain)
            }

            if !dayTodos.isEmpty {
                Text("Tugas").font(.headline).padding(.top, 4)
                ForEach(dayTodos) { todo in
                    TodoRow(todo: todo)
                        .padding(12)
                        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 16))
                }
            }
        }
    }

    // MARK: Data

    private var eventDays: Set<Date> {
        var days = Set<Date>()
        for event in monthEvents {
            var day = cal.startOfDay(for: event.start)
            while day < event.end {
                days.insert(day)
                guard let next = cal.date(byAdding: .day, value: 1, to: day) else { break }
                day = next
            }
        }
        return days
    }

    private var todoDays: Set<Date> {
        Set(todos.filter { !$0.isDone }.compactMap { $0.dueDate.map(cal.startOfDay(for:)) })
    }

    private func changeMonth(by value: Int) {
        guard let newMonth = cal.date(byAdding: .month, value: value, to: month) else { return }
        withAnimation(.snappy) { month = newMonth }
        if cal.isDate(newMonth, equalTo: Date(), toGranularity: .month) {
            selectedDay = cal.startOfDay(for: Date())
        } else {
            selectedDay = newMonth
        }
    }

    private func reload() async {
        guard google.isSignedIn else {
            monthEvents = []
            return
        }
        let grid = cal.monthGridRange(for: month)
        monthEvents = (try? await google.events(from: grid.lowerBound, to: grid.upperBound)) ?? monthEvents
    }
}

// MARK: - Month grid

struct MonthGridView: View {
    let month: Date
    @Binding var selectedDay: Date
    let eventDays: Set<Date>
    let todoDays: Set<Date>
    let onPrev: () -> Void
    let onNext: () -> Void

    private let cal = Calendar.deskboard
    private let columns = Array(repeating: GridItem(.flexible(), spacing: 4), count: 7)

    var body: some View {
        VStack(spacing: 10) {
            HStack {
                Text(Fmt.date(month, "MMMM yyyy"))
                    .font(.title2.weight(.bold))
                Spacer()
                Button(action: onPrev) { Image(systemName: "chevron.left") }
                    .padding(.trailing, 12)
                Button(action: onNext) { Image(systemName: "chevron.right") }
            }
            .font(.headline)

            LazyVGrid(columns: columns, spacing: 6) {
                ForEach(Array(weekdaySymbols.enumerated()), id: \.offset) { _, symbol in
                    Text(symbol)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                }
                ForEach(cal.monthGridDays(for: month), id: \.self) { day in
                    dayCell(day)
                }
            }
        }
    }

    private var weekdaySymbols: [String] {
        let symbols = cal.shortStandaloneWeekdaySymbols // Min, Sen, Sel, ...
        let first = cal.firstWeekday - 1
        return (Array(symbols[first...]) + Array(symbols[..<first])).map { String($0.prefix(3)) }
    }

    private func dayCell(_ day: Date) -> some View {
        let inMonth = cal.isDate(day, equalTo: month, toGranularity: .month)
        let isSelected = cal.isDate(day, inSameDayAs: selectedDay)
        let isToday = cal.isDateInToday(day)
        let key = cal.startOfDay(for: day)

        return Button {
            withAnimation(.snappy) { selectedDay = key }
            Haptics.tap()
        } label: {
            VStack(spacing: 3) {
                Text("\(cal.component(.day, from: day))")
                    .font(.callout.weight(isToday || isSelected ? .bold : .regular))
                    .foregroundStyle(isSelected ? Color.white : (isToday ? Color.red : (inMonth ? Color.primary : Color.secondary.opacity(0.5))))
                    .frame(width: 36, height: 36)
                    .background {
                        if isSelected {
                            Circle().fill(isToday ? Color.red : Color.accentColor)
                        }
                    }
                HStack(spacing: 3) {
                    if eventDays.contains(key) { Circle().fill(Color.red).frame(width: 5, height: 5) }
                    if todoDays.contains(key) { Circle().fill(Color.green).frame(width: 5, height: 5) }
                }
                .frame(height: 5)
            }
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Rows & cards

struct EventRow: View {
    let event: CalendarEvent

    var body: some View {
        HStack(spacing: 12) {
            RoundedRectangle(cornerRadius: 3)
                .fill(Color(hex: event.colorHex ?? "007AFF"))
                .frame(width: 5)
            VStack(alignment: .leading, spacing: 3) {
                Text(event.title).font(.body.weight(.semibold))
                Text(event.timeText).font(.caption).foregroundStyle(.secondary)
                if let location = event.location, !location.isEmpty {
                    Label(location, systemImage: "mappin.and.ellipse")
                        .font(.caption).foregroundStyle(.secondary).lineLimit(1)
                }
            }
            Spacer()
            Text(event.calendarName)
                .font(.caption2)
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }
}

struct ConnectGoogleCard: View {
    @EnvironmentObject private var google: GoogleCalendarService

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("Google Calendar", systemImage: "calendar.badge.plus")
                .font(.headline)
            Text(google.isConfigured
                 ? "Masuk dengan akun Google untuk menampilkan dan menambah jadwal langsung dari Deskboard."
                 : "Isi GOOGLE_CLIENT_ID di Config/Deskboard.xcconfig dulu (lihat README) supaya bisa login Google.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
            Button {
                Task { await google.signIn() }
            } label: {
                Text("Masuk dengan Google")
                    .fontWeight(.semibold)
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .disabled(!google.isConfigured)
        }
        .padding(16)
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
    }
}

struct EventDetailView: View {
    let event: CalendarEvent
    let onChange: () -> Void

    @EnvironmentObject private var google: GoogleCalendarService
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @State private var confirmDelete = false

    var body: some View {
        NavigationStack {
            List {
                Section {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(event.title).font(.title2.weight(.bold))
                        Text(Fmt.date(event.start, "EEEE, d MMMM yyyy")).foregroundStyle(.secondary)
                        Text(event.timeText).foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 4)
                }
                if let location = event.location, !location.isEmpty {
                    Section("Lokasi") { Text(location) }
                }
                if let notes = event.notes, !notes.isEmpty {
                    Section("Catatan") { Text(notes) }
                }
                Section("Kalender") {
                    Label(event.calendarName, systemImage: "circle.fill")
                        .foregroundStyle(Color(hex: event.colorHex ?? "007AFF"))
                }
                Section {
                    if let link = event.link, let url = URL(string: link) {
                        Button("Buka di Google Calendar") { openURL(url) }
                    }
                    Button("Hapus acara", role: .destructive) { confirmDelete = true }
                }
            }
            .navigationTitle("Detail Acara")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Tutup") { dismiss() } }
            }
            .confirmationDialog("Hapus acara ini dari Google Calendar?", isPresented: $confirmDelete, titleVisibility: .visible) {
                Button("Hapus", role: .destructive) {
                    Task {
                        do {
                            try await google.deleteEvent(event)
                            onChange()
                            dismiss()
                        } catch {
                            google.errorMessage = error.localizedDescription
                        }
                    }
                }
            }
        }
    }
}

// MARK: - Calendar helpers

extension Calendar {
    func startOfMonth(for date: Date) -> Date {
        self.date(from: dateComponents([.year, .month], from: date)) ?? startOfDay(for: date)
    }

    /// 42 hari (6 minggu) yang ditampilkan di grid bulan.
    func monthGridDays(for month: Date) -> [Date] {
        let first = startOfMonth(for: month)
        let weekday = component(.weekday, from: first)
        let leading = (weekday - firstWeekday + 7) % 7
        guard let gridStart = date(byAdding: .day, value: -leading, to: first) else { return [] }
        return (0..<42).compactMap { date(byAdding: .day, value: $0, to: gridStart) }
    }

    func monthGridRange(for month: Date) -> Range<Date> {
        let days = monthGridDays(for: month)
        guard let first = days.first, let last = days.last,
              let end = date(byAdding: .day, value: 1, to: last) else {
            return month..<month.addingTimeInterval(86_400 * 31)
        }
        return first..<end
    }
}
