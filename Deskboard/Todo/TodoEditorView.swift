import SwiftData
import SwiftUI

struct TodoEditorView: View {
    let todo: TodoItem?

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @EnvironmentObject private var calendar: GoogleCalendarService

    @State private var title = ""
    @State private var notes = ""
    @State private var hasDue = false
    @State private var includeTime = false
    @State private var dueDate = Date()
    @State private var priority: TodoPriority = .normal
    @State private var addToGoogle = false
    @State private var isSaving = false
    @State private var errorText: String?

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Judul tugas", text: $title)
                        .font(.headline)
                    TextField("Catatan", text: $notes, axis: .vertical)
                        .lineLimit(3...8)
                }

                Section("Jadwal") {
                    Toggle("Tenggat", isOn: $hasDue.animation())
                    if hasDue {
                        DatePicker("Tanggal", selection: $dueDate, displayedComponents: .date)
                        Toggle("Atur jam", isOn: $includeTime.animation())
                        if includeTime {
                            DatePicker("Jam", selection: $dueDate, displayedComponents: .hourAndMinute)
                        }
                        if calendar.isSignedIn && todo?.googleEventID == nil {
                            Toggle(isOn: $addToGoogle) {
                                Label("Tambahkan ke Google Calendar", systemImage: "calendar.badge.plus")
                            }
                        }
                    }
                }

                Section("Prioritas") {
                    Picker("Prioritas", selection: $priority) {
                        ForEach(TodoPriority.allCases) { Text($0.title).tag($0) }
                    }
                    .pickerStyle(.segmented)
                }

                if let errorText {
                    Section { Text(errorText).foregroundStyle(.red).font(.footnote) }
                }

                if let todo {
                    Section {
                        Button(todo.isDone ? "Tandai belum selesai" : "Tandai selesai") {
                            todo.toggle()
                            dismiss()
                        }
                        Button("Hapus tugas", role: .destructive) {
                            modelContext.delete(todo)
                            dismiss()
                        }
                    }
                }
            }
            .formStyle(.grouped)
            .navigationTitle(todo == nil ? "Tugas Baru" : "Edit Tugas")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Batal") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Simpan") { Task { await save() } }
                        .disabled(title.trimmingCharacters(in: .whitespaces).isEmpty || isSaving)
                }
            }
            .onAppear(perform: load)
        }
        .frame(minWidth: 460, minHeight: 480)
    }

    private func load() {
        guard let todo else { return }
        title = todo.title
        notes = todo.notes
        priority = todo.priority
        if let due = todo.dueDate {
            hasDue = true
            dueDate = due
            let comps = Calendar.current.dateComponents([.hour, .minute], from: due)
            includeTime = (comps.hour ?? 0) != 0 || (comps.minute ?? 0) != 0
        }
    }

    private func save() async {
        isSaving = true
        defer { isSaving = false }

        let finalDue: Date? = hasDue ? (includeTime ? dueDate : Calendar.current.startOfDay(for: dueDate)) : nil
        let item: TodoItem
        if let todo {
            item = todo
        } else {
            item = TodoItem(title: "")
            modelContext.insert(item)
        }
        item.title = title.trimmingCharacters(in: .whitespacesAndNewlines)
        item.notes = notes
        item.dueDate = finalDue
        item.priority = priority

        if addToGoogle, let finalDue {
            do {
                let end = includeTime ? finalDue.addingTimeInterval(30 * 60) : finalDue
                item.googleEventID = try await calendar.createEvent(
                    title: "✅ \(item.title)",
                    start: finalDue,
                    end: end,
                    isAllDay: !includeTime,
                    location: nil,
                    notes: item.notes
                )
            } catch {
                errorText = "Tugas tersimpan, tapi gagal menambah ke Google: \(error.localizedDescription)"
                return
            }
        }
        dismiss()
    }
}
