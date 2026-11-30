import SwiftData
import SwiftUI

struct DiaryListView: View {
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \DiaryEntry.date, order: .reverse) private var entries: [DiaryEntry]

    @State private var search = ""
    @State private var editing: DiaryEntry?
    @State private var showNew = false

    private var filtered: [DiaryEntry] {
        guard !search.isEmpty else { return entries }
        return entries.filter {
            $0.title.localizedCaseInsensitiveContains(search) || $0.body.localizedCaseInsensitiveContains(search)
        }
    }

    /// Dikelompokkan per bulan: "November 2026".
    private var sections: [(key: Date, items: [DiaryEntry])] {
        let cal = Calendar.deskboard
        let groups = Dictionary(grouping: filtered) { cal.startOfMonth(for: $0.date) }
        return groups.keys.sorted(by: >).map { (key: $0, items: groups[$0] ?? []) }
    }

    var body: some View {
        List {
            if search.isEmpty {
                Section {
                    MoodWeekStrip(entries: entries)
                        .listRowInsets(EdgeInsets(top: 12, leading: 16, bottom: 12, trailing: 16))
                }
            }

            if filtered.isEmpty {
                EmptyStateView(
                    symbol: "book.closed",
                    title: search.isEmpty ? "Diary masih kosong" : "Tidak ditemukan",
                    message: search.isEmpty ? "Mulai tulis cerita harimu — sedikit saja juga boleh." : "Coba kata kunci lain."
                )
                .listRowBackground(Color.clear)
            }

            ForEach(sections, id: \.key) { section in
                Section(Fmt.date(section.key, "MMMM yyyy")) {
                    ForEach(section.items) { entry in
                        DiaryRow(entry: entry)
                            .contentShape(Rectangle())
                            .onTapGesture { editing = entry }
                            .swipeActions {
                                Button(role: .destructive) {
                                    withAnimation { modelContext.delete(entry) }
                                } label: { Label("Hapus", systemImage: "trash") }
                            }
                    }
                }
            }
        }
        .listStyle(.insetGrouped)
        .searchable(text: $search, prompt: "Cari di diary")
        .navigationTitle("Diary")
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button { showNew = true } label: { Image(systemName: "square.and.pencil") }
            }
        }
        .sheet(item: $editing) { entry in DiaryEditorView(entry: entry) }
        .sheet(isPresented: $showNew) { DiaryEditorView(entry: nil) }
    }
}

struct DiaryRow: View {
    let entry: DiaryEntry

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            VStack(spacing: 0) {
                Text(Fmt.date(entry.date, "d")).font(.title2.weight(.bold))
                Text(Fmt.date(entry.date, "EEE")).font(.caption2).foregroundStyle(.secondary)
            }
            .frame(width: 40)

            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Text(entry.mood)
                    Text(entry.title.isEmpty ? "Tanpa judul" : entry.title)
                        .font(.headline)
                        .lineLimit(1)
                }
                if !entry.body.isEmpty {
                    Text(entry.body)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                }
            }
            Spacer(minLength: 0)
            if let data = entry.photoData, let image = UIImage(data: data) {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
                    .frame(width: 52, height: 52)
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            }
        }
        .padding(.vertical, 4)
    }
}

/// Mood 7 hari terakhir.
struct MoodWeekStrip: View {
    let entries: [DiaryEntry]

    private var days: [Date] {
        let cal = Calendar.current
        let today = cal.startOfDay(for: Date())
        return (0..<7).reversed().compactMap { cal.date(byAdding: .day, value: -$0, to: today) }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Mood minggu ini").font(.subheadline.weight(.semibold))
            HStack {
                ForEach(days, id: \.self) { day in
                    let mood = entries.first { Calendar.current.isDate($0.date, inSameDayAs: day) }?.mood
                    VStack(spacing: 4) {
                        Text(mood ?? "·")
                            .font(.title2)
                            .frame(width: 36, height: 36)
                            .background(Color(.tertiarySystemFill), in: Circle())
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
