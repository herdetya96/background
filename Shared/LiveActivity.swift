import ActivityKit
import Foundation

struct PomodoroActivityAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        var phase: PomodoroPhase
        var endDate: Date
        var phaseDuration: TimeInterval
        var isRunning: Bool
        var remaining: TimeInterval
    }

    var sessionName: String = "Deskboard"
}
