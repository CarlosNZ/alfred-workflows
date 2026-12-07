# Scratch'n'Stick

Developer notes. Quick scratch notes, each a Markdown file, listed in Alfred and opened in a small window: inside Alfred for a quick look or edit, or stuck to the desktop as a sticky note.

This file is the overview: what the workflow does, how its parts fit together, and how to test it. The details are in topic files in [`dev/docs/`](dev/docs/), listed under [Detailed notes](#detailed-notes). The user guide is [README.md](README.md).

## What it does

- **Notes are plain `.md` files** in a notes folder: the workflow's data folder by default, or one the user chooses. Changing the setting doesn't move them: the workflow reads the new folder, takes the notes' hidden sidecars along if it has none, and says where any notes left in its own folder are. Each is named for when it was created and its title (`20261120-153012 Shopping list.md`), and renamed as its title changes; its ID, the timestamp, stays the same. Files added by hand keep their names.
- **The results list** (`scratch`) lists the notes, last edited first, with a title, a preview and when each was edited, and searches their whole text. ↩ opens a note in a **quick view** inside Alfred's window, and ⎋ goes back to the list; ⌘↩ **sticks it to the desktop** as its own window; ⌥↩ trashes it; ⌃↩ reveals it.
- **Notes stay sticky** once closed: a note is sticky from when it's stuck until it's unstuck (Unstick in the lists, or Close and Unstick in its window), so ↩ on a closed sticky note sticks it again. Sticky notes are marked 📌 in the results list, and 📌💤 once their windows are closed.
- **Example notes**, `example-1-…` onwards, are added to the notes folder the first time the workflow runs: a welcome note that's a checklist tour, keyboard shortcuts, Markdown (with an image beside the notes), a phone call's details, a "Back in 5 minutes" sign, and where the notes live. Each shows what it describes. The shortcuts, Markdown and sign start as closed sticky notes, as they're meant to stay on screen (and a link clicked in a quick view closes it).
- **New notes** come from New note in the list, the `newscratch` and `newsticky` keywords (with typed text or the clipboard), the "New scratch note" and "New sticky note" Universal Actions, and an optional hotkey. Text that reads as a heading starts the note as `# <text>`.
- **The sticky notes list** (`sticky`) lists the sticky notes, those on the desktop and then those closed, to bring one to the front or close it, reopen or unstick a closed one, or show or close them all.
- **Reopening after a restart**: sticky notes closed by a restart, shutdown or logout (or a crash) are offered back by "Reopen sticky notes" at the top of both lists.
- **A note's window** has an editor (Edit) and a rendered view (Preview, with task boxes that can be ticked, and images and links to local files by paths relative to the notes folder, from `~/`, or absolute), switched with ↩ (to Edit) and ⌘↩ (to Preview). Its top row sets the note's colour (six slots, customisable), icon (44 Lucide icons) and font size, and its actions menu (⌘K) has Stick, Close, Move to Trash, Share and Copy, and while Checklister is installed and enabled, Mark as Checklist or Not a Checklist. Sticky windows collapse to their top strip with a double-click, and reopen where they were left.
- **Changes made elsewhere** (Checklister, another app, a sync): a window never saves over a change it hasn't seen, but asks in a bar along its bottom whether to keep it or the window's text. While Checklister is installed, sticky notes show such a change within 5 seconds.

## Names

The workflow is **Scratch'n'Stick** (straight apostrophes, as people type them), described as "Scratchpad and sticky notes" so a search for either finds it. Notes stuck to the desktop are **sticky notes** everywhere the user sees them, and the action is **Stick to the desktop** (⌘D; the button's short name is Stick, its accessibility label "Make sticky"). A sticky note's result is marked "📌 …", and a closed one's "📌💤 …", with no words, to leave room for the preview; the action that stops a closed note being sticky is **Unstick**. The rendered mode is **Preview** to the user and View in the code. The quick view is never called anything in the UI.

Keywords: `scratch` (the list), `newscratch` (a new note), `sticky` (the sticky notes list), `newsticky` (a new sticky note). The new-note Script Filter is "New Scratch'n'Stick note", and notifications are titled Scratch'n'Stick.

In code, `sticky` names the form and anything about a sticky note (`"@form": "sticky"`, `stickyNoteIds`) and `stick` the action and its route (`open.js stick`, `window.js stick`, `stick_note`). Names nobody sees follow the bundle ID, `net.smithnz.carl.scratchnstick`: the `.scratchnstick` sidecar folder, the `.scratchnstick-save-…` and `.scratchnstick-move-…` temporary files, and the `scratchnstick_*` variables.

Sticky notes don't float above other windows (Alfred UI can't), so the user guide mustn't promise that.

## How it fits together

### Alfred objects

| Input | Runs | Leads to |
|---|---|---|
| Keyword `{var:keyword}` (Script Filter), optional hotkey | `list.js` | ↩: the quick view's Alfred UI object (Open within Alfred), and the lists' Conditional. ⌘↩: the lists' Conditional. ⌥↩: `trash.js` → Post Notification. ⌃↩: Reveal in Finder. |
| Keyword `{var:keyword_new}` (Script Filter) | `new.js` | ↩: the quick view. ⌘↩: the stick route. |
| Keyword `{var:keyword_new_sticky}` (Script Filter) | `new.js "$1" sticky` | ↩: the stick route. ⌘↩: the quick view. |
| Keyword `{var:keyword_sticky}` (Script Filter), optional hotkey | `list.js "$1" stickies` | ↩ and ⌘↩: the lists' Conditional. ⌥↩ and ⌃↩: as in the results list. |
| Universal Action "New scratch note" | `open.js quick` with `new=1` | The quick view |
| Universal Action "New sticky note" | Arg and Vars (`new` = 1, passing the text through) | The stick route |
| Optional hotkey, new note | The same Arg and Vars | The stick route |
| External Trigger `notify` | | Post Notification (notifications from scripts) |
| External Trigger `stick` | | The stick route (`stickies.js reopen`, one note per run) |
| External Trigger `forget` | `forget.sh` (concurrent) | A closed sticky window's forget timer, started by its `quit` |

**The lists' Conditional** sends a result on by the variable it sets: `stick` to **the stick route** (`open.js stick`, a Conditional on `open_window`, then the sticky Alfred UI object), `sticky_action` to `stickies.js`, and `show_old_notes` to `show-old-notes.js`; ↩ on a note that isn't sticky sets none, so only its quick view opens. The quick view's Alfred UI object connects on to the stick route, for Stick to the desktop. Alfred UI objects open a bundle generated for each note, whose actions run `scripts/window.js` and three zsh scripts by absolute path. See [The routes](dev/docs/windows.md#the-routes).

### Scripts

All JXA unless noted.

| Script | Does |
|---|---|
| `scripts/lib.js` | Shared code, loaded by every script: configuration, the notes folder and a change of it, the note store, sidecars, the palette, icons and images, building and writing window bundles, the page, window state, and sticky windows. Its section comments link to the topic files. |
| `scripts/text-rules.js` | The hand-tuned rules about a note's text, loaded beside `lib.js`: a new note's heading (`newNoteText`), a sticky window's first size (`fittedNoteSize`), and splitting a one-line note into title and preview (`splitTitleLine`), with their tuning as constants at the top. Uses nothing from any other file. A copy of the repo's shared script, as Checklister's titles need `splitTitleLine`: edit it in `shared/scripts/` (see [Shared scripts](../../README.md#shared-scripts)). |
| `scripts/note-files.js` | Notes as files, loaded beside `lib.js`: note IDs and filenames, which file is a note's (`noteFileNameFor`, `noteFilesIn`), and titles and previews (`noteSummary`). A copy of the repo's shared script, used by Checklister too: edit it in `shared/scripts/`. |
| `scripts/note-saving.js` | Saving, loaded beside `lib.js`: writing a file atomically (`writeFileAtomically`), and taking and releasing a file lock (`takeFileLock`, `releaseFileLock`), as the save lock does. A copy of the repo's shared script, as Checklister saves notes too, under the same lock: edit it in `shared/scripts/`. |
| `scripts/note-tasks.js` | Task boxes: markdown-it set up with Preview's options and the task rule (`noteTaskParser`), a task's line (`noteTaskLine`) and ticking it (`toggleNoteTask`). Loaded by `window.js`, and inlined into Preview's page. A copy of the repo's shared script, used by Checklister too: edit it in `shared/scripts/` (see [Shared scripts](../../README.md#shared-scripts)). |
| `scripts/list.js` | The results list's Script Filter; writes each note's quick bundle when out of date, and the theme stylesheet. With `stickies`, the sticky notes list. |
| `scripts/new.js` | The new-note keywords' Script Filter (`sticky` for `newsticky`), writing each result's quick bundle first. |
| `scripts/open.js` | `stick`: sticks a note (writes its sticky bundle, or brings its live window to the front). `quick`: writes a quick bundle, for the New scratch note Universal Action. |
| `scripts/window.js` | A note window's actions: `launched`, `save`, `quit`, `toggle` / `edit` / `view`, `stick`, `colour`, `icon`, `fontsize`, `collapse`, `menu`, `trash`, `share`, `copyrich`, `copytext`, `tick`, `resolve` (the conflict bar's buttons), `refresh` (from the pulse). |
| `scripts/changed.sh` | zsh. The web view's `changed` action: shows the page once drawn, passes task ticks to `window.js tick`. |
| `scripts/picker.sh` | zsh. Opens and closes the icon and colour pickers. |
| `scripts/pulse.sh` | zsh. A sticky window's pulse while Checklister is installed: runs `window.js refresh` when the note's file has changed (see [Changes made elsewhere](dev/docs/windows.md#changes-made-elsewhere)). |
| `scripts/stickies.js` | Both lists' actions on sticky notes: `close [<id>]`, `show`, `unstick <id>`; and Reopen sticky notes': `reopen`, `forget`. |
| `scripts/forget.sh` | zsh. A closed sticky window's forget timer, run by Alfred: deletes its state `CLOSE_GRACE_SECONDS` later, unless a session ending kills it first. |
| `scripts/trash.js` | ⌥↩: closes a note's sticky window and moves the note to the Trash. |
| `scripts/show-old-notes.js` | ↩ on "Your earlier notes are still in the workflow's own folder": shows the default notes folder in Finder. |
| `scripts/place-window.sh`, `scripts/place-window.js` | Move a sticky window that opened on the wrong screen back where it was left. Copies of the repo's shared scripts: edit them in `shared/scripts/` (see [Shared scripts](../../README.md#shared-scripts)). |

`examples/` holds the example notes and their sidecars, laid out as a notes folder, and the files they show (`example-3-icon.svg`). `ui/` holds the templates a window's `ui.json` is built from (`window.json`, `content.json`, `customise.json`, `actions.json`, `menubutton.json`, `windowbuttons.json`, `titlestrip.json`, `collapsedtitle.json`, `keyhints.json`, `conflictbar.json`), Preview's page (`view.html`, `view.js`) and `appicon.png`, sticky windows' app icon. `vendor/markdown-it/` is markdown-it 15.0.3, whose `markdown-it.umd.min.js` is a copy of the repo's shared script. `icons/` holds the images that ship: button icons, drop-down shadows, and New note's icons.

### Where things are kept

| Path | What |
|---|---|
| Notes folder (`$alfred_workflow_data/notes/` by default) | `<id> <title>.md`, one per note (`<id>.md` while it has no title; any name for a file added by hand) |
| `<notes folder>/.scratchnstick/<id>.json` | Each note's metadata sidecar: created, colour, icon, font size, mode, collapsed, sticky, and once the note is gone, when it went (kept 30 days) |
| `$alfred_workflow_data/state.json` | `lastNotesFolder`, the folder the notes were last in, to notice a change of setting, `leftoverNotesShown`, whether the notes left in the default folder have been shown, `lastSidecarSweep`, when sidecars were last swept, and `examplesInstalled`, when the example notes were added |
| `$alfred_workflow_cache/quick/<id>.alfredui` | Each note's quick view bundle, and `quick/.index.json`, their fingerprints |
| `$alfred_workflow_cache/windows/<id>.alfredui` | Each stuck note's sticky window bundle, kept so its saved position stays, until the note and its sidecar are gone |
| `$alfred_workflow_cache/state/<id>.json` | An open window's state: form, PID, mode, collapsed, and a question it's asking; `<id>.picker` while a drop-down is open; `<id>.disk`, the note's file as a sticky window with a pulse last loaded or saved it |
| `$alfred_workflow_cache/icons/` | Badges and dots, made when needed |
| `$alfred_workflow_cache/theme.css` | The quick view's colours from Alfred's theme |
| `$alfred_workflow_cache/locks/` | `save`, the save lock (`flock`) |
| `com.runningwithcrayons.Alfred-UI` defaults | Sticky windows' saved frames, one per bundle path |

A bundle holds `ui.json`, `context.json` (what the window's scripts need from the settings, as Alfred UI scripts don't get User Configuration), and Preview's `view.html` and `note.js`.

### Language

Everything is JavaScript for Automation (JXA), as external script files with an `osascript -l JavaScript` shebang: JSON is native (Script Filter output, Alfred UI actions), string handling is Unicode-safe, Cocoa is there through the ObjC bridge (atomic writes, file dates, the Trash through Finder), and it ships with every macOS that Alfred 6 supports. It costs about 70 ms to start `osascript`. zsh is used only where Alfred waits on every event and start-up time shows (`changed.sh`, `picker.sh`), or that runs every few seconds (`pulse.sh`). zsh with `jq` was rejected for this much text handling (and `/usr/bin/jq` only ships from macOS 15); Swift would need signed, notarised binaries; Python doesn't ship with macOS.

### Loading lib.js

JXA has no `require`, and `Library()` only loads from `~/Library/Script Libraries`, which a workflow can't ship in. So each script ends with this function, and calls `loadLib(argv, "lib.js")`, then `loadLib(argv, "text-rules.js")`, `loadLib(argv, "note-files.js")` and `loadLib(argv, "note-saving.js")`, first thing in `run` (a script that loads only `lib.js` fails when it reaches titles, filenames, new notes or saving):

```js
function loadLib(argv, relativePath) {
  const args = ObjC.deepUnwrap($.NSProcessInfo.processInfo.arguments);
  let script = args[args.length - argv.length - 1];
  if (!script.startsWith("/")) script = `${$.NSFileManager.defaultManager.currentDirectoryPath.js}/${script}`;
  const path = $(script).stringByDeletingLastPathComponent.stringByAppendingPathComponent(relativePath).stringByStandardizingPath.js;
  const source = $.NSString.stringWithContentsOfFileEncodingError(path, $.NSUTF8StringEncoding, null);
  if (source.isNil()) throw new Error(`Can't load ${path}`);
  (0, eval)(source.js);
  return path;
}
```

- It finds `lib.js` from the script's own path (in `osascript`'s arguments, just before `argv`), not the working directory, so it works from Alfred, from an Alfred UI action running a script by absolute path, through a symlinked workflow folder, and from a terminal anywhere.
- The indirect `eval` runs the file in the global scope: its function declarations become globals, while its top-level `const` and `let` stay private to it, so a value a script needs (the palette, say) comes from a function. It mustn't have `"use strict"`, which would keep the functions private too.
- All functions share one namespace, so these files name them for what they do (`noteSummary`, not `summary`), and a script mustn't define a function with the same name.
- `lib.js`, `text-rules.js`, `note-files.js` and `note-saving.js` mustn't use regular expression lookbehind (`(?<=…)`, `(?<!…)`): macOS 12's JavaScriptCore can't parse it, and the whole file fails to load.

### Other workflows

[Checklister](../../wip/checklister/DEVELOPMENT.md) ticks, adds and deletes task items in SnS's notes from Alfred's results, so these parts of SnS are an interface to it. A change to any of them needs a matching change in Checklister, and the copies of Checklister people have installed still expect the old behaviour. Moving one into the repo's shared scripts keeps the two workflows' code the same, but not the installed copies, so it stays on this list.

- The bundle ID, `net.smithnz.carl.scratchnstick`, by which Checklister finds SnS's workflow, data and cache folders, and the `disabled` key Alfred sets in SnS's `info.plist`, by which it knows the `stick` trigger won't run.
- The `notes_folder` setting in `prefs.plist`, which may start with `~` for the home folder, and the default notes folder when it's blank (see [The notes folder](dev/docs/storage.md#the-notes-folder)).
- Note IDs and filenames, including which file is a note's when two share an ID (see [Note IDs and filenames](dev/docs/storage.md#note-ids-and-filenames)).
- Saves that replace the file whole, and the save lock, `locks/save` in the cache folder (see [Saving](dev/docs/storage.md#saving)).
- What counts as a task box: `scripts/note-tasks.js` (see [Ticking task boxes](dev/docs/view-mode.md#ticking-task-boxes)).
- A sidecar's `colour` and `icon` (see [Metadata sidecars](dev/docs/storage.md#metadata-sidecars)), the `colour_1`–`colour_6` and `default_colour` settings with their defaults in `info.plist`, and the badges' and dots' names and folder in the cache (see [What ships and what's made on demand](dev/docs/colours-and-icons.md#what-ships-and-whats-made-on-demand)), from which Checklister shows a list's badge, or its list icon in the note's colour.
- The `stick` External Trigger, whose argument is a note ID (see [The routes](dev/docs/windows.md#the-routes)).
- The `version` in `info.plist`, which Checklister compares with the first SnS version it works with, and `icon.png`, which its row saying SnS needs updating shows.

In turn, SnS relies on these parts of Checklister, which its developer notes list under [Other workflows](../../wip/checklister/DEVELOPMENT.md#other-workflows):

- Its bundle ID, `net.smithnz.carl.checklister` (`CHECKLISTER_BUNDLE_ID`), in a workflow's `info.plist` in Alfred's preferences, with the `disabled` key Alfred sets there. While it's installed, enabled or not, sticky windows get a pulse, which notices Checklister's saves because they replace the file, changing its inode (see [Changes made elsewhere](dev/docs/windows.md#changes-made-elsewhere)).
- While it's installed and enabled, the actions menu offers Mark as Checklist or Not a Checklist (see [The actions menu](dev/docs/window-ui.md#the-actions-menu)). Checklister owns the marks: the menu reads them from `state.json` in its data folder (`checklists`, by note ID, `true` or `false`; a note with no mark is a checklist once it has a task box), and sets one through its `mark` External Trigger, with the argument `on <id>` or `off <id>`.

## Configuration

User Configuration (saved in the gitignored `prefs.plist`):

| Variable | Type | Default | Notes |
|---|---|---|---|
| `keyword` | text | `scratch` | The results list |
| `keyword_new` | text | `newscratch` | New note keyword |
| `keyword_sticky` | text | `sticky` | Sticky notes keyword |
| `keyword_new_sticky` | text | `newsticky` | New sticky note keyword |
| `show_new_note` | checkbox | on | "New note in list". Off hides New note with no query; a query that matches nothing still offers New note: \<query>. |
| `notes_folder` | folder picker | blank: `$alfred_workflow_data/notes/` | Changing it closes sticky notes and doesn't move the notes, as its description says; see [Storage](dev/docs/storage.md#changing-the-notes-folder). |
| `font_size` | slider, 11–20 | `14` | "Default font size", for notes without a size of their own |
| `sticky_corner_radius` | slider, 0–16 | `10` | "Sticky note corners": a sticky window's `cornerradius`, set when it opens. At most half a collapsed window's height (32 pt), as the radius can't change when the window collapses (see [Alfred UI](dev/docs/alfred-ui.md#windows)). Its own option, not the shared `corner_radius`, whose wording is about window buttons this workflow doesn't have. |
| `default_colour` | popup, Colour 1–6 | `1` | |
| `colour_1`–`colour_6` | text | the default palette, e.g. `Yellow #FEF49C #DBC503` | A slot's name and one or two hex colours; see [Colours and icons](dev/docs/colours-and-icons.md#custom-colours) |

Window scripts don't get these, so `list.js`, `new.js` and `open.js` write what a window needs into its bundle's `context.json`; a changed setting reaches a window the next time it opens.

## Detailed notes

- [Storage](dev/docs/storage.md): the notes folder, IDs, sidecars, titles and previews, saving, empty notes, the Trash, sweeping sidecars, the example notes, and changing the notes folder.
- [Results and new notes](dev/docs/results.md): the results list, the sticky notes list, creating notes and text as a heading.
- [Note windows](dev/docs/windows.md): quick views and sticky notes, the routes, generated bundles and templates, window state, reopening after a restart, seamless quick views, saving, escaping Alfred's placeholders, window positions, and changes made elsewhere.
- [Window layout and controls](dev/docs/window-ui.md): the top row, keys, key hints, the conflict bar, drop-downs, collapsing, the actions menu, font sizes, and a sticky window's first size.
- [Preview](dev/docs/view-mode.md): the web view, markdown-it, local links and images, task boxes, and showing the page without a flash.
- [Colours and icons](dev/docs/colours-and-icons.md): the palette and custom colours, note icons, the images and how they're made, macOS 12, and the workflow's own icons.
- [Alfred UI and Alfred behaviour](dev/docs/alfred-ui.md): undocumented behaviour of Alfred and Alfred UI that the workflow relies on.
- [Planned](dev/docs/planned.md): features planned for after the first release, with what's known about each.

Undocumented Alfred behaviour this workflow has hit is collected in the last; requests to Alfred's developer are in the repo's [Alfred requests](../../Alfred%20requests.md).

## Development and testing

### Tests

Run from anywhere; each uses temporary folders from `mktemp`, deleted afterwards, and opens no windows.

| Script | Tests |
|---|---|
| `dev/test-storage.sh` | Everything in [Storage](dev/docs/storage.md) (with `dev/test-storage.js`), loading `lib.js`, titles and previews, and `fittedNoteSize`. The Trash case trashes only a note it made; `SKIP_TRASH=1` skips it. |
| `dev/test-list.sh` | `list.js` and `new.js`: both lists, searching, result icons, the quick bundles and the theme stylesheet, the palette, macOS 12, Reopen sticky notes (from state files written by hand), the example notes' first run, and the new-note keywords (from a private pasteboard, not the clipboard). Sticky windows are given in `scratchnstick_sticky_ids`, as it can't open any. |
| `dev/test-window.sh` | `open.js`, `window.js`, `changed.sh`, `picker.sh`, `pulse.sh` and `forget.sh` (with a 1 s grace): bundles and templates in both forms and modes, every window action, changes made elsewhere (against a scratch Alfred preferences folder, with and without Checklister), macOS 12's windows, a new sticky note's size, saved window frames, and the page's renderer and addresses, run in JXA with the vendored markdown-it. |

Run the three after any change to `lib.js`, the templates or a script, and the repo's `shared/test/note-tasks.sh` too after a change to `note-tasks.js`, which tests the task rule itself. `dev/test-window.sh` checks the drop-downs' sizes, so update it with `NOTE_WINDOW_LAYOUT`.

### Testing in Alfred

The tests can't drive Alfred, open windows, or see what's drawn, so window behaviour and look are checked in Alfred, by hand or by scripts:

- Use a throwaway note (or the samples: `dev/install-samples.js` installs eight, `sample1`–`sample8`, into the notes folder, resetting their text, sidecars and dates) and delete only notes you made and confirmed. Ask before touching the user's own notes.
- For the user guide's screenshots, `dev/docs-examples.js install` swaps the notes for a realistic set from `dev/docs-examples/`, and `uninstall` puts them back.
- To see the example notes as a new user does, close their sticky windows and run `dev/reset-examples.sh` (`-n` lists what it would delete). It deletes the installed examples and everything kept for them, saved window frames included, so the next results list adds them again from `examples/`.
- To run something as Alfred does (with Alfred's permissions, or to open a sticky window from a test bundle), add a temporary External Trigger to the object you need and run it with AppleScript's `run trigger`; remove it afterwards and reload Alfred.
- `CGWindowListCopyWindowInfo` gives windows' bounds without any permission; `lsappinfo front` gives the active app (`NSWorkspace`'s `frontmostApplication` goes stale in a script without a run loop). Screenshots and 60 fps screen recordings show timing and flashes.
- Posted key events reach a window's process, but Alfred reads modifier keys live, so ⌘↩ in Alfred's results has to be pressed by hand; posted drags don't move windows. See [Alfred UI](dev/docs/alfred-ui.md#shortcuts-and-keys).
- `scratchnstick_macos_version` set to `12` in the workflow's variables shows macOS 12's window on a newer Mac (remove it afterwards). The build is also checked on macOS 12 and 13 in virtual machines.
- `dev/sticky-size-test-cases.txt` has sample texts with their expected sticky window sizes.

### Development files

Everything in `dev/` is development only (excluded from builds by `.wfignore`):

| Path | What |
|---|---|
| `dev/docs/` | These notes' topic files |
| `dev/test-*.sh`, `dev/test-storage.js` | The tests |
| `dev/install-samples.js` | Installs the sample notes; outside Alfred it reads `notes_folder` from `prefs.plist` |
| `dev/docs-examples/`, `dev/docs-examples.js` | Notes for the user guide's screenshots, laid out as a notes folder (`docs-<n>-<name>.md`, `<n>` their order in the list, with the images they show in `files/`), and the script that swaps them in: `install` puts everything in the notes folder aside in a subfolder and adds them, newest first, with the images beside them; `uninstall` deletes them and puts the notes back. `install <folder>` installs another set laid out the same, such as Checklister's. Its comment says what it keeps and what it stops for. |
| `dev/palettes/` | Saved palettes, each `{ "<name>": { "tint": "#RRGGBB", "control": "#RRGGBB" }, … }` in slot order (see [Colours and icons](dev/docs/colours-and-icons.md#the-palette)) |
| `dev/reset-examples.sh` | Resets the example notes to a first run: deletes the installed examples, their sidecars, bundles, window states and saved frames, and `examplesInstalled` |
| `dev/make-icons.js` | Draws the button icons and drop-down shadows that ship; `--review <folder>` draws every badge and dot to look at. See [Colours and icons](dev/docs/colours-and-icons.md#devmake-iconsjs). |
| `dev/lucide/` | Lucide's source SVGs (`lucide-static` 1.80.0), its `LICENSE` and `VERSION` |
| `dev/icons/` | The workflow's own button icons in Lucide's style (`close`, `text-size`) |
| `dev/icon.svg`, `dev/note.svg`, `dev/slate.svg` | Sources of `icon.png` and New note's icons. See [The workflow's own images](dev/docs/colours-and-icons.md#the-workflows-own-images). |
| `dev/appicon.icon` | Icon Composer document that `ui/appicon.png` is built from. See [The workflow's own images](dev/docs/colours-and-icons.md#the-workflows-own-images). |

## Still to do

Before the first release:

- Check that `examples/.scratchnstick/` survives installing the built `.alfredworkflow`.
- Finish the wording of the user guide in `README.md`, then `bin/wf sync-readme scratch-n-stick`.
- Check by hand in Alfred:
  - The example notes on a fresh install: each step of the welcome note's tour does what it says, and ↩ on the three 📌💤 examples puts them on the desktop.
  - The list's reruns (every 1.5 s): no flicker in the results or their icons, the selection and the scroll position in a long list hold, and typing a query isn't disturbed. After ⎋ from a quick view, within a couple of seconds: a changed title, colour, icon, font size and mode show in the result and in the view opened from it again, an emptied note's result goes, and New note opens another new note.
  - Custom colours: the Configuration sheet's fields and description, a slot that can't be read (the results and the notification), and a renamed, recoloured slot in the results, quick view and a sticky window.
  - `newscratch`: blank, with text and from the clipboard; ↩ seamless and ⌘↩ sticky. `newsticky`: ↩ sticks each of its three results with its text, and ⌘↩ opens the quick view. The hotkeys, once assigned.
  - The sticky notes list: ↩ (Alfred closes and the window comes to the front, whether or not it was in front), ⌘↩ and Close all (notes saved, and reopening where and as they were), Show all, and its hotkey.
  - Closed sticky notes: ⌘↩ on an open sticky note in `scratch` closes it (saved, now 📌💤) and Alfred closes, whether or not that window was in front. A closed sticky note is 📌💤 in `scratch`; ↩ reopens it where it was; ⌘↩ unsticks it, after which it isn't marked and ↩ opens a quick view. In `sticky` it's listed under the open ones with 💤, ↩ reopens it, ⌘↩ unsticks it, and with only closed notes there's no Show all or Close all. Close and Unstick in a sticky window's actions menu closes it and leaves it unmarked, with no Reopen item even after a restart.
  - Window positions: a note left on another display, closed, and stuck again with ⌘↩ and from its quick view.
  - A collapsed sticky note stays collapsed through sleep and a display connected or disconnected.
  - Preview's fades: scrolling, ↓ and Home after a click in the page, and a translucent theme.
  - The icon picker in a sticky window at its minimum width (220 pt), which it doesn't fit; perhaps raise the minimum.
  - The conflict bar in a quick view with a light Alfred theme, and in a sticky window of each colour.
  - The pulse across a sleep and a display sleep, and with the window hidden (App Nap): log its times, to confirm that a late pulse runs once on waking and picks up changes made meanwhile.
  - Changing the notes folder with sticky notes open: they close, each saved in the old folder, as the next list opens (the windows are closed from a Script Filter's run, which is only tested outside Alfred); notes then moved by hand have their colours and icons; and from the default folder, both lists start with "Your earlier notes are still in the workflow's own folder", which ↩ shows in Finder and doesn't show again.
  - Reopening: a sticky note closed with its button keeps its state with `closed` for 2 minutes, with no Reopen item meanwhile, and can be stuck again straight away; a helper killed with `kill -9` gives the item at once, ↩ reopens the note where and as it was, and ⌘↩ leaves it closed, in both lists; several notes reopen one at a time, the most recently edited on top.
- Check on macOS 12 (in a UTM VM) the system calls the storage uses: two windows saving one note at once leave one file, and a note is renamed as its title changes (including a change of case alone) (`flock` and `renamex_np`).
- Check reopening in real sessions (in a UTM VM): a restart, a shutdown and a logout with sticky notes open give the item straight after logging back in, and ↩ reopens them all. That confirms that `quit` runs as the session ends, that its `forget` trigger reaches Alfred or is skipped, and that `forget.sh` dies with the session.

Later: see [Planned](dev/docs/planned.md) (dark appearance, the workflow's own Quick Look preview, and adding files to a note).
