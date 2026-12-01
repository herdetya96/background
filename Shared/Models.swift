import Foundation
import SwiftData

// MARK: - Todo

enum TodoPriority: Int, CaseIterable, Codable, Identifiable {
    case low = 0, normal = 1, high = 2

    var id: Int { rawValue }

    var title: String {
        switch self {
        case .low: return "Rendah"
        case .normal: return "Normal"
        case .high: return "Tinggi"
        }
    }

    var symbol: String {
        switch self {
        case .low: return "flag"
        case .normal: return "flag.fill"
        case .high: return "exclamationmark.2"
        }
    }
}

@Model
final class TodoItem {
    var id: UUID = UUID()
    var title: String = ""
    var notes: String = ""
    var dueDate: Date?
    var priorityRaw: Int = 1
    var isDone: Bool = false
    var completedAt: Date?
    var createdAt: Date = Date()
    var googleEventID: String?

    init(title: String, notes: String = "", dueDate: Date? = nil, priority: TodoPriority = .normal) {
        self.id = UUID()
        self.title = title
        self.notes = notes
        self.dueDate = dueDate
        self.priorityRaw = priority.rawValue
        self.isDone = false
        self.createdAt = Date()
    }

    var priority: TodoPriority {
        get { TodoPriority(rawValue: priorityRaw) ?? .normal }
        set { priorityRaw = newValue.rawValue }
    }

    var isOverdue: Bool {
        guard let dueDate, !isDone else { return false }
        return dueDate < Date() && !Calendar.current.isDateInToday(dueDate)
    }

    func toggle() {
        isDone.toggle()
        completedAt = isDone ? Date() : nil
    }
}

// MARK: - Diary

@Model
final class DiaryEntry {
    var id: UUID = UUID()
    var date: Date = Date()
    var title: String = ""
    var body: String = ""
    var mood: String = "🙂"
    @Attribute(.externalStorage) var photoData: Data?
    var createdAt: Date = Date()
    var updatedAt: Date = Date()

    init(date: Date = Date(), title: String = "", body: String = "", mood: String = "🙂") {
        self.id = UUID()
        self.date = date
        self.title = title
        self.body = body
        self.mood = mood
        self.createdAt = Date()
        self.updatedAt = Date()
    }
}

enum Mood {
    static let all: [(emoji: String, label: String)] = [
        ("😄", "Senang"), ("🙂", "Baik"), ("😐", "Biasa"),
        ("😔", "Sedih"), ("😤", "Kesal"), ("😴", "Capek"), ("🥰", "Bersyukur")
    ]

    static func label(for emoji: String) -> String {
        all.first { $0.emoji == emoji }?.label ?? ""
    }
}

// MARK: - Sticky notes

enum StickyColor: String, CaseIterable, Identifiable, Codable {
    case yellow, pink, blue, green, purple, orange
    var id: String { rawValue }
}

@Model
final class StickyNote {
    var id: UUID = UUID()
    var text: String = ""
    var colorName: String = "yellow"
    /// Posisi relatif (0...1) di papan sticky notes.
    var positionX: Double = 0.5
    var positionY: Double = 0.5
    var rotation: Double = 0
    /// Ditampilkan di widget desktop & widget home screen.
    var isPinned: Bool = false
    var createdAt: Date = Date()
    var updatedAt: Date = Date()

    init(text: String = "", color: StickyColor = .yellow, x: Double = 0.5, y: Double = 0.5) {
        self.id = UUID()
        self.text = text
        self.colorName = color.rawValue
        self.positionX = x
        self.positionY = y
        self.rotation = Double.random(in: -4...4)
        self.isPinned = false
        self.createdAt = Date()
        self.updatedAt = Date()
    }

    var color: StickyColor {
        get { StickyColor(rawValue: colorName) ?? .yellow }
        set { colorName = newValue.rawValue }
    }
}

// MARK: - Gallery

