# Review findings

A review of the whole workflow (scripts, UI templates, the canvas in `info.plist`, and the developer notes) looking for mistakes, poor design decisions, unnecessary complexity and redundant code. Nothing was changed as part of the review; this file is the list of what was found and what could be done about each item, for working through later. Delete it once every item is either fixed, moved to a "Still to do" list, or turned down.

The review read the code at commit `13fe4e6` on branch `scratchnotes`, with the uncommitted `info.plist` that was in the working tree at the time. Line numbers below are from that commit and will drift; the function names are the stable reference.

## Verdict

The code is in good shape. There is one real problem left, and a few design decisions worth a second look. There is no dead code in the shipping scripts (`noteIcons`, `noteButtonIconNames`, `noteLucideStroke` and `noteDropdownNames` are used only by the dev tools).

## What was checked, and how

- All three test suites pass, run from the workflow folder: `SKIP_TRASH=1 SKIP_VOLUME=1 dev/test-storage.sh`, `dev/test-list.sh`, `dev/test-window.sh`. The Trash and disk-image cases of the storage suite were skipped, so they are unverified.
- Nothing else below was tested; it comes from reading the code.

## Actual mistakes

### Changing the notes folder moves everything visible in the old one, without asking

This is as designed, and the setting's description says so, but it is the riskiest behaviour in the workflow. The move starts on the next run of a list after `notes_folder` changes, and takes every file and subfolder Finder shows in the old folder. If someone points the setting at `~/Desktop` or an Obsidian vault and later changes or clears it, all of that moves on the next keystroke; clearing it sends it into Alfred's Workflow Data folder.

Fix, either of:

- Replace the automatic start with a result such as "Move 12 notes and 340 other items to …? ↩", so the move runs only when asked for. A move started by ↩ runs as a Run Script, so the `setsid` step and the "Moving notes…" rerun loop are no longer needed.
- Move only the notes, their sidecars and the files the notes link to.

## The canvas

Left over from the rewiring:

- Layout: move the quick view's Alfred UI object left of the stick route, so its output runs forward.
- Inline scripts use `exec` inconsistently.
- One title in `info.plist` reads "New Sticky note" where the others read "New sticky note".
- `close_view` exists only so `open.js` opens nothing after a quick view's Close.

## Design decisions worth questioning

### The move machinery is large for a rare event

Roughly 700 lines across `lib.js` (`checkNotesFolderMove`, `moveNotes`, `notesFolderClashes`, `moveFolderTo`, `finishFolderMove`, `copyFileTo`), `move.js`, `reveal-clash.js` and the clash results: cross-volume resume, transit markers, three record files. It is well built and tested, but it is the first thing to shrink before release. Confirm-before-move (above) removes some of it; moving only notes and sidecars removes more.

### Reopen after restart costs a lot for what it adds

Each closed window sends an AppleEvent from a quitting helper and leaves a process sleeping for 120 s, which a `ps` scan later looks for ([lib.js:3705](../../scripts/lib.js#L3705)). Every piece is forced by a documented Alfred UI constraint, and [windows.md](windows.md) lists how to remove the feature cleanly. Closed notes are already one ↩ away as 📌💤.

A cheaper version: keep `closed` in the state and let any list run in the same login session delete it, so only states left from an earlier session are offered. The catch is that a note closed on purpose just before a restart may be offered once, and it needs a reliable session start time, which wasn't tested. Leaving this as it is would be a reasonable decision.

### Listing renames files to follow titles

Running a list renames any note whose title has changed ([lib.js:415-443](../../scripts/lib.js#L415-L443)). In a shared folder this renames a note under another editor and breaks Obsidian links to it. Consider renaming only on the workflow's own saves. Title-following filenames are otherwise a fair product choice and fine at hundreds of notes, though they are the root of most of the storage complexity (`ownerName`, `tidy`, `splitCopy`, a directory scan for every ID lookup).

### The same mechanisms are documented in four to six places

There are about 29,500 words of notes plus about 1,900 comment lines for about 4,700 lines of code, and the reopen mechanism alone is explained in `lib.js`, `window.js`, `stickies.js`, `forget.sh`, `list.js` and [windows.md](windows.md). The copies are already drifting:

- The "Note windows" comment at [lib.js:1558-1562](../../scripts/lib.js#L1558-L1562) still mentions traffic lights and only the icon picker.

Fix: keep each explanation once in `dev/docs/`, and let comments state the local invariant and point there.

## Smaller redundancies

| Where | What | Fix |
|---|---|---|
| Every script | Two `loadLib` calls (`lib.js` then `text-rules.js`), with the 9-line function copied into 9 scripts; forgetting the second call is a documented trap | Have `loadLib` load both files |
| [window.js](../../scripts/window.js) | Nine handlers repeat the same state, form and mode guard; `setColour`, `setIcon` and `setFontSize` share a skeleton | Read state and mode once in `run` |
| [lib.js:2856-2872](../../scripts/lib.js#L2856-L2872) | `noteWindowUi` builds all tokens (45 icon-picker buttons included) and rereads and parses a template nine times per bundle | Build tokens once per bundle and cache templates |
| [lib.js:2261](../../scripts/lib.js#L2261), [3474](../../scripts/lib.js#L3474), [3595](../../scripts/lib.js#L3595) | Three copies of the check `workflowCacheFolder` already makes | Call `workflowCacheFolder` |
| `lib.js` | `launchInBackground` only forwards to `runProgram`; `programOutput` repeats most of it | Fold them together |
| `changed.sh`, `picker.sh`, `forget.sh` | They pattern-match state files as compact JSON, relying on `writeNoteState` writing no spaces | A comment at `writeNoteState` and a test that pins the format |
| `ui/view.js` | `noteLinkAllowed` refuses only `javascript:`, `vbscript:` and non-image `data:`, so `file:` and `smb:` links open on click, including in text that arrived from the clipboard | A conscious call; perhaps an allow-list of `http(s)`, `mailto` and `file` within the notes folder and home |

`place.js` having its own `ps` scan is deliberate (it doesn't load `lib.js`) and is fine.

## Lean and smart; leave alone

- Pre-built quick bundles with fingerprints.
- Atomic writes that keep birth time and tags.
- `flock` locks, which can't go stale.
- Placeholder escaping, argv instead of `{query}`, and `isNoteId` validation.
- `finish` variables instead of AppleEvents.
- zsh for the per-event scripts.
- The template directive system (`@form`, `@mode`, `@needs` and the rest).
- `text-rules.js` as a separate file of tuned rules.
- markdown-it with `html: false`.

## Suggested order

1. Confirm-before-move.
2. The smaller redundancies.
3. Decide on the reopen timers and on renaming at list time.
