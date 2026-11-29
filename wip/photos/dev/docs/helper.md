# The helper app

How the workflow reads the Photos library: a small app, `Photos Workflow.app`, that the scripts launch for each search. Part of Photos' [developer notes](../../DEVELOPMENT.md).

## Why an app

PhotoKit asks macOS for permission on behalf of the app responsible for the process, and the request needs that app's `NSPhotoLibraryUsageDescription`. A script Alfred runs is Alfred's responsibility, and Alfred 6 has no Photos usage string, so anything run as Alfred's child can't read the library. Run directly (`Photos Workflow.app/Contents/MacOS/photos-workflow`), the helper still counts as its parent's and stays `notDetermined`.

Launched through LaunchServices, the helper is an app in its own right, with its own entry in Privacy & Security, under the name in its `Info.plist` ("Photos Workflow"). `LSUIElement` keeps it out of the Dock, and macOS still shows its permission prompt.

Photos' AppleScript dictionary was the alternative; it was set aside because it needs Photos running and gives no thumbnails.

## Launching

`scripts/run-helper.zsh` runs `open -n -g -a "Photos Workflow.app" -o <fifo> --args <mode> <cache> …` and reads the FIFO:

- **`-o` with a named pipe** brings the helper's output back. The read ends when the helper closes stdout, which `Alfred.finishOutput()` does as soon as the answer is written, so the helper can carry on (the grid's remaining thumbnails, the album list's refresh) without holding up Alfred. `open -W` isn't used: it reports "Unable to block on application" and returns at once when the app exits within about 10 ms, as the access check does.
- **`-n`** starts a new instance every time. Without it, a launch while an earlier instance is still writing thumbnails would go to that instance, and its arguments would be lost.
- **`-g`** keeps it in the background.
- The helper doesn't get the scripts' environment (LaunchServices starts it from launchd's), so everything it needs comes as arguments: the cache folder, the input, and the Script Filter's keyword.
- A `perl` alarm stops the read after 30 seconds if the helper never opens the pipe (10 minutes for `authorize`, which waits for the user).
- The helper ignores SIGPIPE and writes with `write(2)`: when a newer keystroke stops the Script Filter (`queuemode` 2), the pipe loses its reader, and the helper should finish its background work rather than die.

A launch costs about 60–70 ms on an Apple silicon Mac, on top of the work itself. The first launch of a newly built helper takes over a second while LaunchServices registers it.

## Signing and permission

macOS ties the permission to the helper's designated requirement. With Developer ID that's its bundle ID and team, so it survives rebuilds; ad-hoc signed, it's the code hash, and every rebuild is a new app that has to ask again.

The hardened runtime, which notarisation requires, blocks Photos access unless the app has the `com.apple.security.personal-information.photos-library` entitlement (`dev/helper/entitlements.plist`).

macOS's prompt can take a while to appear. A Script Filter that asked for access itself would leave Alfred waiting with no results, so asking is a result the user picks (`authorize`), and `scripts/action.zsh` reopens Alfred on the same search afterwards.

## Timings

Measured on a library of about 28,000 items, 82 albums:

- The first PhotoKit call in a run costs about 140 ms while it opens the library, so a mode that can answer without PhotoKit should: the album search checks for missing covers before fetching any.
- Album list built (counts and covers): about 0.8 s. Searching the cached list: about 85 ms a keystroke, nearly all of it the launch.
- A photo search fetches with a predicate, which PhotoKit runs itself, so it needs no index of the workflow's own: about 220 ms a keystroke, most of it opening the library.
- An album of 1,324 photos opens in about 0.37 s with its first 24 thumbnails; the other 1,300 take about 7 s more, in the background.
- A thumbnail takes 4–6 ms when the library has a preview of that size.

## Thumbnails

320 pixels on the short side (the grid's cells are about 160 points wide), JPEG at 0.75, about 30 KB. They come from the library's own previews with network access off. Photos kept only in iCloud often have no local preview at that size; for those the fast delivery mode gives what's on disk, about 64 pixels, rather than a blank cell.
