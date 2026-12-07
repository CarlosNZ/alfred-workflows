# Results

The Script Filters' rows: which notes are lists, how a list is chosen, how its tasks are shown, the keys on each row, and the tasks of all lists in `alltasks`. Part of Checklister's [developer notes](../../DEVELOPMENT.md). What ↩ and ⌥↩ do to a note is in [Editing notes](editing.md).

## Choosing a list

`checklists` is connected to `tasks` through a Conditional that sends only the [SnS update row](scratch-n-stick.md#scratchnstick-versions) elsewhere. ↩ on a list passes its note ID as the result's variable `list`, with an empty `arg`, so `tasks` opens with an empty query for filtering the tasks. Without `list`, `tasks` takes the most recently edited checklist, by any edit, so `tasks` alone reaches the list in use. How `tasks` keeps `list` through its reruns is in [Keeping the list and the order](rerun.md#keeping-the-list-and-the-order).

- The list is passed by ID, so two lists with one title, or a title edited while the list is open, don't matter.
- From `tasks`, Esc closes Alfred and ⌫ doesn't go back to the lists; another list means typing `checklists` again.
- A keyword per list isn't possible: keywords are objects in `info.plist`, which the workflow can't add to at runtime, and a User Configuration popup's choices are fixed, so a list can't be picked in the Configuration sheet either. `tasks` and a picker sorted by last edited are about as quick: `tasks` opens the list in use, and `checklists gro ↩` opens Groceries.

## Filtering the lists

`checklists` has "Alfred filters results" on, with "word matching, any order" (`alfredfiltersresultsmatchmode` 2): every word of the query, in any order, each from the start of a word in the title, ignoring case and accents (see [Alfred behaviour](alfred-ui.md#filtering-results)). So its script runs once when it opens rather than on every keystroke, which with a large folder would mean parsing every checklist each time (see [Parsing cost](rerun.md#parsing-cost)). A query that matches no list shows Alfred's fallback searches, so there's no "No matching checklists" row.

`tasks` filters its own rows, as its Add row and its heading matches depend on the query: every word of the query, anywhere in a word, ignoring case and accents, as SnS searches.

## Which notes are checklists

A note becomes a checklist the first time Checklister finds a task box in it, and stays one with every task removed, so a daily list that's cleared out isn't lost. A checklist with no tasks stays in `checklists`, with the subtitle "No tasks", and opening it shows only "\<title> has no tasks", which a query turns into the Add row. SnS's welcome note, a tour of task boxes, is one.

**Marking by hand**, so a note that's often edited and happens to have a task box needn't keep coming up in `tasks`, or a list can be started in a note with no tasks yet:

- ⌥↩ on a list in `checklists` marks it as not a checklist. Alfred stays open and `checklists` runs again without it: the ⌥ connection, set not to close, goes to a Run Script of `mark.js` connected back to `checklists`, which then opens with an empty query (`mark.js` prints nothing) and the first result selected. It's offered only where SnS can stick the note, as only SnS's actions menu marks a note as a checklist again, and the menu is only in SnS's windows; elsewhere the ⌥ subtitle says why not (see [Without Scratch'n'Stick](scratch-n-stick.md#without-scratchnstick)).
- SnS's actions menu has "Mark as Checklist" and "Not a Checklist", through Checklister's `mark` External Trigger, which has its own Run Script of `mark.js`, as going on to `checklists` would open Alfred. SnS reads the mark from `state.json` to offer the right one, and offers either only while Checklister is installed and enabled. See SnS's [The actions menu](../../../../release/scratch-n-stick/dev/docs/window-ui.md#the-actions-menu).

"Not a checklist" is remembered, or the automatic marking would bring the note back. A mark set by hand is stored as an automatic one is; the difference is that nothing makes it again if it's lost.

**The marks are kept in Checklister's `state.json`**, by note ID, rather than in SnS's sidecars:

- Checklister never writes SnS's files. SnS's `updateMeta` reads, merges and writes a sidecar without the save lock, so a write from here at the moment a sticky window records its mode would lose one of the two.
- It works the same for notes folders that aren't SnS's, where there are no sidecars, and follows notes to another folder, being keyed by ID.
- The cost: it's per Mac. An automatic mark rebuilds itself, so it matters only for a list emptied before another Mac's Checklister first saw it; a mark set by hand doesn't follow the notes to another Mac. IDs of deleted notes stay in the file, a few bytes each.

Every write to `state.json` reads it again just before writing (`setChecklistMarks`), and an automatic mark is added only to a note with none, so a mark set by hand while `checklists` is parsing the notes isn't lost or undone.

`checklists` parses only the notes that are marked or have a line matching `noteTaskLine()`.

## Nested items and headings

```markdown
## Travel
- [ ] Trip
  - [ ] Book flights
  - [x] Pack
    Remember the adaptor
- [ ] Shop
  - milk
```

- Every task box is a row. Bullets without a box (`- milk`) and continuation lines aren't; they belong to the item above them. An item that runs on over several lines has them joined with a space, as Preview shows it.
- An item's subtitle shows the nearest heading above it and the item it's inside, so it keeps its context when the query has filtered the parent out: "Travel › Trip". A heading that's the note's title, its first block after any front matter, isn't a section: items under it have no heading, so their subtitle doesn't repeat the list's name and the query doesn't match it.
- The query matches the heading as well as the item's own text, with matches in the item's own text first, so `tasks travel` shows everything under Travel. The Add row goes after them all (see [The other rows](#the-other-rows)), so ↩ there ticks an item under Travel rather than adding one called "travel".
- No rows for headings: a row that does nothing on ↩ would break ↩ ↓ ↩.
- Ticking changes only that box, not its parent or children, as in SnS's Preview and on GitHub.
- Counts ("3 of 7 completed") include nested boxes. A note with several sections is still one list.
- Text, headings and parents are shown cleaned of Markdown with SnS's `cleanInlineMarkdown`.

## Where done items go

The `done_order` setting, "Where do 'Completed' tasks go?", chooses one of three orders, each one rule applied at every level. A tree can't be kept whole with every done item at the bottom too, and a mix of the two, nested items kept under their parents while top-level ones sink below every section, reads as neither.

- **Last in list** (`last`, the default): open items in document order, then done ones in document order, over the whole note. A nested item can end up apart from its parent, so its subtitle shows both: "Shopping › Hardware".
- **Last within their section** (`section`): within each heading's section, open items then done ones, and within each item, its open children then its done ones, so every item stays under its parent and in its section. A done item with open items under it counts as open, as Clear done keeps it. Items before the first heading are a section of their own, and two sections in a row with one heading's text count as one.
- **Original position** (`document`): document order. Done items stand out only by their icon.

Items are ordered by whether each was done when `tasks` opened, not as they are, so the order stays as it is while the results show and a ticked item stays in place, with the selection on it, until `tasks` is next opened (see [Keeping the list and the order](rerun.md#keeping-the-list-and-the-order)). An item that wasn't there when `tasks` opened, one just added, counts as open, so it goes where an open item there would: after the open items in the first order, after the open items of the last section in the second, as Add puts it there, and where it is in the note in the third.

In the last two, with an empty query, an item's title is indented, one "› " for each task it's under ("› Hose"), and its subtitle shows only the heading. A list item with no box isn't a row, so one between an item and the task it's under stays in the subtitle ("Hardware › Garden"). With a query, rows are filtered and the parent may be gone, so there's no indent and the subtitle shows "Heading › Parent" as in the first. In a flat list with no headings, the first two give the same order.

Headings aren't rows, so in the second order a section's done items sit just above the next section's open ones, told apart by their subtitles.

## The other rows

- **Add "\<text>"** shows in `tasks` unless the query is an item's whole text, ignoring case, accents and spacing, so "milk" can be added beside "Oat milk" but not twice, and typing a ticked item's text finds it to untick. It's the last row, after any heading matches, so ↩ ticks the first match and ↑ ↩ adds, as ↑ from the first result wraps to the last (see [Alfred behaviour](alfred-ui.md)); in a fixed place among the matches it would need a different number of ↓ each time. With nothing matching it's the only row, as SnS's "New note: \<query>" is, so `tasks buy milk ↩` adds. A separate text input for adding isn't needed. With no query, a list with no tasks shows "\<title> has no tasks" instead.
- **Untick all**, for lists that are reused (packing, a weekly shop), and **Clear \<n> completed tasks** are the last two rows of `tasks`, Clear last, so ↑ from the first result reaches them. They show only with an empty query, and each only when it acts on two items or more, as for one, ↩ or ⌥↩ on that item does the same. As modifiers on a list in `checklists` they'd act on items out of sight, the list's count wouldn't update as Alfred doesn't rerun it, and its modifiers are wanted for sticking and marking.
- **Scratch'n'Stick needs updating** comes first in `checklists` while the installed SnS is too old (see [Scratch'n'Stick versions](scratch-n-stick.md#scratchnstick-versions)).
- **No checklists yet**, **This checklist has gone** (the note chosen in `checklists` was deleted), **Missing notes folder** and **Checklister can't read your notes** are rows that do nothing. In Checklister's own default folder (`isDefaultNotesFolder`), where nothing puts notes, No checklists yet says to choose a notes folder in the workflow's Configuration rather than what a checklist is (see [Finding the notes folder](scratch-n-stick.md#finding-the-notes-folder)).

Rows that act on a note have a `uid`: a list's is its note ID, an item's a hash of its heading, parent and text (see [Keeping the list and the order](rerun.md#keeping-the-list-and-the-order)), with its note ID in front in `alltasks`. The Add, Untick all, Clear and SnS update rows have none, so the selection doesn't follow them. Both outputs set `skipknowledge`, as SnS's do, so Alfred's learning doesn't reorder items.

## Keys

| Key | On a list in `checklists` | On a task in `tasks` and `alltasks` |
|---|---|---|
| ↩ | Opens its tasks (see [Choosing a list](#choosing-a-list)) | Ticks or unticks it (see [Editing notes](editing.md)) |
| ⌘↩ | Sticks it to the desktop, or opens its note in the default app | The same, for its list |
| ⌥↩ | Marks it as not a checklist (see [Which notes are checklists](#which-notes-are-checklists)) | Deletes it, with its nested items |
| ⌃↩ | Reveals its note in Finder | Turned off |
| ⇧, ⌘Y | Quick Look its note | Quick Look its note |
| ⌘C, ⌘L | Copy or show the note's text | Copy or show the task's text, as the row shows it |

The keys follow SnS's on a note: ⌘ sticks, ⌥ removes, ⌃ reveals.

- ⌘↩ sticks the list through SnS's `stick` External Trigger, whose argument is the note ID, where SnS can stick it (`cantStickReason`). Elsewhere it opens the note's file in the Mac's default app for it, named in the subtitle ("Open in TextEdit"), so ⌘ always shows the whole note (see [Without Scratch'n'Stick](scratch-n-stick.md#without-scratchnstick)). The row sets the variable `cmd` to `stick` or `open`, and a Conditional on it after the three Script Filters goes on to the trigger or to an Open File object. From `tasks` and `alltasks`, it's the one connection that closes Alfred, as a window or an app comes to the front.
- ⌃ is turned off on a task (`valid: false`), as revealing its note from there is rarely wanted. Left unset, with no connection, Alfred runs its own default fallback on it.
- Rows that aren't a list or a task (Add, Untick all, Clear and the SnS update row) have ⌘, ⌥ and ⌃ set `valid: false`; the rows that do nothing are `valid: false` whole.

## All tasks

`alltasks` shows the tasks of every checklist, the lists in the order of `checklists`, most recently edited first: every list's open items, then every list's done ones, each list's in document order. The `done_order` setting doesn't apply, as its other two orders keep each list together, which puts one list's done items above the next one's open items. The lists are in their order when `alltasks` opened, and items by whether each was done then, as in `tasks`, so a ticked item stays in place until it's next opened (see [Keeping the list and the order](rerun.md#keeping-the-list-and-the-order)); without the lists' order, a tick would make its list the most recently edited and move its tasks to the top. A list that wasn't there when it opened goes first.

- An item's subtitle shows its list's title, then its heading and the item it's inside: "Groceries › Hardware › Garden". Titles aren't indented.
- An item's `uid` is its note ID and its own `uid`, as its own is unique only within its note: "milk" in two lists would otherwise share one and the selection would jump between them. The `order` variable is `all:` and JSON: the list IDs in order, and these `uid`s of the done items.
- Its keys go to the same objects as in `tasks`, as each row's `arg` names its list.
- **Clear \<n> completed tasks** is the last row with no query, shown as in `tasks` (see [The other rows](#the-other-rows)), and clears every checklist with done items to clear; its subtitle says how many ("From 3 checklists, keeping 1 with open tasks under it"), as one ↩ changes them all.
- No Add row, as there's no list for it (`tasks <text>` adds to the most recently edited one), and no Untick all.
- **No checklists yet** shows when there are none, **No tasks** when no checklist has a task, and **No tasks match "\<query>"** when the query matches none, so ↩ never runs a fallback search.

`alltasks` filters its own rows, as `tasks` does, with its list's title matched as well as an item's heading, so `alltasks groceries` shows Groceries' tasks; items whose own text matches still come first. It can't let Alfred filter them, as `checklists` does, because Alfred stops rerunning a Script Filter it filters once a query is typed, so a tick wouldn't show (see [Alfred behaviour](alfred-ui.md#filtering-results)). So it runs on every keystroke, and reuses the checklists it read while no note has changed (see [The checklists cache](rerun.md#the-checklists-cache)).

## Add to Checklist

The Universal Action adds text from another app. The list it should go on has nothing to do with the list last edited, so unlike `tasks` it doesn't guess: its rows are the checklists, in the order of `checklists` and with their icons, and Alfred filters them by the query as in `checklists` (see [Filtering the lists](#filtering-the-lists)), so `↩` adds to the most recently edited list and `gro ↩` to Groceries.

- The text is in the variable `add_text`, not the query, which is left free for choosing the list. So it can't be edited before it's added.
- A row's title is the list's title and its subtitle `Add "<text>"`, as Alfred cuts a title at its first line break (see [Alfred behaviour](alfred-ui.md#result-rows)). The text is added as one line, its line breaks and runs of spaces made single spaces.
- A list that already has the text as an item, by the rule for the Add row in `tasks` (see [The other rows](#the-other-rows)), says so in its subtitle, and ↩ on it does nothing.
- ↩ runs `action.js enter` with the same `arg` as the Add row in `tasks`, and closes Alfred, as the text came from another app.
- No modifiers, and no SnS update row, as adding doesn't need SnS.
- It reads the checklists through the checklists cache, as `alltasks` does (see [The checklists cache](rerun.md#the-checklists-cache)), so opening it costs little while no note has changed.
