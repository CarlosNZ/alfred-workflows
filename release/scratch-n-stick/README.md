# Scratch'n'Stick

_Scratchpad and sticky notes_

**[Download v1.0.0](https://github.com/CarlosNZ/alfred-workflows/releases/download/scratch-n-stick/v1.0.0/scratch-n-stick-1.0.0.alfredworkflow)**

<!-- start of Alfred readme -->

## Usage

Jot down a quick scratch note with the `newscratch` keyword, and find your notes with the `scratch` keyword, or configure the Hotkey to open them faster. Keep your most important notes on hand by pinning them to the desktop as colourful **sticky notes**.

- Notes open right **inside Alfred**: write, edit, check and get back to work without switching apps
- **Sticky notes** stay on your desktop where you put them
- Every note is a plain **Markdown** file, and can display links, images and tickable checklists
- Give each note a **colour** and an **icon** to spot it at a glance

> [!TIP]
> New to Scratch'n'Stick? The first time you open the notes list, you'll find a handful of example notes — start with the **Welcome** note and go from there.

![Scratch'n'Stick notes list](docs/scratch-list.png)

Notes are listed most recently edited first. Sticky notes are marked 📌. Stickies that are currently closed are shown as 📌💤.

- <kbd>↩</kbd> Open the note in Alfred
- <kbd>⌘</kbd><kbd>↩</kbd> Open as sticky note (for an existing sticky note, this closes it; on a closed one, it "unsticks" it)
- <kbd>⌥</kbd><kbd>↩</kbd> Move it to the Trash
- <kbd>⌃</kbd><kbd>↩</kbd> Reveal in Finder
- <kbd>⌘</kbd><kbd>Y</kbd> Quick Look the note's file

Type after the keyword to search the whole text of your notes:

![Searching notes](docs/scratch-list-search.png)

## Start a new note

- **New note** at the top of the `scratch` list: <kbd>↩</kbd> opens it in Alfred, <kbd>⌘</kbd><kbd>↩</kbd> sticks it to the desktop
- The `newscratch` keyword, or `newsticky` for a sticky note — any additional text you write becomes the heading of the new note (there's a "New note from clipboard" option, too)
- Select some text and use the **New scratch note** or **New sticky note** Universal Action
- Configure the Hotkey to start a sticky note from anywhere

## Writing a note

A plain scratch note opens in a small window inside Alfred. **Edit** mode (the default view) shows the note's Markdown text:

![Editing a note](docs/quick-view-edit.png)

**Preview** mode shows it rendered, with task boxes you can tick, and links and images (including local files, by a path relative to the notes folder, from `~/`, or a full path):

![Previewing a note](docs/quick-view-preview.png)

Notes save automatically as you type. Empty notes are deleted.

- <kbd>↩</kbd> Edit (from Preview)
- <kbd>⌘</kbd><kbd>↩</kbd> Preview (from Edit)
- <kbd>⌘</kbd><kbd>D</kbd> Stick to the desktop
- <kbd>⌘</kbd><kbd>K</kbd> Open the Actions menu
- <kbd>⌘</kbd><kbd>⌫</kbd> Move to the Trash
- <kbd>Esc</kbd> Close the note and return to the list

## Sticky notes

A sticky note sits on your desktop as its own colourful window. Double-click its top bar to collapse it to a strip, and again to open it back up.

![Sticky notes on the desktop](docs/stickies-on-desktop.png)

A sticky note stays sticky when you close it, so opening it again puts it straight back on the desktop exactly where it was. Sticky notes closed by a restart or logout are offered back by **Reopen sticky notes** at the top of the notes lists.

- <kbd>⌘</kbd><kbd>W</kbd> Close the sticky note
- <kbd>⇧</kbd><kbd>⌘</kbd><kbd>W</kbd> Close it and unstick it

The Actions menu (<kbd>⌘</kbd><kbd>K</kbd>, or the **···** button) displays all available options, including Share and Copy:

![Sticky note Actions menu](docs/context-menu.png)

List just your sticky notes via the `sticky` keyword, or configure the Hotkey to open them faster.

![Sticky notes list](docs/stickies-list.png)

- <kbd>↩</kbd> Bring the sticky note to the front, or reopen a closed one
- <kbd>⌘</kbd><kbd>↩</kbd> Close it, or unstick a closed one
- **Show all sticky notes** and **Close all sticky notes** act on every sticky note at once

## Colours, icons and font size

Use the buttons at the top of any note to change its colour, icon and font size. The colour and icon help distinguish your notes in the results list, too.

![Choosing a colour](docs/color-select.png)

![Choosing an icon](docs/icon-select.png)

- <kbd>⌘</kbd><kbd>1</kbd> to <kbd>⌘</kbd><kbd>6</kbd> Set the colour
- <kbd>⌘</kbd><kbd>I</kbd> Choose an icon
- <kbd>⌘</kbd><kbd>+</kbd>, <kbd>⌘</kbd><kbd>−</kbd>, <kbd>⌘</kbd><kbd>0</kbd> Bigger, smaller or default font size

> [!WARNING]
> On macOS 12, notes have colours but no icons.

## Your notes are files

Each note is a Markdown `.md` file, named by its creation timestamp and title (e.g. `20261120-153012 Shopping list.md`), and renamed when its title changes. Files you manually add to the folder are included too, but don't get their names changed.

## Configuration

Some options in the Workflow's Configuration you might want to know about:

- **Notes folder**: keep your notes in a folder of your choice (e.g. Dropbox or Obsidian vault), rather than the workflow's own data folder. Changing it doesn't move your existing notes; move them yourself and their colours and icons go with them.
- **Colours**: set your own colour palette — replace each with a name and a hex colour, optionally followed by a stronger colour for its dot (e.g. `Orange #FFD8A8 #F59F00`)
- **New note in list**: hide **New note** from the list if you prefer the other methods and want to keep your list clean
- **Default colour**, **Default font size** and **Sticky note corners**

## Credits

Icons from [Lucide](https://lucide.dev) (ISC licence). Markdown rendered by [markdown-it](https://github.com/markdown-it/markdown-it) (MIT licence).

Workflow created with the assistance of [Claude Code](https://claude.com/product/claude-code).

<!-- end of Alfred readme -->

---

For more detail on how the workflow works, see the [developer notes](DEVELOPMENT.md).
