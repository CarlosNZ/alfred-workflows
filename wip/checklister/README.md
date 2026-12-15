# Checklister

_Manage Markdown checklists — integrated with Scratch'n'Stick_

<!-- start of Alfred readme -->

## Usage

Manage your Markdown checklists right from Alfred — tick, add, and delete. Use the `tasks` keyword to see the items in your most recent checklist, or `checklists` to choose another, or configure the Hotkeys to open them faster.

> [!TIP]
> Using Scratch'n'Stick? Your notes with task boxes are already checklists, with their colours and icons, and any that are on the desktop as sticky notes show your changes as you make them.

- A **checklist** is any Markdown note with a task box (`- [ ] Milk`) in it
- **Tick** an item with <kbd>↩</kbd>, and Alfred stays open for the next one
- **Add** an item by typing it after the keyword
- Works with your [Scratch'n'Stick](https://github.com/CarlosNZ/alfred-workflows/tree/main/release/scratch-n-stick#readme) notes, or any folder of Markdown files



![Checklists](docs/checklists.png)

Checklists are listed most recently edited first, with how many of their tasks are completed. Type after the keyword to filter them.

- <kbd>↩</kbd> Show its tasks
- <kbd>⌘</kbd><kbd>↩</kbd> Stick it to the desktop with Scratch'n'Stick, or open it in its default app
- <kbd>⌥</kbd><kbd>↩</kbd> Not a checklist: hide it from the list
- <kbd>⌃</kbd><kbd>↩</kbd> Reveal in Finder
- <kbd>⌘</kbd><kbd>Y</kbd> Quick Look the note

## Ticking tasks

`tasks` shows the tasks in the checklist you chose, or on its own, the one you edited last. Each task shows the heading it's under, and any task it's nested in. Type after the keyword to filter them.

![A checklist's tasks](docs/tasks.png)

- <kbd>↩</kbd> Tick or untick it
- <kbd>⌥</kbd><kbd>↩</kbd> Delete it, with any tasks nested under it
- <kbd>⌘</kbd><kbd>↩</kbd> Stick its checklist to the desktop, or open it
- **Untick all** and **Clear completed tasks**, at the bottom of the list, reset a checklist you use again, or tidy one up

Ticked tasks stay where they are while the list is showing, so you can tick several in a row, and move to the bottom the next time you open it.

## Adding tasks

Type a new task after the `tasks` keyword. When nothing matches, <kbd>↩</kbd> adds it; when something does, **Add** is the last row, one <kbd>↑</kbd> away.

![Adding a task](docs/tasks-add.png)

To add text from another app, select it and use the **Add to Checklist** Universal Action, then choose the checklist (type to filter them):

![Add to Checklist](docs/add-to-checklist.png)

## All tasks

`alltasks` shows the tasks in all your checklists together, open ones first, with each one's checklist below it. Type to search them all; <kbd>↩</kbd>, <kbd>⌥</kbd><kbd>↩</kbd> and <kbd>⌘</kbd><kbd>↩</kbd> work as in `tasks`.

![Searching all tasks](docs/alltasks-search.png)

## With Scratch'n'Stick

With [Scratch'n'Stick](https://github.com/CarlosNZ/alfred-workflows/tree/main/release/scratch-n-stick#readme) installed, Checklister uses the same notes, and <kbd>⌘</kbd><kbd>↩</kbd> sticks a checklist to the desktop. A sticky note shows each tick, addition or deletion within a few seconds.

![Ticking a task with its sticky note open](docs/sticky-note.png)

Mark a note as a checklist, or not, from a sticky note's Actions menu (<kbd>⌘</kbd><kbd>K</kbd>).

> [!IMPORTANT]
> Checklister needs Scratch'n'Stick 1.1.0 or later, and says so in `checklists` if yours is older.

## What counts as a checklist

Any Markdown note in your notes folder with a task box in it: a list item starting `- [ ]` or `- [x]`. Tasks can be nested, and grouped under headings:

```markdown
# Weekend

## Garden
- [ ] Mow the lawn
- [ ] Repot the herbs
  - [ ] Buy potting mix
```

A checklist stays one when you clear all its tasks, so you can fill it again. A note that only happens to have a task box can be hidden with <kbd>⌥</kbd><kbd>↩</kbd> in `checklists`.

## Configuration

- **Notes folder**: where your checklists are. Leave it empty to use Scratch'n'Stick's notes, or set it to any folder of Markdown files (e.g. an Obsidian vault).
- **Where do 'Completed' tasks go?**: last in the list (the default), last within their section, or where they are.
- **Keywords**: `checklists`, `tasks` and `alltasks`.

## Credits

Icons from [Lucide](https://lucide.dev) (ISC licence). Markdown read by [markdown-it](https://github.com/markdown-it/markdown-it) (MIT licence).

Workflow created with the assistance of [Claude Code](https://claude.com/product/claude-code).

<!-- end of Alfred readme -->

---

For more detail on how the workflow works, see the [developer notes](DEVELOPMENT.md).
