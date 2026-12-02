# Review findings

A review of the whole workflow (scripts, UI templates, the canvas in `info.plist`, and the developer notes) looking for mistakes, poor design decisions, unnecessary complexity and redundant code. Nothing was changed as part of the review; this file is the list of what was found and what could be done about each item, for working through later. Delete it once every item is either fixed, moved to a "Still to do" list, or turned down.

The review read the code at commit `13fe4e6` on branch `scratchnotes`, with the uncommitted `info.plist` that was in the working tree at the time. Line numbers below are from that commit and will drift; the function names are the stable reference.

## Verdict

The code is in good shape. What's left is one design decision worth a second look. There is no dead code in the shipping scripts (`noteIcons`, `noteButtonIconNames`, `noteLucideStroke` and `noteDropdownNames` are used only by the dev tools).

## What was checked, and how

- All three test suites pass, run from the workflow folder: `SKIP_TRASH=1 dev/test-storage.sh`, `dev/test-list.sh`, `dev/test-window.sh`. The Trash case of the storage suite was skipped, so it is unverified.
- Nothing else below was tested; it comes from reading the code.

## Design decisions worth questioning

### Reopen after restart costs a lot for what it adds

Each closed window sends an AppleEvent from a quitting helper and leaves a process sleeping for 120 s, which a `ps` scan later looks for ([lib.js:3705](../../scripts/lib.js#L3705)). Every piece is forced by a documented Alfred UI constraint, and [windows.md](windows.md) lists how to remove the feature cleanly. Closed notes are already one ↩ away as 📌💤.

A cheaper version: keep `closed` in the state and let any list run in the same login session delete it, so only states left from an earlier session are offered. The catch is that a note closed on purpose just before a restart may be offered once, and it needs a reliable session start time, which wasn't tested. Leaving this as it is would be a reasonable decision.

On hold: nothing here changes until Alfred's developer responds to the forum thread [Detached AlfredUI windows don't survive a restart](https://www.alfredforum.com/topic/24292-detached-alfredui-windows-dont-survive-a-restart/#comment-126794). The design will be reconsidered in light of that discussion.

## Lean and smart; leave alone

- Pre-built quick bundles with fingerprints.
- Atomic writes that keep birth time and tags.
- `flock` locks, which can't go stale.
- Placeholder escaping, argv instead of `{query}`, and `isNoteId` validation.
- `finish` variables instead of AppleEvents.
- zsh for the per-event scripts.
- The template directive system (`@form`, `@mode`, `@needs` and the rest).
- `text-rules.js` as a separate file of tuned rules.
- `place-window.js` having its own `ps` scan, as it's shared with other workflows and doesn't load `lib.js`.
- markdown-it with `html: false`.
