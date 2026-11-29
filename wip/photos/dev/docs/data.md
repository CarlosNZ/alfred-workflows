# Searching and thumbnails

What the helper reads from PhotoKit for each mode, what it caches, and how the thumbnails are made. Part of Photos' [developer notes](../../DEVELOPMENT.md).

## What PhotoKit gives

The helper uses three kinds of PhotoKit object:

- **`PHAsset`**, a photo or video: its local identifier (a stable id such as `0015AF3B-…/L0/001`), creation date, media type (photo, video), media subtypes (screenshot, Live Photo, portrait, panorama, HDR), favourite flag, pixel size and location.
- **`PHAssetCollection`**, an album: user albums, shared albums and smart albums, each with a localised title and a local identifier.
- **`PHCollectionList`**, a folder of albums and folders.

Fetches return a `PHFetchResult`, which loads objects as they're read, so a fetch's `count` is cheap even for the whole library.

It doesn't give people, Memories, scene labels, text recognised in photos, or a photo's title, caption or keywords: Photos keeps those, but not through PhotoKit's public interface.

## The album list

`Albums.build()` lists, in this order:

1. Your albums and folders, from `fetchTopLevelUserCollections`, descending into each folder and recording the folder names as the album's `folders`.
2. Shared albums (`albumCloudShared`).
3. Smart albums, leaving out empty ones (Bursts, Slo-mo… on a library without any).

For each it records the id, title, folders, kind, the number of items (a fetch's count) and a cover: the album's key photo, or its first photo if it has none. That takes about 0.8 s for 82 albums, so the list is cached as `albums.json`.

**The cache answers first and refreshes afterwards.** A search uses `albums.json` whatever its age, and only builds the list first if there isn't one. After answering and closing its output, a search whose `albums.json` is more than 30 seconds old touches the file (so the searches of the next few keystrokes, each a new helper, don't all rebuild it too), rebuilds the list and writes it. So a change in Photos appears in the search after next.

**Matching**: the query and each album's folders and title are folded to lower case without accents and split into words at anything that isn't a letter or digit. An album matches if every query word starts some word of its folders or title. So `sri` matches "Bodhi Sri Lanka for school", and `travel` matches every album in a Travel folder.

**Covers** are only fetched when one is missing from the thumbnail cache. The first PhotoKit call of a run takes about 140 ms while it opens the library, so a search whose covers are all cached never touches PhotoKit at all, and takes about 85 ms.

## The photo search

`PhotoQuery` turns the words typed into PhotoKit fetch predicates, which PhotoKit evaluates itself; there is no index of the workflow's own. Words, case-insensitive:

| Word | Predicate |
|---|---|
| `2025` (four digits, 1800–2200) | `creationDate` in that year |
| `2025-06` | `creationDate` in that month |
| `jun`, `june` (three letters or more of a month name, in the Mac's language or English) with a year | `creationDate` in that month |
| `fav`, `favs`, `favourite(s)`, `favorite(s)` | `isFavorite == YES` |
| `video(s)`, `photo(s)` | `mediaType` |
| `screenshot(s)`, `live`, `portrait(s)`, `pano`, `panorama(s)`, `hdr` | `(mediaSubtypes & <bit>) != 0` |

All the predicates are combined with AND. Date ranges are worked out in the Mac's current calendar and time zone, from the first of the month (or year) up to the next. A month on its own, or a word that isn't in the table, gives a single result explaining what the search understands, rather than no results.

**The word being typed** doesn't count until it's a word the search knows: if the last word has no space after it, isn't a known word, but is the start of one (or is all digits and dashes), it's left out. So typing `scre` on the way to `screenshot` shows all photos rather than "not a search word".

The results are the newest 30 of the fetch (sorted by `creationDate`, newest first), under a first result, "Show N in a grid", whose arg is `query:` followed by the words exactly as typed. The grid parses them again.

## The grid's items

`Grid.run` takes `album:<collection id>` or `query:<words>`:

- **An album**: `PHAsset.fetchAssets(in:)` with no sort, which gives the album's own order (a user album's custom order; for a smart album, PhotoKit's default).
- **A search**: the same `PhotoQuery` fetch as the photo search, newest first.

At most 3,000 items are handed over (`Grid.limit`): they all go to Alfred in one JSON answer, and a grid of tens of thousands hasn't been tried. Each item's title is the date, its subtitle "Video" and "★" where they apply, its arg the local identifier with `action` `reveal`, and its icon and Quick Look file the thumbnail's path.

The helper writes the first 24 thumbnails (`Grid.firstBatch`, a little more than the first screen of 4 columns), prints the items, closes its output, and writes the rest in the grid's order, so the ones nearest the top are ready first. It doesn't know where the user has scrolled, so in a long album the far end can be blank for a few seconds the first time.

## Thumbnails

One JPEG per photo in `thumbs/`, named by its local identifier with `/` replaced by `_`. Whether a photo has a thumbnail is decided by the file existing, so each is made once, by whichever helper gets to it first; files are written atomically, so two helpers writing the same one can't leave a broken file.

- **Size**: PhotoKit is asked for at least 320 × 320 pixels, filling (`aspectFill`), so the short side is 320 and the long side whatever the shape gives (a portrait photo comes out about 322 × 400). The grid's cells are about 160 points wide, so 320 pixels on a Retina screen; the same file serves as a result's icon.
- **Source**: PhotoKit's synchronous image request, with network access off, so it uses the previews the library already has on disk. That takes 4–6 ms a photo.
- **iCloud-only photos**: with Optimise Mac Storage on, a photo kept only in iCloud often has no local preview at 320 pixels, and the high-quality request returns nothing. The helper then asks again with the fast delivery mode, which returns whatever smaller preview is on disk, about 64 pixels: blurry, but better than a blank cell. That file is kept like any other, so the photo stays blurry in the cache even once a better preview is downloaded.
- **Encoding**: JPEG at quality 0.75, about 50 KB each.
- **Never invalidated**: a thumbnail isn't remade when the photo is edited or removed when it's deleted, and nothing limits the folder's size.
