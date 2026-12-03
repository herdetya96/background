import Foundation
import SwiftData
import UserNotifications

enum PomodoroPhase: String, Codable, CaseIterable, Identifiable {
    case focus, shortBreak, longBreak

    var id: String { rawValue }

    var title: String {
        switch self {
        case .focus: return "Fokus"
        case .shortBreak: return "Istirahat"
        case .longBreak: return "Istirahat Panjang"
        }
    }

    var emoji: String {
        switch self {
        case .focus: return "🎯"
        case .shortBreak: return "☕️"
        case .longBreak: return "🌿"
        }
    }

    var colorHex: String {
        switch self {
        case .focus: return "FF6B6B"
        case .shortBreak: return "4ECDC4"
        case .longBreak: return "7C83FD"
        }
    }
}

struct PomodoroSettings: Codable, Equatable {
    var focusMinutes: Int = 25
    var shortBreakMinutes: Int = 5
    var longBreakMinutes: Int = 15
    var longBreakEvery: Int = 4
    var autoStartNext: Bool = false
    var dailyGoal: Int = 8

    func duration(for phase: PomodoroPhase) -> TimeInterval {
        switch phase {
        case .focus: return TimeInterval(focusMinutes * 60)
        case .shortBreak: return TimeInterval(shortBreakMinutes * 60)
        case .longBreak: return TimeInterval(longBreakMinutes * 60)
        }
    }
}

struct PomodoroState: Codable, Equatable {
    var phase: PomodoroPhase = .focus
    var isRunning: Bool = false
    /// Waktu selesai fase saat timer berjalan.
    var endDate: Date?
    /// Sisa waktu saat timer dijeda.
    var remaining: TimeInterval = 25 * 60
    var phaseDuration: TimeInterval = 25 * 60
    /// Jumlah sesi fokus selesai dalam siklus saat ini (reset setelah istirahat panjang).
    var focusCountInCycle: Int = 0

    func remaining(at date: Date) -> TimeInterval {
        if isRunning, let endDate {
            return max(0, endDate.timeIntervalSince(date))
        }
        return remaining
    }

    func progress(at date: Date) -> Double {
        guard phaseDuration > 0 else { return 0 }
        return min(1, max(0, 1 - remaining(at: date) / phaseDuration))
    }

    func isFinished(at date: Date) -> Bool {
        isRunning && (endDate.map { $0 <= date } ?? false)
    }

    var startDate: Date? {
        endDate.map { $0.addingTimeInterval(-phaseDuration) }
    }
}

enum PomodoroStore {
    private static let stateKey = "pomodoro.state"
    private static let settingsKey = "pomodoro.settings"

    static func loadState() -> PomodoroState {
        guard let data = AppGroup.defaults.data(forKey: stateKey),
              let state = try? JSONDecoder().decode(PomodoroState.self, from: data) else {
            var state = PomodoroState()
            let duration = loadSettings().duration(for: .focus)
            state.remaining = duration
            state.phaseDuration = duration
            return state
        }
        return state
    }

    static func save(_ state: PomodoroState) {
        if let data = try? JSONEncoder().encode(state) {
            AppGroup.defaults.set(data, forKey: stateKey)
        }
    }

    static func loadSettings() -> PomodoroSettings {
        guard let data = AppGroup.defaults.data(forKey: settingsKey),
              let settings = try? JSONDecoder().decode(PomodoroSettings.self, from: data) else {
            return PomodoroSettings()
        }
        return settings
    }

    static func saveSettings(_ settings: PomodoroSettings) {
        if let data = try? JSONEncoder().encode(settings) {
            AppGroup.defaults.set(data, forKey: settingsKey)
        }
    }
}

/// Logika timer murni, dipakai app dan widget (App Intent).
enum PomodoroLogic {
    static func start(_ state: inout PomodoroState, now: Date = Date()) {
        guard !state.isRunning else { return }
        if state.remaining <= 0 { state.remaining = state.phaseDuration }
        state.endDate = now.addingTimeInterval(state.remaining)
        state.isRunning = true
    }

