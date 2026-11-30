import SwiftData
import SwiftUI

enum TodoFilter: String, CaseIterable, Identifiable {
    case today = "Hari ini"
    case upcoming = "Terjadwal"
    case all = "Semua"
    case done = "Selesai"

    var id: String { rawValue }
}

struct TodoListView: View {
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \TodoItem.createdAt, order: .reverse) private var todos: [TodoItem]

    @State private var filter: TodoFilter = .today
    @State private var quickTitle = ""
    @State private var editing: TodoItem?
    @State private var showNew = false
    @FocusState private var quickFocused: Bool

    private var filtered: [TodoItem] {
        let cal = Calendar.current
        let startOfTomorrow = cal.date(byAdding: .day, value: 1, to: cal.startOfDay(for: Date())) ?? Date()
        let list: [TodoItem]
        switch filter {
        case .today:
            // Tugas hari ini + terlambat + tanpa tanggal.
            list = todos.filter { !$0.isDone && ($0.dueDate == nil || $0.dueDate! < startOfTomorrow) }
        case .upcoming:
            list = todos.filter { !$0.isDone && ($0.dueDate ?? .distantPast) >= startOfTomorrow }
                .sorted { ($0.dueDate ?? .distantFuture) < ($1.dueDate ?? .distantFuture) }
            return list
        case .all:
            list = todos.filter { !$0.isDone }
        case .done:
            return todos.filter(\.isDone).sorted { ($0.completedAt ?? .distantPast) > ($1.completedAt ?? .distantPast) }
        }
        return list.sorted { lhs, rhs in
            if lhs.priorityRaw != rhs.priorityRaw { return lhs.priorityRaw > rhs.priorityRaw }
            return (lhs.dueDate ?? .distantFuture) < (rhs.dueDate ?? .distantFuture)
        }
    }

    private var progress: (done: Int, total: Int) {
        let today = todos.filter { todo in
            if let due = todo.dueDate { return Calendar.current.isDateInToday(due) }
            if let completed = todo.completedAt { return Calendar.current.isDateInToday(completed) }
            return false
        }
        return (today.filter(\.isDone).count, today.count)
    }

    var body: some View {
        List {
            Section {
                progressHeader
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets(top: 4, leading: 0, bottom: 8, trailing: 0))
                Picker("Filter", selection: $filter) {
                    ForEach(TodoFilter.allCases) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets())
            }

            Section {
                if filtered.isEmpty {
                    EmptyStateView(
                        symbol: filter == .done ? "tray" : "checkmark.seal",
                        title: filter == .done ? "Belum ada yang selesai" : "Tidak ada tugas",
                        message: filter == .done ? "Tugas yang kamu centang akan muncul di sini." : "Tambahkan tugas baru di bawah."
                    )
                    .listRowBackground(Color.clear)
                } else {
                    ForEach(filtered) { todo in
                        TodoRow(todo: todo)
                            .contentShape(Rectangle())
                            .onTapGesture { editing = todo }
                            .swipeActions(edge: .trailing) {
                                Button(role: .destructive) {
                                    withAnimation { modelContext.delete(todo) }
                                } label: { Label("Hapus", systemImage: "trash") }
                            }
                            .swipeActions(edge: .leading) {
                                Button {
                                    withAnimation { todo.toggle() }
                                } label: {
                                    Label(todo.isDone ? "Batal" : "Selesai", systemImage: "checkmark")
                                }
                                .tint(.green)
                            }
                    }
                }
            }

            if filter == .done && !filtered.isEmpty {
                Section {
                    Button("Hapus semua tugas selesai", role: .destructive) {
                        withAnimation { filtered.forEach { modelContext.delete($0) } }
                    }
                }
            }
        }
        .listStyle(.insetGrouped)
        .navigationTitle("Tugas")
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button { showNew = true } label: { Image(systemName: "plus.circle.fill") }
            }
        }
        .safeAreaInset(edge: .bottom) { quickAddBar }
        .sheet(item: $editing) { todo in
            TodoEditorView(todo: todo)
        }
        .sheet(isPresented: $showNew) {
            TodoEditorView(todo: nil)
        }
    }

    private var progressHeader: some View {
        let value = progress
        return HStack(spacing: 16) {
            ZStack {
                Circle().stroke(Color.green.opacity(0.15), lineWidth: 8)
                Circle()
                    .trim(from: 0, to: value.total == 0 ? 0 : Double(value.done) / Double(value.total))
                    .stroke(Color.green, style: StrokeStyle(lineWidth: 8, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                Text("\(value.done)/\(value.total)").font(.caption.weight(.bold))
            }
            .frame(width: 58, height: 58)
            VStack(alignment: .leading, spacing: 2) {
                Text(Fmt.date(Date(), "EEEE, d MMMM")).font(.subheadline).foregroundStyle(.secondary)
                Text(value.total == 0 ? "Rencanakan harimu" :
                        value.done == value.total ? "Semua tugas hari ini beres! 🎉" : "Tetap semangat 💪")
                    .font(.headline)
            }
            Spacer()
        }
    }

    private var quickAddBar: some View {
        HStack(spacing: 10) {
            Image(systemName: "plus.circle.fill").foregroundStyle(.green).font(.title2)
            TextField("Tambah tugas cepat…", text: $quickTitle)
                .focused($quickFocused)
                .submitLabel(.done)
                .onSubmit(addQuick)
            if !quickTitle.isEmpty {
                Button("Tambah", action: addQuick).fontWeight(.semibold)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .background(.bar)
    }

    private func addQuick() {
        let title = quickTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty else { return }
        let due: Date? = filter == .today ? Calendar.current.startOfDay(for: Date()) : nil
        withAnimation { modelContext.insert(TodoItem(title: title, dueDate: due)) }
        quickTitle = ""
        Haptics.tap()
    }
}

struct TodoRow: View {
    @Bindable var todo: TodoItem

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Button {
                withAnimation(.snappy) { todo.toggle() }
                if todo.isDone { Haptics.success() }
            } label: {
                Image(systemName: todo.isDone ? "checkmark.circle.fill" : "circle")
                    .font(.title2)
                    .foregroundStyle(todo.isDone ? Color.green : priorityColor)
            }
            .buttonStyle(.plain)

            VStack(alignment: .leading, spacing: 3) {
                Text(todo.title)
                    .strikethrough(todo.isDone)
                    .foregroundStyle(todo.isDone ? Color.secondary : Color.primary)
                if !todo.notes.isEmpty {
                    Text(todo.notes).font(.caption).foregroundStyle(.secondary).lineLimit(2)
                }
                HStack(spacing: 8) {
                    if let due = todo.dueDate {
                        Label(dueText(due), systemImage: "calendar")
                            .foregroundStyle(todo.isOverdue ? Color.red : Color.secondary)
                    }
                    if todo.priority == .high {
                        Label("Penting", systemImage: "exclamationmark.2").foregroundStyle(.red)
                    }
                    if todo.googleEventID != nil {
                        Label("Google", systemImage: "link").foregroundStyle(.blue)
                    }
                }
                .font(.caption2)
                .labelStyle(.titleAndIcon)
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, 2)
    }

    private var priorityColor: Color {
        switch todo.priority {
        case .high: return .red
        case .normal: return .green
        case .low: return .gray
        }
    }

    private func dueText(_ date: Date) -> String {
        let hasTime = Calendar.current.component(.hour, from: date) != 0 || Calendar.current.component(.minute, from: date) != 0
        return hasTime ? "\(Fmt.relativeDue(date)) \(Fmt.time(date))" : Fmt.relativeDue(date)
    }
}
