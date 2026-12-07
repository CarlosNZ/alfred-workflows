# Keeping Alfred open

How Alfred stays open after ↩ with the results catching up, how `tasks` and `alltasks` keep their list and order from run to run, and what makes the frequent reruns cheap. Part of Checklister's [developer notes](../../DEVELOPMENT.md). The Alfred behaviour this relies on is in [Alfred behaviour](alfred-ui.md).

## Keeping Alfred open after ↩

Ticking an item mustn't close Alfred. Every ↩ and ⌥ connection from `tasks` and `alltasks`, and the ⌥ one from `checklists`, has **Window Behaviour: "Don't close the Alfred Window on actioning result"** (`vitoclose: true` on the connection in `info.plist`), going to a Run Script. Alfred doesn't run the Script Filter again after the action, so the change shows at its next `rerun`, which `tasks` and `alltasks` set to 0.2 s. The selection stays on the item and the query is kept. ⌘, which brings a window or an app to the front, closes Alfred.

The other way, the Run Script connected on to a second Script Filter showing the list, shows the change at once, but moves the selection to the first result and empties the query, so ticking several items in a row doesn't work. It's used only where that's wanted:

- **After an add**, as its query, the new item's text, would otherwise filter the list down to that item. `action.js` sets the variable `added`, "1" after an add and empty otherwise, and a Conditional on it after the ↩ Run Script connects back to `tasks`, which runs again at once with an empty query and the first result selected, so the whole list shows with the new item in it and the next can be typed straight away. A tick ends at the Conditional.
- **After ⌥↩ in `checklists`**, which connects back to `checklists` without the list just marked as not a checklist.

