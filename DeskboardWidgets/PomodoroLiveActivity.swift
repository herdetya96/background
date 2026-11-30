import ActivityKit
import SwiftUI
import WidgetKit

/// Live Activity pomodoro di Lock Screen & Dynamic Island.
struct PomodoroLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: PomodoroActivityAttributes.self) { context in
            LockScreenPomodoroView(state: context.state)
                .activityBackgroundTint(Color.black.opacity(0.6))
                .activitySystemActionForegroundColor(.white)
                .widgetURL(DeepLink.url("pomodoro"))
        } dynamicIsland: { context in
            let color = Color(hex: context.state.phase.colorHex)
            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    Label(context.state.phase.title, systemImage: "timer")
                        .font(.headline)
                        .foregroundStyle(color)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    Text(context.state.phase.emoji).font(.title2)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    VStack(spacing: 6) {
                        countdown(context.state)
                            .font(.system(size: 40, weight: .bold, design: .rounded))
                            .monospacedDigit()
                        progress(context.state).tint(color)
                    }
                }
            } compactLeading: {
                Text(context.state.phase.emoji)
            } compactTrailing: {
                countdown(context.state)
                    .monospacedDigit()
                    .frame(maxWidth: 52)
                    .foregroundStyle(color)
            } minimal: {
                Text(context.state.phase.emoji)
            }
            .widgetURL(DeepLink.url("pomodoro"))
            .keylineTint(color)
        }
    }
}

private func interval(_ state: PomodoroActivityAttributes.ContentState) -> ClosedRange<Date> {
    let start = state.endDate.addingTimeInterval(-state.phaseDuration)
    let now = Date()
    let lower = min(start, now)
    return lower...max(state.endDate, lower.addingTimeInterval(1))
}

@ViewBuilder
private func countdown(_ state: PomodoroActivityAttributes.ContentState) -> some View {
    if state.isRunning {
        Text(timerInterval: Date()...max(state.endDate, Date()), countsDown: true)
    } else {
        Text(Fmt.duration(state.remaining))
    }
}

@ViewBuilder
private func progress(_ state: PomodoroActivityAttributes.ContentState) -> some View {
    ProgressView(timerInterval: interval(state), countsDown: false) {
        EmptyView()
    } currentValueLabel: {
        EmptyView()
    }
}

private struct LockScreenPomodoroView: View {
    let state: PomodoroActivityAttributes.ContentState

    var body: some View {
        let color = Color(hex: state.phase.colorHex)
        HStack(spacing: 16) {
            Text(state.phase.emoji)
                .font(.system(size: 36))
                .frame(width: 56, height: 56)
                .background(color.opacity(0.25), in: Circle())
            VStack(alignment: .leading, spacing: 4) {
                Text(state.phase.title).font(.headline).foregroundStyle(color)
                countdown(state)
                    .font(.system(size: 32, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(.white)
                progress(state).tint(color)
            }
        }
        .padding(16)
    }
}
