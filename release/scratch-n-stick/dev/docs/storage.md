# Storage

How notes are kept on disk: the notes folder, note IDs and filenames, metadata sidecars, titles and previews, saving and the save lock, the Trash and sweeping sidecars, the example notes, and changing the notes folder. Part of Scratch'n'Stick's [developer notes](../../DEVELOPMENT.md).

## The notes folder

Each note is one plain `.md` file in the notes folder: by default `notes/` in the workflow's data folder (not the cache, which Alfred or a cleaning app may empty; a subfolder, to keep the notes apart from the workflow's other data), or the folder the `notes_folder` setting names.

- The default folder is created when it's missing. A configured folder is never created, so a folder on an unmounted volume isn't recreated on the startup disk.
- The notes are the files directly in the folder whose names end in `.md`, in any case, and don't start with `.`. Subfolders, hidden files (including temporary save files) and other files are ignored.
- A configured folder that doesn't exist gives a single result, "Missing notes folder", with its path as the subtitle; any other problem opening it gives "Can't open the notes folder", with the reason.

## Note IDs and filenames

Everything about a note is keyed on its ID: its sidecar, its bundles, its window's state, and, through the bundle's path, its sticky window's saved position. So a note's ID never changes, while its filename can.

**New notes** get IDs from their creation time in local time, `YYYYMMDD-HHMMSS`, with `-2`, `-3`… if it's taken, and are named `<ID> <title>.md` (`20261120-153012 Shopping list.md`), or `<ID>.md` while they have no title. Such a name is "prefixed": its ID is the timestamp before the first space, and the rest follows the note's title, so notes can be told apart in Finder, where they also sort by creation. An ID is taken if its note or its sidecar exists (a trashed note keeps its sidecar for 30 days), or if `newId`'s `isTaken` says so: `isNoteIdInUse` counts new notes open but not saved yet (a sticky bundle or a state file exists), so two notes created in the same second don't share an ID. A quick bundle alone doesn't take an ID, so the New note results offered on each list don't pile up as `-2`, `-3`.

**Files added by hand** (`Shopping.md`) have their whole name without `.md` as their ID, and are never renamed, as that would change the ID. Only a name that starts with the timestamp form and then a space or `.md` is prefixed: `20261120-153012-copy.md` and the example notes (`example-1-…`) aren't.

**The title in the name** is the results list's title (see [Titles and previews](#titles-and-previews)), cut at 60 characters (`FILE_NAME_TITLE_LENGTH`) rather than 80, with `/` (which a filename can't have) and `:` (which Finder shows as `/`) made `-`, control characters removed, in NFC. A name over 255 UTF-8 bytes (a long emoji title) has its title cut further. A note whose first line is "Untitled" is named for it. This is `noteFileName(id, text)`.

**A note is renamed only when the workflow writes it.** A save that changes a note's text names the file for its title, whether the title changed or the name was already out of step (a note with only its ID for a name, retitled in another app, or renamed in Finder). Listing, reading and a save that changes nothing rename nothing, so opening and closing a note leaves its name alone: otherwise a list the user only looked at would rename files under another app sharing the folder, breaking its links. Until its next save, a note whose name is out of step keeps it, and the lists show the title from its text. A rename never replaces a file and keeps the birth time: it's `renamex_np` with `RENAME_EXCL`, which is atomic and also does a change of case alone, which `NSFileManager`'s move refuses on a case-insensitive volume. Names are compared in NFC, since an HFS+ volume gives them back decomposed.

**Copies.** Finder's Duplicate (`… copy.md`), a sync app's conflicted copy, or a save that went ahead without the lock can leave two files with one prefixed ID. The note's own file is the one named as `noteFileName` would name it, else the shorter name (copies add to the original's), else the first by name; listing, reading and saving use it. The other file is left as it is and isn't listed, as the lists rename nothing and two notes can't share an ID. It becomes a note when it's renamed by hand away from that timestamp, or when the note's own file goes: it then takes the note's place, sidecar included. Two files named by hand with one ID (`Notes.md` and `Notes.MD` on a case-sensitive volume) are listed as they are.

IDs from script arguments are checked (`isNoteId`: one non-hidden filename component), so an argument can't reach outside the folder.

## Metadata sidecars

Per-note metadata is a hidden JSON sidecar per note, `.scratchnstick/<id>.json` in the notes folder, rather than YAML front matter:

