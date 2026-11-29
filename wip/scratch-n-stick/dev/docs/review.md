# Review findings

A review of the whole workflow (scripts, UI templates, the canvas in `info.plist`, and the developer notes) looking for mistakes, poor design decisions, unnecessary complexity and redundant code. Nothing was changed as part of the review; this file is the list of what was found and what could be done about each item, for working through later. Delete it once every item is either fixed, moved to a "Still to do" list, or turned down.

The review read the code at commit `13fe4e6` on branch `scratchnotes`, with the uncommitted `info.plist` that was in the working tree at the time. Line numbers below are from that commit and will drift; the function names are the stable reference.

## Verdict

The code is in good shape. There are three real problems, a canvas that can be made simpler without losing anything, and a few design decisions worth a second look. There is no dead code in the shipping scripts (`noteIcons`, `noteButtonIconNames`, `noteLucideStroke` and `noteDropdownNames` are used only by the dev tools).

## What was checked, and how

- All three test suites pass, run from the workflow folder: `SKIP_TRASH=1 SKIP_VOLUME=1 dev/test-storage.sh`, `dev/test-list.sh`, `dev/test-window.sh`. The Trash and disk-image cases of the storage suite were skipped, so they are unverified.
- Mistake 1 was reproduced by running the scripts against a scratch notes folder.
- Mistake 2 was reproduced by running the scripts in each order against a scratch folder (script at the end of this file). It was not reproduced in Alfred itself, so how often the bad ordering happens there is unknown.
- Nothing else below was tested; it comes from reading the code.

## Actual mistakes

### 1. The sticky notes list promises "↩ Show them in Finder" and doesn't do it

