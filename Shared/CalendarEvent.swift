import Foundation

/// Event kalender (hasil dari Google Calendar) — Codable supaya bisa di-cache untuk widget.
struct CalendarEvent: Codable, Identifiable, Hashable {
    var id: String
    var calendarID: String
    var calendarName: String
    var title: String
    var start: Date
    var end: Date
    var isAllDay: Bool
    var location: String?
    var notes: String?
    var colorHex: String?
    var link: String?

    func occurs(on day: Date, calendar: Calendar = .current) -> Bool {
        let dayStart = calendar.startOfDay(for: day)
        guard let dayEnd = calendar.date(byAdding: .day, value: 1, to: dayStart) else { return false }
        return start < dayEnd && end > dayStart
    }

    var timeText: String {
        isAllDay ? "Seharian" : "\(Fmt.time(start)) – \(Fmt.time(end))"
    }
}

enum EventCache {
    private static let syncedKey = "events.lastSync"

    static func save(_ events: [CalendarEvent]) {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        if let data = try? encoder.encode(events) {
            try? data.write(to: AppGroup.eventsCacheURL, options: .atomic)
            AppGroup.defaults.set(Date(), forKey: syncedKey)
        }
    }

    static func load() -> [CalendarEvent] {
        guard let data = try? Data(contentsOf: AppGroup.eventsCacheURL) else { return [] }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return (try? decoder.decode([CalendarEvent].self, from: data)) ?? []
    }

    static func clear() {
        try? FileManager.default.removeItem(at: AppGroup.eventsCacheURL)
        AppGroup.defaults.removeObject(forKey: syncedKey)
    }

    static var lastSync: Date? {
        AppGroup.defaults.object(forKey: syncedKey) as? Date
    }

    /// Event yang belum selesai, diurutkan dari yang paling dekat.
    static func upcoming(from date: Date = Date(), limit: Int = 10) -> [CalendarEvent] {
        load()
            .filter { $0.end > date }
            .sorted { $0.start < $1.start }
            .prefix(limit)
            .map { $0 }
    }
}
