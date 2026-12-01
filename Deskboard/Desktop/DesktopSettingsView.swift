import PhotosUI
import SwiftData
import SwiftUI

/// Halaman "Desktop & Wallpaper": atur widget desktop dan pasang wallpaper Mac.
struct DesktopSettingsView: View {
    @EnvironmentObject private var appState: AppState
    @EnvironmentObject private var wallpaper: WallpaperService
    @Query(filter: #Predicate<TodoItem> { $0.isDone == false }, sort: \TodoItem.createdAt, order: .reverse)
    private var todos: [TodoItem]

    @State private var photoItem: PhotosPickerItem?
    @State private var composeBase: WallpaperPreset = .midnight
    @State private var composeCalendar = true
    @State private var composeTodos = true
    @State private var composeQuote = "Sedikit demi sedikit, lama-lama menjadi bukit."
    @State private var status: String?

    private let columns = [GridItem(.adaptive(minimum: 120), spacing: 12)]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                widgetSection
                presetSection
                composerSection
            }
            .padding(24)
        }
        .navigationTitle("Desktop & Wallpaper")
        .onChange(of: photoItem) { _, item in
            guard let item else { return }
            Task {
                if let data = try? await item.loadTransferable(type: Data.self) {
                    wallpaper.applyPhoto(data: data)
                    status = wallpaper.lastError ?? "Foto dipasang sebagai wallpaper ✅"
                }
                photoItem = nil
            }
        }
    }

    // MARK: Widgets

    private var widgetSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Widget di Desktop").font(.title2.weight(.bold))
            Text("Widget Deskboard mengambang di atas wallpaper Mac-mu, di semua Space. Klik dua kali sebuah widget untuk membuka fiturnya, klik kanan untuk opsi lain.")
                .foregroundStyle(.secondary)
            HStack(spacing: 12) {
                Toggle("Tampilkan widget", isOn: $appState.showDesktopWidgets)
                    .toggleStyle(.switch)
                Spacer()
                Button(appState.isEditingDesktop ? "Selesai mengatur" : "Atur tata letak…") {
                    appState.isEditingDesktop.toggle()
                }
                .buttonStyle(.borderedProminent)
            }
            Picker("Lapisan", selection: $appState.layerMode) {
                ForEach(DesktopLayerMode.allCases) { Text($0.title).tag($0) }
            }
            if NSScreen.screens.count > 1 {
                Picker("Tampilkan di layar", selection: $appState.screenIndex) {
                    ForEach(Array(NSScreen.screens.enumerated()), id: \.offset) { index, screen in
                        Text(index == 0 ? "\(screen.localizedName) (utama)" : screen.localizedName).tag(index)
                    }
                }
            }
            Text("Tips: tekan ⌘⇧E untuk mengatur tata letak, ⌘⇧D untuk menyembunyikan/menampilkan widget.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .panelCard()
    }

    // MARK: Presets

    private var presetSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Wallpaper Mac").font(.title2.weight(.bold))
                Spacer()
                PhotosPicker(selection: $photoItem, matching: .images) {
                    Label("Pakai foto…", systemImage: "photo")
                }
            }
            // Wallpaper dari desain Figma.
            HStack(spacing: 16) {
                EmeraldGridWallpaper()
                    .frame(width: 240, height: 150)
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                VStack(alignment: .leading, spacing: 8) {
                    Text("Emerald Grid").font(.headline)
                    Text("Wallpaper hijau bergaris grid dari desain Figma-mu — pasangan untuk widget pomodoro, taskboard, dan photodump.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                    Button("Pasang Emerald Grid") {
                        wallpaper.applyComposition(EmeraldGridWallpaper())
                        status = wallpaper.lastError ?? "Wallpaper Emerald Grid dipasang ✅"
                    }
                    .buttonStyle(.borderedProminent)
                }
            }
            Divider()
            LazyVGrid(columns: columns, spacing: 12) {
                ForEach(WallpaperPreset.allCases) { preset in
                    Button {
                        wallpaper.applyPreset(preset)
                        status = wallpaper.lastError ?? "Wallpaper “\(preset.title)” dipasang ✅"
                    } label: {
                        VStack(spacing: 6) {
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .fill(preset.gradient)
                                .aspectRatio(16 / 10, contentMode: .fit)
                                .overlay(
                                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                                        .strokeBorder(Color.accentColor, lineWidth: wallpaper.choice == preset.rawValue ? 3 : 0)
                                )
                            Text(preset.title).font(.caption)
                        }
                    }
                    .buttonStyle(.plain)
                }
            }
            Text("Foto dari menu Galeri juga bisa dipasang sebagai wallpaper.")
                .font(.caption).foregroundStyle(.secondary)
            if let status {
                Text(status).font(.callout).foregroundStyle(.secondary)
            }
        }
        .panelCard()
    }

    // MARK: Composer

    private var composerSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Wallpaper Produktif").font(.title2.weight(.bold))
            Text("Gabungkan kalender bulan ini, daftar tugas, dan kutipan favorit langsung ke wallpaper — tetap terlihat walau aplikasi ditutup.")
                .foregroundStyle(.secondary)

            HStack(alignment: .top, spacing: 20) {
                composition
                    .frame(width: wallpaper.pointSize.width, height: wallpaper.pointSize.height)
                    .scaleEffect(360 / max(wallpaper.pointSize.width, 1), anchor: .topLeading)
                    .frame(width: 360, height: 360 * wallpaper.pointSize.height / max(wallpaper.pointSize.width, 1), alignment: .topLeading)
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .shadow(radius: 6)

                Form {
                    Picker("Latar", selection: $composeBase) {
                        ForEach(WallpaperPreset.allCases) { Text($0.title).tag($0) }
                    }
                    Toggle("Kalender bulan ini", isOn: $composeCalendar)
                    Toggle("Daftar tugas", isOn: $composeTodos)
                    TextField("Kutipan", text: $composeQuote, axis: .vertical)
                        .lineLimit(2...4)
                    Button("Pasang sebagai wallpaper") {
                        wallpaper.applyComposition(composition)
                        status = wallpaper.lastError ?? "Wallpaper produktif dipasang ✅"
                    }
                    .buttonStyle(.borderedProminent)
                }
                .formStyle(.columns)
            }
        }
        .panelCard()
    }

    private var composition: some View {
        WallpaperComposition(
            preset: composeBase,
            showCalendar: composeCalendar,
            todos: composeTodos ? Array(todos.prefix(6).map(\.title)) : [],
            quote: composeQuote
        )
    }
}