When a notes-folder move is blocked by a clash, both lists show "Can't move the notes … ↩ Show them in Finder" with `move_action: reveal`. [list.js:69](../../scripts/list.js#L69) passes `canReveal: true` whichever list is running, but only the notes list's Conditional has a branch for `move_action` = `reveal`. In the sticky notes list ↩ falls to the Conditional's else, which runs `open.js stick ""`, and that reveals nothing.

Fix: pass `canReveal: !stickiesOnly`. The canvas rewiring below removes the cause instead, so do one or the other.

### 2. Sticking a blank new note from a quick view loses its look, and can break the sticky window

Pressing Stick in a quick view on a new note that has no text yet runs two things: the quick view's `quit`, and the stick route's `open.js`. `quit` treats the note as empty, so `deleteIfEmpty` deletes its sidecar and `removeNoteBundle(id)` deletes both the quick and the sticky bundle ([window.js:529-533](../../scripts/window.js#L529-L533), [lib.js:3101](../../scripts/lib.js#L3101)). What goes wrong depends on which finishes first:

- `quit` first: a colour or icon picked before Stick is lost. `open.js` builds the sticky bundle with `meta = {}` because the note was never saved ([lib.js:2921](../../scripts/lib.js#L2921)), so the window opens in the default colour.
- `open.js` first: the sticky bundle it just wrote is deleted by `quit`. Every script the sticky window then runs throws `No window context for "<id>"`, so nothing typed in it would be saved. This is the less likely order, but `quit` can wait up to 2 s on the save lock.

Fix, in three parts:

- Have `stick` mark the window state as handed over, so `quit` skips `deleteIfEmpty`, removes only the quick state and quick bundle, and leaves the sidecar.
- Give `removeNoteBundle` a form argument so a quick view can never remove a sticky bundle.
- Have `writeNoteWindow` read the sidecar (`store.readMeta(id)`) when `note` is null, so a not-yet-saved note keeps its colour and icon.

### 3. Changing the notes folder moves everything visible in the old one, without asking

This is as designed, and the setting's description says so, but it is the riskiest behaviour in the workflow. The move starts on the next run of a list after `notes_folder` changes, and takes every file and subfolder Finder shows in the old folder. If someone points the setting at `~/Desktop` or an Obsidian vault and later changes or clears it, all of that moves on the next keystroke; clearing it sends it into Alfred's Workflow Data folder.

Fix, either of:

- Replace the automatic start with a result such as "Move 12 notes and 340 other items to …? ↩", so the move runs only when asked for. A move started by ↩ runs as a Run Script, so the `setsid` step and the "Moving notes…" rerun loop are no longer needed.
- Move only the notes, their sidecars and the files the notes link to.

## The canvas

### As it is

28 objects and 35 connections. Objects are named by the last four characters of their UID.

- Notes list: Hotkey `3D25` → Script Filter `F2DE` (`scripts/list.js`). ↩ → Alfred UI `3D01` (quick view) and, in parallel, → Conditional `3D0B`. ⌘ → Run Script `3D06` (`./scripts/open.js stick "$1"`, the stick route). ⌃ → Reveal `73CA`. ⌥ → Run Script `52E7` (`scripts/trash.js`) → Notification `DD5B`.
- Conditional `3D0B`: `sticky` = 1 → `3D06`; `sticky_action` = reopen → Run Script `4EFE` (`./scripts/stickies.js "$sticky_action" "$1"`); `move_action` = reveal → Run Script `3F61` (`./scripts/reveal-clash.js`). No else.
- Sticky notes list: Hotkey `E0F5` → Script Filter `2A63` (`./scripts/list.js "$1" stickies`). ↩ → Conditional `3EA7`. ⌘ → `4EFE`. ⌃ → `73CA`. ⌥ → `52E7`.
- Conditional `3EA7`: `sticky_action` = close, = show, = reopen, all three → `4EFE`; else → `3D06`.
- New note: Script Filter `3D22` (`scripts/new.js`), ↩ → `3D01`, ⌘ → `3D06`. Script Filter `B630` (`./scripts/new.js "$1" sticky`), ↩ → `3D06`, ⌘ → `3D01`.
- Stick route: `3D01` → `3D06` → Conditional `3D08` (`open_window` = 1) → Alfred UI `3D02` (sticky window).
- New sticky note hotkey: Hotkey `3D23` → Arg and Vars `3D24` (`new` = 1, empty argument) → `3D06`.
- Universal Actions: `3D20` "New scratch note" → Run Script `3D21` (`new=1 ./scripts/open.js quick "$1"`) → `3D01`. `EC26` "New sticky note" → Run Script `E6F9` (`new=1 ./scripts/open.js stick "$1"`) → `3D08`.
- External Triggers: `6441` `stick` → `3D06`; `3D30` `notify` → Notification `3D31`; `5167` `forget` → Run Script `75A0` (`scripts/forget.sh`).

### What should stay

- Script Filter wired straight to the quick view with a Conditional in parallel. Alfred forces this: anything between the two breaks the seamless hand-over.
- The `open_window` Conditional and the three External Triggers.
- Trash, notify and forget as scripts; no plain Alfred object does their job.
- Two Run Scripts for the stick route and for `stickies.js`. `reopen` runs the `stick` trigger and waits for it, so it can't share the stick route's non-concurrent Run Script.

### What makes it spaghetti

Dispatch is split four ways: two Conditionals and two scripts each handle part of it, using three routing variables (`sticky`, `sticky_action`, `move_action`). `close <id>`, `unstick <id>` and `forget` are implemented both in [open.js:53-66](../../scripts/open.js#L53-L66) and in `stickies.js`, because the notes list's ⌘ goes to the stick route while the sticky list's ⌘ goes to `stickies.js`.

### Suggested rewiring

From 28 objects to 26, and from 7 conditions to 3.

- Sticky list Conditional (`3EA7`): its three branches all go to the same Run Script. Replace them with one condition, "`sticky_action` is not empty". Whether the Conditional offers that mode wasn't checked (every Conditional in the repo uses "is equal to"); a regex match does the same.
- Notes list ⌘: send it through `3EA7` instead of straight to the stick route. The duplicate `close`/`unstick`/`forget` block in `open.js` can then go.
- Notes list ↩ Conditional (`3D0B`): reduce it to one test for "this row isn't a quick view row" (for example `list.js` setting `sticky` = 1 on every such row) that chains into `3EA7`. Turn `move_action: reveal` into another `sticky_action` handled by `stickies.js`. That removes Run Script `3F61`, removes `move_action`, and fixes mistake 1.
- "New sticky note" Universal Action: route `EC26` through the existing Arg and Vars `3D24`, set to pass `{query}` through as the argument, and delete Run Script `E6F9`. This is the only place a script stands in for a simple Alfred object.
- Labels and layout: only 7 of 28 objects have canvas notes, and the two Alfred UI objects look identical. Label them, and move the quick view left of the stick route so its output runs forward.
- Small things: inline scripts use `exec` inconsistently; one title in `info.plist` reads "New Sticky note" where the others read "New sticky note"; `close_view` exists only so `open.js` doesn't complain after a quick view's Close, which the rewiring may make unnecessary.

A larger option, not recommended ahead of the above: one `action` variable and one dispatcher script in place of both Conditionals. It reads better but `reopen` still needs its own Run Script, so it saves little more.

## Design decisions worth questioning

### The move machinery is large for a rare event

Roughly 700 lines across `lib.js` (`checkNotesFolderMove`, `moveNotes`, `notesFolderClashes`, `moveFolderTo`, `finishFolderMove`, `copyFileTo`), `move.js`, `reveal-clash.js` and the clash results: cross-volume resume, transit markers, three record files. It is well built and tested, but it is the first thing to shrink before release. Confirm-before-move (mistake 3) removes some of it; moving only notes and sidecars removes more.

### Reopen after restart costs a lot for what it adds

Each closed window sends an AppleEvent from a quitting helper and leaves a process sleeping for 120 s, which a `ps` scan later looks for ([lib.js:3705](../../scripts/lib.js#L3705)). Every piece is forced by a documented Alfred UI constraint, and [windows.md](windows.md) lists how to remove the feature cleanly. Closed notes are already one ↩ away as 📌💤.

A cheaper version: keep `closed` in the state and let any list run in the same login session delete it, so only states left from an earlier session are offered. The catch is that a note closed on purpose just before a restart may be offered once, and it needs a reliable session start time, which wasn't tested. Leaving this as it is would be a reasonable decision.

### Listing renames files to follow titles

Running a list renames any note whose title has changed ([lib.js:415-443](../../scripts/lib.js#L415-L443)). In a shared folder this renames a note under another editor and breaks Obsidian links to it. Consider renaming only on the workflow's own saves. Title-following filenames are otherwise a fair product choice and fine at hundreds of notes, though they are the root of most of the storage complexity (`ownerName`, `tidy`, `splitCopy`, a directory scan for every ID lookup).

### The same mechanisms are documented in four to six places

There are about 29,500 words of notes plus about 1,900 comment lines for about 4,700 lines of code, and the reopen mechanism alone is explained in `lib.js`, `window.js`, `stickies.js`, `forget.sh`, `list.js` and [windows.md](windows.md). The copies are already drifting:

- The "Note windows" comment at [lib.js:1558-1562](../../scripts/lib.js#L1558-L1562) still mentions traffic lights and only the icon picker.
- [open.js:26-29](../../scripts/open.js#L26-L29) says `quick` is for testing, though the Universal Action uses it.
- The Alfred objects table at [DEVELOPMENT.md:34](../../DEVELOPMENT.md#L34) omits the `move_action` branch.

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

1. Mistake 2 (Stick on a blank new note).
2. The canvas rewiring, which also fixes mistake 1.
3. Confirm-before-move (mistake 3).
4. The smaller redundancies.
5. Decide on the reopen timers and on renaming at list time.

## Reproducing mistake 2

Save this outside the repo and run it as `bash stickblank.sh <an existing scratch folder> <path to wip/scratch-n-stick> quit-first`, then again with `open-first`. Each run makes a fresh folder under the scratch folder and deletes nothing.

Before the fix, `quit-first` ends with the sidecar gone and the sticky bundle on colour slot 1 where colour 3 was picked; `open-first` ends with the sticky bundle gone and the `launched` script failing with `No window context`.

```bash
#!/bin/bash
# Simulates Stick on a blank new note in a quick view, with the quick view's
# quit and the stick route's open.js in either order. Creates a fresh folder
# per run under the scratch folder; deletes nothing.
BASE="$1"
W="$2"
ORDER="$3"
S="$BASE/stickblank-$ORDER-$$"
mkdir -p "$S/data" "$S/cache" "$S/notes"
cd "$S" || exit 1
printf '{"lastNotesFolder":"%s/notes","examplesInstalled":"2026-11-29T00:00:00+13:00"}\n' "$S" > "$S/data/state.json"
export alfred_workflow_data="$S/data"
export alfred_workflow_cache="$S/cache"
export notes_folder="$S/notes"

bundle=$("$W/scripts/list.js" "" | python3 -c 'import json,sys; print(json.load(sys.stdin)["items"][0]["arg"])')
id=$(basename "$bundle" .alfredui)
"$W/scripts/window.js" launched "$id" quick edit > /dev/null
"$W/scripts/window.js" colour "$id" quick 3 > /dev/null
echo "[$ORDER] new blank note $id; sidecar after picking colour 3: $(tr -d '\n ' < "$S/notes/.scratchnstick/$id.json")"
echo "[$ORDER] stick prints: $("$W/scripts/window.js" stick "$id" quick "")"
if [ "$ORDER" = "quit-first" ]; then
  "$W/scripts/window.js" quit "$id" quick ""
  out=$(stick_note="$id" stick_mode=edit "$W/scripts/open.js" stick "")
else
  out=$(stick_note="$id" stick_mode=edit "$W/scripts/open.js" stick "")
  "$W/scripts/window.js" quit "$id" quick ""
fi
echo "[$ORDER] open.js printed: $(printf '%s' "$out" | cut -c1-160)"
if [ -e "$S/notes/.scratchnstick/$id.json" ]; then
  echo "[$ORDER] sidecar now: $(tr -d '\n ' < "$S/notes/.scratchnstick/$id.json")"
else
  echo "[$ORDER] sidecar now: gone"
fi
if [ -e "$S/cache/windows/$id.alfredui/context.json" ]; then
  echo "[$ORDER] sticky bundle: present, colour slot $(plutil -extract colour raw -o - "$S/cache/windows/$id.alfredui/context.json")"
else
  echo "[$ORDER] sticky bundle: gone"
fi
echo "[$ORDER] the sticky window's launched script: $("$W/scripts/window.js" launched "$id" sticky edit 2>&1 | cut -c1-160)"
```
