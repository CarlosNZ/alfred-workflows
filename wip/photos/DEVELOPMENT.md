# Photos

Developer notes. Searches the Photos library from Alfred: albums by name, photos by date and kind, and a Grid View of an album's or a search's photos. The user guide is [README.md](README.md).

This file is the overview. The details are in [`dev/docs/`](dev/docs/): [the helper app](dev/docs/helper.md) (launching it, permission, signing, thumbnails) and [Alfred behaviour](dev/docs/alfred-ui.md) the workflow relies on.

## What it does

- **Album search** (`album`): your albums with their folder path, shared albums, and smart albums that aren't empty, matched by the start of any word of the name or folders. ↩ opens the album in the grid.
- **Photo search** (`photos`): words for a year or month and for kinds (fav, video, photo, screenshot, live, portrait, panorama, hdr), combined with AND. Lists the newest 30, under a result that opens all of them in the grid. ↩ on a photo shows it in Photos.
- **The grid**: Alfred's Grid View, 4 columns, up to 3,000 items, thumbnails filled in while it's open. ↩ shows the photo in Photos; Quick Look shows its thumbnail.
- **Access**: until macOS grants the helper access, both searches show a single result that asks for it (or opens Privacy & Security if it was refused).

Everything is read through PhotoKit, which works without Photos running. Showing a photo in Photos uses Photos' AppleScript `spotlight` command, which opens Photos.

## Names

The workflow is **Photos**, bundle ID `net.smithnz.carl.photos`. The helper app is **Photos Workflow** (`net.smithnz.carl.photos.helper`), which is the name macOS shows in its permission prompt and in Privacy & Security, so the user guide calls it that. Keywords: `album` and `photos`, both User Configuration (`keyword_albums`, `keyword_photos`).

## How it fits together

| Alfred object | Runs | Leads to |
|---|---|---|
| Script Filter `{var:keyword_albums}` | `scripts/albums.zsh` → helper `albums` | The Conditional |
| Script Filter `{var:keyword_photos}` | `scripts/photos.zsh` → helper `photos` | The Conditional |
| Conditional on `{var:action}` | | `grid`: the Grid View. Otherwise: `scripts/action.zsh`. |
| Grid View (input script) | `scripts/grid.zsh` → helper `grid` | `scripts/action.zsh` |

Each result sets an `action` variable: `grid` (its arg is `album:<collection id>` or `query:<search text>`), `reveal` (its arg is a photo's local identifier), `authorize` (its arg is the search to reopen Alfred on) or `settings` (its arg is a System Settings URL). `scripts/action.zsh` does all but `grid`.

| File | Does |
|---|---|
| `Photos Workflow.app` | The helper, built from `dev/helper/` by `dev/build-helper.sh`. Committed, as builds ship it. |
| `scripts/run-helper.zsh` | Launches the helper through LaunchServices and prints its output; see [Launching](dev/docs/helper.md#launching). |
| `scripts/albums.zsh`, `photos.zsh`, `grid.zsh` | One-line wrappers giving `run-helper.zsh` its mode and the keyword. |
| `scripts/action.zsh` | Shows a photo in Photos, asks for access, or opens System Settings. |
| `dev/helper/*.swift` | The helper: `main.swift` (modes), `Access.swift`, `Albums.swift`, `PhotoSearch.swift` (the query words and the search), `Grid.swift`, `Thumbnails.swift`, `Support.swift` (output, cache paths, log). |

The cache (`$alfred_workflow_cache`) holds `albums.json`, the album list, and `thumbs/`, one 320-pixel JPEG per photo shown, named by its local identifier. Nothing is written to the workflow's data folder.

## Building

`dev/build-helper.sh` compiles the helper for arm64 and x86_64, assembles `Photos Workflow.app` in the workflow folder, and signs it with Developer ID and the hardened runtime. Run it after any change in `dev/helper/`; the result is live in Alfred at once. It must keep the same signing identity, or macOS drops the helper's Photos permission; see [Signing](dev/docs/helper.md#signing-and-permission).

## Testing

Run a script directly with sample input before trying it in Alfred, with the cache pointed somewhere disposable:

```
alfred_workflow_cache=<scratch dir> keyword_albums=album scripts/albums.zsh sri | jq .
alfred_workflow_cache=<scratch dir> scripts/grid.zsh 'query:fav 2019' | jq '.items | length'
```

The helper logs timings to `helper.log` in the cache while Alfred's debugger is open (`alfred_debug` is 1). After adding the workflow in Alfred, reload it (`tell application id "com.runningwithcrayons.Alfred" to reload workflow "net.smithnz.carl.photos"`) before searching from AppleScript: until Alfred has loaded it, its keywords do nothing.

To see the access prompt again: `tccutil reset Photos net.smithnz.carl.photos.helper`.

## Still to do

- An icon for the workflow.
- Notarise the helper (`wf build` requires it); check it still gets its permission prompt when the workflow is installed from a downloaded build, quarantine and all.
- Replace the blurry fallback thumbnails of iCloud-only photos once a better local preview exists, or offer to download previews from iCloud.
- Limit the thumbnail cache, which grows by about 30 KB a photo opened (oldest first).
- Try a grid of more than 3,000 items, and raise or drop the limit.
- More grid actions: export the original, copy it, show the album in Photos.
- Month names without a year ("june" for every June).
