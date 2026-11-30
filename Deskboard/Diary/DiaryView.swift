import PhotosUI
import SwiftData
import SwiftUI

/// Diary dua kolom: daftar catatan di kiri, editor langsung di kanan (tersimpan otomatis).
struct DiaryView: View {
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \DiaryEntry.date, order: .reverse) private var entries: [DiaryEntry]

    @State private var selectedID: UUID?
    @State private var search = ""

    private var filtered: [DiaryEntry] {
        guard !search.isEmpty else { return entries }
        return entries.filter {
            $0.title.localizedCaseInsensitiveContains(search) || $0.body.localizedCaseInsensitiveContains(search)
        }
    }

    private var sections: [(key: Date, items: [DiaryEntry])] {
        let cal = Calendar.deskboard
        let groups = Dictionary(grouping: filtered) { cal.startOfMonth(for: $0.date) }
        return groups.keys.sorted(by: >).map { (key: $0, items: groups[$0] ?? []) }
    }

    private var selected: DiaryEntry? {
        entries.first { $0.id == selectedID }
    }

    var body: some View {
        HSplitView {
            VStack(spacing: 0) {
                MoodWeekStrip(entries: entries)
                    .padding(12)
                Divider()
                List(selection: $selectedID) {
                    ForEach(sections, id: \.key) { section in
                        Section(Fmt.date(section.key, "MMMM yyyy")) {
                            ForEach(section.items) { entry in
                                DiaryRow(entry: entry)
                                    .tag(entry.id)
                                    .contextMenu {
                                        Button("Hapus", role: .destructive) { delete(entry) }
                                    }
                            }
                        }
                    }
                }
                .listStyle(.sidebar)
                .overlay {
                    if filtered.isEmpty {
                        EmptyStateView(
                            symbol: "book.closed",
                            title: search.isEmpty ? "Diary masih kosong" : "Tidak ditemukan",
                            message: search.isEmpty ? "Klik ✎ untuk menulis catatan pertama." : "Coba kata kunci lain."
                        )
                    }
                }
            }
            .frame(minWidth: 260, idealWidth: 300, maxWidth: 380)

            Group {
                if let entry = selected {
                    DiaryEditor(entry: entry)
                        .id(entry.id)
                } else {
                    EmptyStateView(symbol: "square.and.pencil", title: "Pilih atau buat catatan", message: "Tulis cerita harimu — sedikit saja juga boleh.")
                }
            }
            .frame(minWidth: 420, maxWidth: .infinity, maxHeight: .infinity)
        }
        .navigationTitle("Diary")
        .searchable(text: $search, prompt: "Cari di diary")
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button(action: newEntry) { Label("Catatan baru", systemImage: "square.and.pencil") }
                    .keyboardShortcut("n", modifiers: .command)
            }
            if let entry = selected {
                ToolbarItem {
                    Button(role: .destructive) { delete(entry) } label: { Label("Hapus", systemImage: "trash") }
                }
            }
        }
        .onAppear {
            if selectedID == nil { selectedID = entries.first?.id }
        }
    }

    private func newEntry() {
        // Satu catatan per hari: kalau hari ini sudah ada, buka saja.
        if let today = entries.first(where: { Calendar.current.isDateInToday($0.date) }) {
            selectedID = today.id
            return
        }
        let entry = DiaryEntry()
        modelContext.insert(entry)
        selectedID = entry.id
    }

    private func delete(_ entry: DiaryEntry) {
        if selectedID == entry.id { selectedID = nil }
        modelContext.delete(entry)
    }
}

struct DiaryRow: View {
    let entry: DiaryEntry

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            VStack(spacing: 0) {
                Text(Fmt.date(entry.date, "d")).font(.title3.weight(.bold))
                Text(Fmt.date(entry.date, "EEE")).font(.caption2).foregroundStyle(.secondary)
            }
            .frame(width: 34)
            VStack(alignment: .leading, spacing: 2) {
                Text("\(entry.mood) \(entry.title.isEmpty ? "Tanpa judul" : entry.title)")
                    .font(.headline)
                    .lineLimit(1)
                if !entry.body.isEmpty {
                    Text(entry.body).font(.caption).foregroundStyle(.secondary).lineLimit(2)
                }
            }
        }
        .padding(.vertical, 3)
    }
}

