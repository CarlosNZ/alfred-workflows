# Alfred UI and Alfred behaviour

What Alfred and Alfred UI do that the workflow depends on, mostly undocumented, found by testing (macOS 27.2, Alfred 6) and by reading Alfred's framework, whose class names (`AUIView`, `AUIWebKitView`, `AUIMenu`…) are where undocumented keys can be found. Check these after Alfred updates. Part of Scratch'n'Stick's [developer notes](../../DEVELOPMENT.md).

## Processes and launching

- **Each externally launched UI is its own process** of `Alfred UI.app` (in `Alfred 6.app/Contents/Alfred UI/`), started with `open -n` and the bundle path as its argument, with exactly one window. Two launches of one bundle give two independent windows. The stream's argument is a further launch argument.
- **"Open within Alfred" runs in Alfred's own process**: the UI shows in Alfred's window, no helper starts, and its scripts run synchronously as Alfred's children. It only works while Alfred's window is showing: opened while Alfred is hidden, it closes at once (firing `quit`).
- **A script in a quick view must never wait on Alfred.** One that calls Alfred over AppleScript (`run trigger`) and waits deadlocks Alfred until the AppleEvent times out (2 minutes), with no way to quit Alfred normally. Send it in the background and return; killing the stuck `osascript` releases Alfred.
- **An Apple event from a process that has quit is refused**: macOS checks events against the app responsible for the sending process, so a sticky window's background `run trigger` reaching Alfred after its helper quit got -1743 ("Not authorised to send Apple events to Alfred 6"). Wait for the call before closing.
- **The Alfred UI object's path takes placeholders** (`{query}`, `{var:…}`), resolved per run.
- **Variables**: a UI's scripts get the `alfred_*` variables, and the workflow's only if declared in `ui.json`'s `variablesconfig` (`{ "note": { "src": "variable", "scriptenv": true } }`, read by the helper from `__alfredui_variables`). They don't get User Configuration. Variable persistence (`persist`) is keyed on the UI's `bundleid`, so all windows of one UI share it.
- **A window's PID**: its scripts' parent PID is the helper's (Alfred's in a quick view).
- **A new window takes keyboard focus**, as the helper activates on launch, so keystrokes meant for another app land in a window as it opens.
- **Launching the helper directly** (`open -n … --args <bundle>`, even with Alfred's `__alfredui_*` variables) doesn't reliably show a window; go through an Alfred UI object (a temporary External Trigger works for tests).
- **Accessibility**: scripts Alfred runs, and background processes they start, have Alfred's Accessibility permission. A window's own scripts are run by Alfred UI, which doesn't (`AXIsProcessTrusted` false, -25204).
- **A helper that has quit counts as running while a process it started is alive.** LaunchServices keeps it listed ("exited-with-subordinates" in `lsappinfo list`), even if the process called `setsid`, and the Alfred UI object won't launch that bundle again until it has launched a different one. So anything long-running that a window's scripts need must be started by Alfred (an External Trigger).
- **macOS relaunches sticky windows' helpers at login without their bundles.** With "Reopen windows when logging back in" on, a restart or logout records each `Alfred UI` process but not its arguments, so it comes back with no bundle and shows an Alfred UI error. Only the helper could opt out (`disableRelaunchOnLogin`); filed in [Alfred requests](../../../../Alfred%20requests.md#alfred-ui-dont-show-an-error-when-macos-reopens-a-ui-at-login).
- **The process's name** is "Alfred UI", from the helper's bundle, and can't be changed (`_LSSetApplicationInformationItem` reports success and does nothing). `ui.json`'s `iconpath` sets its app icon once, as it finishes launching (`setupIcon`); see Now Playing's developer notes.

## Window lifecycle and events

- `root` goes inside `window` in `ui.json`; at the top level the helper creates a window and never shows it.
- The root view's `events` take `launched` and `quit`; a top-level `events` key doesn't fire.
- **`quit` fires however a window closes**, with nothing to tell the ways apart: its close button, ⌘W, an Esc shortcut followed by `finish`, a `finish`, `NSRunningApplication`'s `terminate` (the process exits about 100 ms later, after the `quit` script's writes), ⌘Q and Quit from the helper's menu or Dock (as `terminate`), and for a quick view Alfred's window closing for any reason. `{value:<id>.text}` still holds the final text. It doesn't fire when the process is killed.
- **`typingstopped`** on a `textarea` fires about 0.3 s after the last key, so at any brief pause, with the whole text, newlines included, in `{value:editor.text}`. It still fires for a `textarea` just removed from the window, with empty text. Its `changed` event fires for every keystroke.
- **The `pulse`** (a top-level key of `ui.json`: `src`, `args`, `interval`, `intervalmode`) runs its script on a timer, and prints actions as any script does. Its `args` are passed as written: `{value:…}` isn't expanded there, so a pulse can't read the window's text.
- **A view put in by `replace` doesn't run its `launched` or `preload` events**; only a sheet runs a new view's events (`preload`).
- **Esc in a quick view** is handled by Alfred, which closes, or goes back to the results under a stacked view (see [Stacking](#stacking)); a `⎋` shortcut doesn't run there, but `quit` does.
- A quick view's `finish` carries on down the Alfred UI object's output connection, with the variables it set.

## Windows

- **Window keys** (`AlfredUIWindow`): `borderless`, `cornerradius` (borderless only), `closeable`, `minimizable` / `minimisable`, `resizeable`, `fullscreenable`, `movablebybackground`, `frameautosave`, `minsize`, and the title bar's. None hides a single traffic light.
- **Height**: a window comes out 32 pt shorter than asked, borderless or not.
- **The corner radius** is set when the window opens, on its content view (`AlfredUIWindowMagicContentView`, an `NSVisualEffectView`), and can't change while it's open. It isn't limited to half the window's height: a larger radius makes the short ends pointed.
- **The title** is set when the window opens and can't change while it's open (neither an `update` of the window nor a `window` action with a `title` changes it). ⌘-Tab, the Dock and window switchers read it even when it's hidden.
- **`minsize`** is read only when the window opens. It limits resizing by hand, and AppKit also puts a window that's shorter (or narrower) than it back up to it when the displays change: on waking from sleep, or a display connected or disconnected.
- **The `window` action** can only `resize` (`resizeWindow:`, the content size), even below `minsize`; with only a `height` it keeps the width, and it keeps the top edge in place. `minimise`, `zoom` and `deminiaturise`, as `window` actions or through `functions`, do nothing on a borderless window, and ⌘M beeps.
- **Dragging**: with `movablebybackground` on, an `AUIView` drags its window (`mouseDownCanMoveWindow`, `performWindowDragWithEvent:`), even with `mousedown` and `doubleclicked` events, unless its JSON sets `vetomovablebybackground`. In Alfred's own window it does unless the window's `movablebybackground` is false. A web view refuses, and so does the area under it, even through views laid over it. Labels don't stop a drag. Posted mouse events can't test dragging.

### Window frames

- With `frameautosave: true`, AppKit saves the frame as `NSWindow Frame <bundle file name>-<SHA-1 of the bundle's path>` in the `com.runningwithcrayons.Alfred-UI` defaults. The path is standardised (`/private/tmp/…` as `/tmp/…`), symlinks unresolved; the window's `id` and `title` don't affect it, and a string `frameautosave` isn't used as a name. So windows of one bundle path share a position, and a per-note path (a folder or a symlink) gives each its own.
- The value is the window's x, y, width and height, then those of the visible frame of its screen, in AppKit's coordinates (`4504 -868 360 279 3440 -944 1440 2530`).
- `AlfredUIWindow` calls `setFrameUsingName:` (falling back to `center`), then `setFrameAutosaveName:`, and moves a window onto the main screen only if it's larger than the screen. It chooses no screen itself.
- **AppKit restores a frame only on the active screen.** A frame saved on another screen comes up at the same relative place on the active screen (scaled by the space each screen leaves beside the window), and that is then saved. A faked frame is pulled back onto a visible screen. With no saved frame, new windows go to varying uncentred positions.
- Accessibility (`AXPosition`) can move a window to another screen, given the permission.

## Layout and components

- A view's `padding` is a single number; per-side spacing is `insets` in a child's `constraints`.
- A vertical `inline` root centres its contents rather than filling the window. A `border` root fills it, but a `top` region collapses without an explicit `size: { height }`.
- A `stack` layers its components, the last on top; elsewhere, a hidden component still takes up space.
- An empty view stretched horizontally with a `size` of only a `height` fills the whole window; placed at the top (`position: top`) with an empty fixed-size view inside, it takes that view's height.
- Every component takes `opacity` (0–1, `AUIFactory`). An opacity set before a web view first draws is lost (though 0 still hides it until then); an `update` after it has drawn holds.
- A view's `border` is `{ "width", "colour" }` (`AUIView`). A `background` as `rgba(…)` didn't show in one test; a hex colour with `opacity` did.
- A view's `appearance` applies to everything inside it, menus included; only the title bar follows the window's.
- Only macOS's named colours follow the appearance; hex, `rgb()`, `hsv()` and `ui.json`'s `colours` constants are fixed. Inside Alfred's window a named colour such as `secondaryLabelColor` can resolve to different appearances for different labels, so set colours explicitly there.
- **Labels**: an `update` of a label's text doesn't re-measure it, so text that changes length needs a `replace`. `linebreak: "truncatetail"` cuts a long label with "…".
- **A `textarea`'s `constraints`** can be changed by an `update` (with `stretch` given again), which moves its insets while it keeps its text. Its `caretstart` and `caretend` keys exist, but an `update` setting them didn't move the cursor, and `{value:editor.caretstart}` isn't expanded. An `update` of its `text` puts the cursor at the end.
- **Bordered buttons** with `text` are ordinary push buttons; none is a default button, so Return in the window doesn't press one.
- An `update` ignores ids the window doesn't have and applies the rest.
- An empty view laid over content gets mouse events (`mousedown`, `doubleclicked`) and lets scrolling through, but blocks selecting text and clicking links under it. `doubleclicked` fires only when the view also handles `mousedown` (an empty `json` action).
- There's no popover component, no shadow (`blur` is the window's, `effect: glass` a button's), and no event for a click outside a view. An untested `grid` layout exists (`AUIGridLayout`).

## Shortcuts and keys

- `shortcuts` work on any view, not only the root; on an inner view they run only while the focus is inside it. Root shortcuts run on the first press whether or not a web view has focus.
- A shortcut's action can be an array of actions.
- `"⌘↩"` matches ⌘ with Return (key code 36), not the keypad's Enter. In a quick view Alfred doesn't act on ⌘↩ or ⌘1–⌘9 itself, and doesn't follow the UI object's connection on ⌘↩.
- `⌘=`, `⇧⌘=`, `⌘-` and `⌘0` each fire; a key fires only one shortcut; `⌘+` doesn't fire for ⇧⌘= on a US layout.
- The space key is `␣` (U+2423); see Now Playing's developer notes.
- For tests: System Events' `keystroke return` doesn't trigger a ↩ shortcut, but a posted Return key event does; ⌘↩ from System Events does.

## Menus

`popupmenu` and `menu` are undocumented (`AUIMenu`, `AUIActionJSONProcessorPopupMenu`):

- `{"popupmenu": {"src": "<component id>", "menu": [items]}}` is an action (a script can print it) that pops up a menu at that component's top left, with the first item under the pointer.
- An item is `{"text", "state", "action", "submenu"}`, or `{"type": "separator"}`. `"state": "on"` shows ✓ and `"mixed"` –. An item without an `action` is greyed out. Items take no image or key equivalent; a `●` in the text takes the text colour.
- An item's `action` is any action (a `script`, `json`, or an array); nothing says which item was chosen, so each carries its own.
- Every component's `menu` key is its right-click menu (`setMenu:`); a child without one shows its parent's. A `textarea` or `markdownarea` keeps its standard text menu.
- A menu takes the appearance of the view it opens from. In a quick view it doesn't close Alfred; Esc closes only the menu.

## Sheets

`AUIActionJSONProcessorSheet` (undocumented) shows a view as a native sheet over the window, in a sticky window and over a quick view in Alfred's window alike:

- `{"sheet": {"id": "<name>", "root": {…a view…}, "closeonescape": false}}` opens it, sized to fit the view; `{"sheet": {"close": "<name>"}}` closes it (`{"close": true}` and `"close"` don't). Its view's `preload` events run as it opens, and its buttons' actions can update the window under it and read the window's values (`{value:editor.text}`).
- It takes the system's appearance, not the window's. Return and Esc do nothing; `closeonescape` (`AUIActionJSONProcessorSheetWindow`) is meant to let Esc close it, untested.
- It's modal: keys typed while it's open are lost. Over a quick view it holds Alfred's window open, so Esc, a click elsewhere and the Alfred hotkey don't close it, and nothing else in Alfred can be used until a button in it is clicked. Don't use one in a quick view.
- An event can have a `confirm` (`AUIEventConfirmation`: `messagetext`, `informativetext`, `confirmbuttontext`, `cancelbuttontext`, `iconpath`) that asks before its action runs; untested.

## Images

- A button's or `imageview`'s `image` (`AUIImage`) reads only `type`, `src` and `size`. `{"type": "file", "src": "<path>", "size": {…}}` shows a file at that size; without `size` it's drawn at its pixel size, so every file image needs one. A relative `src` is from the bundle's folder. A symbol's size follows the button's `font`, not `size`.
- A file image can't be tinted: it's loaded with `initWithContentsOfFile:` and never made a template, so `template` and `contenttintcolour` do nothing, nor does naming a file `…Template`.
- A bordered button draws its bezel behind a file image, which can mark a choice, but draws a symbol in the label colour, so a bezel can't mark a coloured symbol.
- SVG works as a button's file image and a Script Filter result's icon on macOS 13 and later. macOS 12's NSImage can't read SVG, and an unreadable image makes Alfred UI reject the window ("Invalid Alfred UI: The file you're trying to open does not exist or have valid json"); in a quick view it crashed Alfred. On newer macOS a missing or non-image file shows a blank button, and a missing `iconpath` is ignored.
- An `imageview` gets no `clicked`, so clickable images are buttons.

## Web view

`webkitview` (`AUIWebKitView`):

- Keys: `src`, `openlinksexternally` (a boolean, or a regular expression of links to open in the browser) and `text`. A `src` naming a file in the bundle loads as `file://`; any other `src` without a scheme gets `https://`. `text` loads HTML with `loadHTMLString:baseURL:`, but that page can't load local scripts and sends no `changed`. It ignores `background`. Action functions `back`, `forward` and `reload` exist, untested.
- `{value:<id>.src}` is the current URL. It sends `changed` whenever that changes, fragment alone included (`location.hash`, `history.replaceState`), and as a page starts to load; also `preload` and `launched`.
- An `update` of `src` reloads the page. It must be an absolute `file://` URL: a relative one becomes `https://…` and fails, and the web view goes back to the previous URL and sends `changed` again, so a script answering every `changed` with an `update` loops.
- A page can load scripts and stylesheets by absolute `file://` URL from any folder, symlinks included, but `fetch` and `XMLHttpRequest` fail, even beside it.
- It loads images by absolute `file://` URL (or absolute path) from any folder, `~/Desktop` and `~/Documents` included, with no privacy prompt (seen in a sticky window; a quick view, in Alfred's process, is unchecked).
- With `openlinksexternally` on, a clicked link to a local file (an absolute path) opens the file.
- WebKit keeps a page's scripts: a reload runs the old script until the script's own URL changes. A new web view reads them afresh.
- It's opaque: WebKit paints `#1E1E1E` (dark) or white (light) under the page and never turns it off (`drawsBackground`). A new web view shows only that for 130–200 ms before the page first draws, however little the page does; a hidden web view doesn't draw at all.
- The page takes the appearance Alfred gives its window (`prefers-color-scheme`, `-apple-system-label`).
- Selection, ⌘C, the scroll wheel (overlay scroller) and links (opened in the browser by `openlinksexternally`, the page staying) work. A click in the page gives it the focus.

## markdownarea

Alfred's own Markdown renderer: headings, lists, code blocks, tables, quotes, images, links, bold, italic and inline code; no raw HTML or task boxes (`- [ ]` shows its brackets). Display-only, it takes every click itself, sending no `mousedown`, `clicked` or `doubleclicked`; `selectable: false` and `focusable: false` don't apply; the first ↩ after a click in it only moves the focus. `urischemes` only sets which link schemes are clickable. Four undocumented spacing keys: `linespacing`, `paragraphspacing`, `listspacing` and `lineheightmultiple` (below 1 misplaces bullets); `0`, `6` and `2` for the first three suit notes. Heading sizes and bullet style are fixed.

## Share

`{"share": {"src": "<path>"}}` opens macOS's share menu for one file. `src` must be a path (not a `file://` URL); any other string is taken as a file named after its last path component, which doesn't exist. Other keys are ignored (`text`, `items`, `path`, `file`, `files`, `paths`, `url`). The menu opens at the window's top centre, or under it with no room above. Text can't be shared.

## Placeholders

Alfred UI expands `{var:…}` and `{const:…}` in every string it's given: `ui.json` text, the window title, and text in `update` and `replace` actions. An unknown name becomes empty, a match can span lines, and matching is case-sensitive (`{VAR:x}` is left alone). Action arguments also expand `{value:…}` and `{data:…}`. `{file:…}`, `{fileraw:…}`, `{query}` and `{date}` aren't expanded in component text. Text typed into a window reaches a script through `{value:…}` as typed.

`{file:…}` inserts a file's contents as typed JSON, but its path can't contain a placeholder (see Now Playing's developer notes).

## Script Filters and Alfred's flow

- **Seamless quick views**: only a Script Filter connected straight to an Alfred UI object swaps the results for the view from one frame to the next. Anything between (a Run Script, even one that only echoes, or a Conditional) makes Alfred hide its window on ↩ and fade the view in over about 170 ms.
- **`queuemode` 2** stops the run in progress on each keystroke with SIGTERM to its whole process group, so background children die too, even disowned with `&!`. A JXA script that calls `setsid()` (`ObjC.import("unistd")`) survives. AppleScript's `search` with a new query doesn't stop the previous run, so it can't test this.
- **`rerun`** (0.1 to 5 seconds) keeps running the script at that interval while its results are showing, and while a stacked view is open over them. With `uid`s, the selection stays on the same result from one run to the next, and after going into a stacked view and back.
- **`uid` and learning**: with `uid`s, Alfred's knowledge reorders results; `skipknowledge: true` stops new learning but still sorts by old entries (rows of `knowledge` in `~/Library/Application Support/Alfred/Databases/knowledge.alfdb` with `item` `<Script Filter object uid>.<item uid>`).
- **`mods`** can change a result's subtitle, icon, arg and variables, but not its title.
- **Universal Actions**: every Keyword and Script Filter that takes an argument is offered as an action on text unless "Treat Input as Universal Action" is off (`skipuniversalaction`).
- **A Conditional's else output** is a connection with no `sourceoutputuid`, with `hideelse` off; Alfred keeps it when it saves.
- **A Conditional's match modes** are "is equal to" (`matchmode` 0), "is not equal to" (1) and "matches regex". "Is not equal to" an empty value goes on whenever the variable is set.
- **Two connections between the same two objects** with different modifiers (a Script Filter's ↩ and ⌘ to one Conditional) work, and Alfred keeps both when it saves, but its editor draws them as one line and won't add the second. So the second is added in `info.plist` (another entry in the source's `connections`, with its own `modifiers`), invisibly on the canvas; sending one through a Junction gives each its own line.
- **Object icons** in the editor are read only from `<object UID>.png` in the workflow's folder; symlinks work.
- **Theme**: Script Filters get `alfred_theme_background` (`rgba(r,g,b,a)`) and `alfred_theme`; a theme's `theme.json` is at `$alfred_preferences/themes/$alfred_theme/theme.json`, some with `appearanceMode` in their `alfredtheme` object.
- **Alfred's window opens without making Alfred the active app**: the app in front stays active. Alfred closes when it loses focus to an app being activated, so activating the already active app doesn't close it.
- **An action that also reaches an "Open within Alfred" UI object keeps Alfred's window open.** With a Script Filter's modifier connected both to a Run Script and straight to such an object, with an empty arg (which shows nothing), Alfred ran the script and stayed open with the results unchanged (no rerun). It still closed when an app was activated, as when the script quit the app in front and macOS activated another: ⌘↩ closing a sticky window left Alfred open unless that window was in front. To keep Alfred open on purpose, a connection has "Don't close the Alfred Window on actioning result" (Window Behaviour in its Connection Configuration, `vitoclose`), with which a `rerun` carries on.
- `alfred://runtrigger/<bundle id>/<trigger>/?argument=…` runs an External Trigger (with `availableviaurlhandler`) without an AppleEvent.

### Stacking

An Alfred UI object set to "Open within Alfred" has "Stack Alfred UI view on top of active Alfred window" (`stackview`), which Alfred's settings say "defines the Esc behaviour": Esc goes back to the previous view.

- **With a Script Filter connected straight to the object**, the view opens over the results, as seamlessly as without stacking. Esc closes the view, firing its `quit` with the final text, and the results are there again with the same query; another Esc closes Alfred. Alfred doesn't run the Script Filter again as the view closes (though a `rerun` carries on throughout). Seen with a view whose text area had the focus, in this workflow's Preview, and with World Clock's inline view, in which nothing has the focus.
- **With anything between them** (tried with an Arg and Vars), the view has nothing under it and Esc closes Alfred, as with stacking off.
- **A `finish`** from a stacked view closes Alfred's window and carries on down the object's connection, as from one that isn't stacked.
- Nothing in Alfred's AppleScript dictionary runs a Script Filter again in place: `search` starts a new search, selecting the first result.

### Quick Look

With a `quicklookurl` naming an `.html` file (a path or a `file://` URL), ⇧ shows it in macOS's Quick Look panel, titled with the file name, "Open with" offering the default browser. Rendered Markdown, a background tint, inline SVG, `data:` images, and an image and stylesheet beside the page (relative paths) work; an absolute `file://` image elsewhere doesn't load, and JavaScript is off. `prefers-color-scheme` reports light in light appearance; dark is untested.
