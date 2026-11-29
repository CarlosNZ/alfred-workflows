import Foundation
import Photos

/// The Grid View's items: an album's photos in the album's order, or a photo search's newest
/// first. Alfred gets every item at once, with the first screenfuls' thumbnails written; the
/// helper then closes its output and writes the rest. Grid View loads each image as its cell
/// scrolls into view, so thumbnails written after it opened still appear.
enum Grid {
    /// Items written before answering: a little more than the first screen of a 4-column grid.
    static let firstBatch = 24
    /// The most items handed to the Grid View. Smart albums such as Recents hold the whole
    /// library, and a grid of tens of thousands of items hasn't been tried.
    static let limit = 3000

    static func run(_ spec: String, cache: Cache) {
        guard let result = fetch(spec) else {
            Alfred.write([Alfred.message("Can’t find that album", "It may have been deleted in Photos")])
            return
        }
        let count = min(result.count, limit)
        Log.write("fetched \(result.count)")
        if count == 0 {
            Alfred.write([Alfred.message("Nothing to show", "The album is empty")])
            return
        }
        let assets = result.objects(at: IndexSet(integersIn: 0..<count))
        Log.write("first thumbnails written: \(Thumbnails.write(Array(assets.prefix(firstBatch)), cache: cache))")

        Alfred.write(assets.map { item($0, cache: cache) })
        Alfred.finishOutput()
        Log.write("answered")
        Log.write("other thumbnails written: \(Thumbnails.write(Array(assets.dropFirst(firstBatch)), cache: cache))")
    }

    private static func fetch(_ spec: String) -> PHFetchResult<PHAsset>? {
        if spec.hasPrefix("album:") {
            let id = String(spec.dropFirst("album:".count))
            guard let album = PHAssetCollection.fetchAssetCollections(withLocalIdentifiers: [id], options: nil).firstObject
            else { return nil }
            return PHAsset.fetchAssets(in: album, options: nil)
        }
        let text = spec.hasPrefix("query:") ? String(spec.dropFirst("query:".count)) : spec
        return PHAsset.fetchAssets(with: PhotoQuery(text).fetchOptions)
    }

    static func item(_ asset: PHAsset, cache: Cache) -> [String: Any] {
        var marks: [String] = []
        if asset.mediaType == .video { marks.append("Video") }
        if asset.isFavorite { marks.append("★") }
        let thumb = cache.thumb(asset.localIdentifier)
        return [
            "uid": asset.localIdentifier,
            "title": asset.creationDate.map { dayFormatter.string(from: $0) } ?? "",
            "subtitle": marks.joined(separator: " "),
            "arg": asset.localIdentifier,
            "variables": ["action": "reveal"],
            "icon": ["path": thumb],
            "quicklookurl": thumb,
        ]
    }
}