struct MoodWeekStrip: View {
    let entries: [DiaryEntry]

    private var days: [Date] {
        let cal = Calendar.current
        let today = cal.startOfDay(for: Date())
        return (0..<7).reversed().compactMap { cal.date(byAdding: .day, value: -$0, to: today) }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Mood minggu ini").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
            HStack(spacing: 4) {
                ForEach(days, id: \.self) { day in
                    let mood = entries.first { Calendar.current.isDate($0.date, inSameDayAs: day) }?.mood
                    VStack(spacing: 2) {
                        Text(mood ?? "·")
                            .font(.title3)
                            .frame(width: 30, height: 30)
                            .background(Color.primary.opacity(0.06), in: Circle())
                            .opacity(mood == nil ? 0.5 : 1)
                        Text(Fmt.date(day, "EEEEE"))
                            .font(.caption2)
                            .foregroundStyle(Calendar.current.isDateInToday(day) ? Color.accentColor : Color.secondary)
                    }
                    .frame(maxWidth: .infinity)
                }
            }
        }
    }
}

/// Editor catatan — langsung mengubah model (SwiftData menyimpan otomatis).
struct DiaryEditor: View {
    @Bindable var entry: DiaryEntry
    @State private var photoItem: PhotosPickerItem?

    private static let prompts = [
        "Apa satu hal yang bikin kamu senyum hari ini?",
        "Apa yang kamu pelajari hari ini?",
        "Apa yang ingin kamu lakukan lebih baik besok?",
        "Tiga hal yang kamu syukuri hari ini…",
        "Siapa yang membantumu hari ini?"
    ]

    @State private var prompt = DiaryEditor.prompts.randomElement() ?? ""

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                HStack {
                    DatePicker("", selection: $entry.date, displayedComponents: .date)
                        .labelsHidden()
                        .fixedSize()
                    Spacer()
                    ForEach(Mood.all, id: \.emoji) { item in
                        Button {
                            entry.mood = item.emoji
                            entry.updatedAt = Date()
                        } label: {
                            Text(item.emoji)
                                .font(.title2)
                                .padding(4)
                                .background(
                                    entry.mood == item.emoji ? Color.accentColor.opacity(0.25) : Color.clear,
                                    in: RoundedRectangle(cornerRadius: 8)
                                )
                        }
                        .buttonStyle(.plain)
                        .help(item.label)
                    }
                }

                TextField("Judul", text: $entry.title)
                    .textFieldStyle(.plain)
                    .font(.system(size: 26, weight: .bold))

                ZStack(alignment: .topLeading) {
                    if entry.body.isEmpty {
                        Text(prompt)
                            .foregroundStyle(.tertiary)
                            .padding(.top, 1)
                            .padding(.leading, 5)
                            .allowsHitTesting(false)
                    }
                    TextEditor(text: $entry.body)
                        .font(.system(size: 15))
                        .scrollContentBackground(.hidden)
                        .frame(minHeight: 280)
                }

                photoSection
            }
            .padding(28)
            .frame(maxWidth: 760, alignment: .leading)
        }
        .onChange(of: entry.body) { _, _ in entry.updatedAt = Date() }
        .onChange(of: photoItem) { _, item in
            guard let item else { return }
            Task {
                if let data = try? await item.loadTransferable(type: Data.self), let prepared = ImageTools.prepare(data) {
                    entry.photoData = prepared.full
                }
                photoItem = nil
            }
        }
        .dropDestination(for: Data.self) { items, _ in
            guard let data = items.first, let prepared = ImageTools.prepare(data) else { return false }
            entry.photoData = prepared.full
            return true
        }
    }

    @ViewBuilder
    private var photoSection: some View {
        if let data = entry.photoData, let image = NSImage(data: data) {
            ZStack(alignment: .topTrailing) {
                Image(nsImage: image)
                    .resizable()
                    .scaledToFit()
                    .frame(maxHeight: 360)
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                Button {
                    entry.photoData = nil
                } label: {
                    Image(systemName: "xmark.circle.fill").font(.title2)
                }
                .buttonStyle(.plain)
                .padding(8)
            }
        } else {
            PhotosPicker(selection: $photoItem, matching: .images) {
                Label("Tambah foto (atau seret gambar ke sini)", systemImage: "photo.badge.plus")
            }
        }
    }
}
