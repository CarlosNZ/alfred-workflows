import Foundation
import Photos

/// The album search. The album list is cached in albums.json: building it reads every album's
/// count and cover (about 0.8 s for 80 albums), while searching the cached list takes a few
/// milliseconds. A search answers from the cache and then, once Alfred has the results, rebuilds
/// it if it's older than `refreshAfter`, so changes in Photos show up on the next search.
enum Albums {
    static let refreshAfter: TimeInterval = 30

    static func run(_ query: String, cache: Cache) {
        var albums = load(cache)
        let age = cacheAge(cache)
        if albums == nil {
            albums = build()
            save(albums!, cache)
            Log.write("built album list: \(albums!.count)")
        }
        let hits = albums!.filter { matches($0, query) }

        writeCovers(hits, cache: cache)

        var items = hits.map { item($0, cache: cache) }
        if items.isEmpty { items = [Alfred.message("No albums match “\(query)”")] }
        Alfred.write(items)

        if let age, age > refreshAfter {
            Alfred.finishOutput()
            // Marks the list fresh first, so the searches of the next few keystrokes don't
            // each rebuild it too.
            try? FileManager.default.setAttributes([.modificationDate: Date()], ofItemAtPath: cache.albums)
            let fresh = build()
            save(fresh, cache)
            writeCovers(fresh, cache: cache)
            Log.write("refreshed album list: \(fresh.count)")
        }
    }

    /// Covers that have no thumbnail yet. Checked before fetching anything, as the first
    /// PhotoKit call of a run costs about 140 ms while it opens the library.
    private static func writeCovers(_ albums: [Album], cache: Cache) {
        let missing = albums.compactMap { $0.cover }.filter { !FileManager.default.fileExists(atPath: cache.thumb($0)) }
        if missing.isEmpty { return }
        Log.write("covers written: \(Thumbnails.write(fetch(missing), cache: cache))")
    }

    struct Album: Codable {
        var id: String
        var title: String
        /// Folders the album is in, outermost first.
        var folders: [String]
        var kind: Kind
        var count: Int
        /// The local identifier of its key photo.
        var cover: String?
    }

    enum Kind: String, Codable {
        case album, shared, smart
    }

    /// Every word of the query must start a word of the album's name or one of its folders',
    /// ignoring case and accents.
    static func matches(_ album: Album, _ query: String) -> Bool {
        let words = folded(query)
        if words.isEmpty { return true }
        let haystack = folded((album.folders + [album.title]).joined(separator: " "))
        return words.allSatisfy { w in haystack.contains { $0.hasPrefix(w) } }
    }

    private static func folded(_ s: String) -> [String] {
        s.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
            .split(whereSeparator: { !$0.isLetter && !$0.isNumber })
            .map(String.init)
    }

    static func item(_ album: Album, cache: Cache) -> [String: Any] {
        let place: String
        switch album.kind {
        case .album: place = album.folders.isEmpty ? "Album" : album.folders.joined(separator: " › ")
        case .shared: place = "Shared album"
        case .smart: place = "Smart album"
        }
        var item: [String: Any] = [
            "uid": album.id,
            "title": album.title,
            "subtitle": "\(place) · \(album.count.counted("item"))",
            "arg": "album:\(album.id)",
            "autocomplete": album.title,
            "variables": ["action": "grid"],
        ]
        if let cover = album.cover { item["icon"] = ["path": cache.thumb(cover)] }
        return item
    }

    /// Your albums (with their folders), shared albums, and smart albums that aren't empty,
    /// in the order Photos' sidebar lists them.
    static func build() -> [Album] {
        var albums: [Album] = []
        let one = PHFetchOptions()
        one.fetchLimit = 1

        func add(_ c: PHAssetCollection, folders: [String], kind: Kind) {
            let count = PHAsset.fetchAssets(in: c, options: nil).count
            if kind == .smart && count == 0 { return }
            let cover = PHAsset.fetchKeyAssets(in: c, options: one)?.firstObject
                ?? PHAsset.fetchAssets(in: c, options: one).firstObject
            albums.append(Album(id: c.localIdentifier, title: c.localizedTitle ?? "Untitled",
                                folders: folders, kind: kind, count: count, cover: cover?.localIdentifier))
        }

        func walk(_ list: PHFetchResult<PHCollection>, folders: [String]) {
            list.enumerateObjects { c, _, _ in
                if let album = c as? PHAssetCollection {
                    add(album, folders: folders, kind: .album)
                } else if let folder = c as? PHCollectionList {
                    walk(PHCollection.fetchCollections(in: folder, options: nil),
                         folders: folders + [folder.localizedTitle ?? "Folder"])
                }
            }
        }

        walk(PHCollectionList.fetchTopLevelUserCollections(with: nil), folders: [])
        PHAssetCollection.fetchAssetCollections(with: .album, subtype: .albumCloudShared, options: nil)
            .enumerateObjects { c, _, _ in add(c, folders: [], kind: .shared) }
        PHAssetCollection.fetchAssetCollections(with: .smartAlbum, subtype: .any, options: nil)
            .enumerateObjects { c, _, _ in add(c, folders: [], kind: .smart) }
        return albums
    }

    /// Assets for local identifiers, in the order given (PhotoKit doesn't keep it).
    static func fetch(_ ids: [String]) -> [PHAsset] {
        if ids.isEmpty { return [] }
        var byId: [String: PHAsset] = [:]
        PHAsset.fetchAssets(withLocalIdentifiers: ids, options: nil)
            .enumerateObjects { a, _, _ in byId[a.localIdentifier] = a }
        return ids.compactMap { byId[$0] }
    }

    private static func load(_ cache: Cache) -> [Album]? {
        guard let data = FileManager.default.contents(atPath: cache.albums) else { return nil }
        return try? JSONDecoder().decode([Album].self, from: data)
    }

    private static func save(_ albums: [Album], _ cache: Cache) {
        try? JSONEncoder().encode(albums).write(to: URL(fileURLWithPath: cache.albums), options: .atomic)
    }

    private static func cacheAge(_ cache: Cache) -> TimeInterval? {
        guard let modified = try? FileManager.default.attributesOfItem(atPath: cache.albums)[.modificationDate] as? Date
        else { return nil }
        return Date().timeIntervalSince(modified)
    }
}
