# Checklister: design

Design notes for Checklister, an Alfred workflow for using the checklists (`- [ ]` task lists) in Markdown notes from Alfred's results with the keyboard alone. It is a companion to [Scratch'n'Stick](../../release/scratch-n-stick/DEVELOPMENT.md) (SnS): its checklists are SnS notes, and SnS's sticky notes show changes made here. This file records what has been decided and found so far; anything not settled is under [Open questions](#open-questions). Once the workflow is built, the parts that describe it move into its `DEVELOPMENT.md`.

## Goal

Ticking, adding and deleting checklist items should take as few steps as possible: ideally a keyword, an optional few letters, and ↩. The main cost to remove is having to choose a list before reaching its items.

## What it does

- **`check`** lists the notes that contain task items, with a count of done items in the subtitle (for example "3 of 7 done"). Choosing one shows its items as results.
- **Its items**, one result per task:
  - ↩ ticks the item, or unticks one that's done.
  - ⌥↩ deletes the item from the note.
  - **Add item** comes from the query: text that matches no item puts **Add "\<text>"** first, as SnS's "New note: \<query>" does, so `todo buy milk ↩` adds in one step. A separate stacked text input for adding isn't needed.
- **A primary list** opens straight from its own keyword (`todo`, say), skipping the choice of list.
- **Open sticky notes** of a changed note show the change, through SnS (see [Live updates in SnS's sticky notes](#live-updates-in-snss-sticky-notes)).

### Other features

- Done items dimmed and listed after open ones; **Clear done items**; **Untick all**, for lists that are reused (packing, a weekly shop).
- Undo after ⌥↩: a row at the top, for a few seconds, that puts back the deleted item.
- ⌘↩ on a list in `check` sticks it to the desktop, through SnS's `stick` External Trigger, whose argument is the note ID.
- A note with several lists under headings (`## Groceries`, `## Hardware`) shows each item's heading as its subtitle.
- Markdown in an item's text (links, emphasis) shown as plain text, as SnS cleans titles.
- `skipknowledge` and `uid`s on results, as in SnS's `scratch`, so Alfred's learning doesn't reorder items.

Out of scope: due dates, priorities and reminders, which would make it a task manager.

## Keyword limits

A keyword is an object in `info.plist`, so the user can't create keywords at runtime (for example one per list). The text of a fixed keyword can be a User Configuration setting (`{var:…}`), as SnS's keywords are. User Configuration popups have fixed values, so a primary list can't be chosen from a list of notes in the Configuration sheet; it has to be set from inside the workflow.

A picker sorted by last edited and filtered by the query is about as fast as a per-list keyword: `check ↩` opens the most recently edited list, and `check gro ↩` opens Groceries.

## Keeping Alfred open after ↩

Ticking an item mustn't close Alfred. A connection's Connection Configuration sheet in the workflow editor has **Window Behaviour: "Don't close the Alfred Window on actioning result"**, saved as `vitoclose: true` on the connection in `info.plist`. Alfred's help for it says it's meant for chaining input objects, and for a following input object that displays instantly.

A prototype tested two ways of using it, by posting keys to Alfred:

|                                                    | A: Script Filter → Run Script, connection set not to close | B: Script Filter → Run Script → a second Script Filter showing the list |
| -------------------------------------------------- | ---------------------------------------------------------- | ----------------------------------------------------------------------- |
| Alfred stays open after ↩                          | Yes                                                        | Yes                                                                     |
| Keys still work after ↩ (↩, ↓, ↩ ticked two items) | Yes                                                        | Yes                                                                     |
| The list updates                                   | At the next `rerun`: within 0.23 s with a 0.2 s rerun      | Immediately, about 30 ms                                                |
| The selection stays on the ticked item             | Yes                                                        | No: it moves to the first result                                        |
| The query (a typed filter) is kept                 | Yes                                                        | No: the query field is emptied                                          |

Pressed by hand, ⌥↩ on its own connection (`modifiers` 524288, also set not to close) deleted the item, with Alfred staying open.

The workflow uses **A**. Alfred doesn't run the Script Filter again after the action, so how quickly a tick shows depends on the `rerun` interval (0.1 to 5 s). The rerun needs to be short (0.1–0.2 s), and so every run must be cheap. Most runs find nothing changed: a zsh wrapper compares the notes' modification times with those of the last run and prints the last output again, so `osascript` (about 70 ms to start) runs only after a change. Reruns only happen while the results are showing.

Each item's `uid` must stay the same when other lines move: the prototype used line numbers, so after a delete the selection went to the item that took over the deleted one's line. A hash of the item's text, numbered when the text repeats, keeps it.

## Relationship to Scratch'n'Stick

Checklister is a separate workflow, not part of SnS: SnS stays focused, the two are released separately, people who don't want checklists don't get its keywords, and it can be offered on its own, including for Markdown folders that aren't SnS's.

What it costs:

- It depends on parts of SnS that are internal to it, which become an interface between the two workflows. They rarely change. SnS's developer notes list them (see [What it relies on in SnS](#what-it-relies-on-in-sns)), so a change to SnS shows up as a change to that list.
- SnS's quick view can't be opened seamlessly from here: that needs a Script Filter connected straight to SnS's Alfred UI object, inside SnS. A quick view opened while Alfred's window is hidden also closes at once. Sticky windows are fine, through the `stick` trigger.
- An old SnS, or none, has to be handled (see [SnS versions](#sns-versions)).
- SnS has to look for Checklister in turn, to decide whether its sticky windows check for changes on a timer (see [Live updates in SnS's sticky notes](#live-updates-in-snss-sticky-notes)).

### What it relies on in SnS

SnS's developer notes list what Checklister relies on, under [Other workflows](../../release/scratch-n-stick/DEVELOPMENT.md#other-workflows). What follows from it here:

- SnS renames a note's file when its title changes, so Checklister keeps a note's ID and finds its file again for each action. New notes must follow the same rules.
- Sidecars keep keys SnS doesn't know, so Checklister can add its own.
- Saves that skip unchanged text keep "last edited" meaningful.
- Preview finds task boxes with markdown-it, so a task box inside a code fence isn't one. Checklister uses the same parser so the two never disagree.

### Sharing code

The rules Checklister and SnS must agree on exactly live in files in the repo's `shared/scripts/`, copied into both workflows by `bin/wf sync-scripts`:

- Note IDs and filenames, and finding a note's file: `formatNoteId`, `isNoteId`, `noteIdFromFileName`, `noteFileName`, and which file is the note's when two share an ID.
- Atomic saving and the save lock.
- Task lines: `NOTE_TASK_LINE`, `toggleNoteTask`, and markdown-it's task rule, which is inside SnS's `ui/view.js` with the View page's code.
- Titles (`noteSummary` and its Markdown cleaning), if Checklister names lists as SnS does.

Finding the notes folder isn't shared, as Checklister finds it differently (see [Finding the notes folder](#finding-the-notes-folder)), nor is the rest of SnS's note store (trash, the sidecar sweep, the examples) or anything about windows.

Each piece moves out of SnS's `lib.js` when Checklister first needs it, so the boundary follows what Checklister actually uses. A shared file has to run on its own in either workflow: SnS's `noteStore` reaches its notes folder and save lock through SnS's workflow variables, so those become arguments. SnS loads the new file beside `lib.js` with `loadLib`, and each move lands with SnS's `dev/test-storage.sh` and `dev/test-list.sh` passing, as SnS is live in Alfred. Users never see the move, as each workflow ships its own copy, so it doesn't affect the minimum SnS version.

### Finding the notes folder

In order:

1. The folder in Checklister's own User Configuration setting, if set.
2. SnS's notes folder, if SnS is installed (enabled or not): found by looking for SnS's bundle ID in `$alfred_preferences/workflows/*/info.plist`, then reading `notes_folder` from its `prefs.plist`. Searching every workflow on each run is slow, so the folder SnS was found in is cached and checked on each run.
3. Checklister's own data folder.

The folder can change under someone: lists made in Checklister's own folder before SnS was installed stay there when SnS's folder takes over. Checklister records the folder it last used, as SnS does, and when it changes, leaves the notes where they are and shows a row saying where the earlier lists are (see SnS's [Changing the notes folder](../../release/scratch-n-stick/dev/docs/storage.md#changing-the-notes-folder)).

### SnS versions

If the installed SnS is older than the first version with the features Checklister needs, its handling of changes made elsewhere (see [Live updates in SnS's sticky notes](#live-updates-in-snss-sticky-notes)), Checklister shows a warning with a link to download the latest. A linked development copy of SnS has no `version` in its `info.plist`; that's taken as compatible. An older SnS doesn't break anything outright, but its sticky windows don't update, and one in Edit can save over a change made here.

## Live updates in SnS's sticky notes

SnS's windows handle a note changed elsewhere, with no signal from Checklister: every save checks the file first and, if it changed, asks in a bar whether to keep the saved copy or the window's text; and while Checklister is installed (SnS looks for its bundle ID, `net.smithnz.carl.checklister`), sticky windows get a 5-second pulse that shows a change made here, or closes the window when its note is deleted. See SnS's [Changes made elsewhere](../../release/scratch-n-stick/dev/docs/windows.md#changes-made-elsewhere).

## Open questions

- **Choosing a list.** Either the same Script Filter, with ↩ on a list setting the query to `check Groceries › ` through `autocomplete`, so ⌫ goes back to the lists and one script with `rerun` serves both; or a second Script Filter, chained, where Esc closes Alfred rather than going back.
- **The primary list.** How it's set (⌘↩ "Make this my to-do list" in `check`?), where it's stored (`primary: true` in the note's sidecar, which travels with the notes folder to other Macs, or Checklister's own state, which is per Mac), the keyword (`todo`?), and whether there's one or a few.
- **"Last" list.** Whether `check` sorted by last edited is enough or a `last` keyword is still wanted (too generic a word to claim). "Last edited" counts any edit, so a note with one forgotten box jumps up when edited for something else; "last used in Checklister" would need recording.
- **Rerun.** The interval (0.1 or 0.2 s), and how the cached output is kept. Option B could be used alongside A if it can keep the query: the toggle script passing the query to the chained Script Filter is untested. Its selection would still move to the top.
- **Where Add puts an item** in a note with several lists or headings: after the last task in the note, or at the end of the selected item's list. Also where the Add row sits when the query matches items.
- **Deleting** an item that has nested items or continuation lines: delete them with it, or keep them.
- **Editing an item's text**: a stacked Alfred UI text input filled with the text, or `autocomplete` putting the text in the query, with an Update row.
- **Which notes count as checklists**: every note with a task box (SnS's welcome note is a checklist tour), only notes with open items, or a way to hide a note from `check`.
- **New checklists**: `check Packing` with no matching list offering "New checklist: Packing", named as SnS names notes.
- **Reordering**: Alfred results can't be dragged; at most a "Move to top".
- **Notes folders that aren't SnS's** (Obsidian, iA Writer): how much to support. Notes there have no sidecars, and there's no `.scratchnstick` folder to write one to unless Checklister creates it.
- **The SnS version check**: the minimum version, and where the warning shows (a row at the top of `check` rather than a notification on every run).
- **Pushing changes to windows**: Alfred UI has no way for anything outside a window to send it an action. A request to Alfred's developer for one (say, an AppleScript command or External Trigger output that sends actions to the open UI with a given bundle path) would let a sticky note update the moment Checklister changes it; it's not yet in the repo's `Alfred requests.md`.
- **More ways in**: an "Add to to-do list" Universal Action on selected text, and a hotkey for the primary list.
- **Language**: JXA as in SnS (needed for the shared code and markdown-it), with zsh for the cheap rerun check.
