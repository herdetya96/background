import SwiftUI
import WidgetKit

struct AgendaEntry: TimelineEntry {
    let date: Date
    let events: [CalendarEvent]
    let todosDue: Int
    let isConnected: Bool

    static var sample: AgendaEntry {
        let now = Date()
        return AgendaEntry(
            date: now,
            events: [
                CalendarEvent(id: "1", calendarID: "p", calendarName: "Kerja", title: "Daily standup", start: now.addingTimeInterval(1800), end: now.addingTimeInterval(3600), isAllDay: false, location: nil, notes: nil, colorHex: "4285F4", link: nil),
                CalendarEvent(id: "2", calendarID: "p", calendarName: "Pribadi", title: "Makan siang", start: now.addingTimeInterval(7200), end: now.addingTimeInterval(9000), isAllDay: false, location: nil, notes: nil, colorHex: "33B679", link: nil)
            ],
            todosDue: 3,
            isConnected: true
        )
    }
}

struct AgendaProvider: TimelineProvider {
    func placeholder(in context: Context) -> AgendaEntry { .sample }

    func getSnapshot(in context: Context, completion: @escaping (AgendaEntry) -> Void) {
        completion(context.isPreview ? .sample : entry(at: Date()))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<AgendaEntry>) -> Void) {
        let now = Date()
        // Buat entry baru setiap kali sebuah acara selesai, supaya "berikutnya" selalu akurat.
        let boundaries = EventCache.upcoming(from: now, limit: 6).map(\.end).filter { $0 > now }
        let dates = [now] + boundaries.prefix(5)
        let entries = dates.map { entry(at: $0) }
        let refresh = Calendar.current.date(byAdding: .hour, value: 1, to: now) ?? now
        completion(Timeline(entries: entries, policy: .after(min(refresh, boundaries.last ?? refresh))))
    }

    private func entry(at date: Date) -> AgendaEntry {
        AgendaEntry(
            date: date,
            events: EventCache.upcoming(from: date, limit: 6),
            todosDue: WidgetData.todosDueToday(),
            isConnected: EventCache.lastSync != nil
        )
    }
}

struct AgendaWidgetView: View {
    let entry: AgendaEntry
    @Environment(\.widgetFamily) private var family

    private var todayEvents: [CalendarEvent] {
        entry.events.filter { $0.occurs(on: entry.date) }
    }

    var body: some View {
        switch family {
        case .accessoryInline:
            if let next = entry.events.first {
                Text("\(next.isAllDay ? "" : Fmt.time(next.start) + " ")\(next.title)")
            } else {
                Text("Tidak ada acara")
            }
        case .accessoryRectangular:
            if let next = entry.events.first {
                VStack(alignment: .leading, spacing: 1) {
                    Text(next.title).font(.headline).lineLimit(1)
                    Text(next.occurs(on: entry.date) ? next.timeText : "\(Fmt.relativeDue(next.start)), \(next.timeText)")
                        .font(.caption)
                    if !next.isAllDay && next.start > entry.date {
                        Text(next.start, style: .relative).font(.caption2)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                Label("Kosong hari ini", systemImage: "calendar")
            }
        case .systemSmall:
            smallView
        default:
            listView
        }
    }

    private var smallView: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(Fmt.date(entry.date, "EEEE").uppercased())
                .font(.caption2.weight(.bold))
                .foregroundStyle(Color(hex: "FF8A80"))
            Text(Fmt.date(entry.date, "d"))
                .font(.system(size: 40, weight: .bold, design: .rounded))
            Spacer(minLength: 0)
            if let next = entry.events.first {
                Text(next.title).font(.caption.weight(.semibold)).lineLimit(2)
                Text(next.occurs(on: entry.date) ? next.timeText : Fmt.relativeDue(next.start))
                    .font(.caption2).opacity(0.75)
            } else {
                Text(entry.isConnected ? "Tidak ada acara" : "Hubungkan Google").font(.caption).opacity(0.8)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .foregroundStyle(.white)
    }

    private var listView: some View {
        let limit = family == .systemLarge ? 6 : 3
        let events = family == .systemLarge ? entry.events : (todayEvents.isEmpty ? entry.events : todayEvents)
        return HStack(alignment: .top, spacing: 14) {
            VStack(alignment: .leading, spacing: 2) {
                Text(Fmt.date(entry.date, "EEEE").uppercased())
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(Color(hex: "FF8A80"))
                Text(Fmt.date(entry.date, "d"))
                    .font(.system(size: 36, weight: .bold, design: .rounded))
                Spacer(minLength: 0)
                if entry.todosDue > 0 {
                    Label("\(entry.todosDue)", systemImage: "checklist").font(.caption.weight(.semibold))
                }
            }
            VStack(alignment: .leading, spacing: 6) {
                if events.isEmpty {
                    Spacer()
                    Text(entry.isConnected ? "Tidak ada acara mendatang ✨" : "Buka Deskboard untuk menghubungkan Google Calendar")
                        .font(.subheadline)
                    Spacer()
                } else {
                    ForEach(events.prefix(limit)) { event in
                        HStack(spacing: 8) {
                            RoundedRectangle(cornerRadius: 2)
                                .fill(Color(hex: event.colorHex ?? "FFFFFF"))
                                .frame(width: 4)
                            VStack(alignment: .leading, spacing: 0) {
                                Text(event.title).font(.subheadline.weight(.semibold)).lineLimit(1)
                                Text(event.occurs(on: entry.date) ? event.timeText : "\(Fmt.relativeDue(event.start)) · \(event.timeText)")
                                    .font(.caption2).opacity(0.75)
                            }
                        }
                        .frame(maxHeight: 36)
                    }
                    Spacer(minLength: 0)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .foregroundStyle(.white)
    }
}

struct AgendaWidget: Widget {
    let kind = "AgendaWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: AgendaProvider()) { entry in
            AgendaWidgetView(entry: entry)
                .containerBackground(for: .widget) { WidgetWallpaperBackground() }
                .widgetURL(DeepLink.url("calendar"))
        }
        .configurationDisplayName("Agenda")
        .description("Jadwal Google Calendar berikutnya & tugas hari ini.")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge, .accessoryRectangular, .accessoryInline])
    }
}
