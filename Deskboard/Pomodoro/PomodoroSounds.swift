import AppKit

/// Efek suara pomodoro (file WAV buatan Deskboard di Resources/Sounds).
@MainActor
enum PomodoroSounds {
    private static var cache: [String: NSSound] = [:]

    private static func sound(_ name: String) -> NSSound? {
        if let cached = cache[name] { return cached }
        guard let url = Bundle.main.url(forResource: name, withExtension: "wav"),
              let sound = NSSound(contentsOf: url, byReference: true) else { return nil }
        cache[name] = sound
        return sound
    }

    /// Klik saat menekan play / jeda.
    static func playToggle(starting: Bool) {
        guard SoundPreferences.effects, let sound = sound(starting ? "pomodoro-start" : "pomodoro-pause") else { return }
        sound.stop()
        sound.volume = 0.7
        sound.play()
        E2E.log("sound \(starting ? "start" : "pause")")
    }
}

/// Alarm lonceng yang berulang sampai dihentikan (berhenti sendiri setelah batas waktu).
@MainActor
final class AlarmPlayer {
    static let shared = AlarmPlayer()
    static let maxDuration: TimeInterval = 30

    private var sound: NSSound?
    private var stopTask: Task<Void, Never>?
    var onAutoStop: (() -> Void)?

    private init() {}

    func start() {
        stop()
        guard let url = Bundle.main.url(forResource: "pomodoro-alarm", withExtension: "wav"),
              let sound = NSSound(contentsOf: url, byReference: true) else { return }
        sound.loops = true
        sound.volume = 0.9
        sound.play()
        self.sound = sound
        E2E.log("alarm start")
        stopTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: UInt64(Self.maxDuration * 1_000_000_000))
            guard !Task.isCancelled else { return }
            self?.stop()
            self?.onAutoStop?()
        }
    }

    /// Satu kali putar untuk mencoba suara dari Pengaturan.
    func preview() {
        guard let url = Bundle.main.url(forResource: "pomodoro-alarm", withExtension: "wav"),
              let sound = NSSound(contentsOf: url, byReference: true) else { return }
        sound.play()
    }

    func stop() {
        stopTask?.cancel()
        stopTask = nil
        sound?.stop()
        sound = nil
    }
}
