import PhotosUI
import SwiftUI
import UserNotifications

struct SettingsView: View {
    @EnvironmentObject private var google: GoogleCalendarService
    @EnvironmentObject private var appearance: AppearanceStore

    @State private var wallpaperItem: PhotosPickerItem?
    @State private var showExport = false
    @State private var notificationStatus: UNAuthorizationStatus = .notDetermined
    @Environment(\.openURL) private var openURL

    var body: some View {
        Form {
            googleSection
            wallpaperSection
            PomodoroSettingsSection()
            notificationSection
            Section("Tentang") {
                LabeledContent("Versi", value: Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "-")
                Text("Tambahkan widget Deskboard ke Home Screen / Lock Screen: tekan lama layar utama → tombol + → cari “Deskboard”.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
        .navigationTitle("Pengaturan")
        .sheet(isPresented: $showExport) { WallpaperExportView() }
        .task { await refreshNotificationStatus() }
        .onChange(of: wallpaperItem) { _, item in
            guard let item else { return }
            Task {
                if let data = try? await item.loadTransferable(type: Data.self) {
                    appearance.useImage(data: data)
                }
                wallpaperItem = nil
            }
        }
    }

    private var googleSection: some View {
        Section {
            if google.isSignedIn {
                LabeledContent("Akun", value: google.email ?? "-")
                if let sync = EventCache.lastSync {
                    LabeledContent("Sinkron terakhir", value: Fmt.date(sync, "d MMM HH:mm"))
                }
                if !google.calendars.isEmpty {
                    DisclosureGroup("Kalender (\(google.calendars.filter(\.isSelected).count) aktif)") {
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
                Button("Sinkronkan sekarang") { Task { await google.refreshAll() } }
                Button("Keluar dari Google", role: .destructive) { google.signOut() }
            } else {
                Button {
                    Task { await google.signIn() }
                } label: {
                    Label("Masuk dengan Google", systemImage: "person.crop.circle.badge.plus")
                }
                .disabled(!google.isConfigured)
                if !google.isConfigured {
                    Text("GOOGLE_CLIENT_ID belum diisi di Config/Deskboard.xcconfig. Lihat README bagian “Google Calendar”.")
                        .font(.footnote)
                        .foregroundStyle(.orange)
                }
            }
        } header: {
            Text("Google Calendar")
        }
    }

    private var wallpaperSection: some View {
        Section("Wallpaper Desktop") {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 12) {
                    ForEach(WallpaperPreset.allCases) { preset in
                        Button {
                            appearance.usePreset(preset)
                            Haptics.tap()
                        } label: {
                            VStack(spacing: 6) {
                                RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    .fill(preset.gradient)
                                    .frame(width: 60, height: 100)
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                                            .strokeBorder(Color.accentColor, lineWidth: appearance.choice == preset.rawValue ? 3 : 0)
                                    )
                                Text(preset.title).font(.caption2).lineLimit(1)
                            }
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.vertical, 6)
            }
            PhotosPicker(selection: $wallpaperItem, matching: .images) {
                Label(appearance.isCustom ? "Ganti foto wallpaper" : "Pakai foto sendiri", systemImage: "photo")
            }
            VStack(alignment: .leading) {
                Text("Redupkan wallpaper: \(Int(appearance.dimAmount * 100))%")
                Slider(value: $appearance.dimAmount, in: 0...0.6)
            }
            Button {
                showExport = true
            } label: {
                Label("Buat wallpaper iPhone (kalender & tugas)", systemImage: "iphone.gen3")
            }
        }
    }

    private var notificationSection: some View {
        Section("Notifikasi") {
            switch notificationStatus {
            case .authorized, .provisional, .ephemeral:
                Label("Notifikasi pomodoro aktif", systemImage: "bell.badge.fill").foregroundStyle(.green)
            case .denied:
                Button("Buka Pengaturan iOS untuk mengaktifkan notifikasi") {
                    if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                }
            default:
                Button("Izinkan notifikasi") {
                    Task {
                        await PomodoroNotifier.requestAuthorization()
                        await refreshNotificationStatus()
                    }
                }
            }
        }
    }

    private func refreshNotificationStatus() async {
        notificationStatus = await UNUserNotificationCenter.current().notificationSettings().authorizationStatus
    }
}
