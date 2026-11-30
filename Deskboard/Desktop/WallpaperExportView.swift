import SwiftData
import SwiftUI

/// Membuat gambar wallpaper iPhone berisi kalender bulan ini + daftar tugas,
/// lalu menyimpannya ke app Foto (pasang lewat Pengaturan → Wallpaper).
struct WallpaperExportView: View {
    enum ExportContent: String, CaseIterable, Identifiable {
        case both = "Kalender + Tugas"
        case calendar = "Kalender"
        case todos = "Tugas"
        case clean = "Polos"
        var id: String { rawValue }
    }

    @Environment(\.dismiss) private var dismiss
    @Environment(\.displayScale) private var displayScale
    @EnvironmentObject private var appearance: AppearanceStore
    @Query(filter: #Predicate<TodoItem> { $0.isDone == false }, sort: \TodoItem.createdAt, order: .reverse)
    private var todos: [TodoItem]

    @State private var content: ExportContent = .both
    @State private var status: String?
    @State private var saver = PhotoSaver()

    private var screenSize: CGSize {
        let scene = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first
        return scene?.screen.bounds.size ?? CGSize(width: 393, height: 852)
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 20) {
                Picker("Isi", selection: $content) {
                    ForEach(ExportContent.allCases) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)

                GeometryReader { geo in
                    let scale = min(geo.size.width / screenSize.width, geo.size.height / screenSize.height)
                    exportCanvas
                        .frame(width: screenSize.width, height: screenSize.height)
                        .scaleEffect(scale)
                        .frame(width: screenSize.width * scale, height: screenSize.height * scale)
                        .clipShape(RoundedRectangle(cornerRadius: 28 * scale + 8, style: .continuous))
                        .shadow(radius: 12)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }

                if let status {
                    Text(status).font(.footnote).foregroundStyle(.secondary)
                }

                Button {
                    save()
                } label: {
                    Label("Simpan ke Foto", systemImage: "square.and.arrow.down")
                        .fontWeight(.semibold)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                }
                .buttonStyle(.borderedProminent)
            }
            .padding()
            .navigationTitle("Wallpaper iPhone")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Tutup") { dismiss() } }
            }
        }
    }

    private var exportCanvas: some View {
        WallpaperExportCanvas(
            preset: appearance.preset,
            customImage: appearance.isCustom ? appearance.customImage : nil,
            dim: appearance.dimAmount,
            showCalendar: content == .both || content == .calendar,
            todos: (content == .both || content == .todos) ? Array(todos.prefix(6).map(\.title)) : []
        )
    }

    @MainActor
    private func save() {
        let renderer = ImageRenderer(content: exportCanvas.frame(width: screenSize.width, height: screenSize.height))
        renderer.scale = displayScale
        guard let image = renderer.uiImage else {
            status = "Gagal membuat gambar."
            return
        }
        saver.save(image) { error in
            if let error {
                status = "Gagal menyimpan: \(error.localizedDescription)"
            } else {
                Haptics.success()
                status = "Tersimpan ✅ Buka Pengaturan → Wallpaper untuk memasangnya."
            }
        }
    }
}

/// Komposisi wallpaper. Hanya memakai view yang bisa dirender ImageRenderer (tanpa material blur).
struct WallpaperExportCanvas: View {
    let preset: WallpaperPreset
    let customImage: UIImage?
    let dim: Double
    let showCalendar: Bool
    let todos: [String]

    private let cal = Calendar.deskboard

    var body: some View {
        GeometryReader { geo in
            ZStack {
                if let customImage {
                    Image(uiImage: customImage)
                        .resizable()
                        .scaledToFill()
                        .frame(width: geo.size.width, height: geo.size.height)
                        .clipped()
                } else {
                    preset.gradient
                }
                Color.black.opacity(dim)

                VStack(spacing: 16) {
                    // Ruang kosong untuk jam Lock Screen.
                    Spacer().frame(height: geo.size.height * 0.36)
                    if showCalendar { calendarCard }
                    if !todos.isEmpty { todoCard }
                    Spacer()
                }
                .padding(.horizontal, 28)
            }
        }
    }

    private var calendarCard: some View {
        let now = Date()
        let days = cal.monthGridDays(for: now)
        let symbols = cal.veryShortStandaloneWeekdaySymbols
        let first = cal.firstWeekday - 1
        let ordered = Array(symbols[first...]) + Array(symbols[..<first])
        let columns = Array(repeating: GridItem(.flexible(), spacing: 2), count: 7)

        return VStack(spacing: 8) {
            Text(Fmt.date(now, "MMMM yyyy").uppercased())
                .font(.system(size: 13, weight: .bold, design: .rounded))
                .kerning(2)
            LazyVGrid(columns: columns, spacing: 4) {
                ForEach(Array(ordered.enumerated()), id: \.offset) { _, s in
                    Text(s).font(.system(size: 10, weight: .semibold)).opacity(0.6)
                }
                ForEach(days, id: \.self) { day in
                    let inMonth = cal.isDate(day, equalTo: now, toGranularity: .month)
                    let isToday = cal.isDateInToday(day)
                    Text(inMonth ? "\(cal.component(.day, from: day))" : "")
                        .font(.system(size: 12, weight: isToday ? .bold : .regular, design: .rounded))
                        .frame(width: 24, height: 22)
                        .background(isToday ? Color.white.opacity(0.9) : Color.clear, in: Circle())
                        .foregroundStyle(isToday ? Color.black : Color.white)
                }
            }
        }
        .foregroundStyle(.white)
        .padding(16)
        .background(Color.black.opacity(0.28), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
    }

    private var todoCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("FOKUS HARI INI")
                .font(.system(size: 12, weight: .bold, design: .rounded))
                .kerning(2)
                .opacity(0.8)
            ForEach(Array(todos.enumerated()), id: \.offset) { _, title in
                HStack(spacing: 8) {
                    Image(systemName: "circle").font(.system(size: 12))
                    Text(title).font(.system(size: 15, weight: .medium, design: .rounded)).lineLimit(1)
                }
            }
        }
        .foregroundStyle(.white)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(Color.black.opacity(0.28), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
    }
}
