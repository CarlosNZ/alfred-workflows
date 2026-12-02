# Photos: research and open design questions

Findings and options for the next round of design, to be worked into decided designs in [DEVELOPMENT.md](DEVELOPMENT.md) and its topic files. Nothing here is decided.

The preview measurements come from a probe app signed like the helper (so it shared its Photos permission), run on 60 photos sampled across a library of 26,687 images with Optimise Mac Storage on: the newest 15 and 45 spread evenly through the rest.

## 1. What can be searched

### PhotoKit fetch predicates

Fast and needing no index: PhotoKit evaluates them itself. These are the `PHAsset` keys a fetch can filter on, and what's used of them:

| Key or option | Used | Could give |
|---|---|---|
| `creationDate` | year, month | Days, ranges (`2019-2021`), relative dates (today, yesterday, last week), a month in every year, "on this day" (an OR of one date range per year) |
| `mediaType` | photo, video | |
| `mediaSubtypes` | screenshot, live, portrait, panorama, HDR | Video subtypes: slo-mo (`videoHighFrameRate`), time-lapse, cinematic, streamed; on macOS 15+ screen recording and spatial |
| `isFavorite` | yes | |
| `isHidden`, with the `includeHiddenAssets` option | no | The Hidden album (check that PhotoKit returns it while Photos has it locked) |
| `duration` | no | Videos longer or shorter than a given length |
| `pixelWidth`, `pixelHeight` | no | Large or small images. Orientation needs comparing two keys, which PhotoKit may not support |
| `modificationDate` | no | Changes for more than edits, so a poor stand-in for "edited" |
| `burstIdentifier`, with `includeAllBurstAssets` | no | Bursts |
| `includeAssetSourceTypes` option | no | Your library, shared albums, iTunes-synced |
| Album scope: `fetchAssets(in: album, options:)` | no | An album plus filters: `album sri video` |

### Smart albums as filters

PhotoKit maintains some sets that have no predicate: Selfies, Long Exposure, Animated, RAW, Recently Added, Bursts, Cinematic, Spatial. They're already in the album search; they could also be photo-search words (`selfie` = the assets in the Selfies smart album).

### Readable per asset, but not filterable

Filtering on these means reading every candidate asset, so the cost grows with the number of matches:

- `location` (coordinates): "near here", "has a location", distance from a place.
- `playbackStyle`: GIF and animated images, looping videos.
- `hasAdjustments`: edited.
- `sourceType`, burst selection.
- From `PHAssetResource`: original filename and file type (HEIC, RAW, ProRAW, PNG).

### Photos' own search, through AppleScript

Photos' dictionary has `search for "<text>"`, documented as identical to typing in Photos' search field: people, places, scenes ("beach"), text in photos, titles, captions and keywords. It returns media items whose `id` is the PhotoKit local identifier, so the results can feed the grid and thumbnails directly. AppleScript also exposes each item's `name` (title), `description` (caption), `keywords` and `filename`, and the Recently Deleted album.

Costs: Photos has to be running (the command launches it), the caller needs Automation permission for Photos, and its speed is untested. It's the only public route to searching by person or scene.

### An index of the workflow's own

Opt-in, built in the background:

