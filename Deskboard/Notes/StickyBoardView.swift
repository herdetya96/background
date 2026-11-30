import SwiftData
import SwiftUI

/// Papan sticky notes — catatan bisa digeser bebas seperti di meja/kulkas.
struct StickyBoardView: View {
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \StickyNote.updatedAt) private var notes: [StickyNote]

    @State private var editing: StickyNote?
    @State private var draggingID: UUID?
    @State private var dragOffset: CGSize = .zero

    private let noteSize = CGSize(width: 190, height: 190)

    var body: some View {
        GeometryReader { geo in
            ZStack {
                DottedBackground()

                if notes.isEmpty {
                    VStack(spacing: 8) {
                        Image(systemName: "note.text.badge.plus").font(.system(size: 44))
                        Text("Klik dua kali catatan untuk mengedit, seret untuk memindahkan.").font(.caption)
                        Text("Klik + (⌘N) untuk menempel catatan pertama").font(.subheadline)
                    }
                    .foregroundStyle(.secondary)
                }

                ForEach(notes) { note in
                    StickyNoteView(note: note)
                        .frame(width: noteSize.width, height: noteSize.height)
                        .contentShape(Rectangle())
                        .onTapGesture(count: 2) { editing = note }
                        .contextMenu {
                            Button("Edit…") { editing = note }
                            Button(note.isPinned ? "Lepas dari desktop" : "Sematkan ke desktop") { note.isPinned.toggle() }
                            Menu("Warna") {
                                ForEach(StickyColor.allCases) { color in
                                    Button(color.title) { note.color = color }
                                }
                            }
                            Divider()
                            Button("Hapus", role: .destructive) { modelContext.delete(note) }
                        }
                        .gesture(drag(note, in: geo.size))
                        .rotationEffect(.degrees(note.rotation))
                        .scaleEffect(draggingID == note.id ? 1.08 : 1)
                        .shadow(color: .black.opacity(draggingID == note.id ? 0.3 : 0.15), radius: draggingID == note.id ? 16 : 6, y: 4)
                        .position(position(for: note, in: geo.size))
                        .zIndex(draggingID == note.id ? 1 : 0)
                }
            }
        }
        .navigationTitle("Sticky Notes")
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button(action: addNote) { Label("Catatan baru", systemImage: "plus") }
                    .keyboardShortcut("n", modifiers: .command)
            }
        }
        .sheet(item: $editing, onDismiss: removeEmptyNotes) { note in
            StickyEditorView(note: note)
        }
    }

    private func position(for note: StickyNote, in size: CGSize) -> CGPoint {
        var point = CGPoint(x: note.positionX * size.width, y: note.positionY * size.height)
        if draggingID == note.id {
            point.x += dragOffset.width
            point.y += dragOffset.height
        }
        return clamp(point, in: size)
    }

    private func clamp(_ point: CGPoint, in size: CGSize) -> CGPoint {
        let hw = noteSize.width / 2, hh = noteSize.height / 2
        return CGPoint(
            x: min(max(point.x, hw), max(hw, size.width - hw)),
            y: min(max(point.y, hh), max(hh, size.height - hh))
        )
    }

    private func drag(_ note: StickyNote, in size: CGSize) -> some Gesture {
        DragGesture(minimumDistance: 3, coordinateSpace: .global)
            .onChanged { value in
                if draggingID != note.id { draggingID = note.id; Haptics.tap() }
                dragOffset = value.translation
            }
            .onEnded { value in
                let point = clamp(
                    CGPoint(
                        x: note.positionX * size.width + value.translation.width,
                        y: note.positionY * size.height + value.translation.height
                    ),
                    in: size
                )
                withAnimation(.spring(duration: 0.25)) {
                    note.positionX = size.width > 0 ? point.x / size.width : 0.5
                    note.positionY = size.height > 0 ? point.y / size.height : 0.5
                    note.updatedAt = Date() // bawa ke paling atas
                    draggingID = nil
                    dragOffset = .zero
                }
            }
    }

    private func removeEmptyNotes() {
        for note in notes where note.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            modelContext.delete(note)
        }
    }

    private func addNote() {
        let note = StickyNote(
            text: "",
            color: StickyColor.allCases.randomElement() ?? .yellow,
            x: Double.random(in: 0.25...0.75),
            y: Double.random(in: 0.2...0.7)
        )
        withAnimation(.spring) { modelContext.insert(note) }
        editing = note
    }
}

struct StickyNoteView: View {
    let note: StickyNote

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                if note.isPinned {
                    Image(systemName: "pin.fill").font(.caption).foregroundStyle(.red)
                }
                Spacer()
                Text(Fmt.date(note.updatedAt, "d MMM"))
                    .font(.system(size: 10))
                    .foregroundStyle(note.color.ink.opacity(0.5))
            }
            Text(note.text.isEmpty ? "Catatan kosong" : note.text)
                .font(.system(.callout, design: .rounded))
                .foregroundStyle(note.color.ink.opacity(note.text.isEmpty ? 0.4 : 1))
                .lineLimit(6)
            Spacer(minLength: 0)
        }
        .padding(12)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(
            LinearGradient(colors: [note.color.fill, note.color.fill.opacity(0.85)], startPoint: .top, endPoint: .bottom),
            in: RoundedRectangle(cornerRadius: 6, style: .continuous)
        )
    }
}

struct StickyEditorView: View {
    @Bindable var note: StickyNote
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @FocusState private var focused: Bool

    var body: some View {
        NavigationStack {
            VStack(spacing: 16) {
                TextEditor(text: $note.text)
                    .focused($focused)
                    .font(.system(.title3, design: .rounded))
                    .foregroundStyle(note.color.ink)
                    .scrollContentBackground(.hidden)
                    .padding(12)
                    .background(note.color.fill, in: RoundedRectangle(cornerRadius: 12, style: .continuous))

                HStack(spacing: 12) {
                    ForEach(StickyColor.allCases) { color in
                        Circle()
                            .fill(color.fill)
                            .frame(width: 34, height: 34)
                            .overlay(Circle().strokeBorder(Color.primary.opacity(note.color == color ? 0.8 : 0.1), lineWidth: 2))
                            .onTapGesture {
                                note.color = color
                                Haptics.tap()
                            }
                    }
                }

                Toggle(isOn: $note.isPinned) {
                    Label("Sematkan ke desktop & widget", systemImage: "pin")
                }
            }
            .padding()
            .navigationTitle("Catatan")
            .frame(minWidth: 420, minHeight: 380)
            .toolbar {
                ToolbarItem(placement: .destructiveAction) {
                    Button(role: .destructive) {
                        modelContext.delete(note)
                        dismiss()
                    } label: { Image(systemName: "trash") }
                    .tint(.red)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Selesai") {
                        note.updatedAt = Date()
                        dismiss()
                    }
                }
            }
            .onAppear { if note.text.isEmpty { focused = true } }
        }
    }
}

private struct DottedBackground: View {
    var body: some View {
        Canvas { context, size in
            let spacing: CGFloat = 22
            var y: CGFloat = spacing / 2
            while y < size.height {
                var x: CGFloat = spacing / 2
                while x < size.width {
                    context.fill(Path(ellipseIn: CGRect(x: x, y: y, width: 2.5, height: 2.5)), with: .color(.secondary.opacity(0.35)))
                    x += spacing
                }
                y += spacing
            }
        }
        .background(Color(nsColor: .windowBackgroundColor))
    }
}
