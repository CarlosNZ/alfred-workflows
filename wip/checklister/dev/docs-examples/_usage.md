# Screenshot notes: intended usage

Notes for the user guide's screenshots, installed into the notes folder with Scratch'n'Stick's script, from the repo's root:

```zsh
release/scratch-n-stick/dev/docs-examples.js install wip/checklister/dev/docs-examples
release/scratch-n-stick/dev/docs-examples.js uninstall
```

It works as for SnS's own set (see its comment): only `docs-<n>-<name>.md` files are installed, the number is each note's place in the list, newest first, and each note's look is in `.scratchnstick/`. Notes 02, 04 and 06, and their looks, are links to SnS's screenshot notes 03, 02 and 07, so they read the same in both guides.

## The notes

| #   | Title                     | Look               | Tasks       | For                                                                  |
| --- | ------------------------- | ------------------ | ----------- | -------------------------------------------------------------------- |
| 01  | Groceries                 | Yellow, shopping   | 2 of 7      | `tasks`: sections, a nested task, Add, Untick all and Clear          |
| 02  | Lisbon trip 🧳             | Blue, plane        | 3 of 8      | The sticky note beside Alfred; `alltasks plants`                     |
| 03  | Sunday reset              | Grey, sun          | 3 of 5      | A list that's reused; `alltasks plants`                              |
| 04  | Planning call — Thu 2pm   | Purple, user-group | 1 of 2      | A work list in `checklists`                                          |
| 05  | Garden jobs               | Green, sprout      | 1 of 4      | `alltasks plants`                                                    |
| 06  | Gift ideas for Mum's 70th | Pink, gift         | 0 of 1      | Add to Checklist                                                     |

## Shots

- **The lists** (`checklists`, no query): all six, with their coloured badges and "2 of 7 completed".
- **A list's tasks** (`tasks`, no query): Groceries, the newest checklist, with Produce, Dairy and Household in the subtitles, Picture hooks under Hardware store, the two completed tasks after the open ones, and Untick all and Clear 2 completed tasks as the last rows: nine rows, all in view.
- **Adding** (`tasks milk`, then ↑): Oat milk, and Add "milk" selected as the last row.
- **All tasks** (`alltasks plants`): a task from each of Lisbon trip, Garden jobs and Sunday reset, with the list's title in the subtitle and the completed one last.
- **Add to Checklist**: select some text in Safari or Mail (a gift idea, say "Le Creuset casserole dish") and choose Add to Checklist from Alfred's Universal Actions: the six lists, each with `Add "…"` in its subtitle, or with `gift` typed, just Gift ideas.
- **With Scratch'n'Stick**: ⌘↩ on Lisbon trip in `checklists` to stick it, then `tasks` from `checklists` › Lisbon trip, and tick Download offline maps with the sticky note in view; it shows the tick within a few seconds.

Run `install` again between shots to reset the text (ticked tasks, an added one), looks and dates. It needs the sticky notes closed.

### Remember
- Screenshot on Retina display for best quality images
- Use macOS Dark theme
