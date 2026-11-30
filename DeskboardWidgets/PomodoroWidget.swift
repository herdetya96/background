import AppIntents
import SwiftUI
import WidgetKit

struct PomodoroEntry: TimelineEntry {
    let date: Date
    let state: PomodoroState
    let focusCountToday: Int
    let dailyGoal: Int
}

struct PomodoroProvider: TimelineProvider {
    func placeholder(in context: Context) -> PomodoroEntry {
        PomodoroEntry(date: Date(), state: PomodoroState(), focusCountToday: 3, dailyGoal: 8)
    }

    func getSnapshot(in context: Context, completion: @escaping (PomodoroEntry) -> Void) {
        completion(entry(at: Date()))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<PomodoroEntry>) -> Void) {
        let now = Date()
        var entries = [entry(at: now)]
        let state = PomodoroStore.loadState()
        if state.isRunning, let end = state.endDate, end > now {
            entries.append(entry(at: end)) // tampilkan "selesai" tepat waktu
        }
        completion(Timeline(entries: entries, policy: .never))
    }

    private func entry(at date: Date) -> PomodoroEntry {
        PomodoroEntry(
            date: date,
            state: PomodoroStore.loadState(),
            focusCountToday: WidgetData.focusCountToday(),
            dailyGoal: PomodoroStore.loadSettings().dailyGoal
        )
    }
}

struct PomodoroWidgetView: View {
    let entry: PomodoroEntry
    @Environment(\.widgetFamily) private var family

    private var state: PomodoroState { entry.state }
    private var color: Color { Color(hex: state.phase.colorHex) }
    private var isActive: Bool { state.isRunning && !state.isFinished(at: entry.date) }
    private var finished: Bool { state.isFinished(at: entry.date) }

    private var interval: ClosedRange<Date>? {
        guard isActive, let start = state.startDate, let end = state.endDate, start < end else { return nil }
        return start...end
    }

    var body: some View {
        switch family {
        case .accessoryCircular:
            circular
        case .accessoryRectangular:
            VStack(alignment: .leading, spacing: 2) {
                Text("\(state.phase.emoji) \(state.phase.title)").font(.headline)
                timerText.font(.title3.weight(.bold)).monospacedDigit()
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        default:
            small
        }
    }

    @ViewBuilder
    private var timerText: some View {
        if let interval {
            Text(timerInterval: interval, countsDown: true)
        } else if finished {
            Text("Selesai!")
        } else {
            Text(Fmt.duration(state.remaining))
        }
    }

    private var circular: some View {
        ZStack {
            AccessoryWidgetBackground()
            if let interval {
                ProgressView(timerInterval: interval, countsDown: true) {
                    Text(state.phase.emoji)
                } currentValueLabel: {
                    Text(state.phase.emoji)
                }
                .progressViewStyle(.circular)
            } else {
                VStack(spacing: 0) {
                    Text(state.phase.emoji)
                    Text(finished ? "✓" : Fmt.duration(state.remaining)).font(.caption2).monospacedDigit()
                }
            }
        }
    }

    private var small: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("\(state.phase.emoji) \(state.phase.title)")
                    .font(.caption.weight(.bold))
                    .lineLimit(1)
                Spacer(minLength: 0)
            }
            timerText
                .font(.system(size: 34, weight: .bold, design: .rounded))
                .monospacedDigit()
                .minimumScaleFactor(0.6)
                .lineLimit(1)
            if let interval {
                ProgressView(timerInterval: interval, countsDown: false) { EmptyView() } currentValueLabel: { EmptyView() }
                    .tint(.white)
            } else {
                ProgressView(value: state.progress(at: entry.date)).tint(.white)
            }
            Spacer(minLength: 0)
            HStack {
                Button(intent: TogglePomodoroIntent()) {
                    Image(systemName: isActive ? "pause.fill" : "play.fill")
                        .font(.body.weight(.bold))
                        .foregroundStyle(color)
                        .frame(width: 38, height: 38)
                        .background(.white, in: Circle())
                }
                .buttonStyle(.plain)
                Spacer()
                VStack(alignment: .trailing, spacing: 0) {
                    Text("\(entry.focusCountToday)/\(entry.dailyGoal)").font(.headline)
                    Text("hari ini").font(.caption2).opacity(0.8)
                }
            }
        }
        .foregroundStyle(.white)
    }
}

struct PomodoroWidget: Widget {
    let kind = "PomodoroWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: PomodoroProvider()) { entry in
            PomodoroWidgetView(entry: entry)
                .containerBackground(for: .widget) {
                    LinearGradient(
                        colors: [Color(hex: entry.state.phase.colorHex), Color(hex: entry.state.phase.colorHex).opacity(0.7)],
                        startPoint: .topLeading, endPoint: .bottomTrailing
                    )
                }
                .widgetURL(DeepLink.url("pomodoro"))
        }
        .configurationDisplayName("Pomodoro")
        .description("Mulai atau jeda timer fokus tanpa membuka app.")
        .supportedFamilies([.systemSmall, .accessoryCircular, .accessoryRectangular])
    }
}
