import SwiftData
import SwiftUI

struct PomodoroView: View {
    @EnvironmentObject private var engine: PomodoroEngine
    @Query(sort: \FocusSession.endedAt, order: .reverse) private var sessions: [FocusSession]
    @State private var showSettings = false

    var body: some View {
        ScrollView {
            VStack(spacing: 28) {
                phasePicker
                timerRing
                controls
                cycleDots
                statsCard
                weekChart
                recentSessions
            }
            .padding(24)
            .frame(maxWidth: 640)
            .frame(maxWidth: .infinity)
        }
        .background(
            LinearGradient(
                colors: [engine.phaseColor.opacity(0.18), Color(nsColor: .windowBackgroundColor)],
                startPoint: .top, endPoint: .center
            )
            .ignoresSafeArea()
            .animation(.easeInOut, value: engine.phase)
        )
        .navigationTitle("Pomodoro")
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button { showSettings = true } label: { Label("Pengaturan timer", systemImage: "slider.horizontal.3") }
            }
        }
        .sheet(isPresented: $showSettings) {
            NavigationStack {
                Form { PomodoroSettingsSection() }
                    .formStyle(.grouped)
                    .navigationTitle("Pengaturan Timer")
                    .toolbar {
                        ToolbarItem(placement: .confirmationAction) { Button("Selesai") { showSettings = false } }
                    }
            }
            .frame(width: 460, height: 420)
        }
    }

    private var phasePicker: some View {
        HStack(spacing: 8) {
            ForEach(PomodoroPhase.allCases) { phase in
                Button {
                    engine.select(phase)
                } label: {
                    Text(phase.title)
                        .font(.subheadline.weight(.semibold))
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                        .padding(.horizontal, 12).padding(.vertical, 8)
                        .frame(maxWidth: .infinity)
                        .background(
                            engine.phase == phase ? Color(hex: phase.colorHex) : Color.primary.opacity(0.08),
                            in: Capsule()
                        )
                        .foregroundStyle(engine.phase == phase ? Color.white : Color.primary)
                }
                .buttonStyle(.plain)
            }
        }
    }

    private var timerRing: some View {
        ZStack {
            Circle()
                .stroke(engine.phaseColor.opacity(0.15), lineWidth: 18)
            Circle()
                .trim(from: 0, to: engine.progress)
                .stroke(engine.phaseColor, style: StrokeStyle(lineWidth: 18, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .animation(.linear(duration: 1), value: engine.progress)
            VStack(spacing: 6) {
                Text(engine.phase.emoji).font(.largeTitle)
                Text(Fmt.duration(engine.remaining))
                    .font(.system(size: 64, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .contentTransition(.numericText(countsDown: true))
                Text(engine.isRunning ? "Sedang berjalan" : "Dijeda")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
        }
        .frame(width: 280, height: 280)
        .padding(.top, 8)
    }

    private var controls: some View {
        HStack(spacing: 28) {
            circleButton("arrow.counterclockwise", size: 56) { engine.reset() }
            Button {
                engine.toggle()
            } label: {
                Image(systemName: engine.isRunning ? "pause.fill" : "play.fill")
                    .font(.system(size: 34, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(width: 88, height: 88)
                    .background(engine.phaseColor, in: Circle())
                    .shadow(color: engine.phaseColor.opacity(0.4), radius: 14, y: 6)
            }
            .buttonStyle(.plain)
            .keyboardShortcut(.space, modifiers: [])
            circleButton("forward.end.fill", size: 56) { engine.skip() }
        }
    }

    private func circleButton(_ symbol: String, size: CGFloat, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.title3.weight(.semibold))
                .frame(width: size, height: size)
                .background(Color.primary.opacity(0.08), in: Circle())
        }
        .buttonStyle(.plain)
    }

    private var cycleDots: some View {
        let total = max(1, engine.settings.longBreakEvery)
        return HStack(spacing: 10) {
            ForEach(0..<total, id: \.self) { index in
                Circle()
                    .fill(index < engine.state.focusCountInCycle ? Color(hex: PomodoroPhase.focus.colorHex) : Color.primary.opacity(0.08))
                    .frame(width: 12, height: 12)
            }
            Text("menuju istirahat panjang").font(.caption).foregroundStyle(.secondary)
        }
    }

    private var statsCard: some View {
        let todaySeconds = PomodoroEngine.focusSeconds(on: Date(), sessions: sessions)
        let todayCount = sessions.filter { Calendar.current.isDateInToday($0.endedAt) }.count
        let streak = PomodoroEngine.streak(sessions: sessions)
        return HStack {
            stat(Fmt.minutesText(todaySeconds), "Fokus hari ini", "clock.fill", .orange)
            Divider().frame(height: 40)
            stat("\(todayCount)/\(engine.settings.dailyGoal)", "Pomodoro", "target", .red)
            Divider().frame(height: 40)
            stat("\(streak) hari", "Streak", "flame.fill", .pink)
        }
        .padding()
        .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
    }

    private func stat(_ value: String, _ label: String, _ symbol: String, _ color: Color) -> some View {
        VStack(spacing: 4) {
            Image(systemName: symbol).foregroundStyle(color)
            Text(value).font(.headline).monospacedDigit()
            Text(label).font(.caption2).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
    }

    /// Grafik batang menit fokus 7 hari terakhir.
    private var weekChart: some View {
        let cal = Calendar.current
        let today = cal.startOfDay(for: Date())
        let days: [Date] = (0..<7).reversed().compactMap { cal.date(byAdding: .day, value: -$0, to: today) }
        let values = days.map { PomodoroEngine.focusSeconds(on: $0, sessions: sessions) / 60 }
        let maxValue = max(values.max() ?? 0, 1)

        return VStack(alignment: .leading, spacing: 12) {
            Text("7 hari terakhir").font(.headline)
            HStack(alignment: .bottom, spacing: 10) {
                ForEach(Array(days.enumerated()), id: \.offset) { index, day in
                    VStack(spacing: 6) {
                        Text("\(Int(values[index]))").font(.system(size: 10)).foregroundStyle(.secondary)
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .fill(cal.isDateInToday(day) ? Color(hex: PomodoroPhase.focus.colorHex) : Color(hex: PomodoroPhase.focus.colorHex).opacity(0.4))
                            .frame(height: max(4, CGFloat(values[index] / maxValue) * 100))
                        Text(Fmt.date(day, "EEEEE")).font(.caption2).foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity)
                }
            }
            .frame(height: 140, alignment: .bottom)
        }
        .padding()
        .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
    }

    @ViewBuilder
    private var recentSessions: some View {
        if !sessions.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                Text("Sesi terakhir").font(.headline)
                ForEach(sessions.prefix(5)) { session in
                    HStack {
                        Image(systemName: "checkmark.seal.fill").foregroundStyle(Color(hex: PomodoroPhase.focus.colorHex))
                        Text("\(Fmt.date(session.endedAt, "EEE d MMM")), \(Fmt.time(session.startedAt))–\(Fmt.time(session.endedAt))")
                            .font(.subheadline)
                        Spacer()
                        Text(Fmt.minutesText(session.durationSeconds)).font(.subheadline.weight(.semibold))
                    }
                }
            }
            .padding()
            .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        }
    }
}

/// Dipakai di sheet pomodoro dan halaman Pengaturan.
struct PomodoroSettingsSection: View {
    @EnvironmentObject private var engine: PomodoroEngine
    @AppStorage(SoundPreferences.effectsKey, store: AppGroup.defaults) private var soundEffects = true
    @AppStorage(SoundPreferences.alarmKey, store: AppGroup.defaults) private var alarm = true

    var body: some View {
        Section("Durasi") {
            Stepper("Fokus: \(engine.settings.focusMinutes) menit", value: $engine.settings.focusMinutes, in: 5...90, step: 5)
            Stepper("Istirahat: \(engine.settings.shortBreakMinutes) menit", value: $engine.settings.shortBreakMinutes, in: 1...30)
            Stepper("Istirahat panjang: \(engine.settings.longBreakMinutes) menit", value: $engine.settings.longBreakMinutes, in: 5...60, step: 5)
            Stepper("Istirahat panjang tiap \(engine.settings.longBreakEvery) sesi", value: $engine.settings.longBreakEvery, in: 2...8)
        }
        Section("Suara") {
            Toggle("Efek suara saat menekan play / jeda", isOn: $soundEffects)
            Toggle("Alarm saat waktu habis", isOn: $alarm)
            Button("Coba suara alarm") { AlarmPlayer.shared.preview() }
            Text("Alarm berbunyi berulang sampai kamu menekan play, ulang, atau Stop di notch (maks. \(Int(AlarmPlayer.maxDuration)) detik).")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        Section("Kebiasaan") {
            Stepper("Target harian: \(engine.settings.dailyGoal) pomodoro", value: $engine.settings.dailyGoal, in: 1...20)
            Toggle("Mulai fase berikutnya otomatis", isOn: $engine.settings.autoStartNext)
        }
    }
}