- Scene labels (`VNClassifyImageRequest`) and text recognition (`VNRecognizeTextRequest`), run on the local 1024 px previews.
- Place names from coordinates (`CLGeocoder` is rate-limited and needs the network).
- Filenames; camera and lens from EXIF (needs the image data, which usually isn't local; see section 2).

Workable, but an initial pass over about 27,000 photos is likely tens of minutes, and it needs change tracking (section 5.1) to stay current.

### Out of reach

Person names (except through Photos' search), Memories, duplicates, and Recently Deleted through PhotoKit. Reading `Photos.sqlite` would give these but is undocumented and needs Full Disk Access.

## 2. Thumbnails and previews

**The helper generates the thumbnails from images PhotoKit supplies.** PhotoKit returns a decoded image made from previews the library already stores, and the helper re-encodes it as JPEG ([Thumbnails.swift](dev/helper/Thumbnails.swift)). The library's own preview files can't be copied: there's no public path to them, and they're inside the library package, which needs Full Disk Access.

**What's on disk** (from the probe, network access off):

- Nearly every photo has two local previews: **360 px on the short side** (480×360 for 4:3) and **1024 px on the long side** (1024×768). Either takes about 1 ms to fetch.
- **Nothing larger is local**: requests at 2048 px or full size returned nothing for 59 of 60 photos. Larger means downloading from iCloud.
- One near-square photo (2996×2979) had only the small preview.

**Encoded sizes** (JPEG):

| Size | Average | Range |
|---|---|---|
| 320 px short side (current thumbnails, quality 0.75) | ~50 KB | |
| 640 px box (quality 0.75) | ~95 KB | 24–185 KB |
| 1024 px long side (quality 0.8) | ~220 KB | 55–420 KB |

For the whole library that's about **1.3 GB** of thumbnails at the current size and about **5.9 GB** at 1024 px, so 1024 px previews can't be cached for everything.

### Higher-resolution Quick Look

- **Option A: a capped previews folder.** Write 1024 px previews for the 30 search results (about 7 MB) and, in the grid, after the thumbnails, in grid order. Keep them in their own folder and remove the oldest beyond a size cap. `quicklookurl` is fixed when the items are printed, so a preview not yet written would show nothing; a symlink to the thumbnail, replaced atomically by the preview once it's written, would cover that. How Alfred's Quick Look handles a missing file or a symlink is untested.
- **Option B: an on-demand "View full size" action** (e.g. ⌥↩). The helper fetches the full image, downloading from iCloud if allowed, and shows it in Preview or with `qlmanage -p`. No cache cost, but its own window rather than Alfred's Quick Look, and a wait for iCloud.
- Leaning: A with the 1024 px preview (free locally), plus B for full resolution.

## 3. Thumbnail size, columns and rows

**What Alfred's Grid View lets a workflow set**: its config keys, from Alfred's binary, are `columncount`, `imageaspect`, `filterable`, `showtitles`, `titlesinfooter`, `showsubtitles` and `subtitlesinfooter`. There's no row count and no cell size.

- A cell's width is Alfred's window width divided by the columns. The window width comes from the Alfred theme, not the screen: the current theme is 680 pt, which gives the ~160 pt cells at 4 columns.
- Rows are however many fit in Alfred's window height. The workflow can't set them, and the screen size doesn't affect the cells, so neither can be "automatic from screen size".

**Configurable columns:**

- `columncount` is a fixed integer in `info.plist`. Whether it accepts `{var:…}` is untested; as an integer key it probably doesn't.
- A setup certain to work: several Grid View objects (say 2–6 columns) behind a Conditional on a `grid_columns` User Configuration value. It clutters the canvas.

**Thumbnail size should follow from the columns**, not be a second setting: pixels = (window width ÷ columns) × the screen's backing scale, which the helper can read from `NSScreen` as it's an app.

| Columns | Cell | Retina pixels | Source preview |
|---|---|---|---|
| 4 | ~160 pt | 320 px | 480 px |
| 3 | ~215 pt | ~430 px | 1024 px |
| 2 | ~320 pt | 640 px | 1024 px |

- Round to a few fixed sizes and keep each in its own folder (`thumbs/320/`, `thumbs/480/`, `thumbs/640/`), so changing columns doesn't invalidate everything and the cleanup can drop sizes no longer used.
- The theme width is readable (`Alfred.alfredpreferences/themes/<id>/theme.json`, `AlfredTheme.window.width`), but which theme is active on each Mac wasn't found in the synced preferences. That's undocumented and fragile: assume about 680 pt, and treat reading the real width as a refinement.

## 4. Modules still to design

1. **Cache maintenance.** `PHPhotoLibrary.fetchPersistentChanges(since:)` (macOS 13+) returns the assets and collections inserted, updated and deleted since a saved token. That gives exact invalidation of edited and deleted photos' thumbnails, an album list rebuilt only when albums change (rather than every 30 seconds), and re-fetching iCloud-only photos' blurry fallback thumbnails once a better preview exists. On top: a size cap removing the oldest first, and removal of unused thumbnail sizes. It would run after a helper has answered, throttled to about once an hour.
2. **Previews and iCloud.** The Quick Look previews of section 2, and a setting for whether to download from iCloud (full size, exports, better thumbnails).
3. **Search words.** The rest of section 1's tables: more subtypes, date ranges, relative dates, "on this day", smart-album words, album plus filters, negation (`-screenshot`), oldest first, and the known words offered as autocomplete when the query is empty.
4. **Photos' own search.** AppleScript `search for`, as its own keyword or a "Search Photos for '…'" fallback result. Needs a timing test first.
5. **Actions on a photo.** Show in Photos (exists), view full size, copy the image, export the original or edited version (downloading from iCloud if needed), open in Preview, add to an album, toggle favourite, delete (macOS confirms), show the location in Maps, show info (dimensions, camera, file size, location). The helper already asks for read-write access, so PhotoKit edits need no new permission. Some could be modifier keys in the grid.
6. **Navigation.** Browsing folders, going back from the grid to the album list, quick entries for Favourites and Recents, and a way past the 3,000-item grid limit (by year, for example).
7. **Video.** Duration in the subtitle; Quick Look playback, which needs the video exported, so probably a separate action.
8. **User Configuration.** Grid columns, cache size cap, iCloud downloads, including hidden photos and shared albums, number of search results.
9. **An index of the workflow's own** (optional, the largest): Vision labels, recognised text, place names. Only worth it if Photos' AppleScript search turns out too slow.

Packaging (icon, notarisation, testing on Intel and older macOS) is already in DEVELOPMENT.md's "Still to do".
