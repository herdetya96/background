import AppIntents
import Foundation
import SwiftData

/// Centang/batal-centang tugas langsung dari widget home screen (iOS 17 interactive widget).
struct ToggleTodoIntent: AppIntent {
    static var title: LocalizedStringResource = "Tandai Tugas"
    static var description = IntentDescription("Tandai tugas sebagai selesai atau belum selesai.")

    @Parameter(title: "ID Tugas")
    var todoID: String

    init() {}

    init(todoID: UUID) {
        self.todoID = todoID.uuidString
    }

    func perform() async throws -> some IntentResult {
        guard let uuid = UUID(uuidString: todoID) else { return .result() }
        let context = ModelContext(SharedModelContainer.shared)
        let descriptor = FetchDescriptor<TodoItem>(predicate: #Predicate<TodoItem> { $0.id == uuid })
        if let item = try context.fetch(descriptor).first {
            item.toggle()
            try context.save()
        }
        return .result()
    }
}

/// Mulai / jeda pomodoro dari widget.
struct TogglePomodoroIntent: AppIntent {
    static var title: LocalizedStringResource = "Mulai atau Jeda Pomodoro"
    static var description = IntentDescription("Mulai, jeda, atau lanjutkan timer pomodoro.")

    init() {}

    func perform() async throws -> some IntentResult {
        var state = PomodoroStore.loadState()
        let settings = PomodoroStore.loadSettings()
        let context = ModelContext(SharedModelContainer.shared)
        PomodoroLogic.toggle(&state, settings: settings, context: context)
        PomodoroStore.save(state)
        PomodoroNotifier.sync(with: state)
        return .result()
    }
}

/// Shortcut Siri: "Mulai fokus di Deskboard".
struct StartFocusIntent: AppIntent {
    static var title: LocalizedStringResource = "Mulai Sesi Fokus"
    static var openAppWhenRun: Bool = false

    func perform() async throws -> some IntentResult & ProvidesDialog {
        var state = PomodoroStore.loadState()
        let settings = PomodoroStore.loadSettings()
        PomodoroLogic.select(.focus, state: &state, settings: settings)
        PomodoroLogic.start(&state)
        PomodoroStore.save(state)
        PomodoroNotifier.sync(with: state)
        return .result(dialog: "Sesi fokus \(settings.focusMinutes) menit dimulai. Semangat!")
    }
}

struct AddTodoIntent: AppIntent {
    static var title: LocalizedStringResource = "Tambah Tugas"

    @Parameter(title: "Judul")
    var todoTitle: String

    init() {}

    func perform() async throws -> some IntentResult & ProvidesDialog {
        let context = ModelContext(SharedModelContainer.shared)
        context.insert(TodoItem(title: todoTitle, dueDate: Calendar.current.startOfDay(for: Date())))
        try context.save()
        return .result(dialog: "“\(todoTitle)” ditambahkan ke tugas hari ini.")
    }
}
