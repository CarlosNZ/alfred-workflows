# Scratch'n'Stick

_Scratchpad and sticky notes_

<!-- start of Alfred readme -->

## Usage

Jot down a quick note via the `newscratch` keyword, and find your notes via the `scratch` keyword. Stick the ones you want to keep in sight to your desktop as **sticky notes**.

- Notes open right **inside Alfred**: write, check and get back to work without switching apps
- **Sticky notes** stay on your desktop where you put them, collapse out of the way, and come back after a restart
- Every note is a plain **Markdown** file, with checklists you can tick, links and images
- Give each note a **colour** and an **icon** to spot it at a glance

![Scratch'n'Stick notes list](docs/scratch-list.png)

Notes are listed last edited first. Sticky notes are marked 📌, and 📌💤 once they're closed.

- <kbd>↩</kbd> Open the note in Alfred
- <kbd>⌘</kbd><kbd>↩</kbd> Stick it to the desktop (on a sticky note, close it; on a closed one, unstick it)
- <kbd>⌥</kbd><kbd>↩</kbd> Move it to the Trash
- <kbd>⌃</kbd><kbd>↩</kbd> Show it in Finder
- <kbd>⌘</kbd><kbd>Y</kbd> Quick Look the note's file

Type after the keyword to search the whole text of your notes:

![Searching notes](docs/scratch-list-search.png)

Start a new note with **New note** at the top of the list, or type text after `newscratch` to start the note with it (or leave it blank for a blank note, or one from the clipboard). Alternatively, select some text and use the **New scratch note** Universal Action. Configure the Hotkeys to open either list, or start a sticky note, even faster.

## Writing a note

A note opens in a small window inside Alfred. **Edit** shows the note's Markdown:

![Editing a note](docs/quick-view-edit.png)

and **Preview** shows it rendered, with task boxes you can tick, and links and images (including local files, by a path relative to the notes folder, from `~/`, or a full path):

![Previewing a note](docs/quick-view-preview.png)

Notes save as you type, and a note left empty is deleted.

- <kbd>↩</kbd> Edit
- <kbd>⌘</kbd><kbd>↩</kbd> Preview
- <kbd>⌘</kbd><kbd>D</kbd> Stick to the desktop
- <kbd>⌘</kbd><kbd>K</kbd> Open the Actions menu
- <kbd>⌘</kbd><kbd>⌫</kbd> Move to the Trash
- <kbd>Esc</kbd> Close the note and go back to the list

## Sticky notes

Stick a note to the desktop and it becomes its own window, which stays where you leave it, even on another display. Double-click its top bar to collapse it to a strip, and again to open it back up.

![Sticky notes on the desktop](docs/stickies-on-desktop.png)

A sticky note stays sticky when you close it, so opening it again puts it straight back on the desktop where it was. Sticky notes closed by a restart or logout are offered back by **Reopen sticky notes** at the top of the list. Sticky notes are ordinary windows, so other apps' windows can cover them.

- <kbd>⌘</kbd><kbd>W</kbd> Close the sticky note
- <kbd>⇧</kbd><kbd>⌘</kbd><kbd>W</kbd> Close it and unstick it

The Actions menu (<kbd>⌘</kbd><kbd>K</kbd>, or the **···** button) also has Share, and copying the note as Rich Text or Markdown:

![Sticky note Actions menu](docs/context-menu.png)

Manage your sticky notes via the `sticky` keyword, and start one straight on the desktop via the `newsticky` keyword or the **New sticky note** Universal Action.

![Sticky notes list](docs/stickies-list.png)

- <kbd>↩</kbd> Bring the sticky note to the front, or reopen a closed one
- <kbd>⌘</kbd><kbd>↩</kbd> Close it, or unstick a closed one
- **Show all sticky notes** and **Close all sticky notes** act on every sticky note at once

## Colours, icons and font size

Use the buttons at the top of any note to change its colour, icon and font size. The colour and icon show in Alfred's results too.

![Choosing a colour](docs/color-select.png)

![Choosing an icon](docs/icon-select.png)

- <kbd>⌘</kbd><kbd>1</kbd> to <kbd>⌘</kbd><kbd>6</kbd> Set the colour
- <kbd>⌘</kbd><kbd>I</kbd> Choose an icon
- <kbd>⌘</kbd><kbd>+</kbd>, <kbd>⌘</kbd><kbd>−</kbd>, <kbd>⌘</kbd><kbd>0</kbd> Bigger, smaller or default font size

On macOS 12, notes have colours but no icons.

## Your notes are files

Each note is a Markdown file, named for when it was created and its title (e.g. `20261120-153012 Shopping list.md`), and renamed when its title changes. Files you add to the folder yourself are listed too, and keep their names. The first time you open the list, a few example notes show you around.

## Configuration

Some options in the Workflow's Configuration you might want to know about:

- **Notes folder**: keep your notes in a folder of your choice, rather than the workflow's own data folder. Changing it doesn't move your existing notes; move them yourself and their colours and icons go with them
- **Colours**: rename and recolour the six colours, as a name and a hex colour (e.g. `Yellow #FEF49C`), optionally followed by a stronger colour for its dot
- **New note in list**: hide **New note** from the list if you start notes another way
- **Default colour**, **Default font size** and **Sticky note corners**

## Credits

Icons from [Lucide](https://lucide.dev) (ISC licence). Markdown rendered by [markdown-it](https://github.com/markdown-it/markdown-it) (MIT licence).

Workflow created with the assistance of [Claude Code](https://claude.com/product/claude-code).

<!-- end of Alfred readme -->

---

For how the workflow is built, see the [developer notes](DEVELOPMENT.md).
