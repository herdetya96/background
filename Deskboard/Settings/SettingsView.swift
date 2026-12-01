import ServiceManagement
import SwiftUI
import UserNotifications

/// Jendela Pengaturan (⌘,).
struct SettingsView: View {
    var body: some View {
        TabView {
            GeneralSettingsTab()
                .tabItem { Label("Umum", systemImage: "gearshape") }
            GoogleSettingsTab()
                .tabItem { Label("Google", systemImage: "calendar") }
            Form { PomodoroSettingsSection() }
                .formStyle(.grouped)
                .tabItem { Label("Pomodoro", systemImage: "timer") }
        }
    }
}

private struct GeneralSettingsTab: View {
    @EnvironmentObject private var appState: AppState
    @State private var launchAtLogin = SMAppService.mainApp.status == .enabled
    @State private var launchError: String?
    @State private var notificationStatus: UNAuthorizationStatus = .notDetermined

    var body: some View {
        Form {
            Section("Startup") {
                Toggle("Buka Deskboard saat login", isOn: $launchAtLogin)
                    .onChange(of: launchAtLogin) { _, enabled in
                        do {
                            if enabled { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
                            launchError = nil
                        } catch {
                            launchError = error.localizedDescription
                            launchAtLogin = SMAppService.mainApp.status == .enabled
                        }
                    }
                if let launchError {
                    Text(launchError).font(.caption).foregroundStyle(.red)
                }
            }
            Section("Latar belakang") {
                Toggle("Sembunyikan ikon Dock saat jendela ditutup", isOn: $appState.hideDockWhenClosed)
                Toggle("Tampilkan notch (Dynamic Island) di tengah atas layar", isOn: $appState.showNotch)
                Text("Menutup jendela (✕) tidak menghentikan Deskboard — widget desktop, notch, dan ikon menu bar tetap jalan. Pilih Keluar di menu bar atau ⌘Q untuk berhenti.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Section("Widget desktop") {
                Toggle("Tampilkan widget di desktop", isOn: $appState.showDesktopWidgets)
                Picker("Lapisan", selection: $appState.layerMode) {
                    ForEach(DesktopLayerMode.allCases) { Text($0.title).tag($0) }
                }
            }
            Section("Notifikasi") {
                switch notificationStatus {
                case .authorized, .provisional:
                    Label("Notifikasi pomodoro aktif", systemImage: "bell.badge.fill").foregroundStyle(.green)
                case .denied:
                    Button("Buka Pengaturan Sistem → Notifikasi") {
                        if let url = URL(string: "x-apple.systempreferences:com.apple.Notifications-Settings.extension") {
                            NSWorkspace.shared.open(url)
                        }
                    }
                default:
                    Button("Izinkan notifikasi") {
                        Task {
                            await PomodoroNotifier.requestAuthorization()
                            await refreshNotifications()
                        }
                    }
                }
            }
            Section("Widget macOS") {
                Text("Widget Deskboard juga tersedia di Notification Center dan bisa ditaruh di desktop (macOS Sonoma ke atas): klik kanan desktop → Edit Widget → cari “Deskboard”.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .task { await refreshNotifications() }
    }

    private func refreshNotifications() async {
        notificationStatus = await UNUserNotificationCenter.current().notificationSettings().authorizationStatus
    }
}

private struct GoogleSettingsTab: View {
    @EnvironmentObject private var google: GoogleCalendarService

    var body: some View {
        Form {
            if google.isSignedIn {
                Section("Akun") {
                    LabeledContent("Email", value: google.email ?? "-")
                    if let sync = EventCache.lastSync {
                        LabeledContent("Sinkron terakhir", value: Fmt.date(sync, "d MMM HH:mm"))
                    }
                    HStack {
                        Button("Sinkronkan sekarang") { Task { await google.refreshAll() } }
                        Spacer()
                        Button("Keluar", role: .destructive) { google.signOut() }
                    }
                }
                if !google.calendars.isEmpty {
                    Section("Kalender") {
                        ForEach(google.calendars) { cal in
                            HStack {
                                Circle().fill(Color(hex: cal.colorHex ?? "8E8E93")).frame(width: 10, height: 10)
                                Text(cal.name)
                                Spacer()
                                if cal.isSelected { Image(systemName: "checkmark").foregroundStyle(.tint) }
                            }
                        }
                        Text("Pilihan kalender mengikuti yang dicentang di Google Calendar.")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }
            } else {
                Section {
                    Button("Masuk dengan Google") { Task { await google.signIn() } }
                        .disabled(!google.isConfigured)
                    if !google.isConfigured {
                        Text("GOOGLE_CLIENT_ID dan GOOGLE_REVERSED_CLIENT_ID belum diisi di Config/Deskboard.xcconfig. Lihat README bagian “Google Calendar”.")
                            .font(.callout)
                            .foregroundStyle(.orange)
                    }
                    if let error = google.errorMessage {
                        Text(error).font(.caption).foregroundStyle(.red)
                    }
                }
            }
        }
        .formStyle(.grouped)
    }
}
