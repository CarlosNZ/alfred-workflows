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

- It depends on parts of SnS that are internal to it (listed below), which become an interface between the two workflows. They rarely change. SnS's developer notes should list them, so a change to SnS shows up as a change to that list.
- SnS's quick view can't be opened seamlessly from here: that needs a Script Filter connected straight to SnS's Alfred UI object, inside SnS. A quick view opened while Alfred's window is hidden also closes at once. Sticky windows are fine, through the `stick` trigger.
- An old SnS, or none, has to be handled (see [SnS versions](#sns-versions)).
- SnS has to look for Checklister in turn, to decide whether its sticky windows check for changes on a timer (see [Live updates in SnS's sticky notes](#live-updates-in-snss-sticky-notes)).

### What it relies on in SnS

- **The bundle ID**, `net.smithnz.carl.scratchnstick`, to find SnS's workflow folder and its data and cache folders.
- **The notes folder setting**: `notes_folder` in SnS's `prefs.plist` (in SnS's workflow folder), with `~` for the home folder; blank means SnS's default, `notes/` in SnS's data folder (`~/Library/Application Support/Alfred/Workflow Data/net.smithnz.carl.scratchnstick/notes`).
- **Note IDs and filenames**: a note is `<ID> <title>.md`, its ID a `YYYYMMDD-HHMMSS` timestamp (with `-2`, `-3`… if taken), and SnS renames the file when the title changes; a file added by hand has its whole name, without `.md`, as its ID and is never renamed. So Checklister keeps a note's ID and finds its file again for each action. Two files with one ID: the note's own file is the one named as SnS would name it, else the shorter name. New notes must follow the same rules. See SnS's [Storage](../../release/scratch-n-stick/dev/docs/storage.md#note-ids-and-filenames).
- **Sidecars**: `.scratchnstick/<id>.json` in the notes folder. SnS's writes keep keys it doesn't know, so Checklister can add its own.
- **Saving**: whole-text atomic saves (a hidden temporary file in the same folder, then `NSFileManager`'s `replaceItemAtURL`, which keeps the file's birth time, permissions and Finder tags), under SnS's save lock, an `flock` on `locks/save` in SnS's cache folder (`~/Library/Caches/com.runningwithcrayons.Alfred/Workflow Data/net.smithnz.carl.scratchnstick/locks/save`). Saves that skip unchanged text keep "last edited" meaningful.
- **What counts as a task**: the same rules as SnS's Preview. A task line is a list item whose text starts `[ ] ` or `[x] ` (`NOTE_TASK_LINE` in SnS's `lib.js`), and Preview finds them with markdown-it, so a task box inside a code fence isn't one. Checklister uses the same parser so the two never disagree.
- **The `stick` External Trigger**, with a note ID as its argument.

### Sharing code

The note store, atomic saving, the save lock, task lines and titles move out of SnS's `lib.js` into files in the repo's `shared/scripts/`, copied into both workflows by `bin/wf sync-scripts`. That's a refactor of a released workflow, so it lands in SnS first, with SnS's tests passing.

### Finding the notes folder

In order:

1. The folder in Checklister's own User Configuration setting, if set.
2. SnS's notes folder, if SnS is installed (enabled or not): found by looking for SnS's bundle ID in `$alfred_preferences/workflows/*/info.plist`, then reading `notes_folder` from its `prefs.plist`. Searching every workflow on each run is slow, so the folder SnS was found in is cached and checked on each run.
3. Checklister's own data folder.

The folder can change under someone: lists made in Checklister's own folder before SnS was installed stay there when SnS's folder takes over. Checklister records the folder it last used, as SnS does, and when it changes, leaves the notes where they are and shows a row saying where the earlier lists are (see SnS's [Changing the notes folder](../../release/scratch-n-stick/dev/docs/storage.md#changing-the-notes-folder)).

### SnS versions

If the installed SnS is older than the first version with the features Checklister needs (below), Checklister shows a warning with a link to download the latest. A linked development copy of SnS has no `version` in its `info.plist`; that's taken as compatible. An older SnS doesn't break anything outright, but its sticky windows don't update, and one in Edit can save over a change made here.

## Live updates in SnS's sticky notes

When a note changes on disk, its open SnS sticky window should show the change. SnS doesn't do this yet: a window reads its note when it opens and never looks at the file again, and one in Edit writes its old text back over the change when typing stops or it closes. It's SnS's planned "changes made elsewhere" (see SnS's [Planned](../../release/scratch-n-stick/dev/docs/planned.md#changes-made-elsewhere)), and needs no signal from Checklister. It comes in two parts: every window checks the file before it saves, which costs nothing between saves; and only windows that need live updates check it on a timer, so people who don't use Checklister have nothing running in their sticky notes.

### Checking before saving

Every sticky window and quick view checks, before each save, that the file is still what it last loaded or saved, as Preview's ticks already do (`textHash`), so no window writes over a change it hasn't seen. That fixes data loss for anyone whose notes change elsewhere (another Mac through a sync, another app), with or without Checklister. A window without a pulse finds the change only when it's about to save, and then handles it as one with a pulse does (see [What a window does with a change](#what-a-window-does-with-a-change)).

### Why a pulse

Nothing outside an Alfred UI window can send it an action: a window changes only through the output of its own scripts, run on its events or its `pulse`. Its events are `launched`, `preload`, `actioned`, `changed`, `typingstopped`, `mousedown`, `mouseup`, `clicked`, `doubleclicked` and `quit` (from Alfred's framework); none fires when the window is activated. (`focus` is a component key, which puts the cursor in a field, and `blur` a window key, for its background; neither is an event.) An External Trigger runs in Alfred, not in a sticky window's helper process, so a "refresh" trigger could only force-quit and reopen the window, which takes the focus, flashes and loses unsaved typing, or leave a marker file that the window would still have to check. Checking the note itself costs the same, and also catches edits from other apps and syncs from other Macs.

So a sticky window that needs live updates has an Alfred UI `pulse` (a timer in `ui.json`, as in Now Playing and World Clock Cities) every **5 seconds**, so a change made in Checklister shows in a sticky note within 5 s.

**Only with Checklister installed.** SnS looks for Checklister's bundle ID (`net.smithnz.carl.checklister`) in Alfred's workflows when it writes a sticky window's bundle, and puts the pulse in its `ui.json` only if it finds it, enabled or not. A window decides when it opens, so installing or removing Checklister reaches each sticky note the next time it opens, as a changed setting does. There's no setting for it.

The pulse:

- **The check**: a `zsh -f` script compares the file's modification time and size with those the window last loaded or saved, which the window records after each of its own saves, so it doesn't reload its own changes. It writes nothing. `osascript` runs only when something has changed. A check, starting the process included, takes about 3.8 ms, so a few windows cost a negligible fraction of a core. A repeated check of an unchanged file is answered from macOS's in-memory file metadata, not the disk (a measurement couldn't separate the checks from the Mac's own background reads, which were around 1–2 GB in 20 s).
- **Renames** aren't changes: SnS renames a note when its title changes, and the window finds its note by ID.
- **Sleep**: while the Mac sleeps, its processes are suspended and no pulses run; on wake a late timer fires once, not once per missed interval, and that check picks up changes that arrived meanwhile (a sync from another Mac). App Nap may slow a hidden window's timers, or all of them while the display sleeps. Both are macOS's usual behaviour, not yet checked for Alfred UI's pulse: log the pulse times across a sleep and a display sleep to confirm.

### What a window does with a change

- **Preview**, where a checklist's sticky note usually is: reloads the page with the note, as it already does when a tick is refused, keeping the scroll position.
- **Edit, with no typing since the window last loaded or saved**: replaces the editor's text, keeping the cursor near where it was.
- **Edit, with unsaved typing**: the conflict. The window mustn't drop either version silently; what it does is an open question. Its next save finds the change (see [Checking before saving](#checking-before-saving)), so it can't write over it meanwhile.
- **The file is gone** (trashed or deleted elsewhere): the window closes without its final save, so closing doesn't bring the note back.
- **A collapsed window** shows the new title in its title strip. The window's own title (what ⌘-Tab shows) can't change while it's open.

Only sticky windows need this: a quick view and Checklister's results both live in Alfred's window, so they can't be open together.

### Work in SnS first

1. Saves that check the file hasn't changed since the window loaded or last saved it, in every window (see [Checking before saving](#checking-before-saving)).
2. The 5-second pulse, in sticky windows opened while Checklister is installed, that reloads a window when its file changes and closes it when the file is gone (see [What a window does with a change](#what-a-window-does-with-a-change)).
3. The shared storage scripts (see [Sharing code](#sharing-code)).
4. A section in SnS's developer notes listing what Checklister relies on.

Released together as the minimum SnS version for Checklister.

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
- **A change under unsaved typing** in an SnS sticky window in Edit: merge, or keep both versions and tell the user.
- **A pulse for synced notes folders**: whether sticky windows should also get the pulse, without Checklister, when the notes folder is synced (under `~/Library/CloudStorage` or iCloud Drive), where changes from another Mac are likely. Without it, such a change shows the next time the note opens, and checking before saving keeps it safe.
- **Pushing changes to windows**: Alfred UI has no way for anything outside a window to send it an action. A request to Alfred's developer for one (say, an AppleScript command or External Trigger output that sends actions to the open UI with a given bundle path) would let a sticky note update the moment Checklister changes it; it's not yet in the repo's `Alfred requests.md`.
- **More ways in**: an "Add to to-do list" Universal Action on selected text, and a hotkey for the primary list.
- **Language**: JXA as in SnS (needed for the shared code and markdown-it), with zsh for the cheap rerun check.