/// Komposisi wallpaper (hanya view yang bisa dirender ImageRenderer — tanpa blur material).
/// Konten ditaruh di kiri supaya tidak bertabrakan dengan widget desktop di sisi kanan.
struct WallpaperComposition: View {
    let preset: WallpaperPreset
    let showCalendar: Bool
    let todos: [String]
    let quote: String

    private let cal = Calendar.deskboard

    var body: some View {
        ZStack(alignment: .topLeading) {
            preset.gradient
            VStack(alignment: .leading, spacing: 28) {
                if !quote.isEmpty {
                    Text("“\(quote)”")
                        .font(.system(size: 30, weight: .semibold, design: .serif))
                        .italic()
                        .frame(maxWidth: 520, alignment: .leading)
                }
                if showCalendar { calendarCard }
                if !todos.isEmpty { todoCard }
                Spacer()
            }
            .foregroundStyle(.white)
            .padding(.leading, 80)
            .padding(.top, 90)
        }
    }

    private var calendarCard: some View {
        let now = Date()
        let days = cal.monthGridDays(for: now)
        let symbols = cal.veryShortStandaloneWeekdaySymbols
        let first = cal.firstWeekday - 1
        let ordered = Array(symbols[first...]) + Array(symbols[..<first])
        let columns = Array(repeating: GridItem(.fixed(34), spacing: 4), count: 7)

        return VStack(alignment: .leading, spacing: 10) {
            Text(Fmt.date(now, "MMMM yyyy").uppercased())
                .font(.system(size: 15, weight: .bold, design: .rounded))
                .kerning(3)
            LazyVGrid(columns: columns, spacing: 6) {
                ForEach(Array(ordered.enumerated()), id: \.offset) { _, s in
                    Text(s).font(.system(size: 12, weight: .semibold)).opacity(0.6)
                }
                ForEach(days, id: \.self) { day in
                    let inMonth = cal.isDate(day, equalTo: now, toGranularity: .month)
                    let isToday = cal.isDateInToday(day)
                    Text(inMonth ? "\(cal.component(.day, from: day))" : "")
                        .font(.system(size: 14, weight: isToday ? .bold : .regular, design: .rounded))
                        .frame(width: 30, height: 26)
                        .background(isToday ? Color.white.opacity(0.9) : Color.clear, in: Circle())
                        .foregroundStyle(isToday ? Color.black : Color.white)
                }
            }
        }
        .padding(20)
        .background(Color.black.opacity(0.25), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
    }

    private var todoCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("FOKUS MINGGU INI")
                .font(.system(size: 13, weight: .bold, design: .rounded))
                .kerning(3)
                .opacity(0.8)
            ForEach(Array(todos.enumerated()), id: \.offset) { _, title in
                HStack(spacing: 10) {
                    Image(systemName: "circle").font(.system(size: 13))
                    Text(title).font(.system(size: 17, weight: .medium, design: .rounded)).lineLimit(1)
                }
            }
        }
        .frame(width: 300, alignment: .leading)
        .padding(20)
        .background(Color.black.opacity(0.25), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
    }
}

// MARK: - Calendar helpers (dipakai Kalender & komposisi wallpaper)

extension Calendar {
    func startOfMonth(for date: Date) -> Date {
        self.date(from: dateComponents([.year, .month], from: date)) ?? startOfDay(for: date)
    }

    /// 42 hari (6 minggu) yang ditampilkan di grid bulan.
    func monthGridDays(for month: Date) -> [Date] {
        let first = startOfMonth(for: month)
        let weekday = component(.weekday, from: first)
        let leading = (weekday - firstWeekday + 7) % 7
        guard let gridStart = date(byAdding: .day, value: -leading, to: first) else { return [] }
        return (0..<42).compactMap { date(byAdding: .day, value: $0, to: gridStart) }
    }

    func monthGridRange(for month: Date) -> Range<Date> {
        let days = monthGridDays(for: month)
        guard let first = days.first, let last = days.last,
              let end = date(byAdding: .day, value: 1, to: last) else {
            return month..<month.addingTimeInterval(86_400 * 31)
        }
        return first..<end
    }
}