    static func pause(_ state: inout PomodoroState, now: Date = Date()) {
        guard state.isRunning else { return }
        state.remaining = state.remaining(at: now)
        state.endDate = nil
        state.isRunning = false
    }

    static func select(_ phase: PomodoroPhase, state: inout PomodoroState, settings: PomodoroSettings) {
        state.phase = phase
        state.isRunning = false
        state.endDate = nil
        state.phaseDuration = settings.duration(for: phase)
        state.remaining = state.phaseDuration
    }

    static func reset(_ state: inout PomodoroState, settings: PomodoroSettings) {
        select(state.phase, state: &state, settings: settings)
    }

    static func nextPhase(after state: PomodoroState, settings: PomodoroSettings) -> PomodoroPhase {
        switch state.phase {
        case .focus:
            return state.focusCountInCycle >= max(1, settings.longBreakEvery) ? .longBreak : .shortBreak
        case .shortBreak, .longBreak:
            return .focus
        }
    }

    /// Menyelesaikan fase saat ini. Jika fase fokus, catat ke log `FocusSession`.
    @discardableResult
    static func complete(
        _ state: inout PomodoroState,
        settings: PomodoroSettings,
        context: ModelContext?,
        now: Date = Date(),
        countAsCompleted: Bool = true
    ) -> PomodoroPhase {
        let finished = state.phase
        if finished == .focus && countAsCompleted {
            state.focusCountInCycle += 1
            if let context {
                let end = min(state.endDate ?? now, now)
                let session = FocusSession(
                    startedAt: end.addingTimeInterval(-state.phaseDuration),
                    endedAt: end,
                    durationSeconds: state.phaseDuration
                )
                context.insert(session)
                try? context.save()
            }
        }
        if finished == .longBreak { state.focusCountInCycle = 0 }

        let next = nextPhase(after: state, settings: settings)
        select(next, state: &state, settings: settings)
        if settings.autoStartNext { start(&state, now: now) }
        return finished
    }

    /// Toggle untuk tombol widget: kalau fase sudah habis → lanjut fase berikutnya.
    static func toggle(_ state: inout PomodoroState, settings: PomodoroSettings, context: ModelContext?, now: Date = Date()) {
        if state.isFinished(at: now) {
            complete(&state, settings: settings, context: context, now: now)
            if !state.isRunning { start(&state, now: now) }
        } else if state.isRunning {
            pause(&state, now: now)
        } else {
            start(&state, now: now)
        }
    }
}

/// Preferensi suara pomodoro (disimpan di App Group).
enum SoundPreferences {
    static let effectsKey = "sound.effects"
    static let alarmKey = "sound.alarm"

    /// Klik saat menekan play / jeda.
    static var effects: Bool { AppGroup.defaults.object(forKey: effectsKey) as? Bool ?? true }
    /// Alarm lonceng berulang saat waktu habis (dari app).
    static var alarm: Bool { AppGroup.defaults.object(forKey: alarmKey) as? Bool ?? true }
}

enum PomodoroNotifier {
    static let identifier = "pomodoro.phase.end"

    static func requestAuthorization() async {
        _ = try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge])
    }

    static func sync(with state: PomodoroState) {
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: [identifier])
        guard state.isRunning, let endDate = state.endDate, endDate > Date() else { return }

        let content = UNMutableNotificationContent()
        switch state.phase {
        case .focus:
            content.title = "Sesi fokus selesai 🎉"
            content.body = "Kerja bagus! Waktunya istirahat sebentar."
        case .shortBreak, .longBreak:
            content.title = "Istirahat selesai ⏰"
            content.body = "Yuk lanjut fokus lagi."
        }
        // Kalau alarm app aktif, notifikasi tanpa suara supaya tidak berbunyi dobel.
        content.sound = SoundPreferences.alarm ? nil : .default
        content.interruptionLevel = .timeSensitive

        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: max(1, endDate.timeIntervalSinceNow), repeats: false)
        center.add(UNNotificationRequest(identifier: identifier, content: content, trigger: trigger))
    }
}
