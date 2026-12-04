# Note windows

How a note's window is opened, built and kept: its two forms, the generated bundles, window state, sticking, saving and window positions. Part of Scratch'n'Stick's [developer notes](../../DEVELOPMENT.md). What's in the window is in [Window layout and controls](window-ui.md) and [Preview](view-mode.md).

## Quick views and sticky notes

Every note window is an Alfred UI, in one of two forms:

- **Quick view**: ↩ on a note opens it inside Alfred's window ("Open within Alfred"), over the results from one frame to the next, and ⎋ goes back to them (see [Going back to the results](#going-back-to-the-results)). It runs in Alfred's process, has no ⌘-Tab entry, and goes when Alfred closes.
- **Sticky note**: ⌘↩ on a note, or Stick to the desktop (⌘D, or its button) in a quick view, opens it as its own window on the desktop (launched externally), in its own `Alfred UI.app` helper process, with its own saved position.

A note is never open in both: ↩ on a sticky note brings its window to the front.

**A note remembers that it's sticky.** Its sidecar's `sticky` is true from when it opens sticky until it's unstuck, so a closed sticky note (close button, Close all, a restart) is still listed as sticky (📌💤 in the results, 💤 in the sticky notes list), and ↩ sticks it again. A sticky window's `launched` sets it once the note is saved, and its `quit` sets it again, for a note first saved after its window opened. Only Unstick clears it: ⌘↩ on a closed sticky note in either list (`unstickNote`), or Close and Unstick in the actions menu, which marks the state `unstick` so `quit` removes `sticky` and the state instead of keeping it for reopening. Being in the sidecar, it travels with the notes folder: a note open on one Mac is a closed sticky note on another.

