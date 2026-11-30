import PhotosUI
import SwiftData
import SwiftUI
import UniformTypeIdentifiers

struct GalleryView: View {
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \GalleryPhoto.createdAt, order: .reverse) private var photos: [GalleryPhoto]

    @State private var pickerItems: [PhotosPickerItem] = []
    @State private var showFileImporter = false
    @State private var isImporting = false
    @State private var showFavoritesOnly = false
    @State private var selected: GalleryPhoto?
    @State private var isDropTargeted = false
    @State private var thumbSize: Double = 160

    private var visible: [GalleryPhoto] {
        showFavoritesOnly ? photos.filter(\.isFavorite) : photos
    }

    var body: some View {
        ScrollView {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: thumbSize), spacing: 8)], spacing: 8) {
                ForEach(visible) { photo in
                    GalleryThumbnail(photo: photo)
                        .onTapGesture(count: 2) { selected = photo }
                        .contextMenu {
                            Button("Buka") { selected = photo }
                            Button(photo.isFavorite ? "Hapus dari favorit" : "Favoritkan") { photo.isFavorite.toggle() }
                            Button("Jadikan wallpaper Mac") { WallpaperService.shared.applyPhoto(data: photo.imageData) }
                            Divider()
                            Button("Hapus", role: .destructive) { modelContext.delete(photo) }
                        }
                }
            }
            .padding(16)
        }
        .overlay {
            if visible.isEmpty && !isImporting {
                EmptyStateView(
                    symbol: "photo.on.rectangle.angled",
                    title: showFavoritesOnly ? "Belum ada favorit" : "Galeri masih kosong",
                    message: "Seret foto ke sini, atau klik + untuk mengimpor. Foto bisa jadi bingkai di desktop atau wallpaper Mac."
                )
            }
        }
        .overlay {
            if isDropTargeted {
                RoundedRectangle(cornerRadius: 16)
                    .strokeBorder(Color.accentColor, style: StrokeStyle(lineWidth: 3, dash: [8, 6]))
                    .padding(8)
                    .allowsHitTesting(false)
            }
        }
        .overlay(alignment: .bottom) {
            if isImporting {
                ProgressView("Mengimpor foto…").padding().background(.regularMaterial, in: Capsule()).padding()
            }
        }
        .dropDestination(for: Data.self) { items, _ in
            Task { await importData(items) }
            return true
        } isTargeted: { isDropTargeted = $0 }
        .navigationTitle("Galeri")
        .toolbar {
            ToolbarItem {
                Slider(value: $thumbSize, in: 100...300)
                    .frame(width: 120)
                    .help("Ukuran thumbnail")
            }
            ToolbarItem {
                Toggle(isOn: $showFavoritesOnly) {
                    Label("Favorit", systemImage: showFavoritesOnly ? "heart.fill" : "heart")
                }
            }
            ToolbarItem {
                Button { showFileImporter = true } label: {
                    Label("Impor dari file", systemImage: "folder.badge.plus")
                }
                .help("Impor dari file")
            }
            ToolbarItem(placement: .primaryAction) {
                PhotosPicker(selection: $pickerItems, maxSelectionCount: 50, matching: .images) {
                    Label("Impor dari Foto", systemImage: "plus")
                }
                .help("Impor dari app Foto")
            }
        }
        .onChange(of: pickerItems) { _, items in
            guard !items.isEmpty else { return }
            Task {
                var datas: [Data] = []
                for item in items {
                    if let data = try? await item.loadTransferable(type: Data.self) { datas.append(data) }
                }
                pickerItems = []
                await importData(datas)
            }
        }
        .fileImporter(isPresented: $showFileImporter, allowedContentTypes: [.image], allowsMultipleSelection: true) { result in
            guard case let .success(urls) = result else { return }
            let datas: [Data] = urls.compactMap { url in
                let access = url.startAccessingSecurityScopedResource()
                defer { if access { url.stopAccessingSecurityScopedResource() } }
                return try? Data(contentsOf: url)
            }
            Task { await importData(datas) }
        }
        .sheet(item: $selected) { PhotoDetailView(photo: $0) }
    }

    @MainActor
    private func importData(_ items: [Data]) async {
        guard !items.isEmpty else { return }
        isImporting = true
        defer { isImporting = false }
        for data in items {
            // Proses gambar di luar main thread.
            let prepared = await Task.detached(priority: .userInitiated) { ImageTools.prepare(data) }.value
            guard let prepared else { continue }
            modelContext.insert(GalleryPhoto(imageData: prepared.full, thumbnailData: prepared.thumb))
        }
        Haptics.success()
    }
}

struct GalleryThumbnail: View {
    let photo: GalleryPhoto

    var body: some View {
        Color.primary.opacity(0.06)
            .aspectRatio(1, contentMode: .fit)
            .overlay {
                if let image = NSImage(data: photo.thumbnailData ?? photo.imageData) {
                    Image(nsImage: image).resizable().scaledToFill()
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            .overlay(alignment: .bottomTrailing) {
                if photo.isFavorite {
                    Image(systemName: "heart.fill")
                        .font(.caption)
                        .foregroundStyle(.white)
                        .shadow(radius: 2)
                        .padding(6)
                }
            }
            .contentShape(Rectangle())
    }
}

struct PhotoDetailView: View {
    @Bindable var photo: GalleryPhoto

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @EnvironmentObject private var wallpaper: WallpaperService

    @State private var toast: String?
    @State private var confirmDelete = false

    private var image: NSImage? { NSImage(data: photo.imageData) }

    var body: some View {
        VStack(spacing: 0) {
            ZStack {
                Color.black
                if let image {
                    Image(nsImage: image).resizable().scaledToFit()
                }
                if let toast {
                    VStack {
                        Text(toast)
                            .font(.callout.weight(.semibold))
                            .padding(.horizontal, 14).padding(.vertical, 8)
                            .background(.regularMaterial, in: Capsule())
                            .padding()
                        Spacer()
                    }
                    .transition(.move(edge: .top).combined(with: .opacity))
                }
            }

            HStack(spacing: 12) {
                TextField("Tambah keterangan…", text: $photo.caption)
                    .textFieldStyle(.roundedBorder)
                Text(Fmt.date(photo.createdAt, "d MMM yyyy")).foregroundStyle(.secondary)
                Button {
                    photo.isFavorite.toggle()
                } label: {
                    Image(systemName: photo.isFavorite ? "heart.fill" : "heart")
                }
                .help("Favorit")
                Button("Jadikan wallpaper Mac") {
                    wallpaper.applyPhoto(data: photo.imageData)
                    showToast(wallpaper.lastError ?? "Wallpaper Mac diganti ✅")
                }
                if let image {
                    ShareLink(item: Image(nsImage: image), preview: SharePreview("Foto", image: Image(nsImage: image)))
                }
                Button(role: .destructive) { confirmDelete = true } label: { Image(systemName: "trash") }
                    .help("Hapus")
                Button("Tutup") { dismiss() }
                    .keyboardShortcut(.cancelAction)
            }
            .padding(12)
        }
        .frame(minWidth: 720, minHeight: 520)
        .confirmationDialog("Hapus foto ini dari galeri Deskboard?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Hapus", role: .destructive) {
                modelContext.delete(photo)
                dismiss()
            }
        }
    }

    private func showToast(_ message: String) {
        withAnimation { toast = message }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.8) {
            withAnimation { toast = nil }
        }
    }
}
