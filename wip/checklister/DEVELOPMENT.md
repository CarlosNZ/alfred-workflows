# Checklister

Developer notes. Ticks, adds and deletes the items of checklists (`- [ ]` task lists) in Markdown notes from Alfred's results, with the keyboard alone. It's a companion to [Scratch'n'Stick](../../release/scratch-n-stick/DEVELOPMENT.md) (SnS): its checklists are SnS's notes, and SnS's sticky notes show changes made here.

This file is the overview: what the workflow does, how its parts fit together, and how to test it. The details are in topic files in [`dev/docs/`](dev/docs/), listed under [Detailed notes](#detailed-notes). The user guide, `README.md`, is still to write.

## What it does

The aim is as few steps as possible to tick, add or delete an item: ideally a keyword, an optional few letters, and ↩, without having to choose a list first.

- **`checklists`** lists the checklists, most recently edited first, with "3 of 7 completed" in the subtitle, filtered by Alfred as the query is typed. ↩ opens a list's tasks in `tasks`; ⌘↩ sticks it to the desktop through SnS, or without SnS opens it in the default app; ⌥↩ marks it as not a checklist; ⌃↩ reveals it in Finder.
- **`tasks`** shows the tasks of the list chosen in `checklists`, or typed on its own, of the most recently edited checklist: one row per task box, nested ones included, filtered by the query. ↩ ticks or unticks an item and ⌥↩ deletes it, with Alfred staying open so the next item can be ticked straight away, and ⌘↩ sticks or opens its list, as in `checklists`. A query that isn't already an item gets **Add "\<text>"** as the last row: the only one when nothing matches, so `tasks buy milk ↩` adds an item in one step, and otherwise reached with ↑, so `tasks milk ↑ ↩` adds "milk" beside "Oat milk". With no query, **Untick all** and **Clear completed tasks** are the last rows.
- **`alltasks`** shows the tasks of every checklist, open ones first and completed ones last, filtered by the query. ↩, ⌘↩ and ⌥↩ work as in `tasks`, and with no query, **Clear completed tasks** is the last row, clearing every list.
- **Add to Checklist**, a Universal Action on text, shows the checklists in the order of `checklists`, each with `Add "<text>"` in its subtitle, filtered by Alfred as the query is typed; ↩ adds the text to that list as a task and closes Alfred.
- **A checklist** is any note with a task box, once Checklister has seen one in it; it stays one with every task removed. A note can be marked as a checklist or not by hand, here and in SnS's actions menu.
- **Where completed tasks go** is a setting: last in the list, last within their section, or where they are.
- **Open sticky notes** of a changed note show the change, through SnS.

Not a task manager: no due dates, priorities or reminders.

## Names

The workflow is **Checklister**, bundle ID `net.smithnz.carl.checklister`. Keywords: `checklists`, `tasks` and `alltasks`, all User Configuration (`keyword_lists`, `keyword_tasks`, `keyword_alltasks`). Universal Action: Add to Checklist. The rows say **task** and **completed** ("Clear 3 completed tasks"); the code says item and done.

## How it fits together

### Alfred objects

| Input | Runs | Leads to |
|---|---|---|
| Script Filter `{var:keyword_lists}` | `filter.sh lists` | ↩: a Conditional on `open`, which sends the SnS update row to an Open URL and everything else on to `tasks`. ⌘↩: the ⌘ Conditional. ⌥↩ (`vitoclose`): `mark.js`, connected back to `checklists`. ⌃↩: Reveal in Finder. |
| Script Filter `{var:keyword_tasks}` | `filter.sh tasks "$1"` | ↩ (`vitoclose`): `action.js enter`, then a Conditional on `added`, connected back to `tasks`. ⌥↩ (`vitoclose`): `action.js delete`. ⌘↩: the ⌘ Conditional. |
| Script Filter `{var:keyword_alltasks}` | `filter.sh all "$1"` | The same objects as `tasks`: ↩ (`vitoclose`) `action.js enter`, ⌥↩ (`vitoclose`) `action.js delete`, ⌘↩ the ⌘ Conditional. |
| Universal Action "Add to Checklist", on text and URLs | an Arg and Vars, which puts the text in the variable `add_text` and passes on an empty argument, then a Script Filter with no keyword running `filter.sh add` | ↩: `action.js enter`, which closes Alfred. |
| External Trigger `mark` | `mark.js` | Nothing: SnS's actions menu calls it. |
| Hotkeys, one for each keyword | the keyword's Script Filter | Left unassigned, for people to set. |

The ⌘ Conditional, on the variable `cmd`, sends `stick` to a Call External Trigger of SnS's `stick`, and anything else to Open File, which opens the note in the default app (see [Keys](dev/docs/results.md#keys)).

The Script Filters are inline zsh (`type` 5), as an external script file can't be given the mode. Why the connections are set not to close, and how `tasks` keeps its list and its order, is in [Keeping Alfred open](dev/docs/rerun.md).

### Scripts

JXA, as in SnS, for markdown-it and the code shared with SnS, with zsh for the cheap rerun check. Each script loads the files it needs with `loadLib`, as SnS's do (see SnS's [Loading lib.js](../../release/scratch-n-stick/DEVELOPMENT.md#loading-libjs)), so the same rules hold: one namespace for all functions, and no regular expression lookbehind.

Turning a note into results is kept apart from everything else, as plain functions with no file access and no ObjC, which `dev/test-results.sh` checks without Alfred: `model.js`, `results.js` and `edits.js`.

| Script | Does |
|---|---|
| `scripts/model.js` | `parseChecklist`: a note's items as data, from markdown-it's tokens (text, done, line range, depth, parent, heading, `uid`; its comment says what each holds). |
| `scripts/results.js` | Alfred's rows for the keywords: order, indent, matching, subtitles, and the Add, Untick all, Clear done and SnS update rows. |
| `scripts/edits.js` | Tick, delete, add, untick all and clear done, each from a note's text and model to its new text. |
| `scripts/lib.js` | Everything with file access: the notes folder, reading the notes, the lists' badges from SnS, whether SnS needs updating, `state.json`, the checklists cache for `alltasks` and Add to Checklist, and saving under the save lock. |
| `scripts/filter.sh` | zsh. The Script Filters: prints the last output again while nothing it depends on has changed, else runs `filter.js` (see [The rerun cache](dev/docs/rerun.md#the-rerun-cache)). |
| `scripts/filter.js` | The results for `lists`, `tasks`, `all` or `add` (the Universal Action), marking any new checklists first. |
| `scripts/action.js` | `enter` (↩) and `delete` (⌥↩) on a `tasks` row, or ↩ on an Add to Checklist row, from its `arg` (see [Editing notes](dev/docs/editing.md)). |
| `scripts/mark.js` | `on <id>` or `off <id>`: sets a note's mark in `state.json`, for ⌥↩ in `checklists` and the `mark` trigger. |
| `scripts/note-files.js`, `note-saving.js`, `note-tasks.js`, `text-rules.js` | Copies of the repo's shared scripts, used by SnS too: edit them in `shared/scripts/` (see [Shared code](dev/docs/scratch-n-stick.md#shared-code)). |

`vendor/markdown-it/` is markdown-it 15.0.3, whose `markdown-it.umd.min.js` is a copy of the repo's shared script. `icons/` holds the result icons and Lucide's licence.

### Where things are kept

| Path | What |
|---|---|
| Notes folder | Checklister's setting, else SnS's notes folder, else `$alfred_workflow_data/notes/` (see [Finding the notes folder](dev/docs/scratch-n-stick.md#finding-the-notes-folder)) |
| `$alfred_workflow_data/state.json` | `checklists`: each note's mark, by note ID (see [Which notes are checklists](dev/docs/results.md#which-notes-are-checklists)) |
| `$alfred_workflow_cache/filter-lists`, `filter-tasks`, `filter-all`, `filter-add` | Each Script Filter's last output, for the rerun cache |
| `$alfred_workflow_cache/checklists.json` | The checklists `alltasks` or Add to Checklist last read (see [The checklists cache](dev/docs/rerun.md#the-checklists-cache)) |
| `$alfred_workflow_cache/sns-workflow.json` | The folder SnS was last found in, so each run needn't search every workflow |
| `$alfred_workflow_cache/icons/list-<colour>.svg` | The list icon in a note's colour (see [Badges from Scratch'n'Stick](dev/docs/icons.md#badges-from-scratchnstick)) |
| `$alfred_workflow_cache/locks/save` | The save lock, used only while SnS isn't installed; otherwise SnS's |

### Other workflows

Checklister is a separate workflow rather than part of SnS: SnS stays focused, the two are released separately, people who don't want checklists don't get its keywords, and it works on Markdown folders that aren't SnS's. The cost is that each relies on parts of the other, which become an interface between them. How Checklister works with SnS (the shared code, the notes folder, old SnS versions, sticky notes showing changes) is in [Working with Scratch'n'Stick](dev/docs/scratch-n-stick.md).

What Checklister relies on in SnS is listed in SnS's notes, under [Other workflows](../../release/scratch-n-stick/DEVELOPMENT.md#other-workflows). In turn, SnS relies on these parts of Checklister, so a change to one needs a matching change in SnS, and the copies of SnS people have installed still expect the old behaviour:

- The bundle ID, `net.smithnz.carl.checklister`, by which SnS finds Checklister's `info.plist` (whether it's installed, and its `disabled` key) and its data folder.
- The `mark` External Trigger, and its argument, `on <id>` or `off <id>`.
- `state.json` in the data folder: `checklists`, by note ID, `true` for a note marked as a checklist and `false` for one marked as not. A note with no mark is a checklist once it has a task box.

## Configuration

User Configuration (saved in the gitignored `prefs.plist`):

| Variable | Type | Default | Notes |
|---|---|---|---|
| `keyword_lists` | text | `checklists` | |
| `keyword_tasks` | text | `tasks` | |
| `keyword_alltasks` | text | `alltasks` | |
| `done_order` | popup | `last` | "Where do 'Completed' tasks go?": `last`, `section` or `document` (see [Where done items go](dev/docs/results.md#where-done-items-go)) |
| `notes_folder` | folder picker | blank: SnS's notes folder, else the workflow's own | See [Finding the notes folder](dev/docs/scratch-n-stick.md#finding-the-notes-folder) |

## Detailed notes

- [Results](dev/docs/results.md): choosing a list, filtering the lists, which notes are checklists, nested items and headings, where done items go, the other rows, the keys, and all tasks.
- [Editing notes](dev/docs/editing.md): ticking, deleting, adding, Untick all and Clear done, and saving.
- [Keeping Alfred open](dev/docs/rerun.md): staying open after ↩, keeping the list and the order, the rerun cache, the checklists cache, and the cost of parsing.
- [Icons](dev/docs/icons.md): the result icons, badges from SnS, and the workflow's icon.
- [Working with Scratch'n'Stick](dev/docs/scratch-n-stick.md): shared code, finding the notes folder, working without SnS, SnS versions, and sticky notes showing changes.
- [Alfred behaviour](dev/docs/alfred-ui.md): undocumented behaviour of Alfred that the workflow relies on.
- [Planned](dev/docs/planned.md): features for after the first release, with what's known about each.

## Development and testing

### Tests

`dev/test-results.sh` checks `parseChecklist`, the results and the edits against the fixtures in `dev/fixtures/`: sample notes, each beside the items expected, and for some the `tasks` results for a set of cases (a query, or ticking, adding, Untick all or Clear done with the order kept, in each `done_order`) and the note after each edit. The notes are also the lists for the `checklists` results, and `sns-update.results.json` checks version comparisons and the SnS update row. Its comment says what each file holds. With `-u` it writes the expected files as they are, so a change shows in `git diff`.

Run it after any change to the scripts, and SnS's `dev/test-storage.sh`, `dev/test-list.sh` and `dev/test-window.sh` too after a change to a shared script, as well as the repo's `shared/test/note-tasks.sh` after one to `note-tasks.js`.

`dev/bench-filter.sh` times the Script Filters on folders of copies of SnS's example notes (see [The rerun cache](dev/docs/rerun.md#the-rerun-cache)).

### Testing in Alfred

- After editing the scripts, delete `filter-lists`, `filter-tasks`, `filter-all`, `filter-add` and `checklists.json` in `~/Library/Caches/com.runningwithcrayons.Alfred/Workflow Data/net.smithnz.carl.checklister/`: the rerun cache's key doesn't include the code, so Alfred can show the old code's output until a note changes.
- To see what Alfred does, add temporary objects to `info.plist`: back it up to the scratchpad, add Script Filters and Run Scripts with inline zsh that log to `$alfred_workflow_cache`, with `plutil -replace objects -json …` (and `connections`, `uidata`), reload the workflow, then restore the backup, reload again and check `git diff`.
- To drive Alfred, a JXA script opens it with `Application("com.runningwithcrayons.Alfred").search("<keyword> ")` and posts keys with `CGEventCreateKeyboardEvent`, `CGEventSetFlags(e, 0)` and `CGEventPost(kCGHIDEventTap, e)` (↩ 36, ↓ 125, ↑ 126, Esc 53, ⌫ 51). Wait about a second after opening and after each action; a run whose first keys landed before Alfred was ready logs nothing and is simply run again.
- Check ⌥↩, ⌘↩ and ⌃↩ by hand, as a posted modifier reaches Alfred as a plain ↩, and ↑ from the first result, as `search()` opens Alfred with the query selected, where ↑ goes through the query history (see [Alfred behaviour](dev/docs/alfred-ui.md)).
- Use throwaway notes, and ask before touching the user's own.

### Development files

Everything in `dev/` is development only (excluded from builds by `.wfignore`):

| Path | What |
|---|---|
| `dev/docs/` | These notes' topic files |
| `dev/test-results.sh`, `dev/fixtures/` | The tests |
| `dev/bench-filter.sh` | Times the Script Filters |
| `dev/docs-examples/` | Notes for the user guide's screenshots, installed with SnS's `dev/docs-examples.js`; its `_usage.md` says how, and which shot uses which note |
| `dev/make-icons.sh` | Draws the result icons in `icons/` (see [Icons](dev/docs/icons.md#the-result-icons)) |
| `dev/lucide/` | Lucide's source SVGs (`lucide-static` 1.80.0, as SnS's) |
| `dev/icon.svg` | The source of `icon.png` (see [The workflow's icon](dev/docs/icons.md#the-workflows-icon)) |

## Still to do

Before the first release:

- Write the user guide in `README.md`, then `bin/wf sync-readme checklister`.
- Release SnS 1.1.0 first, the first version whose windows handle changes made here, and change `SNS_MIN_VERSION` in `lib.js` if that release gets another number (see [Scratch'n'Stick versions](dev/docs/scratch-n-stick.md#scratchnstick-versions)).
- Check in use whether, in "Last within their section", a section's completed tasks just above the next section's open ones read badly without heading rows (see [Where done items go](dev/docs/results.md#where-done-items-go)).
- Check on an older Mac (in a UTM VM) how long `checklists` and `alltasks` take to open with a large notes folder, and how long a tick takes to show in `alltasks`; if it's slow, add a cache of parsed notes (see [Parsing cost](dev/docs/rerun.md#parsing-cost)). Check the grey list icons on macOS 12, which can't show SVG badges.

Later: see [Planned](dev/docs/planned.md) (undo, new checklists, and more).
