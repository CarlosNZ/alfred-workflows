# Photos

Developer notes. Searches the Photos library from Alfred: albums by name, photos by date and kind, and a Grid View of an album's or a search's photos. The user guide is [README.md](README.md).

This file is the overview: what the workflow does, how a search works from keystroke to result, the design choices behind it and its limits. The details are in [`dev/docs/`](dev/docs/):

- [The helper app](dev/docs/helper.md): why the library is read by a separate app, how it's launched and how its output gets back, permission and signing, timings.
- [Searching and thumbnails](dev/docs/data.md): what's read from PhotoKit, the album list and its cache, the photo search's words, the grid's items, and the thumbnail cache.
- [Alfred behaviour](dev/docs/alfred-ui.md) the workflow relies on, mostly undocumented.

## What it does

- **Album search** (`album`): your albums with their folder path, shared albums, and smart albums that aren't empty, matched by the start of any word of the name or folders. ↩ opens the album in the grid.
- **Photo search** (`photos`): words for a year or month and for kinds (fav, video, photo, screenshot, live, portrait, panorama, hdr), combined with AND. Lists the newest 30, under a result that opens all of them in the grid. ↩ on a photo shows it in Photos.
- **The grid**: Alfred's Grid View, 4 columns, up to 3,000 items, thumbnails filled in while it's open. ↩ shows the photo in Photos; Quick Look shows its thumbnail.
- **Access**: until macOS grants access, both searches show a single result that asks for it (or opens Privacy & Security if it was refused).

## Names

The workflow is **Photos**, bundle ID `net.smithnz.carl.photos`. The helper app is **Photos Workflow** (`net.smithnz.carl.photos.helper`), the name macOS shows in its permission prompt and in Privacy & Security, so the user guide calls it that. Keywords: `album` and `photos`, both User Configuration (`keyword_albums`, `keyword_photos`).

## How it works

There are three layers: Alfred's objects, a few zsh scripts, and a Swift helper app that does all the reading. The scripts only launch the helper and pass on what it prints; every decision is in the helper.

```
Alfred                  scripts/                       Photos Workflow.app (one instance per request)
──────                  ────────                       ──────────────────────────────────────────────
Script Filter ───────▶  albums.zsh / photos.zsh ─┐
                                                 ├─▶ run-helper.zsh ── open -n ─▶ helper <mode> <cache> <input> <keyword>
Grid View input ─────▶  grid.zsh ────────────────┘        ▲                          │ PhotoKit → Photos library
                                                          └──── JSON through a FIFO ─┘ thumbnails → cache/thumbs
Conditional / Grid ──▶  action.zsh  (reveal in Photos, ask for access, open System Settings)
```

### A search, from keystroke to results

Taking `album sri`:

