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
    @State private var search = ""
    @FocusState private var quickFocused: Bool

    private var filtered: [TodoItem] {
        let cal = Calendar.current
        let startOfTomorrow = cal.date(byAdding: .day, value: 1, to: cal.startOfDay(for: Date())) ?? Date()
        var list: [TodoItem]
        switch filter {
        case .today:
            list = todos.filter { !$0.isDone && ($0.dueDate.map { $0 < startOfTomorrow } ?? true) }
        case .upcoming:
            list = todos.filter { !$0.isDone && ($0.dueDate.map { $0 >= startOfTomorrow } ?? false) }
        case .all:
            list = todos.filter { !$0.isDone }
        case .done:
            list = todos.filter(\.isDone).sorted { ($0.completedAt ?? .distantPast) > ($1.completedAt ?? .distantPast) }
        }
        if !search.isEmpty {
            list = list.filter { $0.title.localizedCaseInsensitiveContains(search) || $0.notes.localizedCaseInsensitiveContains(search) }
        }
        guard filter != .done else { return list }
        return list.sorted { lhs, rhs in
            if filter == .upcoming { return (lhs.dueDate ?? .distantFuture) < (rhs.dueDate ?? .distantFuture) }
            if lhs.priorityRaw != rhs.priorityRaw { return lhs.priorityRaw > rhs.priorityRaw }
            return (lhs.dueDate ?? .distantFuture) < (rhs.dueDate ?? .distantFuture)
        }
    }

    private var todayProgress: (done: Int, total: Int) {
        let today = todos.filter { todo in
            if let due = todo.dueDate, Calendar.current.isDateInToday(due) { return true }
            if let completed = todo.completedAt, Calendar.current.isDateInToday(completed) { return true }
            return false
        }
        return (today.filter(\.isDone).count, today.count)
    }

    var body: some View {
        VStack(spacing: 0) {
            header
                .padding(.horizontal, 20)
                .padding(.top, 16)
                .padding(.bottom, 10)

            List {
                if filtered.isEmpty {
                    EmptyStateView(
                        symbol: filter == .done ? "tray" : "checkmark.seal",
                        title: filter == .done ? "Belum ada yang selesai" : "Tidak ada tugas",
                        message: filter == .done ? "Tugas yang kamu centang akan muncul di sini." : "Ketik tugas baru di kolom bawah lalu tekan Enter."
                    )
                    .frame(maxWidth: .infinity)
                    .listRowSeparator(.hidden)
                }
                ForEach(filtered) { todo in
                    TodoRow(todo: todo)
                        .contentShape(Rectangle())
                        .onTapGesture(count: 2) { editing = todo }
                        .contextMenu {
                            Button("Edit…") { editing = todo }
                            Button(todo.isDone ? "Tandai belum selesai" : "Tandai selesai") { todo.toggle() }
                            Menu("Prioritas") {
                                ForEach(TodoPriority.allCases) { p in
                                    Button(p.title) { todo.priority = p }
                                }
                            }
                            Divider()
                            Button("Hapus", role: .destructive) { modelContext.delete(todo) }
                        }
                        .swipeActions {
                            Button(role: .destructive) { modelContext.delete(todo) } label: { Label("Hapus", systemImage: "trash") }
                        }
                }
            }
            .listStyle(.inset)

            quickAddBar
        }
        .navigationTitle("Tugas")
        .searchable(text: $search, prompt: "Cari tugas")
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button { showNew = true } label: { Label("Tugas baru", systemImage: "plus") }
                    .keyboardShortcut("n", modifiers: .command)
            }
            if filter == .done && !filtered.isEmpty {
                ToolbarItem {
                    Button("Bersihkan selesai") {
                        withAnimation { filtered.forEach { modelContext.delete($0) } }
                    }
                }
            }
        }
        .sheet(item: $editing) { TodoEditorView(todo: $0) }
        .sheet(isPresented: $showNew) { TodoEditorView(todo: nil) }
    }

    private var header: some View {
        let value = todayProgress
        return HStack(spacing: 16) {
            ZStack {
                Circle().stroke(Color.green.opacity(0.15), lineWidth: 7)
                Circle()
                    .trim(from: 0, to: value.total == 0 ? 0 : Double(value.done) / Double(value.total))
                    .stroke(Color.green, style: StrokeStyle(lineWidth: 7, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                Text("\(value.done)/\(value.total)").font(.caption.weight(.bold))
            }
            .frame(width: 52, height: 52)
            VStack(alignment: .leading, spacing: 2) {
                Text(Fmt.date(Date(), "EEEE, d MMMM")).foregroundStyle(.secondary)
                Text(value.total == 0 ? "Rencanakan harimu" :
                        value.done == value.total ? "Semua tugas hari ini beres! 🎉" : "Tetap semangat 💪")
                    .font(.title3.weight(.semibold))
            }
            Spacer()
            Picker("Filter", selection: $filter) {
                ForEach(TodoFilter.allCases) { Text($0.rawValue).tag($0) }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .frame(width: 340)
        }
    }

    private var quickAddBar: some View {
        HStack(spacing: 10) {
            Image(systemName: "plus.circle.fill").foregroundStyle(.green).font(.title2)
            TextField("Tambah tugas cepat… (Enter)", text: $quickTitle)
                .textFieldStyle(.plain)
                .font(.body)
                .focused($quickFocused)
                .onSubmit(addQuick)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 12)
        .background(.bar)
    }

    private func addQuick() {
        let title = quickTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty else { return }
        let due: Date? = filter == .today ? Calendar.current.startOfDay(for: Date()) : nil
        withAnimation { modelContext.insert(TodoItem(title: title, dueDate: due)) }
        quickTitle = ""
        quickFocused = true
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
                    .font(.title3)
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
                HStack(spacing: 10) {
                    if let due = todo.dueDate {
                        Label(dueText(due), systemImage: "calendar")
                            .foregroundStyle(todo.isOverdue ? Color.red : Color.secondary)
                    }
                    if todo.priority == .high {
                        Label("Penting", systemImage: "exclamationmark.2").foregroundStyle(.red)
                    }
                    if todo.googleEventID != nil {
                        Label("Google Calendar", systemImage: "link").foregroundStyle(.blue)
                    }
                }
                .font(.caption2)
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, 4)
    }

    private var priorityColor: Color {
        switch todo.priority {
        case .high: return .red
        case .normal: return .green
        case .low: return .gray
        }
    }

    private func dueText(_ date: Date) -> String {
        let comps = Calendar.current.dateComponents([.hour, .minute], from: date)
        let hasTime = (comps.hour ?? 0) != 0 || (comps.minute ?? 0) != 0
        return hasTime ? "\(Fmt.relativeDue(date)) \(Fmt.time(date))" : Fmt.relativeDue(date)
    }
}