- Each `.md` stays plain Markdown for any app, and the editor's text is the whole file, with nothing to strip and put back.
- Changing a note's colour or icon doesn't rewrite the note, so it doesn't jump to the top of "last edited".
- Sidecars are named by ID, so a note renamed to follow its title keeps its sidecar.
- The cost: sidecars travel with the notes when the whole folder is copied or synced, but a note moved on its own, or renamed so that its ID changes, loses its metadata. With the notes in the workflow's own data folder by default, that matters less.

```json
{
  "created": "2026-11-20T15:30:12+13:00",
  "colour": 1,
  "icon": "shopping-cart"
}
```

| Key | Meaning |
|---|---|
| `created` | When the note was created, ISO 8601 in local time with its UTC offset. Never changes. |
| `colour` | The note's palette slot, 1 to 6 (see [Colours and icons](colours-and-icons.md)). Absent for the default colour. A value that isn't a slot is kept but shown in the default colour. |
| `icon` | The note's icon's name (see [Colours and icons](colours-and-icons.md)). Absent for no icon. An unknown name is kept but shown as no icon. |
| `fontSize` | The note's own font size in points (see [Window layout and controls](window-ui.md#font-size)). Absent for the default. |
| `mode` | `edit` or `view`: the mode its window was last in, recorded on every switch and when the window closes, so it reopens that way. |
| `sticky` | `true` from when the note last opened sticky until it's unstuck, whether or not its window is open (see [Note windows](windows.md#quick-views-and-sticky-notes)). Absent otherwise. |
| `collapsed` | While its sticky window is collapsed, the height in points it expands back to (see [Collapsing](window-ui.md#collapsing)). |
| `trashed` | Once the note is gone, when it was trashed, or when a sweep first found it gone. The sidecar is deleted 30 days later (see [Sweeping sidecars](#sweeping-sidecars)). |

- Writes merge (`updateMeta`): keys set to null are removed, and every other key is kept, including ones from other versions or tools. A sidecar is written only once there's something to store, and removed when its last key is. It can be written before a note is first saved (a colour picked before typing).
- An unreadable sidecar, or one that isn't a JSON object, reads as empty and is left alone rather than overwritten.
- Every `.md` in the folder is a note, with or without a sidecar. One without gets one the first time it's read or listed, with the file's birth time as `created`, so "has a sidecar" doesn't mark the notes the workflow made.

## Titles and previews

The title is the note's first line that has any text once Markdown markers are removed: heading `#`s, `>` quotes, list bullets and numbers, task boxes, and inline emphasis, code and link syntax (a link becomes its text). Code fence lines, thematic breaks, setext underlines, link reference definitions (`[name]: address`, which a rendered note doesn't show) and YAML front matter are skipped. It's "Untitled" if nothing is left.

The preview is the following lines, cleaned the same way and joined: " | " before a heading, ": " after one, ", " between list items, and a space otherwise. So `## Team meeting` / `### Decisions` / `- Ship on Friday` / `### Actions` / `- Release notes` gives "Team meeting" and "Decisions: Ship on Friday | Actions: Release notes". Only `#` headings count, since a setext heading's text comes before its underline.

The title is cut at 80 characters and the preview at 100 (`TITLE_MAX_LENGTH`, `PREVIEW_MAX_LENGTH`), with "…", on whole characters: an emoji with modifiers, a flag or a letter with combining accents is never split.

**A note that's one long line** is split between title and preview, so the preview isn't empty: a single line of text, not a `#` heading, longer than `SPLIT_LENGTH` (65, about what Alfred shows of a title at its default width) once cleaned. The title is the first of these that works:

1. as many whole sentences as fit in 65 characters, if they come to at least `SENTENCE_TITLE_MIN_LENGTH` (20);
2. the text up to the last `;`, `:` or dash (` — `, ` – `, ` - `, which is dropped) that leaves a title of `PUNCTUATION_BREAK_MIN_LENGTH` (40) to 65 characters;
3. the same for the last comma;
4. the short whole sentences.

The rest of the line is the preview. With none of these it isn't split, since a split mid-sentence reads no better than a long title cut short. Sentences are found with `Intl.Segmenter`, which also breaks after abbreviations, so no break is taken after a word in `ABBREVIATIONS` ("Dr", "e.g"…). "Hi Sam. Thanks for the notes from yesterday, I've added the action items to the tracker and assigned owners." gives "Hi Sam. Thanks for the notes from yesterday," and "I've added the action items to the tracker and assigned owners."

These rules are `splitTitleLine` in `scripts/text-rules.js`, tuned by the constants at its top; `dev/test-storage.sh` has cases for each.

## Timestamps

"Created" is the sidecar's `created`, so it never changes, whatever happens to the file. "Last edited" is the file's modification time, which only a real change moves: saves skip unchanged text, and colour, icon and mode live in the sidecar.

## Saving

`save(id, text)` writes the whole text atomically (`writeFileAtomically`, in `note-saving.js`, shared with Checklister): to a hidden temporary file (`.scratchnstick-save-…`) in the same folder, which then replaces the note through `NSFileManager`'s `replaceItemAtURL`. So nothing ever sees half a note, and of two racing saves (a window's `typingstopped` and `quit` saves are separate processes) the last to finish wins whole. `replaceItemAtURL` keeps the note's birth time, permissions and Finder tags; Cocoa's `writeToFile:atomically:` loses them. Racing processes writing 5 MB notes in place left mixed notes every time; the atomic save never did.

It returns `"created"`, `"saved"`, `"unchanged"` (nothing written) or `"blank"` (a new note with blank text, nothing written), and records `created` on a note's first save. A new prefixed note is written with the name for its title, and an existing one is renamed after it's written if its title has changed.

**Checked saves.** `save(id, text, { base })` writes only if the note is as the caller last read or wrote it: `base` is that text's `textHash`, or null if the note had no file then. Under the save lock, it returns `"conflict"` if the file's text has changed since, and `"gone"` if the file has gone, writing nothing; a file that already has `text` is `"unchanged"` either way. A window's saves pass `base` (see [Changes made elsewhere](windows.md#changes-made-elsewhere)); without it, `save` writes whatever is there.

**The save lock.** Saving and `deleteIfEmpty` hold the save lock, `$alfred_workflow_cache/locks/save`, one per Mac for all notes: without it, a save could write to a note's name after another save had renamed it, leaving two files. Saves hold it for milliseconds. One that waits more than 2 s (`SAVE_LOCK_TIMEOUT`), or can't take it, saves without it: at worst that leaves a second, unlisted file (see Copies above), where giving up would lose a window's last save. Readers don't take it: a rename is atomic, and `read` looks for the note again if it vanishes between finding its name and reading it.

When a window saves is in [Note windows](windows.md#saving-from-a-window).

## Empty notes

A note is empty when its text is only whitespace, whatever its sidecar holds.

- A new note isn't written until its text isn't blank, so an abandoned new note leaves no files.
- Saving blank text over an existing note does write it, so deleting everything and typing again keeps the note's file and sidecar.
- A note that's empty when its window closes is deleted outright with its sidecar and bundles (`deleteIfEmpty`), not trashed, as there's nothing to recover; except in a quick view closing for Stick (see [Sticking from a quick view](windows.md#sticking-from-a-quick-view)).

## The Trash

`trash(id)` moves a note to the Trash through Finder, so Put Back works, and keeps its sidecar, with the time in `trashed`, so a note put back keeps its colour and icon. A sidecar that can't be read is left alone, and if the time can't be written, the next sweep dates it. macOS asks once for Alfred's permission to control Finder; with it refused, Finder fails at once with -1743 (errAEEventNotPermitted), whose JXA message is only "An error occurred.", so `trash` replaces it with one saying where to allow it. A sticky window's own process can control Finder without a prompt. Finder runs without the save lock, since the first time it can wait on the permission prompt; if it fails because a save renamed the note meanwhile, `trash` tries again with the new name.

## Sweeping sidecars

A note that's gone (trashed, or deleted some other way) leaves its sidecar, for Put Back. A sweep deletes it once it has been gone 30 days (`SIDECAR_KEEP_DAYS`), as long as Finder's "Remove items from the Trash after 30 days" keeps the note.

- A sidecar is deleted when there's no note for it (no file with its ID, whatever its title, extension case or Unicode normalisation) and its `trashed` is 30 days old.
- A sidecar without a `trashed` (the note deleted in Finder, on another Mac or by another app), or with one that isn't a date, is given the sweep's time, so it's kept 30 days from then. The sidecar's own modification time can't stand in: it's when the metadata last changed, maybe long before the note went.
- A note that's back (Put Back) has its `trashed` removed when it's next read or listed, so if it goes again other than through `trash`, a sweep dates it afresh.
- **Left alone**: sidecars of notes open but not saved yet (`isNoteIdInUse`: picking a colour before typing writes a sidecar before the note exists), sidecars that aren't a JSON object, and other files. A file that can't be changed is tried again on the next sweep.

**Sticky bundles and saved frames.** The same sweep then deletes what's left of long-gone notes' sticky windows (`sweepStickyBundles`), which nothing else removes when a note is deleted outside the workflow:

- **A sticky bundle** (`$alfred_workflow_cache/windows/<id>.alfredui`) goes once its note has no file and no sidecar (so it's kept as long as the sidecar, for Put Back) and no window state (none open, or closed in the last few minutes).
- **A saved frame** in Alfred UI's defaults goes once the bundle it's keyed on is gone, whether the sweep deleted it or the workflow did when the note was trashed (`removeNoteBundle`), so a note whose ID comes back (an example added again) opens as if stuck for the first time. Only frames of this workflow's sticky bundles are touched: a frame's key ends in the SHA-1 of its bundle's path (see [Window positions](windows.md#window-positions)). They're removed through `NSUserDefaults` on Alfred UI's domain, as `+[NSWindow removeFrameUsingName:]` only works in Alfred UI's own process. An Alfred request for Alfred UI to forget these frames itself is in [Alfred requests](../../../../Alfred%20requests.md#alfred-ui-forget-the-saved-frames-of-bundles-that-are-gone).

**When**: `list.js` sweeps once a day, on its first run on a new local date (`sweepSidecarsDaily`, recording `lastSidecarSweep` in `$alfred_workflow_data/state.json`), after `followNotesFolder`, so it sweeps only the folder the record names. So a sidecar goes 30 to 31 days after a note trashed through the workflow, and up to a day more for one that went some other way. An error in a sweep is logged and the list carries on. A sweep of 1,000 notes and 1,100 sidecars (50 to date, 50 to delete) takes about 55 ms; with nothing to change, under 10 ms.

## Example notes

The workflow ships example notes in `examples/`, laid out as a notes folder: `example-<n>-<name>.md`, each with its sidecar in `examples/.scratchnstick/`. The first time the results list or the new-note keywords run, they're added to the notes folder (`installExamplesOnce`), after the check for a change of notes folder and before the notes are listed.

- **Names.** The `example-` prefix makes them easy to spot and delete in the notes folder. `<n>` sets their order, as a number (`example-10` follows `example-9`); a file not named this way isn't installed.
- **Sidecars.** A shipped sidecar holds only what the example shows off: `colour`, `icon`, `fontSize`, `mode`, and `sticky` for one that starts as a closed sticky note (📌💤), whose window, with no sticky bundle yet, opens sized to its text (see [A sticky window's first size](window-ui.md#a-sticky-windows-first-size)). Installing copies it and adds `created`, replacing any sidecar there for that ID, which with no note can only be a trashed example's.
- **Dates.** The copies are dated at install time, a second apart, `example-1` newest, so the list shows them in their numbered order above any notes already there. Their creation and modification dates and `created` all get that time; the dates in the bundle are when the build was made or unzipped.
- **Never replaced.** An example whose note is in the notes folder is left alone, sidecar included, as someone may have been using it for months.
- **Once.** `examplesInstalled` in `$alfred_workflow_data/state.json` records when they were added; nothing else stops them being installed, as the notes folder may already have notes. With the data folder gone, or on another Mac sharing the notes folder (the state is per Mac), the missing examples come back beside the user's notes. If one can't be added, the ones before it stay, nothing is recorded, and the next run tries again; the error is logged and the list carries on.
- **Files they show.** Other files in `examples/` named `example-<n>-<name>`, such as `example-3-icon.svg` (`exampleFileNames`), are copied beside the notes, each only if nothing in the notes folder has its name. An example refers to its image by a path relative to the notes folder, which keeps working when the folder moves. They're beside the notes rather than in an `attachments/` folder so their `example-` names make them as easy to spot and delete as the notes. Trashing an example leaves its files.
- **Checks.** `dev/test-storage.sh` checks the shipped examples: numbered from 1 with no gaps, a sidecar for each with only those keys and valid values (a colour slot, a note icon, a font size from the menu, `edit` or `view`, `sticky` only as `true`), each file an example links to shipped, each shipped file linked to by its example, and nothing else in the folder.

## Changing the notes folder

The notes are the user's to move. When `notes_folder` changes, the workflow reads the folder it names and never moves, renames or deletes a note because of it: moving them would mean emptying a folder the setting once named (a Desktop or an Obsidian vault, say), and the setting syncs between Macs while each records its own last folder, so each would start a move of its own. It's `followNotesFolder`, `moveSidecars` and `leftoverNotesFolder` in `lib.js`.

**Noticing a change.** The folder the notes were last in is `lastNotesFolder`, an expanded path, in `$alfred_workflow_data/state.json`, local to each Mac. That file also holds `leftoverNotesShown`, `lastSidecarSweep` and `examplesInstalled`, and every write merges into it as read just before writing, so no key is lost. Alfred runs nothing when a setting changes, so `list.js`, `new.js` and `open.js` call `followNotesFolder` first, which compares the record with the setting.

- The same folder by another path (a symlink, or a different case on a case-insensitive volume) is no change: folders are compared by volume and file number (`isSameFolder`), and the record takes the new path.
- With no record yet, the folder is only recorded.
- A configured folder that's missing (an unmounted volume) changes nothing until it's there; the list shows "Missing notes folder".

**On a change**, in this order:

1. **The sticky windows are closed** (`quitStickyNoteWindows`). A window saves to the folder in its bundle's context, so each saves its note into the old folder as it closes, rather than carrying on saving there unlisted. `list.js` does this before it reads which windows are open.
2. **The sidecars folder goes along** (`moveSidecars`), if the old folder has a `.scratchnstick` and the new one has none: Finder hides it, so someone moving their notes by hand leaves it, and every note's look, behind. It's copied under a temporary hidden name (`copyFileTo`), renamed once complete, and only then deleted from the old folder. With one in both, the new folder's is taken as right and the old one's is left: nothing is merged or deleted.
3. **The record changes**, last, so a run stopped part way (Alfred stops a Script Filter on the next keystroke) is done again by the next. An error in the first two steps is logged and the record changes all the same, as the notes are read from the new folder either way.

Sidecars that arrive before their notes (the setting changed first, the notes moved later) wait as a trashed note's do, and are deleted 30 days later (see [Sweeping sidecars](#sweeping-sidecars)); notes moved after that lose their look. So do notes moved into a folder that already had a `.scratchnstick`, and notes left behind on purpose, whose sidecars went with the setting (and come back with it within the 30 days).

**Notes left in the default folder.** The default folder is inside Alfred's Workflow Data, where most people couldn't find it, and leaving it for a folder of one's own is the commonest change. So while the setting names another folder and the default one still has anything Finder shows (`leftoverNotesFolder`; names starting with `.` don't count), both lists start, with no query, with "Your earlier notes are still in the workflow's own folder", subtitled "↩ Show them in Finder, to move them to your notes folder".

- ↩ runs `scripts/show-old-notes.js` (`showLeftoverNotes`), which opens the folder in Finder and records `leftoverNotesShown`, so the result isn't shown again until the next change of folder. It also goes once nothing visible is left there.
- No other old folder gets such a result: what's left in a folder the user chose is theirs to know about.

The `notes_folder` field's description says that changing it doesn't move the notes, that their colours and icons follow when the user moves them, and that any sticky notes are closed.

## Locks

The save lock is a file in `$alfred_workflow_cache/locks/`, locked with `flock(2)`, the kernel's advisory lock (`takeFileLock` and `releaseFileLock`, in `note-saving.js`, shared with Checklister, which takes the save lock too; `withFileLock` in `lib.js`):

- One process holds a lock at a time; even the holder can't take it twice, as each take opens the file afresh.
- It's released when its process exits, however it exits (a crash, `kill -9`, Alfred stopping a Script Filter's process group), so there are no stale locks to detect.
- A process the holder starts (with `NSTask`) doesn't inherit it (tested).
- A take that has to wait tries every 10 ms until its timeout.
- The file is created by writing in place, never replaced: a replaced file would be a second lock.
- The files are in the cache, on the local disk, where `flock` is reliable, even when the notes are in a synced or network folder.

`flock` and `renamex_np` are called through `ObjC.bindFunction`, as `CC_SHA1` is. Both have been in macOS since well before macOS 12.

## The storage API

`noteStore(folder = notesFolder(), { lockFile })` returns the functions for the notes in a folder, taking notes by ID (`lockFile` lets the tests use their own lock). `list({ ids })` and `read(id)` return note objects, `{ id, path, fileName, text, meta, modified, created, title, preview }`, with `meta` `{}` without a sidecar and the dates as `Date`s. The rest are as above; the comments in `lib.js` describe each. `noteSummary(text)` gives the title and preview of text that isn't saved yet (a window's title). IDs, filenames, which file is a note's (`noteFileNameFor(folder, id)`, `noteFilesIn(folder)`) and titles are in `note-files.js`, shared with Checklister (see [Other workflows](../../DEVELOPMENT.md#other-workflows)), and need no store.

JXA lessons from this code:

- Give an ObjC object parameter `$()` for nil: JavaScript `null` arrives as `NSNull`, which crashed `replaceItemAtURL` (as its backup name). `null` is fine for out parameters.
- Pass `$()` for an `NSError **`, not `Ref()`: reading an NSError back from a `Ref()` crashes `osascript`. `errorText(error)` gives its description.
- `list()` of 300 notes takes about 110 ms on top of `osascript`'s startup, and about 240 ms the first time, when it writes their sidecars.
