# Working with Scratch'n'Stick

How Checklister shares code and notes with Scratch'n'Stick (SnS), copes with an old SnS or none, and how SnS's sticky notes show its changes. Part of Checklister's [developer notes](../../DEVELOPMENT.md), whose [Other workflows](../../DEVELOPMENT.md#other-workflows) says why they're separate workflows and what SnS relies on here. What Checklister relies on in SnS is listed in SnS's [Other workflows](../../../../release/scratch-n-stick/DEVELOPMENT.md#other-workflows).

## Shared code

The rules Checklister and SnS must agree on exactly live in the repo's `shared/scripts/`, copied into both workflows by `bin/wf sync-scripts` (see [Shared scripts](../../../../README.md#shared-scripts)):

- `note-files.js`: note IDs, filenames, finding a note's file, and titles. Filenames follow titles, so Checklister names lists as SnS does. Titles split a long line with `splitTitleLine`, from SnS's tuned rules in `text-rules.js`, which is shared whole: it stands alone, and its other rules share helpers with that one.
- `note-saving.js`: atomic saving (`writeFileAtomically`) and the save lock's file lock (`takeFileLock`, `releaseFileLock`). Each workflow finds the lock's path itself (see [Saving](editing.md#saving)).
- `note-tasks.js`: task boxes, with `noteTaskParser` (markdown-it with Preview's options and the task rule), `noteTaskLine` and `toggleNoteTask`. Preview finds task boxes with markdown-it, so a task box inside a code fence isn't one, and Checklister uses the same parser so the two never disagree.
- `markdown-it.umd.min.js`, so both parse with the same version, in each workflow's `vendor/markdown-it/` with its `LICENSE` and `VERSION`.

A shared file has to run on its own in either workflow, so anything SnS finds through its own workflow variables, such as its notes folder and save lock, is an argument. Each workflow ships its own copy, so moving code into a shared file doesn't change what either needs of the other installed.

Not shared: finding the notes folder, which Checklister does differently (below), the rest of SnS's note store (the Trash, the sidecar sweep, the examples), and anything about windows.

## Finding the notes folder

In order (`checklistNotesFolder`):

1. The folder in Checklister's `notes_folder` setting, if set.
2. SnS's notes folder, if SnS is installed, enabled or not: found by looking for SnS's bundle ID in `$alfred_preferences/workflows/*/info.plist`, then reading `notes_folder` from its `prefs.plist`, else its default. Searching every workflow on each run is slow, so the folder SnS was found in is cached in `sns-workflow.json` and checked on each run.
3. `notes/` in Checklister's own data folder.

A folder set in either workflow's settings must exist, or `checklists` shows "Missing notes folder". A change of folder needs nothing of its own: notes are never moved, as in SnS (see SnS's [Changing the notes folder](../../../../release/scratch-n-stick/dev/docs/storage.md#changing-the-notes-folder)); marks are kept by note ID, so they follow notes the user moves; and the rerun cache stamps the folder, so the new one shows at once. Checklister's own folder holds lists only if they were put there by hand, as Checklister can't make a note yet (see [New checklists](planned.md#new-checklists)).

## Scratch'n'Stick versions

An SnS older than the first version that handles changes made elsewhere doesn't break anything outright, but its sticky windows don't update, and one in Edit can save over a change made here. So while the installed SnS's `version` is older than `SNS_MIN_VERSION` in `lib.js` (1.1.0, SnS's first release after 1.0.1), `checklists` starts with "Scratch'n'Stick needs updating", with SnS's icon.

- Versions are compared by their numbers alone, so a pre-release of the minimum counts as the minimum. With no SnS there's no row, as Checklister works on its own; a disabled SnS still gets one, as its sticky notes can be open.
- The row is first, so it's seen. It costs only `checklists ↩` with an empty query opening the first list, which `tasks` does anyway, and Alfred filters it out once the query doesn't match its title.
- ↩ on it opens SnS's readme in the repo, which links to the latest download: the row sets the variable `open` to `sns-update`, and the Conditional after `checklists` sends it to an Open URL rather than on to `tasks`. The URL is SnS's folder in the repo, so it changes if SnS moves to `gallery/`. ⌘ and ⌥ do nothing on it.
- An update rewrites SnS's `info.plist`, which the rerun cache stamps, so the row goes the next time `checklists` opens.

## Sticky notes showing changes

SnS's windows handle a note changed elsewhere with no signal from Checklister: every save checks the file first and, if it changed, asks in a bar whether to keep the saved copy or the window's text; and while Checklister is installed, sticky windows get a 5-second pulse that shows a change made here, or closes the window when its note is deleted. See SnS's [Changes made elsewhere](../../../../release/scratch-n-stick/dev/docs/windows.md#changes-made-elsewhere). Checklister's part is to save under SnS's save lock, replacing the file whole (see [Saving](editing.md#saving)).

SnS's quick view can't be opened from here: that needs a Script Filter connected straight to SnS's Alfred UI object, inside SnS, and a quick view opened while Alfred's window is hidden closes at once. Sticky windows are fine, through the `stick` trigger.
