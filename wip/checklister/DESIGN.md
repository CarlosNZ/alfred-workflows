# Checklister: design

Design notes for Checklister, an Alfred workflow for using the checklists (`- [ ]` task lists) in Markdown notes from Alfred's results with the keyboard alone. It is a companion to [Scratch'n'Stick](../../release/scratch-n-stick/DEVELOPMENT.md) (SnS): its checklists are SnS notes, and SnS's sticky notes show changes made here. This file records what has been decided and found so far; anything not settled is under [Open questions](#open-questions). Once the workflow is built, the parts that describe it move into its `DEVELOPMENT.md`. To start building, read it through, then follow the [Build plan](#build-plan).

## Goal

Ticking, adding and deleting checklist items should take as few steps as possible: ideally a keyword, an optional few letters, and ↩. The main cost to remove is having to choose a list before reaching its items.

## What it does

- **`checklists`** lists the checklists (see [Which notes are checklists](#which-notes-are-checklists)), most recently edited first, with a count of done items in the subtitle (for example "3 of 7 completed"), filtered by Alfred as the query is typed (see [Filtering the lists](#filtering-the-lists)). Choosing one opens its tasks (see [Choosing a list](#choosing-a-list)).
- **`tasks`** shows a list's tasks: the one chosen in `checklists`, or typed on its own, the most recently edited checklist. One result per task (see [Nested items and headings](#nested-items-and-headings)):
  - ↩ ticks the item, or unticks one that's done, as the row shows it, so ↩ pressed again before the results rerun does nothing.
  - ⌥↩ deletes the item from the note, with its nested items and continuation lines (the range markdown-it gives the list item). The ⌥ subtitle says when there's more than the one line ("Delete, with 2 nested items"), and undo will cover mistakes (see [Open questions](#open-questions)). Deleting only the line and outdenting the children would be more surprising and harder to undo. If a blank line or the start of the note comes before the item, the blank lines after it go too, so deleting from a loose list leaves one gap, not two.
  - **Add item** comes from the query: text that matches no item puts **Add "\<text>"** first, as SnS's "New note: \<query>" does, so `tasks buy milk ↩` adds in one step. After an add, `tasks` runs again with an empty query, so the whole list shows with the new item in it and the next item can be typed straight away (see [Keeping Alfred open after ↩](#keeping-alfred-open-after-)). A separate stacked text input for adding isn't needed. The new item goes after the last task in the note, or the outermost task it's inside, with that task's indent and bullet (after its nested items, and numbered one on after a numbered task); in an empty checklist, `- [ ] ` at the end of the note, after a blank line unless the note ends with a list item. The action adds only if the query still matches no item's own text, so ↩ pressed again before the results rerun adds it once.
- **Open sticky notes** of a changed note show the change, through SnS (see [Live updates in SnS's sticky notes](#live-updates-in-snss-sticky-notes)).

The keywords are User Configuration settings, `keyword_lists` and `keyword_tasks`, as SnS's are; `checklists` and `tasks` are their defaults.

### Choosing a list

The two keywords are two Script Filters, with `checklists` connected to `tasks` through a Conditional that sends only the [SnS update row](#sns-versions) elsewhere. ↩ on a list passes its note ID as the result's variable `list`, and the result's `arg` is empty, so `tasks` opens with an empty query for filtering the tasks. `tasks` copies `list` into its own top-level `variables`, as the result's variable is gone after the first action (see [What Alfred does on a rerun](#what-alfred-does-on-a-rerun)). Without `list`, `tasks` takes the most recently edited checklist, by any edit, so `tasks` alone reaches the list in use.

- The list is passed by ID, so two lists with one title, or a title edited while the list is open, don't matter.
- From `tasks`, Esc closes Alfred and ⌫ doesn't go back to the lists; another list means typing `checklists` again.

### Filtering the lists

`checklists` has "Alfred filters results" on, with the match mode "word matching, any order" (`alfredfiltersresultsmatchmode` 2), so its script runs once when it opens, with an empty query, rather than on every keystroke, which with a large folder means parsing every checklist each time (see [Parsing cost](#parsing-cost)). `tasks` can't: its Add row and its heading matches depend on the query.

What Alfred's matching does, found by testing:

- **Mode 2**: every word of the query, in any order, each from the start of a word in the title, ignoring case and accents: `cafe` and `shopping café` both find "Café Shopping", but `opping` doesn't. The script's order is kept.
- Mode 0 needs the words in order (`store hard` doesn't find "Hardware store"), and mode 1 matches the query from the start of the title only.
- A query that matches no list shows Alfred's fallback searches, so there's no "No matching checklists" row, and ↩ there runs the first fallback.

### Which notes are checklists

A note becomes a checklist the first time Checklister finds a task box in it, and stays one with every task removed, so a daily list that's cleared out isn't lost. A checklist with no tasks stays in `checklists`, with the subtitle "No tasks", and opening it shows only the Add row. SnS's welcome note, a tour of task boxes, is one.

**Marking by hand**: "Mark as checklist" and "Not a checklist" are actions in both Checklister and SnS's actions menu, so a note that's often edited and happens to have a task box needn't keep coming up in `tasks`. "Not a checklist" is remembered too, or the automatic marking would bring the note back; "Mark as checklist" also starts a list in a note with no tasks yet. A mark set by hand is stored as an automatic one is; the difference is that nothing makes it again if it's lost.

- In Checklister, ⌥↩ on a list in `checklists` marks it as not a checklist. Alfred stays open and `checklists` runs again without it: the ⌥ connection, set not to close, goes to a Run Script connected back to `checklists`, which then has an empty query and the first result selected (see [What Alfred does on a rerun](#what-alfred-does-on-a-rerun)). Every list there is a checklist, so "Mark as checklist" is only in SnS's menu, which is where a note is marked again. So ⌥↩ is offered only for notes in SnS's notes folder, as ⌘↩ is: elsewhere nothing could undo it, and its ⌥ subtitle says so.
- Checklister owns the marks. Both ways in run `scripts/mark.js` with one argument, `on <id>` or `off <id>`, the ID last as it can contain spaces: the ⌥ Run Script, and the Run Script of the `mark` External Trigger, which SnS calls. They're two Run Scripts, as the trigger's mustn't go on to `checklists`, which would open Alfred.
- SnS reads the mark from `state.json` to offer the right one of the two: "Not a checklist" for a note marked as one, or with no mark and a task box; "Mark as checklist" otherwise. It offers either only while Checklister is installed and not disabled (`disabled` in its `info.plist`); otherwise its menu doesn't mention checklists.

The marks are kept in Checklister's own `state.json` in its data folder, by note ID, rather than in SnS's sidecars:

- Checklister never writes SnS's files. SnS's `updateMeta` reads, merges and writes a sidecar without the save lock, so a write from here at the moment a sticky window records its mode would lose one of the two.
- It works the same for notes folders that aren't SnS's, where there are no sidecars.
- It follows a change of notes folder, being keyed by ID.
- The cost: it's per Mac. An automatic mark rebuilds itself, so it matters only for a list emptied before another Mac's Checklister first saw it. A mark set by hand doesn't follow the notes to another Mac, which is more noticeable. IDs of deleted notes stay in the file, a few bytes each.

Every write to `state.json` reads it again just before writing (`setChecklistMarks`), and an automatic mark is added only to a note with none. So a mark set while `checklists` is parsing the notes isn't lost or undone, which matters for a mark set by hand, as the next run wouldn't make it again.

### Nested items and headings

```markdown
## Travel
- [ ] Trip
  - [ ] Book flights
  - [x] Pack
    Remember the adaptor
- [ ] Shop
  - milk
```

- Every task box is a result, in a flat list. A nested item's subtitle shows its parent's text, so it keeps its context when the query has filtered the parent out. Bullets without a box (`- milk`) and continuation lines aren't results; they belong to the item above them.
- An item's subtitle also shows the nearest heading above it: "Travel › Trip". A heading that's the note's title, its first block after any front matter, isn't a section: items under it have no heading, so their subtitle doesn't repeat the list's name and the query doesn't match it.
- The query matches the heading as well as the item's own text, with matches in the item's own text first, so `tasks travel` shows everything under Travel. The Add row still goes first when no item's own text matches.
- No rows for headings: a row that does nothing on ↩ would break ↩ ↓ ↩.
- Ticking changes only that box, not its parent or children, as in SnS's Preview and on GitHub.
- Items are ordered by the `done_order` setting, a popup in User Configuration (see [Where done items go](#where-done-items-go)), by whether each was done when `tasks` opened. So the order stays as it is while the results are showing, editing the query included, and a ticked item stays in place, with the selection on it, until `tasks` is next opened (see [What Alfred does on a rerun](#what-alfred-does-on-a-rerun)). An item that wasn't there when `tasks` opened (one just added) counts as open, so it goes where an open item there would.
- Counts ("3 of 7 completed") include nested boxes.
- A note with several sections is still one list.

### Where done items go

The `done_order` setting, "Where do 'Completed' tasks go?", chooses one of three orders, each one rule applied at every level. A tree can't be kept whole with every done item at the bottom too, and a mix of the two, nested items kept under their parents while top-level ones sink below every section, reads as neither.

- **Last in list** (`last`, the default): open items in document order, then done ones in document order, over the whole note. A nested item can end up apart from its parent, so its subtitle shows both: "Shopping › Hardware". An item just added goes after the open items.
- **Last within their section** (`section`): within each heading's section, open items then done ones, and within each item, its open children then its done ones, so every item stays under its parent and in its section. A done item with open items under it counts as open, as Clear done keeps it. Items before the first heading are a section of their own. A section is a run of items under headings with the same text, so two sections in a row with one name count as one. An item just added goes after the open items of the last section, as Add puts it there.
- **Original position** (`document`): document order. Done items stand out only by their icon (see [Other features](#other-features)). An item just added goes where it is in the note.

In the last two, an item stays under its parent, so with an empty query its title is indented, one "› " for each task it's under ("› Hose"), and its subtitle shows only the heading. A list item with no box isn't a row, so one between an item and the task it's under stays in the subtitle ("Hardware › Garden"). With a query, rows are filtered and the parent may be gone, so there's no indent and the subtitle shows "Heading › Parent" as in the first. In a flat list with no headings, the first two give the same order.

Headings aren't rows, so in the second order a section's done items sit just above the next section's open ones, told apart by their subtitles. If that reads badly in use, heading rows can be looked at again (see adding to a section, under [Open questions](#open-questions)).

### Other features

- **Untick all**, for lists that are reused (packing, a weekly shop), and **Clear done items**, which deletes each done item as ⌥↩ does, but skips a done item that still has open items under it. They're the last two rows of `tasks`, Clear done last, so ↑ from the first result reaches them, shown only with an empty query, and each only when it acts on two items or more, as for one, ↩ or ⌥↩ on that item does the same. Each works on the items done when it runs, so ↩ pressed again before the results rerun finds none. In `checklists`, as modifiers on a list, they'd act on items out of sight, the list's count wouldn't update as Alfred doesn't rerun it, and its modifiers are wanted for sticking and marking.
- ⌘↩ on a list in `checklists` sticks it to the desktop, through SnS's `stick` External Trigger, whose argument is the note ID. It's offered only when the notes folder is SnS's, as SnS finds the note there; otherwise the ⌘ subtitle says why not.
- Icons of its own, from Lucide, with its licence in `icons/`: an open item is a grey `square` and a done one a sage `square-check`; Untick all is a `list-restart` in the workflow icon's apricot, and Clear done a muted red `list-x`, as it deletes; the Add row and an empty list's row are a blue `circle-plus`; a list without a badge is a grey `list-checks`, and No checklists yet a grey `list`; the error rows (This checklist has gone, and the notes folder's errors) are a red `triangle-alert`. A coloured icon is one PNG for light and dark themes, in a mid-tone that reads on both. A grey one has a version for each, picked by whether Alfred's theme is dark (decided as in [Badges from Scratch'n'Stick](#badges-from-scratchnstick)), as one opaque grey vanishes where a translucent theme shows something of the same brightness behind it. The greys are macOS's secondary label colour, black at 50% opacity in light and white at 55% in dark: being see-through, they keep their contrast with whatever is behind. A done item is told apart by colour rather than drawn lighter: a pale icon that recedes on a light theme is the brightest thing in its row on a dark one.
- A list in `checklists` shows its note's badge from SnS, or for a note with no icon, the list icon in its colour (see [Badges from Scratch'n'Stick](#badges-from-scratchnstick)).
- `skipknowledge` and `uid`s on results, as in SnS's `scratch`, so Alfred's learning doesn't reorder items.

Out of scope: due dates, priorities and reminders, which would make it a task manager.

## Keyword limits

A keyword is an object in `info.plist`, so the user can't create keywords at runtime (for example one per list). The text of a fixed keyword can be a User Configuration setting (`{var:…}`), as SnS's keywords are. User Configuration popups have fixed values, so a list can't be chosen from a list of notes in the Configuration sheet.

Between them, `tasks` and a picker sorted by last edited and filtered by the query are about as fast as a per-list keyword: `tasks` opens the most recently edited list, and `checklists gro ↩` opens Groceries.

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

Pressed by hand, ⌥↩ on its own connection (`modifiers` 524288, also set not to close) deleted the item, with Alfred staying open. A posted ⌥↩ reaches Alfred as a plain ↩, whether the Option flag is set on posted key events (with Option key down and up around them) or sent by System Events' `key code 36 using option down`, so ⌥↩ is checked by hand.

Ticking, deleting and adding use **A**. An add then goes on as in B, as its query, the new item's text, would otherwise filter the list down to that item: `action.js` sets the variable `added`, "1" after an add and empty otherwise, and a Conditional on it after the ↩ Run Script connects back to `tasks` itself, which runs again at once with an empty query and the first result selected, keeping its `list` and `order` (see [What Alfred does on a rerun](#what-alfred-does-on-a-rerun)). A tick ends at the Conditional, so it keeps the query and the selection. Going from `checklists` to `tasks` chains one Script Filter to the other, through a Conditional but no Run Script. Alfred doesn't run the Script Filter again after the action, so how quickly a tick shows depends on the `rerun` interval (0.1 to 5 s). The rerun needs to be short (0.1–0.2 s), and so every run must be cheap. Most runs find nothing changed, so a zsh wrapper prints the last output again and `osascript` (about 25 ms to start on an M4 Pro, more on older Macs) runs only after a change (see [The rerun cache](#the-rerun-cache)). Reruns only happen while the results are showing.

Each item's `uid` must stay the same when other lines move: the prototype used line numbers, so after a delete the selection went to the item that took over the deleted one's line. A hash of the item's heading, parent and text, numbered when they repeat, keeps it. The hash leaves out the box, so ticking an item keeps its `uid`.

### What Alfred does on a rerun

Found by posting keys to test Script Filters (see [Testing in Alfred](#testing-in-alfred)):

- **The selection follows the selected result's `uid`** to wherever it is in the new results, except when the first result is selected, where the selection stays on the first result. So with done items sorted last on every run, ticking any item but the first sends the selection to the bottom.
- **When the selected `uid` is gone** from the new results, the selection goes to the first result. A done item can't be given a `uid` of its own to avoid the above.
- **↑ on the first result** wraps to the last when the cursor is at the end of the query, as it is after typing the keyword or choosing a list in `checklists`. When Alfred opens with its last query shown and selected, ↑ goes back through the query history instead.
- **A Script Filter's own top-level `variables`** come back to it on every rerun, after an action on a `vitoclose` connection, when the query is edited, and when its own action connects back to it. They're cleared when Alfred is opened again.
- **A result's `variables`** reach a Script Filter chained after it, and stay through its reruns, but are gone after an action from it on a `vitoclose` connection.
- **A result's `arg`** becomes the query of a Script Filter chained after it, shown in Alfred's query field.
- **A Conditional between two chained Script Filters** changes neither: the result's `variables` and empty `arg` reach the second as they would directly.
- **A Script Filter that its own action connects back to** (through a Run Script on a `vitoclose` connection) runs again at once, with the Run Script's `arg` as its query. The query field shows only that, without the keyword, with the workflow's icon at the right, and the selection goes to the first result.

So:

- `tasks` keeps its order in its own `variables` (`order`: `done:` and the `uid`s of the items that were done when it opened, joined with `,`), and each run sorts by those rather than by the boxes as they are. It's taken from the note on a run without it, which is when `tasks` opens. The `uid`s of items that have gone stay in it, so an item put back by undo returns to its place. With the order kept, ↓ ↩ ↓ ↩ ticked the second item and then the third.
- `tasks` keeps the list's ID in its own `variables` (`list`).
- A list result in `checklists` has an empty `arg`.

## Relationship to Scratch'n'Stick

Checklister is a separate workflow, not part of SnS: SnS stays focused, the two are released separately, people who don't want checklists don't get its keywords, and it can be offered on its own, including for Markdown folders that aren't SnS's.

What it costs:

- It depends on parts of SnS that are internal to it, which become an interface between the two workflows. They rarely change. SnS's developer notes list them (see [What it relies on in SnS](#what-it-relies-on-in-sns)), so a change to SnS shows up as a change to that list.
- SnS's quick view can't be opened seamlessly from here: that needs a Script Filter connected straight to SnS's Alfred UI object, inside SnS. A quick view opened while Alfred's window is hidden also closes at once. Sticky windows are fine, through the `stick` trigger.
- An old SnS, or none, has to be handled (see [SnS versions](#sns-versions)).
- SnS has to look for Checklister in turn, to decide whether its sticky windows check for changes on a timer (see [Live updates in SnS's sticky notes](#live-updates-in-snss-sticky-notes)) and whether its actions menu offers marking (see [What SnS relies on in Checklister](#what-sns-relies-on-in-checklister)).

### What it relies on in SnS

SnS's developer notes list what Checklister relies on, under [Other workflows](../../release/scratch-n-stick/DEVELOPMENT.md#other-workflows). What follows from it here:

- SnS renames a note's file when its title changes, so Checklister keeps a note's ID and finds its file again for each action. New notes must follow the same rules.
- Saves that skip unchanged text keep "last edited" meaningful.
- Preview finds task boxes with markdown-it, so a task box inside a code fence isn't one. Checklister uses the same parser so the two never disagree.

### What SnS relies on in Checklister

SnS's actions menu marks notes through Checklister (see [Marking by hand](#which-notes-are-checklists)), so these are an interface the other way. A change to one needs a matching change in SnS, and the copies of SnS people have installed still expect the old behaviour.

- The bundle ID, `net.smithnz.carl.checklister`, by which SnS finds Checklister's `info.plist` (whether it's installed, and its `disabled` key) and its data folder.
- The `mark` External Trigger, and its argument, `on <id>` or `off <id>`.
- `state.json` in the data folder: `checklists`, by note ID, `true` for a note marked as a checklist and `false` for one marked as not. A note with no mark is a checklist once it has a task box.

### Badges from Scratch'n'Stick

A list in `checklists` has its note's badge from SnS's results (its icon on its colour), so it looks the same in both. A note with no icon has a dot in SnS; here it has the list icon drawn in its colour instead, so every row still reads as a checklist: in the tint on a dark Alfred theme, and in the control colour on a light one, where the tint is too pale to see. Whether the theme is dark is decided as SnS decides it for its quick views (see SnS's [Which appearance](../../release/scratch-n-stick/dev/docs/colours-and-icons.md#the-images)), as an SVG's `prefers-color-scheme` is ignored in a result icon.

- Badges aren't drawn here: Checklister uses the files SnS has drawn into `icons/` in its cache folder (see SnS's [What ships and what's made on demand](../../release/scratch-n-stick/dev/docs/colours-and-icons.md#what-ships-and-whats-made-on-demand)), found by name.
- A note's sidecar (`.scratchnstick/<id>.json`, read only) gives its `colour` slot and `icon`. A slot that isn't one, or none, is SnS's `default_colour`, or slot 1.
- The slot's colours are the hex colours in SnS's `colour_<slot>` setting, the tint and then the control colour: from SnS's `prefs.plist`, which holds only settings changed from their defaults, else the default in SnS's `info.plist`, so a customised palette is read as SnS reads it, with no copy of the default colours here. A setting with only a tint has its control colour worked out by SnS, which Checklister reads from the name of any badge or dot SnS has drawn in that tint rather than working it out again.
- The badge is the first file named `badge-<icon>-<tint>-….svg`. The rest of the name (the control colour, the Lucide version, a hash of SnS's drawing code) is left as a wildcard.
- The coloured list icon is Lucide's `list-checks`, as the grey list icons draw it, in an SVG in Checklister's cache, `icons/list-<colour>.svg`, written whenever it isn't what the code draws, so a change to the drawing needs no new name. A few hundred bytes each, they aren't swept.
- SnS draws a badge when a result needs it, not when an icon is chosen in a window, so an icon that hasn't been in SnS's results yet in that colour shows as the coloured list icon until it has. The grey list icon is for macOS 12, which can't read SVG (and where SnS draws no badges), a palette slot SnS can't read, a tint-only colour SnS hasn't drawn anything in on a light theme, and notes folders that aren't SnS's.
- The sidecars' folder and SnS's `icons/` folder are among the paths the rerun cache stamps (see [The rerun cache](#the-rerun-cache)), so a new colour or icon, or a badge SnS has just drawn, shows the next time `checklists` opens.
- Reading the settings and one sidecar per list takes about 3 ms for a handful of lists.

### Sharing code

The rules Checklister and SnS must agree on exactly live in files in the repo's `shared/scripts/`, copied into both workflows by `bin/wf sync-scripts`:

- Note IDs, filenames, finding a note's file, and titles: `note-files.js`. Filenames follow titles, so Checklister names lists as SnS does. Titles split a long line with `splitTitleLine`, from SnS's tuned rules in `text-rules.js`, which is shared whole: it stands alone, and its other rules share helpers with that one.
- Atomic saving and the save lock's file lock: `note-saving.js`, with `writeFileAtomically`, `takeFileLock` and `releaseFileLock`. Each workflow finds the lock's path itself: Checklister takes SnS's, `locks/save` in SnS's cache folder, whenever SnS is installed, so the two never save at once.
- markdown-it itself, so both parse with the same version: each workflow's `vendor/markdown-it/` has the shared `markdown-it.umd.min.js`, with its `LICENSE` and `VERSION`.
- Task boxes: `note-tasks.js`, with `noteTaskParser` (markdown-it with Preview's options and the task rule), `noteTaskLine` and `toggleNoteTask`.

Finding the notes folder isn't shared, as Checklister finds it differently (see [Finding the notes folder](#finding-the-notes-folder)), nor is the rest of SnS's note store (trash, the sidecar sweep, the examples) or anything about windows.

Each piece moves out of SnS's `lib.js` when Checklister first needs it, so the boundary follows what Checklister actually uses. A shared file has to run on its own in either workflow: SnS's `noteStore` reaches its notes folder and save lock through SnS's workflow variables, so those become arguments. SnS loads the new file beside `lib.js` with `loadLib`, and each move lands with SnS's `dev/test-storage.sh`, `dev/test-list.sh` and `dev/test-window.sh` passing, as SnS is live in Alfred. Users never see the move, as each workflow ships its own copy, so it doesn't affect the minimum SnS version.

### Finding the notes folder

In order:

1. The folder in Checklister's own User Configuration setting, if set.
2. SnS's notes folder, if SnS is installed (enabled or not): found by looking for SnS's bundle ID in `$alfred_preferences/workflows/*/info.plist`, then reading `notes_folder` from its `prefs.plist`. Searching every workflow on each run is slow, so the folder SnS was found in is cached and checked on each run.
3. Checklister's own data folder.

A change of folder needs nothing of its own. Notes are never moved, as in SnS (see SnS's [Changing the notes folder](../../release/scratch-n-stick/dev/docs/storage.md#changing-the-notes-folder)); marks are kept by note ID, so they follow notes the user moves; and the rerun cache stamps the folder, so the new one shows at once. Checklister's own folder holds lists only if they were put there by hand, as Checklister can't make a note, so a row saying where earlier lists are waits for [New checklists](#open-questions).

### SnS versions

An SnS older than the first version that handles changes made elsewhere (see [Live updates in SnS's sticky notes](#live-updates-in-snss-sticky-notes)) doesn't break anything outright, but its sticky windows don't update, and one in Edit can save over a change made here. So while the installed SnS's `version` is older than `SNS_MIN_VERSION` in `lib.js`, `checklists` starts with a row saying it needs updating.

- The minimum is 1.1.0, SnS's first release after 1.0.1, so Checklister is released after it, with the constant changed if that release gets another number.
- Versions are compared by their numbers alone, so a pre-release of the minimum counts as the minimum. With no SnS there's no row, as Checklister works on its own; a disabled SnS still gets one, as its sticky notes can be open.
- The row is first, so it's seen. It costs only `checklists ↩` with an empty query opening the first list, which `tasks` does anyway, and Alfred filters it out once the query doesn't match its title.
- ↩ on it opens SnS's readme in the repo, which links to the latest download: the row sets the variable `open` to `sns-update`, and the Conditional after `checklists` sends it to an Open URL rather than on to `tasks`. The URL is SnS's folder in the repo, so it changes if SnS moves to `gallery/`. ⌘ and ⌥ do nothing on it.
- An update rewrites SnS's `info.plist`, which is among the paths the rerun cache stamps, so the row goes the next time `checklists` opens.

## Live updates in SnS's sticky notes

SnS's windows handle a note changed elsewhere, with no signal from Checklister: every save checks the file first and, if it changed, asks in a bar whether to keep the saved copy or the window's text; and while Checklister is installed (SnS looks for its bundle ID, `net.smithnz.carl.checklister`), sticky windows get a 5-second pulse that shows a change made here, or closes the window when its note is deleted. See SnS's [Changes made elsewhere](../../release/scratch-n-stick/dev/docs/windows.md#changes-made-elsewhere).

## Structure

JXA, as in SnS, for the shared code and markdown-it, with zsh for the cheap rerun check. Scripts load each other with `loadLib`, as SnS's do (see SnS's [Loading lib.js](../../release/scratch-n-stick/DEVELOPMENT.md#loading-libjs)).

Turning a note into results is kept apart from everything else, as it will change most while the workflow is built: plain functions with no file access and no ObjC, tested without Alfred.

- `scripts/model.js`: `parseChecklist(text, md)`, a note's items as data (text, done, line, line range, depth, how many list items are inside it, parent, heading, `uid`; its comment says what each holds). markdown-it is passed in, set up by `noteTaskParser`, and the task rule marks each task's list item, which the model reads. An item that runs on over several lines has them joined with a space, as Preview shows it; its parent is the list item it's inside, with a box or not; its range leaves out the blank lines markdown-it gives it after its last line.
- `scripts/results.js`: `listResults(lists, cantStick, snsUpdate)` and `itemResults(list, query, order, doneOrder)`, Alfred's items: the order and the indent, matching the tasks (as SnS's: every word, anywhere in a word, ignoring case and accents), subtitles, the Add, Untick all, Clear done and SnS update rows, the ⌥ subtitles, and a list's ⌥↩ `arg` for `mark.js`. Item text, headings and parents are shown cleaned of Markdown with SnS's `cleanInlineMarkdown`. An item's `arg` is JSON, `{ list, uid, text, done }`, with `done` as shown; the Add row's is `{ list, add }`. `checklistAddText` decides whether there's an Add row, for the action too.
- `scripts/edits.js`: toggle, delete, add, untick all and clear done, each from a note's text and model to its new text. A delete also returns the lines it removed and where, which put back give the note as it was.

Around them:

- `scripts/lib.js`: finding the notes folder, reading the notes, the lists' badges from SnS, whether SnS needs updating, `state.json`, and saving under the save lock.
- `scripts/filter.sh` and `filter.js`: both Script Filters, `filter.sh lists` and `filter.sh tasks`. The zsh wrapper prints the last output again while nothing it depends on has changed (see [The rerun cache](#the-rerun-cache)). Otherwise `filter.js` runs, marks any new checklists, and prints the results with the variables (see [What Alfred does on a rerun](#what-alfred-does-on-a-rerun)). For `checklists` it parses only the notes that are marked or have a line matching `noteTaskLine()`; for `tasks`, only the one note.
- `scripts/action.js <verb>`: ↩ (`enter`, which ticks, or adds from the Add row, or unticks all or clears done from theirs) and ⌥↩ (`delete`), with a result's `arg`. It takes the save lock, then finds the note's file from the ID and the item from its `uid`, does nothing if the item has gone, its text has changed or it's no longer as shown, applies the edit and saves, all under the lock, so a sticky window's checked save can't be lost. If the lock is held for 2 s it gives up, as all that loses is a keypress (SnS saves without the lock then, as giving up would lose typing). The lock is SnS's whenever SnS is installed, else Checklister's own. Errors go to stderr, for Alfred's debugger, as Alfred stays open. It prints the variable `added` for the Conditional after it (see [Keeping Alfred open after ↩](#keeping-alfred-open-after-)).
- `scripts/mark.js "on|off <id>"`: sets a note's mark in `state.json`, for ⌥↩ on a list and the `mark` trigger (see [Which notes are checklists](#which-notes-are-checklists)). It loads only `lib.js` and `note-files.js`, and prints nothing, so `checklists` runs again with an empty query.
- The shared copies (see [Sharing code](#sharing-code)), and markdown-it in `vendor/`.
- `info.plist`: the two keywords' Script Filters (inline zsh running `filter.sh lists` or `filter.sh tasks "$1"`, as an external script can't be given the mode), with `checklists` connected to `tasks` through a Conditional on `open`, whose other output is an Open URL for the SnS update row; in `tasks`, a Run Script on a `vitoclose` connection for ↩, with a Conditional on `added` after it connected back to `tasks`, and another for ⌥↩; for ⌘↩ in `checklists`, a Call External Trigger aimed at SnS's `stick`; for ⌥↩ there, a Run Script on a `vitoclose` connection running `mark.js`, connected back to `checklists`; and the `mark` External Trigger, with a Run Script of its own running `mark.js`.
- `dev/fixtures/`: sample notes, each beside the items expected (`<name>.model.json`) and, for some, the `tasks` results expected (`<name>.results.json`) for the cases in `<name>.queries.json`: queries, and ticking or adding an item with the order kept, each with the default `done_order` or one of the others. The notes are also the lists for the `checklists` results (`lists.results.json`), and `sns-update.results.json` has version comparisons and the SnS update row. `dev/test-results.sh` checks them through `osascript`, so a change shows as a diff (`-u` writes them as they are). `dev/bench-filter.sh` times the Script Filters (see [The rerun cache](#the-rerun-cache)). `dev/` is listed in `.wfignore`, as in SnS, so it isn't built.
- `dev/icon.svg`: the source of the workflow's icon, edited by hand: a checklist on SnS's slate tile, two items ticked and one open, the boxes in apricot (`#E59A5C`, shading gently to `#DA8C4E`) and the writing in the slate's grey ink. The tile and its gradient are copied from SnS's `dev/slate.svg`, so a change to one is made in the other by hand. `icon.png`, 512 px, is rendered from it with `rsvg-convert -w 512 -h 512 dev/icon.svg -o icon.png`, as SnS's icons are (see [The workflow's own images](../../release/scratch-n-stick/dev/docs/colours-and-icons.md#the-workflows-own-images)).
- `dev/make-icons.sh`: draws the result icons in `icons/`, 256 px, each in the colour it lists, from Lucide's sources in `dev/lucide/` (lucide-static 1.80.0, as SnS's), with `rsvg-convert`.

### Parsing cost

A whole `checklists` run grows with the folder, from 0.06 s with 6 notes to 0.9 s with 2,000 on an M4 Pro, warm (1.9 s cold); see the table in [The rerun cache](#the-rerun-cache). Loading markdown-it takes about 5 ms; parsing a note about 0.6 ms; checking every note against `noteTaskLine()` first, under 10 ms for 2,000, and it halves the parsing. As Alfred filters the lists, this is paid once each time `checklists` opens, not per keystroke, so there's no cache of parsed notes. If opening it is slow on an older Mac with a large folder, one can be added, keyed by each note's modification time.

### The rerun cache

`filter.sh` keeps each keyword's last output in `filter-<mode>` in the cache folder, and prints it again, without starting `osascript`, while both of these are unchanged:

- **What it was made for**: the mode, the query, the variables `list` and `order`, Checklister's `done_order` and `notes_folder` settings, Alfred's theme (`alfred_theme`), which decides the shade of the coloured list icons and which grey icons are used, and Checklister's version (`alfred_workflow_version`), so an update shows at once. Editing Checklister's scripts doesn't change the key, so when testing a change in Alfred, delete the cached output first (see [Testing in Alfred](#testing-in-alfred)).
- **A stamp of the modification times** of the paths `filter.js` reported depending on, with the name and time of the newest note in the notes folder. The paths are the notes folder, `state.json`, Alfred's workflows folder, SnS's `prefs.plist`, the sidecars' folder, SnS's result icons' folder and SnS's `info.plist`, so a change of notes folder, of whether SnS can stick the lists, of marks, of a list's badge, or of SnS's version shows too. The folder's time changes when a note is added, removed or renamed, and on every save by SnS or Checklister, which save by renaming a temporary file into place; the newest note's catches an editor saving in place.

zsh's `zstat` gives whole seconds, so ↩ ↓ ↩ within a second can leave every time the same. A cache is only used once all the times in its stamp are older than the second it was made, as Git does for its index, so the reruns in the second after a change run `filter.js`. The stamp is taken before `filter.js` reads anything, so a change during a run shows at the next. An edit that leaves a note older than the newest note isn't seen: only a tool setting times back would do that, and sync tools replace files by renaming them.

`tasks` reruns every 0.2 s, about 5 runs a second, most finding nothing changed. Measured with `dev/bench-filter.sh` on an M4 Pro, warm, with notes copied from SnS's examples, a third of them with tasks:

| Notes | `checklists` opening | again, cached | `tasks` rerun, uncached | cached | after a change |
| ----- | ------ | ------- | ----- | ------ | ----- |
| 6     | 61 ms  | 3.9 ms  | 56 ms | 4.1 ms | 61 ms |
| 100   | 99 ms  | 4.9 ms  | 57 ms | 4.3 ms | 61 ms |
| 500   | 264 ms | 6.6 ms  | 69 ms | 6.8 ms | 69 ms |
| 2,000 | 930 ms | 11 ms   | 63 ms | 8.7 ms | 73 ms |

So `tasks` showing takes about 2–4% of a core rather than 30%, and a run after a change costs about 5–10 ms more than an uncached one, for the stamp and the wrapper. `checklists` gains only when it's opened again with nothing changed, as Alfred filters it (see [Filtering the lists](#filtering-the-lists)).

### Testing in Alfred

Temporary objects in Checklister's `info.plist` show what Alfred does, with nothing left behind: back `info.plist` up to the scratchpad, add Script Filters and Run Scripts with inline zsh (`type` 5) that log to `$alfred_workflow_cache`, with `plutil -replace objects -json …` (and `connections`, `uidata`), reload the workflow, then restore the backup, reload again and check `git diff`. A JXA script drives Alfred: `Application("com.runningwithcrayons.Alfred").search("<keyword> ")` opens it, and keys are posted with `CGEventCreateKeyboardEvent`, `CGEventSetFlags(e, 0)` and `CGEventPost(kCGHIDEventTap, e)` (↩ 36, ↓ 125, ↑ 126, Esc 53, ⌫ 51). Wait about a second after opening and after each action before the next key; a run whose first keys landed before Alfred was ready logs nothing and is simply run again. `search()` opens Alfred with the query selected, so ↑ there goes through the query history, not to the last result: check ↑ by hand.

After editing Checklister's scripts, delete `filter-lists` and `filter-tasks` in `~/Library/Caches/com.runningwithcrayons.Alfred/Workflow Data/net.smithnz.carl.checklister/`, or Alfred can show the old code's output until a note changes (see [The rerun cache](#the-rerun-cache)).

## Build plan

Each step is one change for review, with its tests passing, and isn't committed until it's been reviewed.

1. **The model** (done). The task code in `shared/scripts/note-tasks.js`, with SnS loading it; then `model.js`, `dev/fixtures/` and `dev/test-results.sh` for it.
2. **The results** (done; the Script Filters run `filter.js` directly until step 4). Move note IDs and filenames, and finding a note's file, into `shared/scripts/`. Then `results.js`, `lib.js` (the notes folder: Checklister's setting, else SnS's, else its own; `state.json` with the automatic marks) and `filter.js`, called directly by the Script Filters for now: both keywords, the chaining with `list` and the empty `arg`, the order kept in `order`, filtering, and the Add row. Fixtures for the results.
3. **The actions** (done; `tasks` reruns every second until step 4). Move atomic saving and the save lock into `shared/scripts/`. Then `edits.js` and `action.js`: toggle, delete and add on `vitoclose` connections. Check ↩ ↓ ↩ and ⌥↩ in Alfred, and ↩ on a list in `checklists` reaching `tasks` with an empty query.
4. **The rerun** (done). `filter.sh` and its cached output, with a 0.2 s rerun, measuring a run with nothing changed and one after a change; Alfred filters the `checklists` results.
5. **The other features** (done; undo is under [Open questions](#open-questions)). Untick all and Clear done, and ⌘↩ in `checklists` to stick a list.
6. **Where done items go** (done): the `done_order` setting and its three orders, with the indent, results fixtures for each order, and where an item added while the results show goes in each (see [Where done items go](#where-done-items-go)).
7. **Marking by hand** (done), in two changes: in Checklister, `mark.js`, the `mark` trigger and ⌥↩ on a list in `checklists`, with `state.json` read again before each write; then in SnS's actions menu, offered while Checklister is installed and enabled, with SnS's tests and its list of what it relies on in Checklister.
8. **The SnS version warning, and notes folders that aren't SnS's** (done).
9. **UI design**, once everything else is built:
   - The result icons (done).
   - The workflow's own icon (done): `icon.png`, from `dev/icon.svg`.
   - The wording and formatting of every row: titles, subtitles (counts, the heading and parent shown with an item), ⌥ subtitles, the Add, Untick all, Clear done and error rows, and the User Configuration labels.
10. `DEVELOPMENT.md` and the user guide in `README.md`, from this file.

Steps 1 to 4 make a usable Checklister.

## Open questions

- **Rerun.** The interval: 0.2 s, which 0.1 s would halve the wait for, at twice the runs. Option B would show a tick at once rather than at the next rerun, and could keep the query, as a chained Script Filter takes the incoming `arg` as its query, but its selection would still move to the top.
- **Undo** after ⌥↩, Clear done and Untick all, each a keypress that loses more than one keypress puts back. The likely shape: `action.js` keeps the note's text before and after a change in `undo.json` in the cache, and `tasks` shows an Undo row at the top of that list while the note is still exactly the text after, so it never undoes over a later change; ↩ on it saves the text before. No timer, as a row that vanishes as ↩ is pressed sends ↩ to the first item; `tasks` opening removes the record, so it doesn't outlive the results it was made in. `undo.json` is one of the paths `filter.js` reports, so the cache sees it come and go. After any of the three actions the selected row has gone and the selection goes to the first result, the Undo row. An Undo row for ⌥↩ given the deleted item's `uid` would hand the selection back to the item when it returns.
- **The Add row** when the query matches items: where it sits, or whether it shows at all.
- **Adding to a section or under an item**: Add puts items at the top level after the last task, which in a note with sections is the last section. Perhaps `tasks Hardware › nails`.
- **Editing an item's text**: a stacked Alfred UI text input filled with the text, or `autocomplete` putting the text in the query, with an Update row.
- **New checklists**: `checklists Packing` with no matching list offering "New checklist: Packing", named as SnS names notes. The script doesn't see the query while Alfred filters the lists (see [Filtering the lists](#filtering-the-lists)), so this would need the script to filter them again, or another way in. `tasks milk` with no checklists yet could start one the same way. In Checklister's own notes folder, the first one creates the folder, which `checklistNotesFolder` doesn't. Lists made there stay there when SnS's folder, or one set in Checklister, takes over, so this would also bring a row saying where they are, as SnS has for its default folder, with Checklister recording the folder it last used, as SnS does.
- **Reordering**: Alfred results can't be dragged; at most a "Move to top".
- **Pushing changes to windows**: Alfred UI has no way for anything outside a window to send it an action. A request to Alfred's developer for one (say, an AppleScript command or External Trigger output that sends actions to the open UI with a given bundle path) would let a sticky note update the moment Checklister changes it; it's not yet in the repo's `Alfred requests.md`.
- **More ways in**: an "Add to checklist" Universal Action on selected text, and a hotkey for `tasks`.
- **Going back from `tasks` to the lists**: Esc can't, as Alfred closes the window on Esc without telling the workflow, and it keeps no history of chained Script Filters. Untested ways: one Script Filter for both, where a list's `autocomplete` puts `<title> › ` in the query and ⌫ past the `›` shows the lists again (the list is then named by text in the query, so its ID would have to be kept in the variables); or a modifier (⌃↩) or a row in `tasks` that goes back to `checklists`, by a connection or through an External Trigger if the editor won't loop (does the window stay open, and what happens to the query?).
