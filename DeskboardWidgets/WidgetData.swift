import Foundation
import SwiftData
import SwiftUI
import UIKit
import WidgetKit

struct TodoSnapshot: Identifiable, Hashable {
    let id: UUID
    let title: String
    let isDone: Bool
    let dueDate: Date?
    let isHighPriority: Bool
    let isOverdue: Bool
}

struct StickySnapshot: Hashable {
    let text: String
    let color: StickyColor
}

/// Membaca data bersama dari SwiftData + App Group untuk timeline widget.
enum WidgetData {
    static func context() -> ModelContext {
        ModelContext(SharedModelContainer.shared)
    }

    static func openTodos(limit: Int = 8) -> (items: [TodoSnapshot], remaining: Int) {
        let descriptor = FetchDescriptor<TodoItem>(
            predicate: #Predicate<TodoItem> { $0.isDone == false },
            sortBy: [SortDescriptor(\.createdAt, order: .reverse)]
        )
        let todos = (try? context().fetch(descriptor)) ?? []
        let sorted = todos.sorted { lhs, rhs in
            if lhs.priorityRaw != rhs.priorityRaw { return lhs.priorityRaw > rhs.priorityRaw }
            return (lhs.dueDate ?? .distantFuture) < (rhs.dueDate ?? .distantFuture)
        }
        let items = sorted.prefix(limit).map {
            TodoSnapshot(
                id: $0.id,
                title: $0.title,
                isDone: $0.isDone,
                dueDate: $0.dueDate,
                isHighPriority: $0.priority == .high,
                isOverdue: $0.isOverdue
            )
        }
        return (Array(items), todos.count)
    }

    static func todosCompletedToday() -> Int {
        let start = Calendar.current.startOfDay(for: Date())
        let descriptor = FetchDescriptor<TodoItem>(predicate: #Predicate<TodoItem> { $0.isDone == true })
        let done = (try? context().fetch(descriptor)) ?? []
        return done.filter { ($0.completedAt ?? .distantPast) >= start }.count
    }

    static func todosDueToday() -> Int {
        let cal = Calendar.current
        let descriptor = FetchDescriptor<TodoItem>(predicate: #Predicate<TodoItem> { $0.isDone == false })
        let open = (try? context().fetch(descriptor)) ?? []
        return open.filter { $0.dueDate.map(cal.isDateInToday) ?? false }.count
    }

    static func focusSecondsToday() -> Double {
        let start = Calendar.current.startOfDay(for: Date())
        let descriptor = FetchDescriptor<FocusSession>(predicate: #Predicate<FocusSession> { $0.endedAt >= start })
        let sessions = (try? context().fetch(descriptor)) ?? []
        return sessions.reduce(0) { $0 + $1.durationSeconds }
    }

    static func focusCountToday() -> Int {
        let start = Calendar.current.startOfDay(for: Date())
        let descriptor = FetchDescriptor<FocusSession>(predicate: #Predicate<FocusSession> { $0.endedAt >= start })
        return (try? context().fetchCount(descriptor)) ?? 0
    }

    static func stickyNote() -> StickySnapshot? {
        let descriptor = FetchDescriptor<StickyNote>(sortBy: [SortDescriptor(\.updatedAt, order: .reverse)])
        let notes = (try? context().fetch(descriptor)) ?? []
        guard let note = notes.first(where: \.isPinned) ?? notes.first else { return nil }
        return StickySnapshot(text: note.text, color: note.color)
    }

    static func todayMood() -> String? {
        let start = Calendar.current.startOfDay(for: Date())
        let descriptor = FetchDescriptor<DiaryEntry>(predicate: #Predicate<DiaryEntry> { $0.date >= start })
        let entries = (try? context().fetch(descriptor)) ?? []
        return entries.first { Calendar.current.isDateInToday($0.date) }?.mood
    }
}

/// Latar widget yang mengikuti wallpaper pilihan pengguna (gradien) dengan lapisan gelap tipis.
struct WidgetWallpaperBackground: View {
    var body: some View {
        ZStack {
            if WallpaperSetting.isCustom, let image = UIImage(contentsOfFile: AppGroup.widgetWallpaperURL.path) {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
            } else {
                WallpaperSetting.preset.gradient
            }
            Color.black.opacity(0.3)
        }
    }
}