1. **Alfred runs the Script Filter** `scripts/albums.zsh sri`, with the workflow's variables in its environment (`alfred_workflow_cache`, `keyword_albums`). Its `queuemode` is 2, so each new keystroke stops the previous run's script.
2. **`albums.zsh` hands over to `run-helper.zsh albums sri album`**, adding the keyword, which the helper needs only for the access result (step 4).
3. **`run-helper.zsh` launches the helper through LaunchServices.** It makes a named pipe (FIFO) in the cache folder and runs `open -n -g -a "Photos Workflow.app" -o <fifo> --args albums <cache> sri album`, then reads the pipe and prints whatever comes through, which Alfred takes as the Script Filter's output. Launching with `open` is what makes the helper an app of its own in macOS's eyes, with its own Photos permission; Alfred can't have one. `-n` starts a fresh instance every time, `-g` keeps it in the background, and `-o` connects its stdout to the pipe. See [Launching](dev/docs/helper.md#launching).
4. **The helper checks its permission** without asking for it. If it hasn't been granted, it prints one result, "Allow access to your photos" (or "Photos access is turned off"), and exits. See [Asking for access](#asking-for-access).
5. **The helper does the search.** For albums, it reads the album list from `albums.json` in the cache (building it first if there's none), keeps the albums whose name or folders have a word starting with each word typed, writes any missing cover thumbnails, and prints the results. Each result's arg is `album:<collection id>` and its `action` variable is `grid`. For photos, it turns the words into a PhotoKit fetch predicate, asks PhotoKit for the matches newest first, writes thumbnails for the first 30, and prints a "Show N in a grid" result (arg `query:<the words typed>`) above those 30. See [Searching and thumbnails](dev/docs/data.md).
6. **The helper closes its stdout**, which ends the script's read, so Alfred shows the results now. Anything the helper still has to do happens after this, while Alfred carries on: the album search rebuilds `albums.json` here if it's more than 30 seconds old.

A keystroke costs about 85 ms for an album search and 220 ms for a photo search. Most of it is starting the helper (60–70 ms) and, for a photo search, PhotoKit opening the library on its first call (about 140 ms).

### Opening the grid

↩ on an album, or on "Show N in a grid", reaches the Conditional, which sends `action` = `grid` to the Grid View. The Grid View runs `scripts/grid.zsh album:<id>` (or `query:<words>`), which runs the helper's `grid` mode the same way:

1. The helper fetches the album's photos in the album's own order, or redoes the search newest first, keeping at most 3,000.
2. It writes thumbnails for the first 24 (more than the first screen) and prints every item, with an icon path for each, although most of those files don't exist yet.
3. It closes its stdout, so Alfred opens the grid, and carries on writing the other thumbnails in order.

Grid View loads a cell's image when the cell scrolls into view, so thumbnails written after the grid opened still appear. A 1,324-photo album opens in about 0.37 s the first time and its other thumbnails take about 7 s more; opened again, every thumbnail is already there.

### Actions

Every result that does something sets an `action` variable, which `scripts/action.zsh` reads (the Grid View's results go straight to it, the Script Filters' through the Conditional):

- `reveal`: the arg is the photo's local identifier, which is also its id in Photos' AppleScript. `osascript` tells Photos to `spotlight` it, which opens Photos on that photo. This is the only part that uses Photos itself; PhotoKit has no way to open a photo in Photos.
- `authorize` and `settings`: see below.

### Asking for access

macOS's prompt can take a while to appear, so a Script Filter never asks: it would leave Alfred showing nothing in the meantime. Instead the access result's `action` is `authorize` and its arg is the search the user typed (the keyword plus the words). ↩ runs `action.zsh`, which runs the helper's `authorize` mode. The helper asks macOS for access, showing the prompt the first time, and waits for the answer; `action.zsh` then reopens Alfred on the same search with AppleScript. If access was refused before, macOS doesn't ask again, so the result is "Photos access is turned off" with `action` `settings`, which opens Privacy & Security › Photos.

## Design choices

Each is explained further in the topic files.

- **PhotoKit, not Photos' AppleScript or its database.** PhotoKit is Apple's public framework for the library: fast, with thumbnails, and it works without Photos running. Photos' AppleScript needs Photos open, is slow over thousands of items and has no thumbnails; reading `Photos.sqlite` directly gives the most (people, places, labels) but is undocumented, changes with macOS releases and needs Full Disk Access.
- **A helper app launched with `open`, not a binary Alfred runs.** macOS grants Photos access per app, to the app responsible for the process, and anything Alfred runs is Alfred's responsibility. Only LaunchServices starts a process as its own app, and it launches app bundles. See [Why an app](dev/docs/helper.md#why-an-app).
- **A new helper instance per request, not one that stays running.** Nothing has to be started, stopped, kept in sync or cleaned up, and a stopped Script Filter can't leave anything in a bad state. The cost is the launch and PhotoKit's library opening on every keystroke, about 200 ms in the worst case.
- **Output through a named pipe**, read until the helper closes it. That lets the helper answer and then keep working, which the grid depends on, and it works however quickly the helper exits, which `open -W` doesn't.
- **No index of the library's photos.** The photo search's words all map to things PhotoKit can filter on itself (dates, favourite, media type and subtypes), so there's nothing of the library's to copy, store or keep up to date. Only the album list is cached, as building it means a count and cover for every album.
- **The album list answers from its cache, then refreshes.** A search never waits for the 0.8 s rebuild except the very first; the price is that a change in Photos shows up a search later.
- **Alfred's own Grid View, not a window of the helper's.** It needs no UI code and looks like the rest of Alfred, and because it loads images as cells appear, the grid can open before its thumbnails are written.
- **One thumbnail size for everything**, 320 pixels on the short side, used by the grid and as the results' icons, so a photo's thumbnail is made once.
- **Asking for access is a result the user chooses**, never something a search does on its own (see above).
- **Signed with Developer ID and the hardened runtime**, as a release has to be notarised, which also keeps the permission across rebuilds. The built app is committed, as builds ship it.

## Limitations

- **What PhotoKit can't see**: people and pets, Memories, scene and object labels ("beach"), text in photos, captions, titles and keywords, and place names (it has a photo's coordinates, which the search doesn't use). Only the system photo library is read.
- **Dates** are in the Mac's current time zone, so a photo taken just before midnight somewhere else can fall in the next day, or month. A month needs a year (`jun 2025`, not `june`).
- **The grid shows at most 3,000 items**: the newest 3,000 of a search, or the first 3,000 of an album. Smart albums such as Recents hold the whole library.
- **The grid can only be filtered by date** (typing filters on the item titles, which are dates).
- **Thumbnails are never refreshed or removed**: an edited photo keeps its old thumbnail, a deleted photo's stays in the cache, and the cache keeps growing (about 50 KB a photo).
- **Photos kept only in iCloud** usually have no local preview at 320 pixels. They get the small one the Mac has, about 64 pixels and blurry; the helper never downloads from iCloud.
- **The album list can be out of date** by one search after a change in Photos.
- **Showing a photo opens Photos**, and needs Alfred to be allowed to control Photos (macOS asks the first time).
- **Only tested** on macOS 27.2 on Apple silicon. The helper is built for Intel too and targets macOS 13, but hasn't been run on either.

## Files

| Alfred object | Runs | Leads to |
|---|---|---|
| Script Filter `{var:keyword_albums}` | `scripts/albums.zsh` → helper `albums` | The Conditional |
| Script Filter `{var:keyword_photos}` | `scripts/photos.zsh` → helper `photos` | The Conditional |
| Conditional on `{var:action}` | | `grid`: the Grid View. Otherwise: `scripts/action.zsh`. |
| Grid View (input script) | `scripts/grid.zsh` → helper `grid` | `scripts/action.zsh` |

| File | Does |
|---|---|
| `Photos Workflow.app` | The helper, built from `dev/helper/` by `dev/build-helper.sh`. |
| `scripts/run-helper.zsh` | Launches the helper and prints its output. |
| `scripts/albums.zsh`, `photos.zsh`, `grid.zsh` | One-line wrappers giving `run-helper.zsh` the mode, and the keyword for the Script Filters. |
| `scripts/action.zsh` | Shows a photo in Photos, asks for access, or opens System Settings. |
| `dev/helper/main.swift` | Reads the arguments, checks access, and runs the mode. |
| `dev/helper/Access.swift` | The permission: the access results, and asking. |
| `dev/helper/Albums.swift` | The album list, its cache and the album search. |
| `dev/helper/PhotoSearch.swift` | The photo search's words (`PhotoQuery`) and its results. |
| `dev/helper/Grid.swift` | The grid's items and its background thumbnails. |
| `dev/helper/Thumbnails.swift` | Writing thumbnails from the library's previews. |
| `dev/helper/Support.swift` | Output to Alfred, cache paths, the log, date formats. |

The cache (`$alfred_workflow_cache`, `~/Library/Caches/com.runningwithcrayons.Alfred/Workflow Data/net.smithnz.carl.photos`) holds `albums.json`, `thumbs/`, the short-lived pipes, and `helper.log` while debugging. Nothing is written to the workflow's data folder.

## Building

`dev/build-helper.sh` compiles the helper for arm64 and x86_64, assembles `Photos Workflow.app` in the workflow folder, and signs it with Developer ID and the hardened runtime. Run it after any change in `dev/helper/`; the result is live in Alfred at once. It must keep the same signing identity, or macOS drops the helper's Photos permission; see [Signing](dev/docs/helper.md#signing-and-permission).

## Testing

Run a script directly with sample input before trying it in Alfred, with the cache pointed somewhere disposable:

```
alfred_workflow_cache=<scratch dir> keyword_albums=album scripts/albums.zsh sri | jq .
alfred_workflow_cache=<scratch dir> scripts/grid.zsh 'query:fav 2019' | jq '.items | length'
```

The helper logs timings to stderr, which `run-helper.zsh` appends to `helper.log` in the cache while Alfred's debugger is open (`alfred_debug` is 1); add `alfred_debug=1` to the commands above to get it from the shell. After adding the workflow to Alfred, reload it (`tell application id "com.runningwithcrayons.Alfred" to reload workflow "net.smithnz.carl.photos"`) before searching from AppleScript: until Alfred has loaded it, its keywords do nothing.

To see the access prompt again: `tccutil reset Photos net.smithnz.carl.photos.helper`.

## Still to do

- An icon for the workflow.
- Notarise the helper (`wf build` requires it); check it still gets its permission prompt when the workflow is installed from a downloaded build, quarantine and all.
- Test on an Intel Mac and on macOS 13 to 26.
- Refresh the thumbnails of edited photos, remove those of deleted ones, and limit the cache's size (oldest first).
- Replace the blurry fallback thumbnails of iCloud-only photos once a better local preview exists, or offer to download previews from iCloud.
- Try a grid of more than 3,000 items, and raise or drop the limit.
- More grid actions: export the original, copy it, show the album in Photos.
- Month names without a year ("june" for every June).
