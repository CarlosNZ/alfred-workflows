import Foundation
import Photos

/// What a photo search asks for, parsed from the words typed. PhotoKit filters by these itself
/// (a fetch predicate), so the search needs no index of its own.
struct PhotoQuery {
    private(set) var predicates: [NSPredicate] = []
    /// Words that aren't understood, to explain rather than silently show nothing.
    private(set) var unknown: [String] = []
    /// A short description of what's shown ("Favourites · Videos · June 2025").
    private(set) var summary: [String] = []

    static let help = "Try a year (2025), a month (jun 2025, 2025-06), fav, video, photo, screenshot, live, portrait, panorama"

    private static let filters: [(words: [String], label: String, predicate: NSPredicate)] = [
        (["fav", "favs", "favourite", "favourites", "favorite", "favorites"], "Favourites",
         NSPredicate(format: "isFavorite == YES")),
        (["video", "videos"], "Videos",
         NSPredicate(format: "mediaType == %d", PHAssetMediaType.video.rawValue)),
        (["photo", "photos"], "Photos",
         NSPredicate(format: "mediaType == %d", PHAssetMediaType.image.rawValue)),
        (["screenshot", "screenshots"], "Screenshots", subtype(.photoScreenshot)),
        (["live"], "Live Photos", subtype(.photoLive)),
        (["portrait", "portraits"], "Portraits", subtype(.photoDepthEffect)),
        (["pano", "panorama", "panoramas"], "Panoramas", subtype(.photoPanorama)),
        (["hdr"], "HDR", subtype(.photoHDR)),
    ]

    private static func subtype(_ s: PHAssetMediaSubtype) -> NSPredicate {
        NSPredicate(format: "(mediaSubtypes & %d) != 0", s.rawValue)
    }

    init(_ text: String) {
        var words = text.lowercased().split(separator: " ").map(String.init)
        // The word being typed is ignored until it's a word the search knows, so results don't
        // flash "unknown" on every keystroke ("scre…" for "screenshot").
        if let last = words.last, !text.hasSuffix(" "), Self.isPrefixOfKnownWord(last), !Self.isKnown(last) {
            words.removeLast()
        }
        var year: Int?
        var month: Int?
        for w in words {
            if let y = Self.year(w) {
                year = y
            } else if let (y, m) = Self.yearMonth(w) {
                year = y
                month = m
            } else if let m = Self.month(w) {
                month = m
            } else if let f = Self.filters.first(where: { $0.words.contains(w) }) {
                predicates.append(f.predicate)
                summary.append(f.label)
            } else {
                unknown.append(w)
            }
        }
        if let month, year == nil {
            unknown.append(Calendar.current.monthSymbols[month - 1] + " (add a year)")
        } else if let year {
            let cal = Calendar.current
            let start = cal.date(from: DateComponents(year: year, month: month ?? 1, day: 1))!
            let end = cal.date(byAdding: month == nil ? .year : .month, value: 1, to: start)!
            predicates.append(NSPredicate(format: "creationDate >= %@ AND creationDate < %@",
                                          start as NSDate, end as NSDate))
            let f = DateFormatter()
            f.setLocalizedDateFormatFromTemplate(month == nil ? "yyyy" : "MMMM yyyy")
            summary.append(f.string(from: start))
        }
    }

    /// Newest first.
    var fetchOptions: PHFetchOptions {
        let o = PHFetchOptions()
        if !predicates.isEmpty { o.predicate = NSCompoundPredicate(andPredicateWithSubpredicates: predicates) }
        o.sortDescriptors = [NSSortDescriptor(key: "creationDate", ascending: false)]
        return o
    }

    private static func year(_ w: String) -> Int? {
        guard w.count == 4, let y = Int(w), (1800...2200).contains(y) else { return nil }
        return y
    }

    private static func yearMonth(_ w: String) -> (Int, Int)? {
        let parts = w.split(separator: "-")
        guard parts.count == 2, let y = year(String(parts[0])), let m = Int(parts[1]), (1...12).contains(m)
        else { return nil }
        return (y, m)
    }

    /// A month name or its first three letters or more, in the user's language or English.
    private static func month(_ w: String) -> Int? {
        guard w.count >= 3 else { return nil }
        for names in monthNames {
            if let i = names.firstIndex(where: { $0.hasPrefix(w) }) { return i + 1 }
        }
        return nil
    }

    private static let monthNames: [[String]] = {
        let english = DateFormatter()
        english.locale = Locale(identifier: "en_US_POSIX")
        return [Calendar.current.monthSymbols, english.monthSymbols].map { $0.map { $0.lowercased() } }
    }()

    private static var knownWords: [String] { filters.flatMap { $0.words } + monthNames.flatMap { $0 } }

    private static func isKnown(_ w: String) -> Bool {
        year(w) != nil || yearMonth(w) != nil || month(w) != nil || filters.contains { $0.words.contains(w) }
    }

    private static func isPrefixOfKnownWord(_ w: String) -> Bool {
        w.allSatisfy { $0.isNumber || $0 == "-" } || knownWords.contains { $0.hasPrefix(w) }
    }
}

/// The photo search: the newest matches as results, under one that opens all of them in the grid.
enum PhotoSearch {
    static let shown = 30

    static func run(_ text: String, cache: Cache) {
        let query = PhotoQuery(text)
        if !query.unknown.isEmpty {
            let words = query.unknown.map { "“\($0)”" }.joined(separator: ", ")
            Alfred.write([Alfred.message("Not a search word: \(words)", PhotoQuery.help)])
            return
        }
        let result = PHAsset.fetchAssets(with: query.fetchOptions)
        let count = result.count
        Log.write("fetched \(count)")
        if count == 0 {
            Alfred.write([Alfred.message("No photos match", query.summary.joined(separator: " · "))])
            return
        }
        let assets = result.objects(at: IndexSet(integersIn: 0..<min(shown, count)))
        Log.write("thumbnails written: \(Thumbnails.write(assets, cache: cache))")

        let what = query.summary.isEmpty ? "All photos and videos" : query.summary.joined(separator: " · ")
        var items: [[String: Any]] = [[
            "title": "Show \(count.counted("item")) in a grid",
            "subtitle": what + (count > Grid.limit ? " · the newest \(Grid.limit.counted("item"))" : ""),
            "arg": "query:\(text)",
            "variables": ["action": "grid"],
            "icon": ["path": cache.thumb(assets[0].localIdentifier)],
        ]]
        items += assets.map { item($0, cache: cache) }
        Alfred.write(items)
    }

    static func item(_ asset: PHAsset, cache: Cache) -> [String: Any] {
        var details = [asset.mediaType == .video ? "Video" : "Photo", "\(asset.pixelWidth) × \(asset.pixelHeight)"]
        if asset.isFavorite { details.append("★") }
        let thumb = cache.thumb(asset.localIdentifier)
        return [
            "uid": asset.localIdentifier,
            "title": asset.creationDate.map { dateTimeFormatter.string(from: $0) } ?? "No date",
            "subtitle": details.joined(separator: " · "),
            "arg": asset.localIdentifier,
            "variables": ["action": "reveal"],
            "icon": ["path": thumb],
            "quicklookurl": thumb,
        ]
    }
}
