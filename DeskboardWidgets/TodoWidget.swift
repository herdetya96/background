import AppIntents
import SwiftUI
import WidgetKit

struct TodoEntry: TimelineEntry {
    let date: Date
    let todos: [TodoSnapshot]
    let remaining: Int
    let doneToday: Int

    static let sample = TodoEntry(
        date: Date(),
        todos: [
            TodoSnapshot(id: UUID(), title: "Kirim proposal", isDone: false, dueDate: Date(), isHighPriority: true, isOverdue: false),
            TodoSnapshot(id: UUID(), title: "Olahraga 30 menit", isDone: false, dueDate: nil, isHighPriority: false, isOverdue: false),
            TodoSnapshot(id: UUID(), title: "Baca buku", isDone: false, dueDate: nil, isHighPriority: false, isOverdue: false)
        ],
        remaining: 3,
        doneToday: 2
    )
}

struct TodoProvider: TimelineProvider {
    func placeholder(in context: Context) -> TodoEntry { .sample }

    func getSnapshot(in context: Context, completion: @escaping (TodoEntry) -> Void) {
        completion(context.isPreview ? .sample : load())
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<TodoEntry>) -> Void) {
        let next = Calendar.current.date(byAdding: .minute, value: 30, to: Date()) ?? Date()
        completion(Timeline(entries: [load()], policy: .after(next)))
    }

    private func load() -> TodoEntry {
        let data = WidgetData.openTodos()
        return TodoEntry(date: Date(), todos: data.items, remaining: data.remaining, doneToday: WidgetData.todosCompletedToday())
    }
}

struct TodoWidgetView: View {
    let entry: TodoEntry
    @Environment(\.widgetFamily) private var family

    private var limit: Int {
        switch family {
        case .systemSmall: return 3
        case .systemMedium: return 4
        case .systemLarge: return 8
        case .accessoryRectangular: return 2
        default: return 3
        }
    }

    var body: some View {
        switch family {
        case .accessoryRectangular:
            VStack(alignment: .leading, spacing: 2) {
                Label("\(entry.remaining) tugas", systemImage: "checklist").font(.headline)
                ForEach(entry.todos.prefix(limit)) { todo in
                    Text("◦ \(todo.title)").font(.caption).lineLimit(1)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        case .accessoryCircular:
            ZStack {
                AccessoryWidgetBackground()
                VStack(spacing: 0) {
                    Image(systemName: "checklist").font(.caption)
                    Text("\(entry.remaining)").font(.title3.weight(.bold))
                }
            }
        default:
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text("Tugas").font(.headline)
                    Spacer()
                    Text("\(entry.remaining)")
                        .font(.caption.weight(.bold))
                        .padding(.horizontal, 7).padding(.vertical, 2)
                        .background(.white.opacity(0.25), in: Capsule())
                }
                if entry.todos.isEmpty {
                    Spacer()
                    Text("Semua beres! 🎉").font(.subheadline)
                    Spacer()
                } else {
                    ForEach(entry.todos.prefix(limit)) { todo in
                        HStack(spacing: 8) {
                            Button(intent: ToggleTodoIntent(todoID: todo.id)) {
                                Image(systemName: todo.isDone ? "checkmark.circle.fill" : "circle")
                                    .font(.body)
                                    .foregroundStyle(todo.isHighPriority ? Color(hex: "FF8A80") : Color.white)
                            }
                            .buttonStyle(.plain)
                            Text(todo.title).font(.subheadline).lineLimit(1)
                            Spacer(minLength: 0)
                            if family != .systemSmall, let due = todo.dueDate {
                                Text(Fmt.relativeDue(due))
                                    .font(.caption2)
                                    .foregroundStyle(todo.isOverdue ? Color(hex: "FF8A80") : Color.white.opacity(0.7))
                            }
                        }
                    }
                    Spacer(minLength: 0)
                }
                if family == .systemLarge {
                    Text("\(entry.doneToday) selesai hari ini").font(.caption).opacity(0.7)
                }
            }
            .foregroundStyle(.white)
        }
    }
}

struct TodoWidget: Widget {
    let kind = "TodoWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: TodoProvider()) { entry in
            TodoWidgetView(entry: entry)
                .containerBackground(for: .widget) { WidgetWallpaperBackground() }
                .widgetURL(DeepLink.url("todo"))
        }
        .configurationDisplayName("Tugas")
        .description("Lihat dan centang tugas langsung dari Home Screen.")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge, .accessoryRectangular, .accessoryCircular])
    }
}