No key opens a closed sticky note in a quick view: a seamless one from ⌘↩ needs ⌘ connected straight to the quick view's Alfred UI object as well as to the stick route, which keeps Alfred's window open after the other ⌘ actions (see [Alfred UI](alfred-ui.md#script-filters-and-alfreds-flow)).

### Why two forms

Each externally launched Alfred UI is a helper process with exactly one window, and nothing can give it a second window or keep it out of ⌘-Tab and the Dock (only the process itself could, and it's Alfred's signed app). So every sticky note is its own ⌘-Tab and Dock entry, "Alfred UI", at about 50 MB. The alternatives were many notes in one window (no sticky notes), a native Swift app (much more code, signed and notarised), or asking Alfred. The workflow accepts the cost only for notes deliberately stuck to the desktop; a native app is in reserve, and the requests for several windows per process and for keeping a UI out of ⌘-Tab are in [Alfred requests](../../../../Alfred%20requests.md#alfred-ui-several-windows-in-one-ui-process). Sticky windows are titled with the note's title for window switchers, and their app icon is the workflow's (`ui/appicon.png`; see [Colours and icons](colours-and-icons.md#the-images)). They don't float above other apps' windows, as Alfred UI can't (also filed), so the user guide doesn't promise it.

## The routes

The Alfred objects (see also [Results and new notes](results.md)):

- **↩ in the results list or a new-note keyword** goes straight to the quick view's Alfred UI object, whose path is `{query}`, the result's quick bundle. Nothing may sit between them (see [Seamless quick views](#seamless-quick-views)).
- **↩ on a sticky note**, open or closed, has no arg and sets `stick` = `1` and `stick_note` = its ID. The Script Filter's ↩ also connects to the lists' Conditional, which sends it to the stick route; the Alfred UI object shows nothing for the empty path.
- **The lists' Conditional** takes both lists' ↩ and ⌘↩ and routes by variable: `stick` = `1` to the stick route, any `sticky_action` to `stickies.js "$sticky_action" "$1"`, and `show_old_notes` = `1` to `show-old-notes.js`. It has no else, so ↩ on a note that isn't sticky stops there. ⌘↩ on such a note sets `stick`, with the note's ID as arg, and on New note sets `stick` and `new`, with its text as arg. Both lists' ⌘ reach it through a Junction that does nothing but make every connection show on the canvas (see [Alfred UI](alfred-ui.md#script-filters-and-alfreds-flow)).
- **The stick route**: the Run Script `exec ./scripts/open.js stick "$1"` (inline, as an external script can't take a fixed first argument), a Conditional on `open_window` = `1`, then the sticky Alfred UI object (Launch Externally). `open.js` sets `open_window` only when it wrote a bundle to open; for a note with a live sticky window it activates that instead. It's reached by ↩ on a sticky note, ↩ in the sticky notes list, ⌘↩ in the results list and new-note keyword, the new sticky note keyword, the New sticky note Universal Action and the new-note hotkey.
- **The quick view's Alfred UI object** connects on to the stick route, so a quick view that finishes with `stick_note` set (Stick) carries on there once closed, with no AppleEvent to deadlock Alfred or need permission. A quick view's Close sets `close_view`, so `open.js` opens nothing.

On a sticky note, ⌘↩ in either list sets `sticky_action` to `close` (open) or `unstick` (closed).

`open.js` checks for a change of notes folder and the palette, guards against a second window, writes the sticky bundle, saves a new note's starting text, and starts the window placement (below). `open.js quick` writes a quick bundle as `list.js` does, for the New scratch note Universal Action and the tests.

## Bundles

Each note opens from a bundle generated for it: `$alfred_workflow_cache/quick/<id>.alfredui` for its quick view, written by `list.js` or `new.js` when out of date, and `$alfred_workflow_cache/windows/<id>.alfredui` for its sticky window, rewritten by `open.js` on every Stick and kept after the window closes so its path, and so its saved position, stays the same. Separate folders keep `list.js` from rewriting an open sticky window's bundle.

Both go when the workflow deletes the note, except that a quick view closing on an empty note deletes only its quick bundle (`removeNoteBundle(id, "quick")`), as Stick may be opening the sticky one (see [Sticking from a quick view](#sticking-from-a-quick-view)). A sticky bundle left that way, or by a note deleted outside the workflow, goes in the daily sweep once its sidecar has gone too (see [Sweeping sidecars](storage.md#sweeping-sidecars)).

They're generated, rather than one shared bundle with the note in variables, because some window settings need real JSON types (the font size is a number) and variables reach a UI only as strings, which Alfred ignores there; a `{file:…}` placeholder can insert typed JSON, but its path can't contain a placeholder. And AppKit saves a window's position per bundle path, so each note needs its own path anyway.

A bundle holds:

- `ui.json`, built by `noteWindowUi` from the templates in `ui/`, with the note's text, title (the window `title`), colour, icon, font size, form and mode, its text, title and ID escaped (see [Placeholders in a note's text](#placeholders-in-a-notes-text)).
- `context.json`, what the window's scripts need and don't get (a UI's scripts get only the `alfred_*` variables, not User Configuration): the notes folder, the palette and colour slot, the icon, the note's font size and the setting's, the button icons' appearance, whether collapsed, and `textHash`, the hash of the text the window was given, for `launched`'s and `tick`'s checks. `updateNoteContext` merges changes in, so parts built later match. A changed setting reaches a window the next time it opens.
- The page, `view.html` and `note.js` (see [Preview](view-mode.md)).

Its actions run `scripts/window.js` by absolute path, with the note ID and form as arguments.

### Templates

The `ui/` files are `ui.json` as Alfred UI reads it, plus directives that `resolveNoteTemplate` resolves and removes, so one set covers both forms, both modes, a collapsed window and macOS 12:

- `"@form"` (`quick`, `sticky`), `"@mode"` (`edit`, `view`) and `"@needs": "icons"` on an array element keep it only in that form, mode, or a window that can show note icons (not macOS 12).
- `"@quick"`, `"@sticky"`, `"@edit"`, `"@view"` and `"@collapsed"` hold properties merged into their object in that form, mode, or a collapsed sticky window.
- A string that's a whole token (`"@text"`, `"@title"`, `"@fontSize"`, `"@buttonIcon:<name>"`, the layout tokens from `NOTE_WINDOW_LAYOUT`, and the rest in `noteWindowTokens`) becomes its typed value (a number, an object), except in `args`, where it's a string. An array element whose value is an array is replaced by its elements, as with `"@colourShortcuts"`, `"@fontSizeShortcuts"` and `"@dropdowns"`.
- `{ "id": "<part>" }` in `window.json` is filled with the template of that name (`NOTE_WINDOW_PARTS`). Scripts replace a part with a fresh copy (`noteWindowPart`), such as the `customise` group after a colour change.
- An action's `"src": "scripts/…"` becomes absolute, as the bundle isn't in the workflow folder.

## Window state

Variable persistence (`persist`) is keyed on a UI's `bundleid`, which all windows share, so each window's state is a file keyed by note ID, `$alfred_workflow_cache/state/<id>.json`: form, PID, mode, whether collapsed, and for a sticky window `launched`, when its helper started. `launched` writes it (the PID is `window.js`'s parent: the helper's when sticky, Alfred's when quick), and the mode switch and collapsing update it. A quick view's `quit` removes it; a sticky window's keeps it a while (see [Reopening after a restart](#reopening-after-a-restart)). `<id>.picker` beside it exists while a drop-down is open (see [Drop-downs](window-ui.md#drop-downs)), and `<id>.disk` holds what a pulse watches (see [Changes made elsewhere](#changes-made-elsewhere)). The state also records a question the window is asking (`conflict`) and a window closing on a note deleted elsewhere (`gone`).

A note has a sticky window only while its state is `sticky`, not closed, and its PID is still an Alfred UI helper started when `launched` says (`stickyNotePid`), so neither another app nor a later helper with the same PID counts; a state without `launched` is checked by PID alone. `noteWindowStates()` reads the folder once and sorts sticky states into open windows and notes to reopen. A window's own actions treat a closed state as none (`windowState` in `window.js`), and a `quit` with no state (its `launched` failed) saves only non-blank text.

Opening a note whose sticky window is live brings that window forward: two queued Sticks once opened two windows for a note, and once none.

`activateWindowProcess(pid)` brings a sticky window to the front and closes Alfred's window. Alfred's window opens without making Alfred active (see [Alfred UI](alfred-ui.md#script-filters-and-alfreds-flow)), so activating a note's window that was already in front left Alfred open. So while Alfred has a window on screen, it activates Alfred, waits until it's active (about 7 ms), then the note; with Alfred's window closed it doesn't, as that could leave a third app in front. Accessibility calls (`AXFrontmost`, `AXRaise`) succeed but leave Alfred open. `activateWindowProcesses(pids)` does several, each once the one before is active.

`closeStickyNoteWindow(id)` force-quits a window's process, so `quit` doesn't write the note back (`trash.js`, before trashing). `quitStickyNoteWindows` asks windows to quit normally, so they save (Close all, a change of notes folder).

## Reopening after a restart

A restart, shutdown or logout quits every sticky window's helper, which runs `quit` just as any close does (the close button, ⌘Q, the Dock's Quit), so the notes close and `quit` can't tell why. (macOS may also relaunch the helpers without their bundles; see [Alfred UI](alfred-ui.md#processes-and-launching).) So a closed sticky window leaves its state behind for a while, and a state that outlives the session is a note to offer back with "Reopen sticky notes" (see [Results](results.md#reopen-sticky-notes)).

**Closing.** A sticky window's `quit` keeps its state, adding `closed` (ms since 1970), and runs the `forget` External Trigger, whose concurrent Run Script is `scripts/forget.sh "<closed> <seconds> <state path>"`, one argument (`keepClosedNoteState`). The timer sleeps `CLOSE_GRACE_SECONDS` (120), then deletes the state if its `closed` is unchanged (a note opened again since has a new state). A session that ends first kills the timer, so the state stays; one held up for longer than the grace (an app asking to save changes) lets it finish, and those notes aren't offered, so raise the constant if that happens.

Alfred runs the timer, not the window, because a helper that has quit counts as running while a process it started is alive, and Alfred then won't launch that bundle again, so the note couldn't be stuck. `quit` waits for Alfred to take the trigger, as macOS refuses an Apple event from a helper that has quit, and sends it only while Alfred is running, so a session ending can't start Alfred again. (Both are in [Alfred UI](alfred-ui.md#processes-and-launching).)

**Finding them.** `noteWindowStates` reads the state folder once. A sticky state that isn't open or `trashed` is a note to reopen if it's closed and no timer is running for that close (`runningForgetTimers`: one `ps`, only when there's a closed state), or it isn't closed and its process has gone (a crash, a force quit, power loss). Quick views' states never count. `reopenNotes` drops notes that no longer exist and removes their states, and `isNoteIdInUse` keeps new notes off IDs with a state, so a new note never inherits one.

**Reopening** (`stickies.js reopen`) runs the `stick` External Trigger once per note, as only an Alfred UI object can open a sticky window, one per run. Each note opens as ⌘↩ opens it: in its mode, collapsed or not, where it was. It waits for each window (up to 10 s) before asking for the next, in Show all's order, so the most recently edited note ends up on top. **Leaving them closed** (`stickies.js forget`) removes their states.

`dev/test-window.sh` runs the timer directly with a 1 s grace; `dev/test-list.sh` writes the states by hand, with timers running.

**If Alfred UI comes to reopen its own windows** when macOS relaunches it (see the [Alfred request](../../../../Alfred%20requests.md#alfred-ui-dont-show-an-error-when-macos-reopens-a-ui-at-login)), restarts won't need this, though it would still catch crashed windows; one that only stops relaunching changes nothing. To take the feature out, start from `quit`'s call to `keepClosedNoteState` (the state is then removed, as a quick view's is) and the `forget` and `stick` External Triggers, and remove what only they reach: `forget.sh`, the reopen half of `noteWindowStates`, Reopen sticky notes in `list.js` and `stickies.js`, the closed check in `windowState`, this section and their tests. Keep `launched` in the state (`stickyNotePid` uses it) and `runWorkflowTrigger`.

## Seamless quick views

Alfred replaces the results with a quick view seamlessly only when the Script Filter connects straight to the Alfred UI object; anything between makes it hide its window and fade the view in after 170–200 ms of nothing (see [Alfred UI](alfred-ui.md#script-filters-and-alfreds-flow)). Filling an empty view from `launched` pops the text in about 100 ms late. So each note's quick bundle, text included, must exist before ↩: `list.js` writes them (`quickWindows`), and each result's arg is its bundle's path.

- **Fingerprints.** A bundle is rebuilt only when its fingerprint changes, a hash of the note's text, mode, colour, icon and own font size, the font size setting, the palette, the button icons' appearance, whether the Mac can show note icons, the notes and workflow folders, and the modification times of `NOTE_WINDOW_SOURCES` (the `ui/` files, `lib.js`, `text-rules.js`, `note-files.js`, `note-tasks.js`). They're kept in `quick/.index.json`, read once per run. So most keystrokes rebuild nothing, an edited note rebuilds its bundle once, and a workflow update or changed setting rebuilds them all once. Images aren't in it: Alfred UI reads them by path when the window opens.
- **Speed.** With 300 notes, a run with nothing to rebuild takes about 0.2 s, mostly reading the notes; rebuilding all about 1.5 s (5 ms a bundle). Variables and the bundle folder are read once per run (per note, the ObjC bridge added 0.1 s). Reading the templates once per run rather than per bundle would save about 0.2 s of a full rebuild.
- **An open note's bundle is left alone.** The list reruns while a quick view is open (see [Results](results.md#the-results-list)), and the view's scripts change its `context.json` as they go, so a note with a window state isn't rebuilt, and keeps its old fingerprint; the first run after the view closes rebuilds it, with the colour, icon, font size and mode the view left.
- **Clean-up.** Each run removes the quick bundles of notes that have gone and of New notes never opened, keeping any with a state.
- **New note.** `list.js` gives it the time as its ID and writes its bundle with the query as text on every run; within one second it's the same ID and bundle, and each rerun offers a new one. An unopened one is kept for `NEW_NOTE_BUNDLE_GRACE_SECONDS` (10, by the time in its ID), as Alfred may still be showing the result of the run before, or opening it, with no state yet.
- **A note changed since the list**: `launched` compares the note with `textHash` and gives the window the note as it is now (an `update` of the editor in Edit, a page reload in Preview), so stale text can't be saved over it.
- **A note stuck since the list**: its quick view opens for about 130 ms, then `launched` finishes as Stick does, with `stick_note`, so Alfred carries on to the stick route. It records no state, and its `quit` sees the sticky window's state and leaves everything alone.

## Going back to the results

The quick view's Alfred UI object has Stacking on (`stackview`), so the view opens over the results it came from and ⎋ takes it away again, leaving the results with their query; a second ⎋ closes Alfred. That needs the same direct connection as the seamless swap (see [Alfred UI](alfred-ui.md#stacking)), so the New scratch note Universal Action's view, which opens through a Run Script, has nothing under it and ⎋ closes Alfred.

- ⎋ fires the view's `quit` as any close does, so the note is saved, or deleted if it's empty.
- Stick, Close and Move to Trash end with `finish`, which closes Alfred's window whether or not the view is stacked.
- Alfred doesn't run the Script Filter again as the view closes, so the results list reruns on a timer to follow what the view changed (see [Results](results.md#the-results-list)). The new-note keywords' results don't, so ↩ on one again after ⎋ opens the note it made.

## Sticking from a quick view

Stick runs `window.js stick`, which saves the editor's text and finishes with `stick_note` (the ID) and `stick_mode` (the view's mode, which the sticky window opens in). It must save first: Alfred runs the stick route without waiting for the view's `quit`, and a new note whose text wasn't yet saved (from a Universal Action, or New note with a query) opened blank, and closing that window deleted it.

The view's `quit` (about 70 ms) and `open.js` (about 155 ms) then run at once, in either order. So `stick` marks the view's state `stick`, and a `quit` that finds the mark leaves the note to the sticky window:

- It doesn't delete an empty note: a blank new note keeps its sidecar, with the colour, icon and font size picked before Stick, which `writeNoteWindow` reads for a note with no file. The sticky window deletes the note if it closes still empty.
- It removes only the quick bundle, never the sticky one `open.js` may just have written: a sticky window whose bundle has gone fails every script with "No window context".
- It removes the state only if it's still the quick view's, as the sticky window's `launched` may have written its own.

A quick view with no state (its `launched` failed) can't be marked, which is why any quick view closing on an empty note leaves the sticky bundle.

## Saving from a window

- `typingstopped` runs `window.js save` with the editor's text (`{value:editor.text}`) shortly after typing stops, and `quit` saves once more. The actions aren't `async`, so an earlier save can't overtake the `quit` one.
- Every save from the editor first checks that the note hasn't changed elsewhere (see [Changes made elsewhere](#changes-made-elsewhere)).
- Both save only while the state says Edit (`isEditorText`): in Preview the hidden editor holds the text it last showed, which ticks may have changed on disk, and a late `typingstopped` after a switch to Preview must not write stale text.
- `quit` fires however a window closes (close button, ⌘W, Esc, sticking, Alfred closing a quick view), but not when its process is killed.
- Switching to Preview saves and reloads the page; ticking a task box edits the file (see [Preview](view-mode.md#ticking-task-boxes)). A note blank when its window closes is deleted with its bundles (see [Storage](storage.md#empty-notes)).

In a quick view these saves run synchronously inside Alfred's process; this felt fine in use.

## Placeholders in a note's text

Alfred UI expands `{var:…}` and `{const:…}` in every string it's given, and `{value:…}` and `{data:…}` in action arguments (see [Alfred UI](alfred-ui.md#placeholders)), so a note containing `{var:x}` would lose it in its window and the next save would write it back without it. So everything put into a window from a note (text, title, ID, and user text such as a palette slot's name) gets an invisible word joiner (U+2060) after the `{` of each of those (`escapeForAlfredUi`), and `window.js` removes it from exactly those places before saving (`unescapeFromAlfredUi`). In notes containing these strings the caret steps over an invisible character, and text copied from the editor includes it. The page isn't affected, as it gets the note from `note.js`.

## Window positions

Each sticky window keeps its own position because AppKit saves a window's frame under its bundle's path (`frameautosave`; see [Alfred UI](alfred-ui.md#window-frames)).

AppKit restores a saved frame only on the active screen, so a note left on one display would reopen on whichever was active. So `open.js` runs `scripts/place-window.sh` with the sticky bundle's path just before the window opens (`startStickyWindowPlacement`), which moves the window back to the screen it was left on once it opens. It's shared with the repo's other workflows: see [Window positions](../../../../shared/docs/window-positions.md) for how it works and what it needs.

## Changes made elsewhere

A note can change while its window is open: Checklister ticks or adds an item, another app edits it, or a sync brings an edit from another Mac. A window mustn't write over a change it hasn't seen, and a sticky window should show it.

**Checking before saving.** Each window's bundle context holds `textHash`, the hash of the text the window last loaded or saved, or null while the note has no file. Every save from the editor (`saveEditorText` in `window.js`) passes it to `store.save` as `base` (see [Storage](storage.md#saving)), which writes only if the file still has that text, and records the new hash after it does. Otherwise the save writes nothing and the window asks what to do. Preview's ticks check the same hash (see [Preview](view-mode.md#ticking-task-boxes)). This holds in every window, with or without Checklister.

**Asking.** A bar along the window's bottom (`ui/conflictbar.json`; its layout is in [The conflict bar](window-ui.md#the-conflict-bar)):

| The note | Says | Buttons |
|---|---|---|
| changed | This note changed on disk. Replace your text with the saved copy, or keep yours? | **Replace it** puts the file's text in the editor; **Keep mine** saves the editor's text over it |
| was deleted | This note was deleted elsewhere. Keep your text as a note, or close it? | **Keep it** writes the note again, under its own ID, so it keeps its sidecar; **Close** closes the window without saving |

- The bar isn't modal: the user can type on, and the buttons only answer to the mouse, so no stray key picks a version. Until it's answered, saves write nothing and show nothing more, the mode switch, collapsing, Stick and Share do nothing, and Move to Trash does nothing on a changed note and just closes the window on a deleted one.
- A window that closes with the bar unanswered, or whose final save finds the change, keeps the change elsewhere and saves the editor's text as a new note, with a notification ("Your unsaved changes to “<title>” were saved as a new note"). Its title is the same, as it's the same text. A deleted note is written again instead.
- A sheet was tried and dropped. It's modal, and appears at the first brief pause in typing (`typingstopped` comes about 0.3 s after the last key), so it swallowed the keys typed after it; and in a quick view it held Alfred's window open, so even the Alfred hotkey couldn't close it. See [Alfred UI](alfred-ui.md#sheets).

**The pulse.** While Checklister is installed (enabled or not: its bundle ID in a workflow in Alfred's preferences, `checklisterInstalled`), a sticky window gets a `pulse` every 5 s (`NOTE_PULSE_SECONDS`), which runs `scripts/pulse.sh`. A window decides as its bundle is written, so installing or removing Checklister reaches each sticky note the next time it opens. For development, the workflow's environment variable `PULSE_ACTIVE` (empty and not exported in `info.plist`) set to `true` or `false` decides instead (`stickyWindowHasPulse`). It's read only then too: a sticky note already open keeps the pulse it opened with (bringing it to the front doesn't rewrite its bundle) until it's closed and opened again, and a window's own scripts can't read it, as they get only the `alfred_*` variables. Without Checklister there's no pulse, so nothing runs in the sticky notes of people who don't use it, and a change shows when the window next saves or opens. Quick views have none: they reload a changed note as they open, and can't be open alongside Checklister's results.

- Why a pulse: nothing outside a window can send it an action; it changes only through the output of its own scripts, on its events or its pulse, and no event fires when it's activated. An External Trigger runs in Alfred, not in the window's helper, so Checklister could only force the window to quit and reopen (taking the focus, flashing, losing unsaved typing) or leave a marker file that the window would still have to check. Checking the note itself costs the same, and also catches other apps and syncs.
- A check that finds nothing takes about 4 ms, starting the process included, so a few windows cost a negligible fraction of a core; macOS answers a repeated look at an unchanged file from memory, not the disk.

- `pulse.sh` compares the note's file with `state/<id>.disk`, `<inode>:<mtime>:<size> <path>` as the window last loaded or saved it (`noteFileSignature`), written when the bundle is written and after each save. It runs `window.js refresh` only when they differ; otherwise it takes a few milliseconds, with zsh builtins and `zsh/stat`. The modification time is in whole seconds, so an edit in place that keeps the size within the same second goes unseen until the next change; SnS's and Checklister's saves replace the file, so its inode changes. A rename isn't a change: the path is only where to look.
- `refresh` compares the file's text with `textHash`. In Preview it reloads the page; in Edit it replaces the editor's text, only once no key or mouse button has been pressed anywhere for 2 s (`NOTE_REFRESH_QUIET_SECONDS`, from `CGEventSourceSecondsSinceLastEventType`), by when typing has been saved. The pulse's script can't read the editor's text (see [Alfred UI](alfred-ui.md#window-lifecycle-and-events)), so it can't tell unsaved typing apart; until the user stops, it tries again at each pulse, and a save meanwhile asks. Text added without a key or a click (dictation) could be replaced if the file changes in the moment before it's saved. A collapsed window's title is replaced too. The cursor goes to the end of the text: Alfred UI can't read or set it.
- A note deleted elsewhere closes its window, marked `gone` so that `quit` doesn't write it back.
- `pulse.sh` and `refresh` do nothing while the window is asking.

⌥↩ in the results closes a sticky note's window before trashing it.