The 0.2 s rerun means about 5 runs a second while `tasks` or `alltasks` is showing, so every run must be cheap: see [The rerun cache](#the-rerun-cache). Reruns happen only while the results are showing.

## Keeping the list and the order

`tasks` returns two variables in its own top-level `variables`, which Alfred gives back to it on every rerun, after an action on a `vitoclose` connection, when the query is edited, and when its own action connects back to it, until Alfred is opened again:

- `list`, the list's note ID, copied from the variable of the result chosen in `checklists`, which is gone after the first action.
- `order`: `done:` and the `uid`s of the items that were done when `tasks` opened, joined with `,`. It's taken from the note on a run without it, which is when `tasks` opens, and each run sorts by it rather than by the boxes as they are (see [Where done items go](results.md#where-done-items-go)). The `uid`s of items that have gone stay in it, so an item put back by undo would return to its place.

Without a kept order, the selection follows the ticked item's `uid` to wherever it sorts, the bottom with done items last, and a done item can't be given a new `uid` to stop that, as the selection then goes to the first result (see [What Alfred does on a rerun](alfred-ui.md#what-alfred-does-on-a-rerun)). With it, ↓ ↩ ↓ ↩ ticks the second item and then the third.

`alltasks` keeps its `order` in the same way, with no `list`, its items named with their note IDs, and the order of the lists too (see [All tasks](results.md#all-tasks)).

An item's `uid` must also stay the same when other lines move, or after a delete the selection goes to the item that took over the deleted one's line. So it's a hash of the item's heading, parent and text, numbered when they repeat, leaving out the box, so ticking an item keeps its `uid`.

## The rerun cache

`filter.sh` keeps each keyword's last output in `filter-<mode>` in the cache folder, and prints it again, without starting `osascript` (about 25 ms to start on an M4 Pro, more on older Macs), while both of these are unchanged:

- **What it was made for**: the mode, the query, the variables `add_text` (quoted, as it can have line breaks), `list` and `order`, the `done_order` and `notes_folder` settings, Alfred's theme (`alfred_theme`), which decides the badges' shade and which grey icons are used, and Checklister's version (`alfred_workflow_version`), so an update shows at once. Editing the scripts doesn't change the key (see [Testing in Alfred](../../DEVELOPMENT.md#testing-in-alfred)).
- **A stamp of the modification times** of the paths `filter.js` reported depending on, with the name and time of the newest note in the notes folder. The paths (`checklistInputPaths`) are the notes folder, `state.json`, Alfred's workflows folder, SnS's `prefs.plist`, its sidecars' folder, its result icons' folder and its `info.plist`, so a change of notes folder, of whether SnS can stick the lists, of marks, of a list's badge, or of SnS's version shows too. The folder's time changes when a note is added, removed or renamed, and on every save by SnS or Checklister, which save by renaming a temporary file into place; the newest note's catches an editor saving in place.

zsh's `zstat` gives whole seconds, so ↩ ↓ ↩ within a second can leave every time the same. A cache is only used once all the times in its stamp are older than the second it was made, as Git does for its index, so the reruns in the second after a change run `filter.js`. The stamp is taken before `filter.js` reads anything, so a change during a run shows at the next. An edit that leaves a note older than the newest note isn't seen: only a tool setting times back would do that, and sync tools replace files by renaming them.

Measured with `dev/bench-filter.sh` on an M4 Pro, warm, with notes copied from SnS's examples, a third of them with tasks:

| Notes | `checklists` opening | again, cached | `tasks` rerun, uncached | cached | after a change |
| ----- | ------ | ------- | ----- | ------ | ----- |
| 6     | 61 ms  | 3.9 ms  | 56 ms | 4.1 ms | 61 ms |
| 100   | 99 ms  | 4.9 ms  | 57 ms | 4.3 ms | 61 ms |
| 500   | 264 ms | 6.6 ms  | 69 ms | 6.8 ms | 69 ms |
| 2,000 | 930 ms | 11 ms   | 63 ms | 8.7 ms | 73 ms |

`alltasks`, measured in the same way, takes about as long as `checklists` to open (67 ms with 6 notes, 330 ms with 500, 980 ms with 2,000), and as long again after a change. A keystroke, which reuses the checklists (see [The checklists cache](#the-checklists-cache)), takes 65 ms, 77 ms and 98 ms. A cached rerun takes 4.5 ms with 6 notes and 12 ms with 500, but 33 ms with 2,000, as its output is then 1.7 MB: 3,000 rows from 670 checklists, which Alfred also reads 5 times a second.

So `tasks` showing takes about 2–4% of a core rather than 30%, and a run after a change costs about 5–10 ms more than an uncached one, for the stamp and the wrapper. `checklists` gains only when it's opened again with nothing changed, as Alfred filters it.

## The checklists cache

`alltasks` filters its own rows, so it runs on every keystroke, and each run would read every checklist (see [Parsing cost](#parsing-cost)). So `filter.js` keeps the checklists it read in `checklists.json` in the cache folder, with the stamp they were read under, and a keystroke reuses them while `filter.sh`'s stamp is the same, which leaves only the filtering and starting `osascript`.

- The stamp is the rerun cache's (see [The rerun cache](#the-rerun-cache)), passed from `filter.sh` in the variables `filter_stamp`, `filter_paths`, `filter_latest` and `filter_now`, and used only when it's of the paths `filter.js` reports. Its key is the stamp, those paths and Checklister's version, not the query, the order or the theme, which the rows are made from afresh each run.
- It's reused only once all the stamp's times are older than the second it was saved, as for the rerun cache, so the run after a change in that second reads the checklists again.
- It holds the checklists, not finished rows, as the rows also depend on `order` and the theme.
- A tick changes a note, so the run after it reads every checklist again. A cache of each note keyed by its modification time would read only that note, but checking every note's time on each keystroke costs more than the one stamp.
- Add to Checklist uses it too, as its rows need each list's items, to say which already have the text, but not the notes' text. Its Script Filter runs only when it opens, but the cache saves parsing every note each time it does.
- `tasks` doesn't use it: it parses only its one note, which costs less than reading the cache.

## Parsing cost

A whole `checklists` run grows with the folder, from 0.06 s with 6 notes to 0.9 s with 2,000 on an M4 Pro, warm (1.9 s cold). Loading markdown-it takes about 5 ms and parsing a note about 0.6 ms; checking every note against `noteTaskLine()` first takes under 10 ms for 2,000, and halves the parsing. As Alfred filters the lists, this is paid once each time `checklists` opens, not per keystroke, so there's no cache of parsed notes. `alltasks` pays it when it opens and after each change while it's showing, so after each tick, but not per keystroke (see [The checklists cache](#the-checklists-cache)). If either is slow on an older Mac with a large folder, a cache of parsed notes can be added, keyed by each note's modification time, so a run after a tick parses only the note that changed.
