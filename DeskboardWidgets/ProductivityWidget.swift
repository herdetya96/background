import SwiftUI
import WidgetKit

struct ProductivityEntry: TimelineEntry {
    let date: Date
    let focusSeconds: Double
    let focusCount: Int
    let dailyGoal: Int
    let todosDone: Int
    let todosRemaining: Int
    let nextEvent: CalendarEvent?
    let mood: String?
}

struct ProductivityProvider: TimelineProvider {
    func placeholder(in context: Context) -> ProductivityEntry {
        ProductivityEntry(date: Date(), focusSeconds: 5400, focusCount: 4, dailyGoal: 8, todosDone: 5, todosRemaining: 3, nextEvent: AgendaEntry.sample.events.first, mood: "😄")
    }

    func getSnapshot(in context: Context, completion: @escaping (ProductivityEntry) -> Void) {
        completion(context.isPreview ? placeholder(in: context) : load())
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<ProductivityEntry>) -> Void) {
        let next = Calendar.current.date(byAdding: .minute, value: 30, to: Date()) ?? Date()
        completion(Timeline(entries: [load()], policy: .after(next)))
    }

    private func load() -> ProductivityEntry {
        ProductivityEntry(
            date: Date(),
            focusSeconds: WidgetData.focusSecondsToday(),
            focusCount: WidgetData.focusCountToday(),
            dailyGoal: PomodoroStore.loadSettings().dailyGoal,
            todosDone: WidgetData.todosCompletedToday(),
            todosRemaining: WidgetData.openTodos(limit: 0).remaining,
            nextEvent: EventCache.upcoming(limit: 1).first,
            mood: WidgetData.todayMood()
        )
    }
}

struct ProductivityWidgetView: View {
    let entry: ProductivityEntry
    @Environment(\.widgetFamily) private var family

    private var goalProgress: Double {
        min(1, Double(entry.focusCount) / Double(max(1, entry.dailyGoal)))
    }

    private var todoProgress: Double {
        let total = entry.todosDone + entry.todosRemaining
        return total == 0 ? 0 : Double(entry.todosDone) / Double(total)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(Fmt.greeting(for: entry.date)).font(.headline)
                Spacer()
                Text(entry.mood ?? "📝").font(.title3)
            }
            HStack(spacing: 14) {
                ring(progress: goalProgress, color: Color(hex: "FF6B6B"), value: Fmt.minutesText(entry.focusSeconds), label: "Fokus")
                ring(progress: todoProgress, color: Color(hex: "34C759"), value: "\(entry.todosDone)/\(entry.todosDone + entry.todosRemaining)", label: "Tugas")
                if family != .systemSmall {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("BERIKUTNYA").font(.caption2.weight(.bold)).opacity(0.7)
                        if let event = entry.nextEvent {
                            Text(event.title).font(.subheadline.weight(.semibold)).lineLimit(2)
                            Text(event.occurs(on: entry.date) ? event.timeText : Fmt.relativeDue(event.start))
                                .font(.caption2).opacity(0.75)
                        } else {
                            Text("Tidak ada acara").font(.caption).opacity(0.8)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            Spacer(minLength: 0)
        }
        .foregroundStyle(.white)
    }

    private func ring(progress: Double, color: Color, value: String, label: String) -> some View {
        VStack(spacing: 4) {
            ZStack {
                Circle().stroke(.white.opacity(0.2), lineWidth: 6)
                Circle()
                    .trim(from: 0, to: progress)
                    .stroke(color, style: StrokeStyle(lineWidth: 6, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                Text(value)
                    .font(.system(size: 11, weight: .bold, design: .rounded))
                    .minimumScaleFactor(0.6)
                    .lineLimit(1)
                    .padding(6)
            }
            .frame(width: 56, height: 56)
            Text(label).font(.caption2).opacity(0.8)
        }
    }
}

struct ProductivityWidget: Widget {
    let kind = "ProductivityWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: ProductivityProvider()) { entry in
            ProductivityWidgetView(entry: entry)
                .containerBackground(for: .widget) { WidgetWallpaperBackground() }
                .widgetURL(DeepLink.url("pomodoro"))
        }
        .configurationDisplayName("Produktivitas")
        .description("Ringkasan fokus, tugas, mood, dan acara berikutnya.")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}
