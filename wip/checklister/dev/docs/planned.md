# Planned

Features planned for after the first release, with what's known about each. Part of Checklister's [developer notes](../../DEVELOPMENT.md), whose "Still to do" list has the work before the first release.

## Undo

After ⌥↩, Clear done and Untick all, each a keypress that loses more than one keypress puts back. The likely shape: `action.js` keeps the note's text before and after a change in `undo.json` in the cache, and `tasks` shows an Undo row at the top of that list while the note is still exactly the text after, so it never undoes over a later change; ↩ on it saves the text before. No timer, as a row that vanishes as ↩ is pressed sends ↩ to the first item; `tasks` opening removes the record, so it doesn't outlive the results it was made in. `undo.json` would be one of the paths `filter.js` reports, so the rerun cache sees it come and go. After any of the three actions the selected row has gone and the selection goes to the first result, the Undo row. An Undo row for ⌥↩ given the deleted item's `uid` would hand the selection back to the item when it returns. The Clear row of `alltasks` changes several notes, so its record would hold the text of each, and its Undo row would show in `alltasks` while every one of them is still as it left it.

## New checklists

`checklists Packing` with no matching list offering "New checklist: Packing", named as SnS names notes. The script doesn't see the query while Alfred filters the lists (see [Filtering the lists](results.md#filtering-the-lists)), so this needs the script to filter them again, or another way in. `tasks milk` with no checklists yet could start one the same way. In Checklister's own notes folder, the first one creates the folder, which `checklistNotesFolder` doesn't. Lists made there stay there when SnS's folder, or one set in Checklister, takes over, so this also brings a row saying where they are, as SnS has for its default folder, with Checklister recording the folder it last used, as SnS does.

## Going back from `tasks` to the lists

Esc can't, as Alfred closes the window on Esc without telling the workflow, and it keeps no history of chained Script Filters. Untested ways: one Script Filter for both, where a list's `autocomplete` puts `<title> › ` in the query and ⌫ past the `›` shows the lists again (the list is then named by text in the query, so its ID would have to be kept in the variables); or a row in `tasks` that goes back to `checklists`, by a connection or through an External Trigger if the editor won't loop (does the window stay open, and what happens to the query?). Not a modifier: ⌘ opens the list, ⌥ deletes, and ⌃ means Reveal in Finder, on a list here and on a note in SnS (see [Keys](results.md#keys)).

## Smaller ideas

- **The rerun interval**: 0.2 s; 0.1 s would halve the wait for a tick to show, at twice the runs.
- **The Add row** when the query matches items: where it would sit, or whether it shows at all.
- **Adding to a section or under an item**: Add puts items at the top level after the last task, which in a note with sections is the last section. Perhaps `tasks Hardware › nails`.
- **Editing an item's text**: a stacked Alfred UI text input filled with the text, or `autocomplete` putting the text in the query, with an Update row.
- **Reordering**: Alfred results can't be dragged; at most a "Move to top".
- **Pushing changes to windows**: Alfred UI has no way for anything outside a window to send it an action. A request to Alfred's developer for one (say, an AppleScript command or External Trigger output that sends actions to the open UI with a given bundle path) would let a sticky note update the moment Checklister changes it; it's not yet in the repo's [Alfred requests](../../../../Alfred%20requests.md).
- **More ways in**: an "Add to checklist" Universal Action on selected text.
- **A keyword for completed tasks** across all lists, like `alltasks` with only the completed ones. Markdown doesn't record when a task was completed, so they could only be in list order, and `alltasks` already puts them last.
