import SwiftUI

struct EventEditorView: View {
    let initialDate: Date

    @EnvironmentObject private var google: GoogleCalendarService
    @Environment(\.dismiss) private var dismiss

    @State private var title = ""
    @State private var location = ""
    @State private var notes = ""
    @State private var isAllDay = false
    @State private var start = Date()
    @State private var end = Date()
    @State private var calendarID = "primary"
    @State private var isSaving = false
    @State private var errorText: String?

    init(initialDate: Date) {
        self.initialDate = initialDate
        let base = Self.defaultStart(for: initialDate)
        _start = State(initialValue: base)
        _end = State(initialValue: base.addingTimeInterval(3600))
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Judul acara", text: $title).font(.headline)
                    TextField("Lokasi", text: $location)
                }
                Section {
                    Toggle("Seharian", isOn: $isAllDay.animation())
                    DatePicker("Mulai", selection: $start, displayedComponents: isAllDay ? [.date] : [.date, .hourAndMinute])
                    DatePicker("Selesai", selection: $end, in: start..., displayedComponents: isAllDay ? [.date] : [.date, .hourAndMinute])
                }
                let writable = google.calendars.filter(\.canWrite)
                if writable.count > 1 {
                    Section("Kalender") {
                        Picker("Simpan ke", selection: $calendarID) {
                            ForEach(writable) { cal in
                                Text(cal.name).tag(cal.isPrimary ? "primary" : cal.id)
                            }
                        }
                    }
                }
                Section("Catatan") {
                    TextField("Deskripsi", text: $notes, axis: .vertical).lineLimit(3...10)
                }
                if let errorText {
                    Section { Text(errorText).foregroundStyle(.red).font(.footnote) }
                }
            }
            .formStyle(.grouped)
            .frame(minWidth: 460, minHeight: 460)
            .navigationTitle("Acara Baru")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Batal") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    if isSaving {
                        ProgressView()
                    } else {
                        Button("Simpan") { Task { await save() } }
                            .disabled(title.trimmingCharacters(in: .whitespaces).isEmpty)
                    }
                }
            }
            .onChange(of: start) { oldValue, newValue in
                // Geser jam selesai mengikuti jam mulai.
                end = end.addingTimeInterval(newValue.timeIntervalSince(oldValue))
            }
        }
    }

    /// Hari ini → jam bulat berikutnya; hari lain → jam 09.00.
    private static func defaultStart(for day: Date) -> Date {
        let cal = Calendar.current
        let now = Date()
        if cal.isDateInToday(day) {
            return cal.nextDate(after: now, matching: DateComponents(minute: 0), matchingPolicy: .nextTime) ?? now
        }
        return cal.date(bySettingHour: 9, minute: 0, second: 0, of: day) ?? day
    }

    private func save() async {
        isSaving = true
        defer { isSaving = false }
        do {
            try await google.createEvent(
                title: title.trimmingCharacters(in: .whitespacesAndNewlines),
                start: start,
                end: end,
                isAllDay: isAllDay,
                location: location,
                notes: notes,
                calendarID: calendarID
            )
            Haptics.success()
            dismiss()
        } catch {
            errorText = error.localizedDescription
        }
    }
}
