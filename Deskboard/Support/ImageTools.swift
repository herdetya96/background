import SwiftUI
import UIKit

enum ImageTools {
    /// Perkecil gambar supaya tidak terlalu berat disimpan.
    static func downscaled(_ image: UIImage, maxDimension: CGFloat) -> UIImage {
        let size = image.size
        let longest = max(size.width, size.height)
        guard longest > maxDimension, longest > 0 else { return image }
        let scale = maxDimension / longest
        let target = CGSize(width: (size.width * scale).rounded(), height: (size.height * scale).rounded())
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1
        return UIGraphicsImageRenderer(size: target, format: format).image { _ in
            image.draw(in: CGRect(origin: .zero, size: target))
        }
    }

    /// Hasilkan data foto ukuran penuh + thumbnail.
    static func prepare(_ data: Data) -> (full: Data, thumb: Data)? {
        guard let image = UIImage(data: data) else { return nil }
        let full = downscaled(image, maxDimension: 2400).jpegData(compressionQuality: 0.85)
        let thumb = downscaled(image, maxDimension: 500).jpegData(compressionQuality: 0.75)
        guard let full, let thumb else { return nil }
        return (full, thumb)
    }
}

/// Menyimpan UIImage ke app Foto.
final class PhotoSaver: NSObject {
    private var completion: ((Error?) -> Void)?

    func save(_ image: UIImage, completion: @escaping (Error?) -> Void) {
        self.completion = completion
        UIImageWriteToSavedPhotosAlbum(image, self, #selector(didFinish(_:error:contextInfo:)), nil)
    }

    @objc private func didFinish(_ image: UIImage, error: Error?, contextInfo: UnsafeRawPointer) {
        completion?(error)
        completion = nil
    }
}
