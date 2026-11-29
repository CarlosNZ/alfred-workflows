# Planned

Features planned for after the first release, with what's known about each. Part of Scratch'n'Stick's [developer notes](../../DEVELOPMENT.md), whose "Still to do" list has the work before the first release.

## Changes made elsewhere

A note's window doesn't notice its file changing or being deleted (see [Changes made elsewhere](windows.md#changes-made-elsewhere)). The plan: a slow `pulse` in each window that checks the file's modification time, reloads the window when it has no unsaved typing, and closes it without a final save when the file has gone.

## Dark appearance

- **The palette.** Hex colours don't follow the appearance, so adaptive notes need a light and a dark tint per colour, chosen when the window opens, or a translucent tint that suits both. Sticky windows stay in the light appearance until then (see [Colour in the window](colours-and-icons.md#colour-in-the-window)).
- **The drop-downs.** Their shadow images are drawn for the light look only (see [Drop-downs](window-ui.md#drop-downs)).

## The workflow's own Quick Look preview

So ⇧ shows the note as Preview does, in its colour, on every Mac. Alfred runs no script on ⇧ / ⌘Y but previews the `quicklookurl` it was given, so the page must exist before `list.js` returns. The plan: `bundleFor` in `quickWindows` writes a static `preview.html` into each quick bundle when it rebuilds it, so the fingerprint, the missing-bundle check and the clean-up cover it unchanged. The page is the note rendered with markdown-it under `osascript` (as `noteRichHtml` does), with inline CSS for the tint and the icon as inline SVG, and `quicklookurl` is its path. The sticky notes list builds no quick bundles, so it would keep the `.md` unless it reads the previews too. Rendering at save time won't do, as notes change outside the workflow and the page also depends on settings and the theme; rendering on demand would need a web server or a signed Quick Look extension. What Alfred's Quick Look does with an `.html` is in [Alfred UI and Alfred behaviour](alfred-ui.md#quick-look).

## Adding files to a note

A Universal Action that puts local files (not only images) into a note as Markdown links: `![](…)` for an image, `[name](…)` for anything else. It would copy each file into a folder in the notes folder (perhaps `attachments/`), or link to it where it is with a `~/` path, and add the link to a new note or to the end of a chosen one. Paths with spaces need `<…>` (macOS's screenshot names have spaces). It's an action, not something done in Edit, as Alfred UI's textarea may not accept a dropped or pasted image.
