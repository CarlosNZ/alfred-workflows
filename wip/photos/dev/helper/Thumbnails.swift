import AppKit
import Photos

/// JPEG thumbnails in the cache, one per asset, named by its local identifier. They're sized for
/// the 4-column Grid View (cells about 160 points wide, so 320 pixels on a Retina screen) and
/// also serve as the results list's icons.
enum Thumbnails {
    static let size: Double = 320
    static let quality = 0.75

    /// Writes thumbnails for the assets in `assets` that don't have one yet, in order.
    /// Returns how many it wrote.
    @discardableResult
    static func write(_ assets: [PHAsset], cache: Cache) -> Int {
        let missing = assets.filter { !FileManager.default.fileExists(atPath: cache.thumb($0.localIdentifier)) }
        var written = 0
        for asset in missing {
            if autoreleasepool(invoking: { writeOne(asset, to: cache.thumb(asset.localIdentifier)) }) {
                written += 1
            }
        }
        return written
    }

    /// The library's own preview at this size, or failing that the smaller one the fast format
    /// gives. Photos stored only in iCloud often have no local preview at this size; their fast
    /// format is about 64 pixels, blurry but better than a blank cell.
    private static func writeOne(_ asset: PHAsset, to path: String) -> Bool {
        for delivery in [PHImageRequestOptionsDeliveryMode.highQualityFormat, .fastFormat] {
            let options = PHImageRequestOptions()
            options.isSynchronous = true
            options.deliveryMode = delivery
            options.resizeMode = .fast
            options.isNetworkAccessAllowed = false
            var image: NSImage?
            PHImageManager.default().requestImage(
                for: asset, targetSize: CGSize(width: size, height: size),
                contentMode: .aspectFill, options: options
            ) { result, _ in image = result }
            if let image, let jpeg = jpegData(image),
                (try? jpeg.write(to: URL(fileURLWithPath: path), options: .atomic)) != nil
            {
                return true
            }
        }
        return false
    }

    private static func jpegData(_ image: NSImage) -> Data? {
        guard let cg = image.cgImage(forProposedRect: nil, context: nil, hints: nil) else { return nil }
        return NSBitmapImageRep(cgImage: cg).representation(
            using: .jpeg, properties: [.compressionFactor: quality])
    }
}
