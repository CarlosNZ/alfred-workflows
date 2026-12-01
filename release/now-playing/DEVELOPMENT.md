# Now Playing

Developer notes. A small Alfred 6 panel showing the current track (artwork, title, artist, album, playing app, elapsed time) with playback controls.

For the user guide, see [README.md](README.md), which `bin/wf sync-readme` copies into the workflow's readme in Alfred. It's also on the [Alfred forum](https://www.alfredforum.com/topic/24235-now-playing-%C2%A0see-currently-playing-track-and-launch-a-mini-player/).

## How it works

The ⌃N hotkey runs `scripts/window.sh` (a Run Script object), which builds the window definition from the preferences, then opens an Alfred UI object, which loads the `nowplaying.alfredui` bundle. The keywords (`nowplaying` and `np` by default) show the current track as an Alfred result first (see [Alfred result](#alfred-result)); actioning it opens the same panel, through the same Run Script. The keywords are set in the workflow's configuration; see [Preferences](#preferences).

- `ui.json` holds the pulse and the app icon (`iconpath`), and loads the window from the file `window.sh` writes; see [Window](#window) and [App icon and name](#app-icon-and-name).
- `window.json` is the template for the window (a resizeable dark panel, from 280×240 to 1000×960): a `{ "id": "toprow" }` placeholder that `window.sh` fills with `parts/toprow.json`, then a `{ "id": "content" }` placeholder that it fills with the artwork and track details for the current layout; see [Layouts](#layouts).
- `parts/toprow.json` is the top row: the playing app's icon (26pt) and name (14pt) in an `app` view, right-aligned, then the rotate button (14pt); see [Playing app](#playing-app) and [Layouts](#layouts). `parts/art.json` is the artwork image view, stacked with the `idleart` view (the workflow's icon, shown when nothing is playing; see [Default app](#default-app)) and the `appart` view (the playing app's icon, shown when there's no artwork; see [Artwork](#artwork)), `parts/text.json` the title (21pt bold), artist (19pt) and album (17pt) labels, 6pt apart (`parts/idle.json` takes its place when nothing is playing; see [Default app](#default-app)), and `parts/controls.json` a progress bar with elapsed time and duration above a row of five buttons (back 15 seconds, previous, play/pause, next, forward 15 seconds). The buttons' symbols are enlarged with `font` (size 19; a button's symbol size follows its font size), and the buttons made taller to fit with a `size` constraint (`{ "height": 31 }`), which Alfred applies to the button's frame, stretching the bezel to fill it. They measure 30pt tall in a screenshot, leaving at least 4.5pt above and below the tallest symbols (the 15-second arrows, which sit slightly low); without the constraint a bordered button is 19pt tall at the default font, and a larger font alone grows it only a little. Alfred UI has no control size setting. Change the font and height together, and check the padding in a screenshot. Components that get updated have `id`s: `art`, `idleart`, `appart`, `appartimage`, `title`, `artist`, `album`, `progress`, `elapsed`, `duration`, `playpause`.
- The `pulse` runs `scripts/poll.sh` every second (`intervalmode: delay`, so the next run waits for the previous one to finish), and immediately on open (`now: true`). `poll.sh` slows it down when nothing is playing; see [Pulse interval](#pulse-interval).
- `scripts/poll.sh` reads the player state (`load_track`) and prints a JSON `{update: {ids: {…}}}` object that sets each component's text, image, progress or visibility, plus a `replace` of the content view when it switches between the track details and the "No media playing" view (`with_content`), and of the app view when the playing app changes (`with_toprow`).
- Each button runs `scripts/control.sh <action>` asynchronously (`playpause`, `next`, `prev`, `back`, `forward`). Play/pause, next and previous send MediaRemote command (MRCommand) IDs through the adapter: `send 2` toggle play/pause, `4` next track, `5` previous track (`0` play, `1` pause and `3` stop are also available). It then waits for the player to publish its new state (see [Play/pause, next and previous](#playpause-next-and-previous)) and runs `poll.sh`, so the panel updates without waiting for the next pulse. Back and forward jump 15 seconds (`JUMP`); see [Jumping back and forward](#jumping-back-and-forward).
- `scripts/lib.sh` is sourced by all the scripts: it locates the bundle, puts the vendored jq first on `PATH` (see [The vendored jq](#the-vendored-jq)), sets `CACHE` and `DATA`, and defines the layout helpers `current_layout`, `layout_size` and `content_view` (see [Layouts](#layouts)), the idle helpers `default_app`, `idle_update`, `text_view`, `with_content` and `content_kind` (see [Default app](#default-app)), the top row helpers `app_view`, `toprow_view` and `with_toprow` (see [Playing app](#playing-app)), `adapter` (runs the vendored adapter), `app_path` (an app's path from its bundle ID, cached; see [Playing app](#playing-app)), `load_track` (reads the player state, artwork and app into variables; see [Status messages](#status-messages), [Artwork](#artwork) and [Playing app](#playing-app)), `JQ_TIME` (jq `clock` and `position` definitions), `show_message` (puts a status message and SF Symbol in the panel instead of a track, hiding the app and timeline) and `with_pulse` (see below).
- `scripts/apppath.js` (JXA) turns a bundle ID into an app path with `NSWorkspace`.
- `scripts/openapp.sh` opens the playing app, or brings it to the front, when its icon or name is clicked; see [Playing app](#playing-app).
- `scripts/opendefault.sh` opens the default app when its icon is clicked while nothing is playing; see [Default app](#default-app).
- `scripts/window.sh` builds the window from `window.json`, the parts, the preferences and the saved layout; see [Window](#window).
- `scripts/layout.sh` switches the open panel's layout; see [Layouts](#layouts).

### Window

The window is forced to the `dark` appearance and dragged from anywhere on its background (`movablebybackground`). Its translucency comes from two layers: the window's `blur`, and a dark tint, the root view's (`panel`) `background`. The padding sits on the root view rather than the window so the tint reaches the edges.

With the window buttons preference on (the default), the window has a title bar with no title (`titlevisibility: false`), made transparent (`titlebarappearstransparent`) with the content extending up behind it (`fullsizecontentview`), so only the window buttons show, over the panel at top left, and the corners have the system's standard window rounding. The app icon and name sit at the top right to keep clear of the buttons. Minimise is disabled (`minimisable: false`) but still drawn as a grey dot, and zoom is enabled, since the window is resizeable: it grows the window as far as the screen and the maximum size allow (see [Layouts](#layouts); `fullscreenable: false` stops it going full screen). Alfred UI has no option to hide either button or disable zoom, and no hover event that could show the buttons only while the pointer is over the window. With the preference off, the window is `borderless` (the title bar options are then ignored) and its `cornerradius` comes from the corner radius preference. `cornerradius` has no effect on a window with a title bar, so the corner radius preference applies only to the borderless window.

#### App icon and name

Alfred runs each open Alfred UI as its own process of a helper app, `Alfred UI.app` (inside `Alfred 6.app/Contents/Alfred UI/`), launched with the path of the `.alfredui` package. The helper has no icon of its own, so without one from the UI, ⌘-Tab, the Dock and window switchers such as AltTab show a blank placeholder. `ui.json`'s top-level `iconpath` sets the helper's application icon when the UI launches. A path starting with `/` or `~` is used as given, and any other path is relative to the `.alfredui` package. It's set to `appicon.png`, described below. The key isn't in Alfred's docs; it's read by `-[AlfredUI loadJSONAndConfigureUI:]` in Alfred's framework and applied by the helper's `setupIcon`, so check it after Alfred updates. A missing or unreadable file leaves the placeholder.

`icon.png` is our own artwork (a cream play button and note on an orange disc, on a rounded blue tile), made with a paid AI image tool, so it needs no attribution. It's 512×512 and the tile fills the canvas edge to edge, which suits Alfred, where it's the workflow's icon. It's `icon-candidates/flatter.png` (1024×1024) scaled down with `sips -Z 512` and set to 72 DPI, so its size is 512pt, then compressed with TinyPNG. `icon-candidates/` holds the tool's other variants; it's development-only and listed in `.wfignore`.

The image tool exports tiles over a light grey background at about 3% opacity (alpha 6–12 of 255) rather than a fully transparent one, which shows as a faint lighter square around the tile on the dark panel. The repo's `bin/dehaze` (JXA, shared with other workflows' icons) removes it in place, given one or more PNGs (`../../bin/dehaze <png>…` from the workflow folder): it takes the haze's alpha from the image's four corners and remaps alpha so the haze becomes fully transparent, stretching the tile's anti-aliased edges to match, leaving colour alone. Images whose corners are already transparent are left as they are. The candidates have all been through it; run it on any new export before using it.

The app icon is the same artwork laid out as a macOS app icon, so it matches other apps' icons in switchers and the Dock: Apple's icon shape and rim lighting, as a tile 824/1024 of the canvas, in a transparent margin with the system's drop shadow. The edge-to-edge `icon.png` would look about a fifth larger than its neighbours, and AI-generated tiles tend to have tighter, circular corners. The repo's `bin/make-appicon` builds it, from the 1024px original rather than `icon.png`, for a sharper result; see [App icons](../../README.md#app-icons) for how it works and what it needs. After changing the artwork, from the workflow folder:

```zsh
../../bin/dehaze icon-candidates/flatter.png
sips -Z 512 -s dpiWidth 72 -s dpiHeight 72 icon-candidates/flatter.png --out icon.png
../../bin/make-appicon icon-candidates/flatter.png nowplaying.alfredui/appicon.png
pngquant --speed 1 --force --ext .png nowplaying.alfredui/appicon.png
```

Then compress `icon.png` with TinyPNG.

The window's title is `Now Playing` (`title` in `window.json`), hidden by `titlevisibility` but still reported to the accessibility API, which is what window switchers read. The helper also names its menu-bar app menu after the window title. The app's own name, `Alfred UI`, comes from the helper's bundle, so ⌘-Tab and the Dock (and window switchers set to show app names) label the panel `Alfred UI`. A workflow can't change that: only a process can change its own display name, and setting it from outside with LaunchServices' private `_LSSetApplicationInformationItem` reports success but has no effect. See [Alfred requests](../../Alfred%20requests.md#alfred-ui-an-app-name-for-the-uis-process).

#### Building the window from the preferences

Preferences reach an Alfred UI only as strings (through `variablesconfig`, `src: "variable"`), and the window's settings ignore a string where they expect a boolean or a number: a `"{var:…}"` placeholder for `borderless` or `cornerradius` has no effect, and an unquoted placeholder is invalid JSON, so Alfred can't load the UI at all. The update action can't change window properties once the window is open, so a script in the UI can't set them either.

A `{file:…}` placeholder, though, inserts a file's contents as JSON with their real types (for an object; a file holding a bare `true` arrives as the string `"true"`). So `ui.json`'s whole `window` is one placeholder:

```json
"window": "{file:~/Library/Caches/com.runningwithcrayons.Alfred/Workflow Data/net.smithnz.carl.nowplaying/window.json}"
```

`scripts/window.sh` writes that file: it takes `window.json` (the template, with the title bar settings), adds `borderless` and `cornerradius` when the window buttons are off, fills in the content view and window size for the saved layout, sets the tint to `rgb(18, 18, 20, (100 − transparency) ÷ 100)`, and moves the result into place atomically. A Run Script object runs it on every route into the Alfred UI object (the hotkey and the keyword result), so the panel opens with the current preferences and the file always exists when Alfred loads `ui.json`; if it doesn't, Alfred falls back to a default 800×600 window titled "Alfred UI".

The path is spelled out because `{file:…}` doesn't resolve a placeholder in its path (`{file:{const:alfred_workflow_cache}/window.json}` fails), though it does expand `~`. It must match `$alfred_workflow_cache`, so it changes with the workflow's bundle ID. Absolute and `~` paths in `{file:…}` aren't in Alfred's docs, so check this after Alfred updates.

At 100 transparency the tint is gone but the panel is still dark grey: that is the blur's own material, which the dark appearance darkens and the UI JSON can't adjust.

The thin black outline around the panel is the outline macOS draws around dark-appearance windows, and Alfred UI has no option to remove it. Turning `blur` off doesn't help: the window then gets an opaque black background, so the tint can't show anything through.

The panel closes with the window's close button, or with Esc (a `⎋` entry in the root view's `shortcuts`, running a `finish` action). The space bar toggles play/pause while the panel is in front: a `␣` entry (U+2423, open box) runs `control.sh playpause`, like the button. Alfred UI's docs don't name the space key; `␣` is the spelling it matches, tested against `space`, `Space`, a literal space, `⎵` and `spacebar`, none of which fire.

After a layout's starting size is set (on first open, or by a layout switch), the window reopens 32pt shorter (540 becomes 508, 300 becomes 268), then stays at that size: restoring the saved frame (`frameautosave`) seems to lose the title bar's height. Not yet investigated.

### Layouts

The rotate button (top right) switches between the two layouts: it runs `scripts/layout.sh toggle`. It shows the current layout's shape with a rotate arrow (the SF Symbols `rectangle.portrait.rotate` and `rectangle.landscape.rotate`, available from macOS 12) and a tooltip naming the layout it switches to; `rotate_button` in `lib.sh` gives these for a layout, `window.sh` sets them when building the window, and `layout.sh` updates them after a switch. (A Portrait / Landscape `popupmenu` was tried first, but it always opened with the first item under the pointer, whichever layout was current, and offered the current layout too.) The two layouts arrange the same components, so poll.sh and control.sh work with either:

- **Portrait** (starts at 340×540): the artwork fills the space between the top row and the details below it (the whole content is inset `PORTRAIT_GAP`, 6pt, below the top row): the text, then, after a wider gap (24pt), the controls.
- **Landscape** (starts at 620×332, or 620×316 when borderless, where the artwork's cell is square): two equal columns, the artwork on the left and a details column on the right, inset 16pt (`LANDSCAPE_INSET`) from the top so the artwork clears the window buttons at the top left. The bottom has only the panel's padding, like the sides; an inset there too would centre the artwork between the window's top and bottom edges, but leaves a gap below it twice the width of the sides. A borderless window has no buttons to clear, so it has no inset (`landscape_inset` in `lib.sh`), and its starting height is that much less. `layout.sh` builds the layout too, and the UI's scripts don't see the preferences (they only get variables listed in `variablesconfig`), so `window.sh` saves the window buttons preference to `$CACHE/window-buttons`, as it does the default app (see [Default app](#default-app)), and `has_window_buttons` in `lib.sh` reads it back. The details column is inset below the top row, with the controls at its bottom and the text vertically centred in the space above (`region: centre` with `position: centre`, `stretch: horizontal`). When the artwork fills its cell's height (a square image in a cell at least as wide as it is tall, as at the starting size), the controls are flush with the bottom of the artwork; when the window is taller than that, the artwork is centred with space above and below, and no longer lines up.

The root view is a `stack`: the content fills it and the top row (`parts/toprow.json`, `position: top`, `stretch: horizontal`) is laid over it, so the top row takes no space from the content. What must stay clear of it is inset by the row's height, `TOPROW_HEIGHT` (28, set by the 26pt app icon, which measures 2pt more as laid out), plus a gap: `PORTRAIT_GAP` (6) above the portrait artwork, `LANDSCAPE_GAP` (14) above the landscape details column. This lets the landscape artwork start just below the window buttons rather than below the top row.

The artwork view fills its space either way, and `resize: fit` scales the image to fit it, keeping its aspect ratio and centring it, so it grows and shrinks with the window. Text and controls keep the same styles in both.

The window is resizeable. A layout switch sets the new layout's starting size; within a layout, `frameautosave` keeps the size the user chooses across reopens. The minimum, 280×240 (`minsize` in `window.json`), is shared by both layouts: a `window` JSON Action resizes the open window but ignores `minsize` (Alfred sets the window's limits only when it opens it), so the minimum set then stays in force after a switch, and separate minimums (portrait taller, landscape wider) would block one layout's shape. At the minimum, portrait shrinks the artwork to a thumbnail with all the details still showing, and landscape is cramped (two 116pt columns, the title truncated, 20pt buttons).

The maximum, 1000×960 (`maxsize` in `window.json`), is shared too, for the same reason: a `window` JSON Action's `maxsize` is ignored as well, so a maximum for each layout (640×960 and 1000×560 suit their shapes) leaves the panel, after a switch, unable to grow past the previous layout's. It's each dimension's larger value, and is there mainly so the zoom button doesn't fill the screen; zoom takes either layout towards it, so a zoomed panel can be a shape that doesn't suit its layout, which a switch there and back resets.

`content_view` in `lib.sh` builds the `content` view for a layout from `parts/art.json`, `parts/text.json` and `parts/controls.json`, adding the layout's container and constraints, and `layout_size` gives its starting size. `layout.sh` saves the choice to `$alfred_workflow_data/layout` (read back by `current_layout`, default portrait) and prints JSON Actions for the open panel: `replace` swaps the `content` view for the new layout's (Alfred then re-lays out the whole UI), `window` → `resize` sets the layout's starting size, and poll.sh's `update` is merged in so the new components show the track straight away. `window.sh` builds the panel in the saved layout when it next opens; the frame `frameautosave` then restores belongs to the same layout, the last one used.

Both layouts can't live in the window with one hidden: Alfred's docs say a hidden component "will still take up space". Nothing documents changing a view's `layout` or a component's constraints with `update`, so `replace` is the way to rearrange.

The rotate button only responds to a real click: an accessibility `click` (AXPress) doesn't trigger its `actioned` event, which matters when scripting tests. Like most macOS buttons, its first click on an inactive panel only activates the window.

### Status messages

`load_track` sets `state` to `error`, `idle` or `track` (a track is loaded, playing or paused). For the first two, `poll.sh` and `results.sh` show these in place of a track:

| Message                | When                                                                                                                                                           |
| ---------------------- | -------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Adapter error (*code*) | the adapter exits non-zero; the subtitle is the first line of its stderr, saved to `$CACHE/adapter-stderr`. Stderr output with exit 0 is treated as harmless.  |
| Nothing playing        | the adapter returns nothing or `null`                                                                                                                          |

Nothing checks that the adapter's files are there, as nothing checks the workflow's other files: a missing adapter script or framework is an adapter error (exit 2 or 1), whose stderr line names the missing file.

The panel shows the error in the title and artist labels, with an SF Symbol in place of the artwork. For "Nothing playing" it shows the workflow's icon instead, and its own "No media playing" view, with the default app's icon to click, in place of the labels; see [Default app](#default-app). The Alfred result shows both as listed.

### Default app

When nothing is playing, the panel has no controls (progress bar and buttons), as there's nothing to control. The text takes their space, raised by eye so it doesn't sit at the bottom: `IDLE_LIFT_PORTRAIT` (40pt above the bottom of the panel) and `IDLE_LIFT_LANDSCAPE` (18pt above the middle of the details column, which centres it on the artwork at the starting size), both in `lib.sh`. The panel shows the workflow's icon (`icon.png` in the workflow folder) in place of the artwork. Below it, in place of the track details, is `parts/idle.json`: the icon of the default app (the `default_app` preference, Music unless changed), 112pt, which opens the app when clicked, with "No media playing" (in the title's style, italic, outlined; see below) stacked over the lower part of the icon (pinned to its bottom with `position: bottom` and raised by `insets.bottom`, 25pt, adjusted by eye), and below that a hint, "Click the icon to open <app>" (15pt, secondary colour). With no default app (the preference is empty or the app doesn't exist), the icon and its button are hidden and the hint is empty, leaving just the words.

`idle.json` is a border layout, with the icon and its text in the centre region and the hint in the bottom region, so that in a short space (a small landscape window) the icon shrinks and the hint keeps its full height. In an inline (stacked) layout the icon stops shrinking at about 47pt and the hint is cut through the middle of its line. The hint is 15pt, so it fits on one line in a landscape details column about 200pt wide (17pt needs about 215pt), and `truncatetail` ends it with an ellipsis in narrower windows rather than cutting off mid-letter. `text_view` in `lib.sh` fills in the icon (a `fileicon` image at 112pt), the button's tooltip and the hint when it builds the view, so the view needs no updates.

Alfred UI labels have no stroke or shadow, and white text is unreadable over a light icon such as Music's, so `text_view` gives "No media playing" (the `idletext` label) an outline with `stroked`: eight copies of the label behind it in black at 75% opacity, each moved `IDLE_STROKE` (1.5pt) in one direction, or 0.7 of that on the diagonals to keep the outline round. Insets move a label: one stretched across the stack (`stretch: horizontal`) and inset on one side by twice the distance moves by that distance, as its text is centred in what's left. A label that isn't stretched disappears when inset from the side. The copies have no accessibility label, as Alfred UI has no documented way to hide a component from VoiceOver; the label itself has one, "No media playing".

A hidden component still takes up space, so the idle view and the track labels can't both be in the panel with one hidden. Instead `with_content` replaces the whole `content` view, built by `content_view` with the idle or track text (and, for the idle kind, without `parts/controls.json`, so the text takes its space), when the kind of text changes. The kind last drawn is in `$CACHE/content-kind`, and `window.sh` and `layout.sh` build the content with that kind, so reopening the panel or switching layout while idle doesn't swap it back and forth. Error messages use the track labels. `with_content` and `with_toprow` set their `replace` entries by path, so both can be in one output. Alfred UI's fonts have no italic option, so the words are Unicode's Mathematical Sans-Serif Bold Italic letters (U+1D63C onwards), which macOS draws in a matching italic. The label's accessibility label is the plain text, so VoiceOver reads it normally. To change the words, regenerate the letters rather than typing them.

The workflow's icon in place of the artwork is at most 256pt (`IDLE_ART_SIZE` in `lib.sh`), half `icon.png`'s size, so it stays sharp at 2x, unlike album art, which fills the space. It has its own image view, `idleartimage`, in the `idleart` view in `parts/art.json`, stacked over the artwork view. The artwork view stretches to fill its space, and `resize: fit` scales the image both up and down; no `resize` mode only scales down, and constraints have no maximum size. `idleart` is centred without stretching, so it takes the icon's own size (the `size` of its `file` image) and shrinks only when the space is smaller. `content_view` puts the image in `idleartimage` (by its absolute path) when it builds the content, rather than leaving it to an update, so `idleart` is laid out at the icon's size from the start: Alfred doesn't always lay the window out again when an update changes an image's size, and an image sent by an update over a small placeholder sometimes stayed tiny until the window was resized. `idle_update` in `lib.sh` hides the artwork view (and `appart`) and shows `idleart`; track and status updates hide `idleart`.

The click goes to `opendefault`, a borderless button with no text or image, last in the stack in `idle.json` so it's over both the icon and the "No media playing" label, and given the icon's size and position (`size: 112`, `position: centre`) so only the icon is clickable. `text_view` gives it an "Open <app>" tooltip. Its `actioned` event runs `scripts/opendefault.sh`. A `clicked` event on the artwork never fires, whether it's on the image view itself or on a view wrapped around it (tested with real clicks, which the control buttons received), unlike the top row's `app` view; the image view presumably takes the mouse-down to drag the window (`movablebybackground`).

The panel's scripts don't see the workflow's preferences, so `window.sh` saves the app's path to `$CACHE/default-app` when it builds the window, and `default_app` in `lib.sh` reads it back. Passing the preference to the UI through `ui.json`'s `variablesconfig` (`src: "variable"`, `scriptenv: true`) was tried first, but the pulse script didn't get it in its environment. A changed preference takes effect when the panel is next opened.

### Artwork

`get` returns the artwork base64-encoded (60,000 to 330,000 characters for Spotify's 600×600 covers). The adapter takes no longer to return it, but extracting, hashing and decoding it roughly doubles a poll (about 0.13s against 0.07s), so each pulse calls `get --no-artwork`, and only a track's first `ART_WAIT` (10) seconds of polls make the full call as well. Artwork is cached as `art-<track>-<image>.<ext>` in `$alfred_workflow_cache` (shared by the panel and the Alfred result): a hash of the player's bundle ID, title, artist and album, then a hash of the image data. A changed image gets a new file name, which is what makes the image view load it. The image is decoded to a temporary file and moved into place, so an overlapping poll never reads part of one.

An empty `art-<track>.seen` file marks when a track was first seen; the previous track's files are deleted when it's created. For those first 10 seconds every poll fetches the artwork and keeps the latest image, because the first one a player reports isn't always the one it settles on. Measured by skipping through a mixed Spotify playlist: for about half the tracks the first image was replaced within a second or two, sometimes by a re-encoding that looks the same, sometimes by a different cover altogether (a single's cover, then the album's; or the previous track's), and for about 50ms, twice in the first second or so, no artwork was reported at all. A poll that finds no artwork keeps the image it has. After 10 seconds the image is kept for as long as the track plays, and a track still without artwork has none (a video in Firefox, say), so neither costs a second adapter call on every poll. A stream that changes its artwork under the same title keeps the image from its first 10 seconds.

With no artwork, the panel shows the playing app's icon instead, or the workflow's icon when there's no app (no bundle ID, or no app found for it), so an icon also shows briefly while a track's artwork is on its way. The icon is at most 256pt (`APP_ART_SIZE` in `lib.sh`): the artwork view would scale it up to fill the space, so, like the workflow's icon when nothing is playing (see [Default app](#default-app)), it has its own image view, `appartimage`, in an `appart` view in `parts/art.json`, centred without stretching. `content_view` gives it the workflow's icon at that size, so the pulse's update (`app_art` in `lib.sh`, with the icon always at the same size) changes the image without changing its size, which Alfred might not lay out again.

`parts/art.json` has no images of its own: `content_view` puts the workflow's icon in all three image views. The artwork view starts hidden, so nothing shows in its place until the first pulse, which runs as the panel opens, has chosen which view to show.

### Playing app

`get` returns the player's `bundleIdentifier`, and, for a player that plays through a helper process, the app the helper belongs to as `parentApplicationBundleIdentifier`: Safari, Orion and other apps that play through WebKit report `com.apple.WebKit.GPU`, which is no app, with the app itself as the parent. So `load_track` looks up the parent when there is one, and the player's own bundle ID when there's no parent or no app is found for it. It resolves a bundle ID to an app path with `apppath.js` and caches the result per bundle ID as `app-<bundle id>` in the cache folder (an empty file means no app), so the lookup doesn't run on every poll. A cached path is used for as long as it exists; when it's gone (the app was moved, renamed or removed), the next poll looks the app up again. "No app" is kept until the panel is next opened, when `window.sh` deletes the empty entries. A failed lookup, or one that gives a path that doesn't exist, is stored as "no app" too, so nothing is retried on every poll: most empty entries are players that have no app (a command-line player, or WebKit's helper), where retrying is pointless, and reopening the panel (or pressing the hotkey with it open, which also runs `window.sh`) retries the rest. The Alfred result on its own never retries. The file is written under a temporary name and moved into place, so an overlapping poll never reads a lookup that's still running as "no app". The icon is an image view with `type: "fileicon"` and the app path as `src`; the name is the app bundle's file name without `.app`. Both are hidden when there's no bundle ID or app. Media playing in a browser shows the browser, not the site.

`apppath.js` is the one script in JXA rather than shell because the lookup needs a Cocoa API: `NSWorkspace`'s `URLForApplicationWithBundleIdentifier` gives Launch Services' own answer, the same app macOS would open for that bundle ID, and returns nil when there is none. The shell alternatives each have a catch: `mdfind "kMDItemCFBundleIdentifier == '…'"` depends on the Spotlight index and can return several copies (backups, mounted disk images, Xcode build folders) or none; AppleScript's `path to application id` errors or shows a "Where is …?" dialog for a missing app, and on some macOS versions launches it; `lsregister -dump` is slow to parse. Swift would need a compiled binary, and Python no longer ships with macOS. The rest of the scripts are glue (running the adapter, reshaping JSON with `jq`, managing cache files), which shell does well and starts fast enough for a one-second pulse; `osascript` costs roughly 70ms per run, which the per-bundle-ID cache keeps off the pulse.

The icon and name aren't set with `update`. Alfred sizes a component when it's laid out and doesn't re-measure it when an update changes its text, so the name (which starts empty) could keep a width of a few points and be truncated, depending on whether the first pulse beat the first layout. `relayout: true` doesn't fix it: views keep the space they were given and squeeze their contents. Instead `with_toprow` adds a `replace` of the `app` view, built by `app_view` with the icon and name in place, so it's measured with them. The `app` view sits in the top row's centre region (all the width the rotate button leaves) with `position: right`, so its new size has room. It's replaced only when the app changes: the app last drawn is in `$CACHE/toprow-app`, which `window.sh` removes, so a newly opened panel gets its app on the first pulse. The rotate button is outside the replaced view, as it doesn't change with the app.

Clicking the icon or name opens the app, or brings it to the front: `app_view` gives the `app` view a `clicked` event that runs `scripts/openapp.sh` with the app's path as its argument, so the path stays current as the view is replaced (there's no event when no app is showing). Alfred's docs list click events only for buttons, but a view's `clicked` trigger works.

The name is vertically centred on the icon with `position: centre`, raised 1.5pt with a 3pt bottom inset, because centred on its frame the lowercase letters sit about 2pt below the icon's centre. The icon and name are 5pt apart (`spacing`), though the visible gap is larger, as the icon's image has transparent margins. The rotate button is vertically centred too, and raised the same way to line up with the name; its symbol size follows its `font` size (an `image` `size` has no effect on a button).

### Time and progress

`load_track` calls `get --no-artwork --now`, which adds `elapsedTimeNow`, the adapter's estimate of the current position (up to a second off). The position is clamped to 0…`duration` (`position` in `JQ_TIME`), the bar is position ÷ duration, and times are formatted `m:ss`, or `h:mm:ss` from an hour (`clock`). The time labels use monospaced digits so they don't jitter as they change. With no `duration` (e.g. live streams) the bar and times are hidden; `hidden` keeps their space, so the layout doesn't jump.

### Play/pause, next and previous

The player takes a moment to publish its new state after a command. Measured for Spotify: 0.05s after play, 0.3s after pause, and 0.05–0.6s after next or previous. A poll before then shows the old state. So `send_and_wait` in `control.sh` reads the state, sends the command, and reads the state again every 0.1s or so (`wait_until`) until it differs, giving up after about 1.5s (a command that changes nothing, such as next at the end of a queue, waits that long); `control.sh` then runs `poll.sh`. A change is the track playing or pausing, another track (title, artist or album), or a position more than a second earlier, which is previous restarting the same track.

With nothing playing (or the adapter failing) no command is sent. The space bar's shortcut belongs to the window, so it's live in the "No media playing" view too, and macOS answers a play/pause that has no player by opening Music, whatever the default app is.

The panel can't show the expected state at once and confirm it afterwards. Alfred reads a script's output once, when the script exits, as one JSON document: a script that prints one update, waits, and prints another gets neither applied. And an expected state shown with no confirmation gets undone by a pulse poll that lands before the player has published the change, until the poll after it.

### Jumping back and forward

`jump` in `control.sh` seeks with the adapter's `seek`, which takes an absolute position in microseconds, worked out from `get --now --micros` and clamped to the track. With no `duration` (e.g. live streams) it does nothing. MediaRemote also has skip forward and backward commands, but `send` can't pass them an interval, so the player would choose the distance.

The player takes a moment to report the new position after a seek (0.2–0.7s for Spotify, measured), and a jump that reads the position before then starts from the old one: two quick clicks would jump only once. So each jump waits, up to about 1.5s (`wait_until`, the loop `send_and_wait` uses too), until the reported position is within a second of where its target has got to: the target itself for a paused track, and the target plus the time since the seek for a playing one, which moves on while the jump waits. A player that ignores `seek` costs the whole wait on every click; an ignored seek can't be told from a slow one.

The buttons run `control.sh` asynchronously, so clicks can overlap, and jumps run one at a time under a lock (`$CACHE/jump.lock`, a directory). A jump holds it for under 2s, so one that finds a lock more than 3s old takes it over: a script killed mid-jump left it. A jump that has waited 5s for the lock goes ahead without it, and leaves the lock for its owner to remove.

### Pulse interval

The pulse runs every `PULSE_TRACK` seconds (1, matching `interval` in `ui.json`) while a track is loaded, playing or paused, and every `PULSE_IDLE` seconds (3) when nothing is playing or when showing an error. `with_pulse` adds a `pulse` JSON Action with the wanted interval to every poll's output, whether or not it has changed, so the scripts never need to know the open window's interval (which they can't ask for, and which is back at the `ui.json` default in a reopened window). Re-sending the same interval doesn't disturb the timer: measured with the panel open, polls stay 1.1s apart at the 1s interval and 3.1s apart at the 3s one (the interval plus the poll's own time), and return to that straight after a run of button presses, whose polls send the action too.

A changed interval takes effect one poll late: Alfred has already scheduled its next run when it reads a poll's output, so the run after the poll that sends the new interval still comes at the old one. Adding `now: true` to the action runs one extra poll at once but leaves the scheduled run where it was. So a reopened panel polls at once, a second later, then at the wanted interval, and when a track starts with nothing playing before, the time starts ticking up to two idle intervals later. This is why a paused track polls as often as a playing one, though nothing on screen changes: at the slower interval, the time stood still for up to 3s after play was pressed, until the scheduled run came round. The cost is about 0.05s of CPU a second while the panel is open and paused.

### Alfred result

The two keywords belong to one Script Filter (no argument): its keyword field is `{var:keyword}||{var:keyword_short}`, `||` being Alfred's separator for alternative keywords, and the variables are filled in before it's split. Both settings are required fields, so Alfred doesn't keep an empty one (a cleared field has its old value back when the configuration is reopened), and the field never has an empty alternative. It runs `scripts/results.sh`, which prints one result: the title and artist (`Title — Artist`), with a subtitle of `Paused` (when paused), album, elapsed / duration and the app name, skipping whatever is missing, then a `(↩ to open mini player)` hint. The hint is last so that Alfred truncates it, not the track details, when the line is too long. The icon is the cached artwork, falling back to the app's icon, then the workflow icon. When there is artwork, ⇧ or ⌘Y Quick Looks it. `rerun` refreshes the result every second while playing (so the time ticks) and every 3 seconds otherwise. Every result, track or status message, has the same `uid` (`nowplaying`): on a rerun Alfred keeps the selection on the item with the selected item's `uid`, so with other results matching the keyword, the selection stays on this one instead of jumping back to the top. Without a `uid` it does jump back. The `uid` also lets Alfred learn from the result being chosen, which may rank it higher among other matches over time. Actioning the result (or a status message result) opens the panel. Every result defines ⌘, ⌥ and ⌃ modifiers that do nothing (`valid: false`, with the result's own subtitle; `inert_mods` in `results.sh`), so holding them leaves the result unchanged. Without them Alfred applies its own modifiers, ⌥ "Search in Finder" and ⌃ "Search with default fallback", which are meaningless here. The `strictmods` flag in the JSON doesn't stop those, here or inside a Script Filter that takes an argument. ⇧ is left alone for Quick Look. Alfred only runs a Script Filter once its whole keyword is typed (a partial match shows the fixed title and subtext), which is why there's a short keyword as well.

Fetching artwork for a new track makes the first result slower to appear, as it does for the panel's first pulse.

### Preferences

The workflow's User Configuration (defined in `info.plist`; values the user saves go to the gitignored `prefs.plist`) has:

| Variable         | Type          | Default                          | Used by                                                                           |
| ---------------- | ------------- | -------------------------------- | --------------------------------------------------------------------------------- |
| `keyword`        | text          | `nowplaying`                     | the Script Filter's keyword field; see [Alfred result](#alfred-result)            |
| `keyword_short`  | text          | `np`                             | its second keyword, in the same field                                             |
| `window_buttons` | checkbox      | on                               | `window.sh`: title bar with window buttons, or borderless                         |
| `corner_radius`  | slider, 0–32  | `16`                             | `window.sh`: the borderless window's `cornerradius`                               |
| `transparency`   | slider, 0–100 | `45`                             | `window.sh`: the panel's tint                                                     |
| `default_app`    | file picker   | `/System/Applications/Music.app` | the app shown and opened when nothing is playing; see [Default app](#default-app) |

`window_buttons`, `corner_radius` and `transparency` are shared with World Clock, so their wording and settings are in the repo's `shared/userconfig/window.json`: change them there and run `bin/wf sync-config`, not in Alfred (see [Shared User Configuration](../../README.md#shared-user-configuration)). The defaults in `window.sh` match the shared ones. Alfred's sliders only give whole numbers, which is all `window.sh` accepts.

Alfred passes them to the workflow's scripts as environment variables. The Alfred UI itself sees none of them (it would need each listed in `ui.json`'s `variablesconfig`), and doesn't need to: `window.sh` builds them into the window before the UI opens (see [Window](#window)), and saves `default_app` and `window_buttons` to the cache for the panel's scripts.

The file picker's `filtermode` is 0. Other workflows use 1 for folders only; 0 is presumably files only, which still allows apps, since an app bundle counts as a file in an open panel. The value is the app's full path. The picker has no setting for its starting folder.

## The vendored adapter

Recent macOS versions only let entitled processes use the private MediaRemote framework, which holds now-playing information. [ungive/mediaremote-adapter](https://github.com/ungive/mediaremote-adapter) works around this by loading its own framework into the system's `/usr/bin/perl`; its `test` command checks that this still works on the current macOS. It's vendored into `nowplaying.alfredui/vendor/` so the workflow has no runtime dependencies:

- `mediaremote-adapter.pl`: the entry point, run as `/usr/bin/perl mediaremote-adapter.pl <absolute path to framework> <command>`. The framework path must be absolute, which is why `lib.sh` resolves the bundle root.
- `MediaRemoteAdapter.framework`: the compiled framework (keep its internal symlinks intact; `wf build` does).
- `MediaRemoteAdapterTestClient`: used only by `vendor.sh`'s post-build test. It and the `vendor*.sh` build scripts are listed in `.wfignore`, so they aren't in builds.
- `LICENSE` and `VERSION` (the upstream commit that was built). The vendored build is release `v0.7.7` (commit `e3ff502`).

`vendor.sh` rebuilds it: it clones the adapter (default `master`, or pass a tag/branch, e.g. `./vendor.sh v0.5.0`), builds it with cmake, replaces the adapter's files in `vendor/` (leaving `vendor/jq/`, which `vendor-jq.sh` builds), and runs the adapter's `test` command. It needs Xcode command line tools, cmake and git, at build time only. Prefer passing a tag so rebuilds are reproducible; `vendor/VERSION` records what was built.

The build targets macOS 12.0, Alfred 6's minimum (override with `MIN_MACOS=…`). Without an explicit target cmake uses the build machine's macOS version, and the framework then refuses to load on any older macOS. `vendor.sh` checks the built framework's minimum version (`otool -l`, the `minos` field) and stops before touching `vendor/` if it doesn't match. Compiler availability warnings in the build output point at APIs newer than the target. The `test` command only proves the adapter works on the Mac that built it; test on an older macOS (e.g. in a VM) before relying on the target.

### Signing and notarising

The framework and jq are compiled binaries, so each must be signed with a Developer ID certificate and notarised. A browser marks a downloaded `.alfredworkflow` as quarantined, Alfred can carry that flag onto the imported files, and Gatekeeper then refuses to load a framework that isn't notarised: `dl_load_file` fails ("Failed to load framework"), after a security dialog that blocks the adapter until it's dismissed. The Gallery also requires it. A local build only gets an ad-hoc signature, which works on the Mac that built it because nothing there is quarantined.

`vendor.sh` and `vendor-jq.sh` sign the framework and jq (`codesign` with the hardened runtime and a secure timestamp), notarise them with `notarytool`, and check that `spctl` reports `source=Notarized Developer ID`, all before touching `vendor/`, so a failure leaves the existing build in place. The shared steps are in `vendor-common.sh`, which both scripts source. Neither a framework nor a bare binary can have its notarisation ticket stapled, so Gatekeeper looks it up online. The test client isn't shipped and keeps its ad-hoc signature.

One-time setup, with a paid Apple Developer Program membership:

1. Create a Developer ID Application certificate: Xcode → Settings → Accounts → (team) → Manage Certificates → + → Developer ID Application. `security find-identity -v -p codesigning` should then list it.
2. Store notarisation credentials in the keychain as the profile the vendor scripts use: `xcrun notarytool store-credentials alfred-workflows --apple-id <Apple ID> --team-id <team ID>`, entering an app-specific password from account.apple.com when asked.

The vendor scripts find the certificate themselves when the keychain has exactly one Developer ID Application identity; otherwise set `SIGN_IDENTITY` to its full name. `NOTARY_PROFILE` overrides the profile name. They check both before building. `SIGN=0 ./vendor.sh …` (or `SIGN=0 ./vendor-jq.sh`) skips signing for a local test build, and warns that the result mustn't be released.

To check a signed framework by hand: `codesign -dv --verbose=4 vendor/MediaRemoteAdapter.framework` shows `Authority=Developer ID Application: …` and a `TeamIdentifier`, and `spctl -a -vv -t open --context context:primary-signature vendor/MediaRemoteAdapter.framework/Versions/A/MediaRemoteAdapter` shows `accepted` and `source=Notarized Developer ID`; the same `spctl` command on `vendor/jq/bin/jq` checks jq. For an end-to-end check, download a release with a browser and import it on another Mac (or another user account). `wf build` and `wf release` run the same `spctl` check on every shipped binary and refuse to build if one isn't notarised; `wf build --allow-unsigned now-playing` makes a local test build.

Other runtime requirements: `/usr/bin/perl` and `osascript`, which ship with macOS, and jq, which is vendored too; see [The vendored jq](#the-vendored-jq).

Run `/usr/bin/perl vendor/mediaremote-adapter.pl` with no arguments for the adapter's full usage. Besides `get` and `send` it has `stream`, which emits changes as they happen and could replace the one-second polling.

## The vendored jq

The scripts reshape JSON with `jq` nearly everywhere. `/usr/bin/jq` only ships from macOS 15, and Alfred 6 supports macOS 12, so jq is vendored into `nowplaying.alfredui/vendor/jq/`: `bin/jq` (a universal arm64 and x86_64 binary), `COPYING` (jq's licence, which also covers code jq includes, such as decNumber), `COPYING.oniguruma` (the regex library's licence) and `VERSION`. The vendored build is jq 1.8.2.

`lib.sh` puts `vendor/jq/bin` first on `PATH`, so the vendored jq is used on every macOS, not only where `/usr/bin/jq` is missing. Every Mac then runs the jq the workflow is tested with, and a macOS update can't change the workflow's behaviour by changing `/usr/bin/jq` (Apple ships its own patched build, `jq-1.7.1-apple`). The costs are a bigger download (about 0.7 MB of the roughly 1 MB build), and about 0.5 ms more per run than `/usr/bin/jq` (3.5 ms against 3.0 ms on an Apple silicon Mac), so a millisecond or two per pulse.

`vendor-jq.sh` rebuilds it. It downloads jqlang's source tarball for the version pinned at the top of the script and checks it against the pinned SHA-256. It builds jq once per architecture with `--with-oniguruma=builtin` (regex support from the copy in the tarball, as Apple builds `/usr/bin/jq`) and static libraries, so the binary links only `libSystem`, then joins the two builds with `lipo` and strips the result. It checks the architectures, the minimum macOS, the version and the output of the builtins the scripts use (plus `test()`, for regex support), running the Intel slice under Rosetta when it's installed. Then it signs and notarises the binary (see [Signing and notarising](#signing-and-notarising)) and replaces `vendor/jq/`. It needs Xcode command line tools, at build time only, and takes about half a minute plus notarisation. To update jq, change the version and the hash at the top of the script; the hash is in the release's `sha256sum.txt`.

jq is built from source because no ready-made binary runs on macOS 12: jqlang's macOS release binaries target macOS 13.0 (1.7.1) or 14.0 (1.8.2), and Apple's `/usr/bin/jq` targets the macOS it ships with. Like the framework, it targets macOS 12.0 (`MIN_MACOS`); test on an older macOS (e.g. in a VM) before relying on the target.

The vendored jq doesn't follow `/usr/bin/jq`, so it only needs rebuilding for a jq security fix worth taking or a newer jq feature the scripts need. The scripts can use anything in the vendored version, on every macOS.

## To-do

- [x] Overall icon
- [ ] Volume controls: perhaps a slider showing the current level (`output volume of (get volume settings)` via `osascript`).
- [ ] Notifications on track change, with a preference to turn them on.
- [ ] Always-on-top option, with a toggle button. Blocked: Alfred UI has no window level setting; see [Alfred requests](../../Alfred%20requests.md#alfred-ui-always-on-top-windows).
- [ ] Show "Now Playing" rather than "Alfred UI" as the app name in ⌘-Tab and the Dock. Blocked: only Alfred's helper can rename itself; see [Alfred requests](../../Alfred%20requests.md#alfred-ui-an-app-name-for-the-uis-process).
- [x] When "Nothing playing", there should be a default app to open
- [ ] A pointing-hand cursor over the default app's icon and the top row's app. Blocked: Alfred UI has no cursor setting, and no hover event to change one; see [Alfred requests](../../Alfred%20requests.md#alfred-ui-a-pointer-cursor-for-clickable-components).
- [ ] Scrolling for long titles?
- [ ] Actions from the Result -- back/forward/play/pause, etc
- [ ] Keyboard for back/forward (arrows?)
- [x] When there's no thumbnail, show the app icon rather than generic music note
- [ ] If 15s jump buttons aren't supported in current playback, hide them (if this is possible)

## Testing

Run the scripts directly with something playing (`control.sh` really controls playback):

```zsh
cd nowplaying.alfredui
./scripts/poll.sh | jq
./scripts/results.sh | jq
./scripts/control.sh playpause | jq
window_buttons=0 corner_radius=24 transparency=30 default_app=/System/Applications/Music.app ./scripts/window.sh
./scripts/layout.sh landscape | jq 'del(.replace)'   # also saves the layout
```

Alfred doesn't notice `info.plist` edits made through the symlinked folder; reload the workflow with `osascript -e 'tell application id "com.runningwithcrayons.Alfred" to reload workflow "net.smithnz.carl.nowplaying"'`.

Set `ADAPTER=/path/to/mock` to replace the adapter with a script of your own, e.g. to test the error and "Nothing playing" states. Outside Alfred, artwork, `adapter-stderr` and `window.json` go to `~/Library/Caches/net.smithnz.carl.nowplaying`, and the saved layout to `~/Library/Application Support/net.smithnz.carl.nowplaying`.

The `.alfredui` bundle lives inside the workflow folder; Alfred doesn't need a copy at the top level of its workflows directory.
