# Editing notes

What ↩ and ⌥↩ on a `tasks` row do to the note, and how it's saved. Part of Checklister's [developer notes](../../DEVELOPMENT.md). Why Alfred stays open afterwards, and how the results catch up, is in [Keeping Alfred open](rerun.md).

## The actions

`action.js enter` (↩) ticks or unticks an item, adds one from the Add row, or unticks all or clears done items from those rows; `action.js delete` (⌥↩) deletes an item. A row's `arg` is JSON naming the list and what to do: `{ list, uid, text, done }` for an item, with `done` as the row showed it, `{ list, add }` for the Add row, and `{ list, untick: true }` or `{ list, clear: true }`, or `{ lists, clear: true }` for the Clear done row of `alltasks`, which clears each note in `lists` in turn, each saved as below.

Each is safe to press twice before the results rerun:

- **Tick** acts on the item as the row shows it, so ↩ again ticks nothing more.
- **Add** adds only if the query still matches no item's own text (`checklistAddText`, shared with the results), so it adds once.
- **Untick all** and **Clear done** work on the items done when they run, so pressed again they find none.

The edits themselves are in `edits.js`, each from a note's text and model to its new text.

- **Delete** removes the item with its nested items and continuation lines, the range markdown-it gives the list item; the ⌥ subtitle says when there's more than the one line ("Delete, with 2 nested tasks"). Deleting only the line and outdenting the children would be more surprising and harder to undo. If a blank line or the start of the note comes before the item, the blank lines after it go too, so deleting from a loose list leaves one gap, not two. A delete also returns the lines it removed and where, which put back give the note as it was, for [undo](planned.md#undo).
- **Add** puts the item after the last task in the note, or after the outermost task it's inside, with that task's indent and bullet: after its nested items, and numbered one on after a numbered task. In a checklist with no tasks, `- [ ] ` goes at the end of the note, after a blank line unless the note ends with a list item.
- **Clear done** deletes each done item as Delete does, but skips a done item that still has open items under it.

## Saving

`action.js` takes the save lock, then reads the note, finds its file from the ID and the item from its `uid`, does nothing if the item has gone, its text has changed or it's no longer as shown, applies the edit and saves, all under the lock (`changeChecklistNote`). Reading under the lock means a sticky window's save, which checks the file first, can't be lost (see SnS's [Changes made elsewhere](../../../../release/scratch-n-stick/dev/docs/windows.md#changes-made-elsewhere)).

- The lock is SnS's, `locks/save` in its cache folder, whenever SnS is installed, whichever notes folder is in use, so the two never save at once; otherwise Checklister's own.
- If the lock is held for 2 s (`SAVE_LOCK_TIMEOUT`), it gives up, as all that loses is a keypress. SnS saves without the lock then, as giving up would lose typing.
- The note's file is found again for each action, as SnS renames a note's file when its title changes.
- Saves replace the file whole, through the shared `writeFileAtomically` (see [Shared code](scratch-n-stick.md#shared-code)), and skip unchanged text, which keeps "last edited" meaningful.
- Alfred stays open, so errors go to stderr, for Alfred's debugger, rather than a notification.
