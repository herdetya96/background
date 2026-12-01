import AppKit
import Combine
import SwiftData
import SwiftUI
import WidgetKit

/// Timer pomodoro yang berjalan di app. State disimpan di App Group supaya widget ikut sinkron.
@MainActor
final class PomodoroEngine: ObservableObject {
    static let shared = PomodoroEngine()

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

    private init() {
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

    /// Teks untuk menu bar, mis. "🎯 24:13".
    var menuBarText: String? {
        guard state.isRunning || state.remaining < state.phaseDuration else { return nil }
        return "\(state.phase.emoji) \(Fmt.duration(remaining))"
    }

    // MARK: Actions

    func start() {
        if !askedForNotifications {
            askedForNotifications = true
            Task { await PomodoroNotifier.requestAuthorization() }
        }
        PomodoroLogic.start(&state)
        commit()
    }

    func pause() {
        PomodoroLogic.pause(&state)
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

    /// Ambil perubahan dari widget (App Intent) dan cek fase yang sudah habis.
    func syncFromStore() {
        state = PomodoroStore.loadState()
        settings = PomodoroStore.loadSettings()
        now = Date()
        if state.isFinished(at: now) { finishPhase() }
    }

    // MARK: Internals

    private func tick(_ date: Date) {
        now = date
        if state.isFinished(at: date) { finishPhase() }
    }

    private func finishPhase() {
        let context = SharedModelContainer.shared.mainContext
        PomodoroLogic.complete(&state, settings: settings, context: context, now: now)
        NSSound(named: NSSound.Name("Glass"))?.play()
        commit()
    }

    private func commit() {
        E2E.log("pomodoro isRunning=\(state.isRunning)")
        persist()
        PomodoroNotifier.sync(with: state)
        WidgetCenter.shared.reloadAllTimelines()
    }

    private func persist() {
        PomodoroStore.save(state)
    }

    // MARK: Stats

    nonisolated static func focusSeconds(on day: Date, sessions: [FocusSession]) -> Double {
        sessions
            .filter { Calendar.current.isDate($0.endedAt, inSameDayAs: day) }
            .reduce(0) { $0 + $1.durationSeconds }
    }

    /// Jumlah hari berturut-turut (sampai hari ini) yang punya minimal 1 sesi fokus.
    nonisolated static func streak(sessions: [FocusSession]) -> Int {
        let cal = Calendar.current
        let days = Set(sessions.map { cal.startOfDay(for: $0.endedAt) })
        var day = cal.startOfDay(for: Date())
        if !days.contains(day) {
            guard let yesterday = cal.date(byAdding: .day, value: -1, to: day) else { return 0 }
            day = yesterday
        }
        var count = 0
        while days.contains(day) {
            count += 1
            guard let previous = cal.date(byAdding: .day, value: -1, to: day) else { break }
            day = previous
        }
        return count
    }
}
