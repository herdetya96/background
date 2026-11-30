import PhotosUI
import SwiftData
import SwiftUI

struct DiaryEditorView: View {
    let entry: DiaryEntry?

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext

    @State private var date = Date()
    @State private var title = ""
    @State private var text = ""
    @State private var mood = "🙂"
    @State private var photoData: Data?
    @State private var photoItem: PhotosPickerItem?
    @State private var confirmDelete = false
    @FocusState private var bodyFocused: Bool

    private static let prompts = [
        "Apa satu hal yang bikin kamu senyum hari ini?",
        "Apa yang kamu pelajari hari ini?",
        "Apa yang ingin kamu lakukan lebih baik besok?",
        "Tiga hal yang kamu syukuri hari ini…",
        "Siapa yang membantumu hari ini?"
    ]

    @State private var prompt = DiaryEditorView.prompts.randomElement() ?? ""

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    DatePicker("Tanggal", selection: $date, displayedComponents: .date)
                        .font(.subheadline)

                    VStack(alignment: .leading, spacing: 8) {
                        Text("Perasaanmu").font(.subheadline.weight(.semibold))
                        HStack {
                            ForEach(Mood.all, id: \.emoji) { item in
                                Button {
                                    mood = item.emoji
                                    Haptics.tap()
                                } label: {
                                    Text(item.emoji)
                                        .font(.title)
                                        .frame(maxWidth: .infinity)
                                        .padding(.vertical, 6)
                                        .background(
                                            mood == item.emoji ? Color.accentColor.opacity(0.2) : Color.clear,
                                            in: RoundedRectangle(cornerRadius: 12)
                                        )
                                        .scaleEffect(mood == item.emoji ? 1.1 : 1)
                                }
                                .buttonStyle(.plain)
                                .accessibilityLabel(item.label)
                            }
                        }
                        Text(Mood.label(for: mood)).font(.caption).foregroundStyle(.secondary)
                    }

                    TextField("Judul", text: $title)
                        .font(.title2.weight(.bold))

                    ZStack(alignment: .topLeading) {
                        if text.isEmpty {
                            Text(prompt)
                                .foregroundStyle(.tertiary)
                                .padding(.top, 8)
                                .padding(.leading, 5)
                        }
                        TextEditor(text: $text)
                            .focused($bodyFocused)
                            .frame(minHeight: 240)
                            .scrollContentBackground(.hidden)
                    }

                    photoSection
                }
                .padding(20)
            }
            .navigationTitle(entry == nil ? "Catatan Baru" : "Edit Catatan")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Batal") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Simpan", action: save).fontWeight(.semibold) }
                if entry != nil {
                    ToolbarItem(placement: .bottomBar) {
                        Button("Hapus catatan", role: .destructive) { confirmDelete = true }
                    }
                }
            }
            .confirmationDialog("Hapus catatan ini?", isPresented: $confirmDelete, titleVisibility: .visible) {
                Button("Hapus", role: .destructive) {
                    if let entry { modelContext.delete(entry) }
                    dismiss()
                }
            }
            .onAppear(perform: load)
            .onChange(of: photoItem) { _, item in
                guard let item else { return }
                Task {
                    if let data = try? await item.loadTransferable(type: Data.self),
                       let prepared = ImageTools.prepare(data) {
                        photoData = prepared.full
                    }
                }
            }
        }
    }

    @ViewBuilder
    private var photoSection: some View {
        if let photoData, let image = UIImage(data: photoData) {
            ZStack(alignment: .topTrailing) {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFit()
                    .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                Button {
                    withAnimation { self.photoData = nil; photoItem = nil }
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.title2)
                        .symbolRenderingMode(.palette)
                        .foregroundStyle(.white, .black.opacity(0.5))
                }
                .padding(8)
            }
        } else {
            PhotosPicker(selection: $photoItem, matching: .images) {
                Label("Tambah foto", systemImage: "photo.badge.plus")
                    .frame(maxWidth: .infinity)
                    .padding()
                    .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 14))
            }
        }
    }

    private func load() {
        guard let entry else { return }
        date = entry.date
        title = entry.title
        text = entry.body
        mood = entry.mood
        photoData = entry.photoData
    }

    private func save() {
        let target: DiaryEntry
        if let entry {
            target = entry
        } else {
            target = DiaryEntry()
            modelContext.insert(target)
        }
        target.date = date
        target.title = title.trimmingCharacters(in: .whitespacesAndNewlines)
        target.body = text
        target.mood = mood
        target.photoData = photoData
        target.updatedAt = Date()
        Haptics.success()
        dismiss()
    }
}
