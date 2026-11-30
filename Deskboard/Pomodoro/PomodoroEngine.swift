import ActivityKit
import Combine
import SwiftData
import SwiftUI
import WidgetKit

/// Timer pomodoro yang berjalan di app. State disimpan di App Group supaya widget ikut sinkron.
@MainActor
final class PomodoroEngine: ObservableObject {
    @Published private(set) var state: PomodoroState
    @Published private(set) var now = Date()
    @Published var settings: PomodoroSettings {
        didSet {
            guard settings != oldValue else { return }
            PomodoroStore.saveSettings(settings)
            if !state.isRunning && state.remaining == state.phaseDuration {
                PomodoroLogic.reset(&state, settings: settings)
                persist()
            }
        }
    }

    private var ticker: AnyCancellable?
    private var askedForNotifications = false

    init() {
        state = PomodoroStore.loadState()
        settings = PomodoroStore.loadSettings()
        ticker = Timer.publish(every: 1, on: .main, in: .common)
            .autoconnect()
            .sink { [weak self] date in self?.tick(date) }
    }

    // MARK: Derived

    var remaining: TimeInterval { state.remaining(at: now) }
    var progress: Double { state.progress(at: now) }
    var phase: PomodoroPhase { state.phase }
    var isRunning: Bool { state.isRunning }
    var phaseColor: Color { Color(hex: state.phase.colorHex) }

    // MARK: Actions

    func start() {
        if !askedForNotifications {
            askedForNotifications = true
            Task { await PomodoroNotifier.requestAuthorization() }
        }
        PomodoroLogic.start(&state)
        Haptics.tap()
        commit()
    }

    func pause() {
        PomodoroLogic.pause(&state)
        Haptics.tap()
        commit()
    }

    func toggle() {
        state.isRunning ? pause() : start()
    }

    func reset() {
        PomodoroLogic.reset(&state, settings: settings)
        commit()
    }

    func skip() {
        PomodoroLogic.complete(&state, settings: settings, context: nil, countAsCompleted: false)
        commit()
    }

    func select(_ phase: PomodoroPhase) {
        PomodoroLogic.select(phase, state: &state, settings: settings)
        commit()
    }

    /// Dipanggil saat app aktif lagi — ambil perubahan dari widget dan cek fase yang sudah habis.
    func syncFromStore() {
        state = PomodoroStore.loadState()
        settings = PomodoroStore.loadSettings()
        now = Date()
        if state.isFinished(at: now) {
            finishPhase()
        } else {
            updateLiveActivity()
        }
    }

    // MARK: Internals

    private func tick(_ date: Date) {
        now = date
        if state.isFinished(at: date) {
            finishPhase()
        }
    }

    private func finishPhase() {
        let context = SharedModelContainer.shared.mainContext
        PomodoroLogic.complete(&state, settings: settings, context: context, now: now)
        Haptics.success()
        commit()
    }

    private func commit() {
        persist()
        PomodoroNotifier.sync(with: state)
        updateLiveActivity()
        WidgetCenter.shared.reloadAllTimelines()
    }

    private func persist() {
        PomodoroStore.save(state)
    }

    private func updateLiveActivity() {
        guard ActivityAuthorizationInfo().areActivitiesEnabled else { return }
        let activities = Activity<PomodoroActivityAttributes>.activities

        guard state.isRunning, let endDate = state.endDate else {
            Task {
                for activity in activities {
                    await activity.end(nil, dismissalPolicy: .immediate)
                }
            }
            return
        }

        let content = ActivityContent(
            state: PomodoroActivityAttributes.ContentState(
                phase: state.phase,
                endDate: endDate,
                phaseDuration: state.phaseDuration,
                isRunning: true,
                remaining: state.remaining(at: Date())
            ),
            staleDate: endDate.addingTimeInterval(60)
        )

        if let activity = activities.first {
            Task { await activity.update(content) }
        } else {
            _ = try? Activity.request(
                attributes: PomodoroActivityAttributes(),
                content: content,
                pushType: nil
            )
        }
    }

    // MARK: Stats

    static func focusSeconds(on day: Date, sessions: [FocusSession]) -> Double {
        sessions
            .filter { Calendar.current.isDate($0.endedAt, inSameDayAs: day) }
            .reduce(0) { $0 + $1.durationSeconds }
    }

    /// Jumlah hari berturut-turut (sampai hari ini) yang punya minimal 1 sesi fokus.
    static func streak(sessions: [FocusSession]) -> Int {
        let cal = Calendar.current
        let days = Set(sessions.map { cal.startOfDay(for: $0.endedAt) })
        var count = 0
        var day = cal.startOfDay(for: Date())
        if !days.contains(day) {
            guard let yesterday = cal.date(byAdding: .day, value: -1, to: day) else { return 0 }
            day = yesterday
        }
        while days.contains(day) {
            count += 1
            guard let previous = cal.date(byAdding: .day, value: -1, to: day) else { break }
            day = previous
        }
        return count
    }
}