@Model
final class GalleryPhoto {
    var id: UUID = UUID()
    @Attribute(.externalStorage) var imageData: Data = Data()
    var thumbnailData: Data?
    var caption: String = ""
    var isFavorite: Bool = false
    var createdAt: Date = Date()

    init(imageData: Data, thumbnailData: Data?, caption: String = "") {
        self.id = UUID()
        self.imageData = imageData
        self.thumbnailData = thumbnailData
        self.caption = caption
        self.isFavorite = false
        self.createdAt = Date()
    }
}

// MARK: - Pomodoro log

@Model
final class FocusSession {
    var id: UUID = UUID()
    var startedAt: Date = Date()
    var endedAt: Date = Date()
    var durationSeconds: Double = 0

    init(startedAt: Date, endedAt: Date, durationSeconds: Double) {
        self.id = UUID()
        self.startedAt = startedAt
        self.endedAt = endedAt
        self.durationSeconds = durationSeconds
    }
}

// MARK: - Desktop layout

enum DesktopWidgetKind: String, CaseIterable, Identifiable, Codable {
    case clock, agenda, todo, pomodoro, focus, sticky, diary, photo

    var id: String { rawValue }

    var title: String {
        switch self {
        case .clock: return "Jam & Tanggal"
        case .agenda: return "Agenda"
        case .todo: return "Tugas"
        case .pomodoro: return "Pomodoro"
        case .focus: return "Statistik Fokus"
        case .sticky: return "Sticky Note"
        case .diary: return "Diary"
        case .photo: return "Bingkai Foto"
        }
    }

    var symbol: String {
        switch self {
        case .clock: return "clock.fill"
        case .agenda: return "calendar"
        case .todo: return "checklist"
        case .pomodoro: return "timer"
        case .focus: return "chart.bar.fill"
        case .sticky: return "note.text"
        case .diary: return "book.closed.fill"
        case .photo: return "photo.fill"
        }
    }

    var isWide: Bool {
        switch self {
        case .clock, .agenda, .todo: return true
        default: return false
        }
    }
}

@Model
final class DesktopWidget {
    var id: UUID = UUID()
    var kindRaw: String = "todo"
    /// Titik tengah widget, relatif (0...1) terhadap kanvas desktop.
    var centerX: Double = 0.5
    var centerY: Double = 0.5
    var order: Int = 0
    /// Tampilan yang bisa diatur pengguna (klik kanan → Tampilan).
    var styleRaw: String = "darkGlass"
    var accentHex: String = ""
    var scale: Double = 1.0

    init(kind: DesktopWidgetKind, centerX: Double, centerY: Double, order: Int) {
        self.id = UUID()
        self.kindRaw = kind.rawValue
        self.centerX = centerX
        self.centerY = centerY
        self.order = order
    }

    var kind: DesktopWidgetKind {
        get { DesktopWidgetKind(rawValue: kindRaw) ?? .todo }
        set { kindRaw = newValue.rawValue }
    }
}

// MARK: - Container

enum SharedModelContainer {
    static let models: [any PersistentModel.Type] = [
        TodoItem.self, DiaryEntry.self, StickyNote.self,
        GalleryPhoto.self, FocusSession.self, DesktopWidget.self
    ]

    static let shared: ModelContainer = {
        let schema = Schema(models)
        do {
            let config = ModelConfiguration(
                "Deskboard",
                schema: schema,
                groupContainer: .identifier(AppGroup.identifier),
                cloudKitDatabase: .none
            )
            return try ModelContainer(for: schema, configurations: [config])
        } catch {
            // App Group belum dikonfigurasi (mis. di simulator tanpa signing) → simpan lokal saja.
            print("⚠️ App Group store gagal: \(error). Memakai store lokal.")
            do {
                let local = ModelConfiguration("Deskboard", schema: schema, groupContainer: .none, cloudKitDatabase: .none)
                return try ModelContainer(for: schema, configurations: [local])
            } catch {
                fatalError("Tidak bisa membuat ModelContainer: \(error)")
            }
        }
    }()
}
