# Results and new notes

The workflow's Alfred inputs: the results list, the sticky notes list, and the ways of creating a note. Part of Scratch'n'Stick's [developer notes](../../DEVELOPMENT.md). Where each route leads once a note opens is in [Note windows](windows.md).

## The results list

A Script Filter on `{var:keyword}` (`scratch` by default), run by `scripts/list.js`, also shown by an optional hotkey (unset by default).

**Order.** One result per note, last edited first. Each result has a `uid`, which the reruns need (below), and the output sets `skipknowledge`, so Alfred keeps this order: left to learn, it moved often-chosen notes above New note and above more recent ones. `skipknowledge` doesn't undo what Alfred has already learned (see [Alfred UI](alfred-ui.md#script-filters-and-alfreds-flow)), so a note's `uid` is `note:` and its ID, a form Alfred has never learned from (and one that can't clash with the other results' `new`, `reopen` and `leftover`, as an ID can be any file name).

**Reruns.** The output sets `rerun` (`RERUN_SECONDS` in `list.js`, 1.5), so Alfred runs `list.js` again that often while the list is showing, and while a quick view is open over it (see [Going back to the results](windows.md#going-back-to-the-results)). Alfred doesn't run a Script Filter again when a quick view closes back to it, so without reruns the results would stay as they were listed: a note's old title, a deleted note's result, whose ↩ does nothing, New note opening the note just made, and a quick bundle with the note's old colour, icon and font size. A quick view's last save, rename or delete happens as it closes, so the results can be out of date for up to one interval after ⎋; ↩ on a note just deleted does nothing then. The `uid`s keep the selection on the same result from one run to the next. A rerun is a whole run, with nothing to rebuild: about 0.07 s of one core with 20 notes, 0.1 s with 100 and 0.2 s with 300 (an M4 Pro). If that needs cutting, a rerun could print the last run's output again when nothing has changed since. The sticky notes list doesn't rerun, as nothing opens over it.

**A result:**

- Title: the note's title (see [Storage](storage.md#titles-and-previews)).
- Subtitle: when it was last edited and its preview, `Edited 3h ago • milk, eggs, flour…`: "just now", "5m ago", "3h ago", "2d ago", then the date in the Mac's format ("12 Nov", with the year if not this year). A sticky note's starts "📌 ", a closed sticky note's (see [Note windows](windows.md#quick-views-and-sticky-notes)) "📌💤 ": emoji stand out among grey subtitles where a word was easy to miss, and take less room. A space follows them, as the separator looked stranded after an emoji. The separator is a bullet (`SUBTITLE_SEPARATOR` in `list.js`): a middle dot looked too small, ● too heavy, and a pipe clashes with the preview's ` | `.
- Icon: the note's badge or colour dot (see [Colours and icons](colours-and-icons.md)).
- ⌘C copies the text, ⌘L shows it in Large Type, → shows Alfred's file actions, and ⇧ / ⌘Y Quick Look the `.md` (`quicklookurl`), so the preview is whatever Markdown previewer the Mac has, possibly plain text. A Quick Look preview of the workflow's own is [planned](planned.md#the-workflows-own-quick-look-preview).

**Keys on a note:**

| Key | Does |
|---|---|
| ↩ | Opens it in a quick view inside Alfred; on a sticky note (📌), brings its window to the front, and on a closed one (📌💤), sticks it again |
| ⌘↩ | Sticks it to the desktop (`stick`, for the stick route); on a sticky note (📌) "Close this sticky note", saving it and leaving it sticky, and on a closed one (📌💤) "Unstick" (`sticky_action` `close` or `unstick`, for `stickies.js`), as in the sticky notes list |
| ⌥↩ | Moves it to the Trash (`trash.js`, through Finder, without asking), closing its sticky window first, and posts "Moved “\<title>” to the Trash" |
| ⌃↩ | Reveals it in Finder |

**Searching.** Every word of the query must appear somewhere in the note, in any order, ignoring case and accents ("cafe" finds "Café"). `list.js` matches itself (`alfredfiltersresults` off), as it needs to know when nothing matches. It reruns on every keystroke, reading every note (about 115 ms for 300 notes, plus `osascript`'s startup), and `queuemode` 2 stops the previous run.

**New note.** With no query, a New note result comes first, unless `show_new_note` is off. A query that matches nothing gives a single **New note: \<query>** whatever the setting, as it isn't clutter there and an empty list would fall through to Alfred's fallback searches. ↩ opens it in a quick view and ⌘↩ sticks it; ⌥ and ⌃ are `valid: false`, as their actions take a note's ID or path. Its icon shows what its key creates (`newNoteResult`): the slate (`icons/slate.png`) for a quick note, the sticky note (`icons/note.png`) under ⌘. Its title can't follow the modifier, as `mods` can't change a title.

New note from the clipboard is a result of the new-note keyword rather than a key here: the free key, ⌥, trashes a note, so one slip would trash a note.

**"Loading notes..."** is the `runningsubtext`, shown before the first results. A run usually takes 0.1–0.2 s, but rebuilding every quick bundle (after a workflow update or changed setting) about 1.5 s for 300 notes. While typing, Alfred keeps the previous results up, so it doesn't show then.

**Before the results**, `list.js` checks for a change of notes folder (see [Storage](storage.md#changing-the-notes-folder)) and the palette (see [Colours and icons](colours-and-icons.md#the-palette); a problem replaces the results with a message). Its first run of all adds the example notes, as the new-note keywords' does (see [Example notes](storage.md#example-notes)), and its first run of the day sweeps sidecars of notes gone 30 days (see [Sweeping sidecars](storage.md#sweeping-sidecars)). It then writes the out-of-date quick bundles and the theme stylesheet (see [Seamless quick views](windows.md#seamless-quick-views)).

## The sticky notes list

A Script Filter on `{var:keyword_sticky}` (`sticky` by default), also on an optional hotkey, showing only the sticky notes, open and closed: to find one among other windows, close them, and bring closed ones back or unstick them. It runs `exec ./scripts/list.js "$1" stickies` (inline, as a `scriptfile` takes no arguments of its own), which reads every note to find the closed ones by their sidecars, and writes no quick bundles.

- Open sticky notes come first, then closed ones, each last edited first.
- Results are the results list's (`noteItem`, with each list's arg and ⌘ added by `notesListItem` and `stickiesListItem`), without the 📌 and without New note; a closed note's subtitle starts "💤 ".
- ↩ takes the note's ID down the stick route (`open.js stick`), which brings its window to the front or opens it.
- ⌘↩ on an open note closes its window (`stickies.js close <id>`), asking it to quit as its close button does, so it saves and reopens as it was. (Nothing outside a window can tell it to do anything but quit, so there's no Edit / Preview switch here.) On a closed note, ⌘↩ "Unstick" (`stickies.js unstick <id>`) removes `sticky` from its sidecar and its window's state, so it leaves this list and Reopen sticky notes; a note whose window has opened since is left alone.
- ⌥↩ and ⌃↩ trash and reveal, as in the results list.
- **Show all sticky notes** and **Close all sticky notes** come last, whatever the query, while any sticky window is open, and act on every sticky window, listed or not, counting them in their subtitles ("Bring the 3 sticky notes on the desktop to the front"). Each sets `sticky_action` (`show` or `close`) with an empty arg, for `stickies.js` (see [The routes](windows.md#the-routes)). A sticky window whose note isn't saved yet has no result but is counted, shown and closed.
- **Show all** (`activateWindowProcesses`) activates the windows in the list's order from the bottom up, each once the one before is active, so the most recently edited ends on top with the focus, and Alfred closes. A window hidden with ⌘H is shown again.
- With no sticky notes: one result, "No sticky notes", subtitled "Stick a note to the desktop with ⌘↩ in “scratch”" (the configured keyword). With a query that matches none: "No sticky notes match “\<query>”", subtitled "Search all your notes with “scratch”", then Show all and Close all if any window is open.

`dev/test-list.sh` can't open windows, so it names the open sticky notes in `scratchnstick_sticky_ids` (IDs one per line), which `list.js` reads in place of the live windows (`windowStates`).

## Reopen sticky notes

With no query, both lists start with **Reopen sticky notes** while there are existing notes whose sticky windows were closed by a restart, shutdown or logout, or ended without closing (see [Reopening after a restart](windows.md#reopening-after-a-restart)). It comes before New note, and in the sticky notes list before the notes, where the same notes are also listed as closed sticky notes, to reopen one at a time. With no other sticky notes, it's the only result there, in place of "No sticky notes".

- Title and subtitle: for one note, "Reopen “\<title>”" and "Put the sticky note back on the desktop"; for several, "Reopen sticky notes" and their titles, last edited first: "A and B", "A, B and C", or "A, B and 2 more" (`listedTitles`). The icon is the sticky note's.
- ↩ reopens them all: it sets `sticky_action` to `reopen` with an empty arg, for `stickies.js`. In the results list, ↩ also reaches the quick view's Alfred UI object, which shows nothing for an empty path.
- ⌘↩, "Leave it closed" / "Leave them closed", sets `sticky_action` to `forget`, so they're no longer offered; they stay sticky, so they're still listed as closed sticky notes. ⌘ is the free key, as ⌥ is Move to Trash.
- ⌥↩ and ⌃↩ do nothing (`valid: false`).

It costs the lists almost nothing: the pass that reads every state file to mark the sticky notes (`noteWindowStates`) finds them, and their notes are read only when there are some.

## Creating notes

Every route creates a new note the same way: it opens before it's saved, with its starting text, and is saved when its window saves (a pause in typing, a switch to Preview, sticking, or closing). Even a quick view opened while Alfred's window is hidden fires `quit` with its text, so text from elsewhere is lost only if the window's process crashes. A new note opened sticky is the exception: `open.js` saves its starting text (unless blank) as the window opens, so it's in both lists while open.

**The new-note keyword**, a Script Filter on `{var:keyword_new}` (`newscratch` by default), run by `scripts/new.js`. `newscratch buy milk` gives **New note: buy milk**, whether or not a note matches. `newscratch` alone gives **New note**, then **New note from clipboard** when the clipboard has text, with that text on one line as its subtitle. They behave as New note in the results list (`newNoteResult`): ↩ opens a quick view seamlessly (the Script Filter connects straight to the quick view's Alfred UI object, and `new.js` writes the bundle first) and ⌘↩ sticks it. The two get their own IDs and bundles (the second has `-2`).

**The new sticky note keyword**, `{var:keyword_new_sticky}` (`newsticky` by default), runs `exec ./scripts/new.js "$1" sticky`: the same results, titled "New sticky note…", with the keys swapped. ↩ goes to the stick route and ⌘↩ ("Create it in Alfred instead") to the quick view's Alfred UI object; ⌘ clears `new` so it doesn't carry into the quick view.

**From the clipboard**: offered only for plain text that isn't only whitespace (rich text gives its plain version), and not when the clipboard also holds files copied in Finder or is marked concealed or transient (`org.nspasteboard.ConcealedType`, `org.nspasteboard.TransientType`), as a password manager's is, which Alfred's clipboard history also skips (`clipboardText`). The text is kept exactly as copied.

**Universal Actions**, "New scratch note" and "New sticky note", on text and URLs (one item each), covering the macOS selection and Alfred's clipboard history:

- New scratch note → Run Script `new=1 exec ./scripts/open.js quick "$1"` → the quick view's Alfred UI object. Alfred's window is showing while an action is chosen, so the quick view opens and stays; the Run Script in between makes Alfred fade it in, which is fine here.
- New sticky note → the new-note hotkey's Arg and Vars (`new` = `1`, passing the text through) → the stick route.

**Keywords aren't Universal Actions.** All four Script Filters have "Treat Input as Universal Action" off (`skipuniversalaction`), so Alfred's action list shows only the two Universal Actions, not also "New Scratch'n'Stick note" and a search of the notes for the selection.

**A hotkey for a new note**, unset by default: Hotkey → Arg and Vars (`new` = `1`, passing its empty input through) → the stick route. A quick view only works while Alfred's window is showing, so a hotkey from another app opens the new note sticky.

### Text as a heading

Text that starts a new note (typed after a keyword, from the clipboard, or from a Universal Action) is usually a heading, so text that reads as one starts the note as `# <text>`, an empty line, and the caret on the body's line. Any other text is kept exactly as given.

Text reads as a heading when, trimmed, it's one line of at most `HEADING_MAX_LENGTH` (60) characters that isn't a sentence (no sentence break and no final full stop, though `...` and `?` are fine), doesn't start with Markdown block syntax (`#`, a bullet or number, `>`, a code fence, `|`, a thematic break), and isn't a URL, email address or file path. A trailing colon is dropped: "Things to buy:" gives `# Things to buy`.

Typed text's result says which it will be: "Create a note with this heading" or "Create a note with this text" (`newNoteSubtitle`). There's no key to keep the text as typed: deleting `# ` takes a moment, and the modifiers are taken.

It's `newNoteText` in `scripts/text-rules.js`, applied wherever a new note's text is set (`quickWindows`' `bundleForNew` for ↩, `open.js` with `new` for ⌘↩ and the Universal Actions), so every route agrees.
