import PhotosUI
import SwiftData
import SwiftUI

struct GalleryView: View {
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \GalleryPhoto.createdAt, order: .reverse) private var photos: [GalleryPhoto]

    @State private var pickerItems: [PhotosPickerItem] = []
    @State private var isImporting = false
    @State private var showFavoritesOnly = false
    @State private var selected: GalleryPhoto?

    private let columns = Array(repeating: GridItem(.flexible(), spacing: 3), count: 3)

    private var visible: [GalleryPhoto] {
        showFavoritesOnly ? photos.filter(\.isFavorite) : photos
    }

    var body: some View {
        ScrollView {
            if visible.isEmpty && !isImporting {
                EmptyStateView(
                    symbol: "photo.on.rectangle.angled",
                    title: showFavoritesOnly ? "Belum ada favorit" : "Galeri masih kosong",
                    message: "Impor foto untuk moodboard, bingkai foto desktop, atau wallpaper."
                )
                .padding(.top, 80)
            }
            LazyVGrid(columns: columns, spacing: 3) {
                ForEach(visible) { photo in
                    Button { selected = photo } label: {
                        GalleryThumbnail(photo: photo)
                    }
                    .buttonStyle(.plain)
                }
            }
            if isImporting {
                ProgressView("Mengimpor foto…").padding()
            }
        }
        .navigationTitle("Galeri")
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                Button {
                    withAnimation { showFavoritesOnly.toggle() }
                } label: {
                    Image(systemName: showFavoritesOnly ? "heart.fill" : "heart")
                }
            }
            ToolbarItem(placement: .primaryAction) {
                PhotosPicker(selection: $pickerItems, maxSelectionCount: 30, matching: .images) {
                    Image(systemName: "plus.circle.fill")
                }
            }
        }
        .onChange(of: pickerItems) { _, items in
            guard !items.isEmpty else { return }
            Task { await importItems(items) }
        }
        .fullScreenCover(item: $selected) { photo in
            PhotoDetailView(photo: photo)
        }
    }

    private func importItems(_ items: [PhotosPickerItem]) async {
        isImporting = true
        defer {
            isImporting = false
            pickerItems = []
        }
        for item in items {
            guard let data = try? await item.loadTransferable(type: Data.self),
                  let prepared = ImageTools.prepare(data) else { continue }
            modelContext.insert(GalleryPhoto(imageData: prepared.full, thumbnailData: prepared.thumb))
        }
        Haptics.success()
    }
}

struct GalleryThumbnail: View {
    let photo: GalleryPhoto

    var body: some View {
        Color(.secondarySystemFill)
            .aspectRatio(1, contentMode: .fit)
            .overlay {
                if let image = UIImage(data: photo.thumbnailData ?? photo.imageData) {
                    Image(uiImage: image).resizable().scaledToFill()
                }
            }
            .clipped()
            .overlay(alignment: .bottomTrailing) {
                if photo.isFavorite {
                    Image(systemName: "heart.fill")
                        .font(.caption)
                        .foregroundStyle(.white)
                        .shadow(radius: 2)
                        .padding(6)
                }
            }
    }
}

struct PhotoDetailView: View {
    @Bindable var photo: GalleryPhoto

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @EnvironmentObject private var appearance: AppearanceStore

    @State private var showChrome = true
    @State private var toast: String?
    @State private var confirmDelete = false

    private var image: UIImage? { UIImage(data: photo.imageData) }

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            if let image {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFit()
                    .onTapGesture { withAnimation { showChrome.toggle() } }
            }

            if showChrome {
                VStack {
                    HStack {
                        Button { dismiss() } label: {
                            Image(systemName: "xmark")
                                .font(.headline)
                                .frame(width: 40, height: 40)
                                .background(.ultraThinMaterial, in: Circle())
                        }
                        Spacer()
                        Text(Fmt.date(photo.createdAt, "d MMM yyyy"))
                            .font(.subheadline.weight(.medium))
                            .padding(.horizontal, 12).padding(.vertical, 8)
                            .background(.ultraThinMaterial, in: Capsule())
                    }
                    Spacer()
                    TextField("Tambah keterangan…", text: $photo.caption)
                        .padding(12)
                        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 14))
                    HStack {
                        actionButton(photo.isFavorite ? "heart.fill" : "heart", "Favorit") {
                            photo.isFavorite.toggle()
                            Haptics.tap()
                        }
                        actionButton("iphone.gen3", "Wallpaper") {
                            appearance.useImage(data: photo.imageData)
                            Haptics.success()
                            showToast("Dijadikan wallpaper desktop")
                        }
                        if let image {
                            ShareLink(item: Image(uiImage: image), preview: SharePreview("Foto", image: Image(uiImage: image))) {
                                actionLabel("square.and.arrow.up", "Bagikan")
                            }
                        }
                        actionButton("trash", "Hapus") { confirmDelete = true }
                    }
                    .padding(.vertical, 8)
                    .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 20))
                }
                .foregroundStyle(.white)
                .padding()
                .transition(.opacity)
            }

            if let toast {
                Text(toast)
                    .font(.subheadline.weight(.semibold))
                    .padding(.horizontal, 16).padding(.vertical, 10)
                    .background(.ultraThinMaterial, in: Capsule())
                    .transition(.move(edge: .top).combined(with: .opacity))
            }
        }
        .preferredColorScheme(.dark)
        .confirmationDialog("Hapus foto ini dari galeri Deskboard?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Hapus", role: .destructive) {
                modelContext.delete(photo)
                dismiss()
            }
        }
    }

    private func actionButton(_ symbol: String, _ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) { actionLabel(symbol, title) }
            .buttonStyle(.plain)
    }

    private func actionLabel(_ symbol: String, _ title: String) -> some View {
        VStack(spacing: 4) {
            Image(systemName: symbol).font(.title3)
            Text(title).font(.caption2)
        }
        .frame(maxWidth: .infinity)
    }

    private func showToast(_ message: String) {
        withAnimation { toast = message }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.8) {
            withAnimation { toast = nil }
        }
    }
}
