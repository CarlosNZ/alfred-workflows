# Window positions

`shared/scripts/place-window.sh` and `place-window.js` put an Alfred UI window back on the screen it was left on. Now Playing's mini player, World Clock Cities' detail windows and Scratch'n'Stick's sticky notes use them.

## Why it's needed

A window with `frameautosave` has its frame saved by AppKit, keyed on its package's path, but AppKit restores the frame only on the active screen: a window left on one display reopens at the same relative place on whichever display is active, and that frame is then saved over the old one. Alfred UI has no position setting, and its `window` action can't move a window. Editing the saved frame before the window opens doesn't help either, as AppKit pulls a frame that doesn't match its screen back onto a visible screen. See Scratch'n'Stick's notes on [window frames](../../wip/scratch-n-stick/dev/docs/alfred-ui.md#window-frames) for how AppKit saves and restores them. The request for Alfred UI to do this itself is in [Alfred requests](../../Alfred%20requests.md#alfred-ui-reopen-a-window-on-the-screen-it-was-saved-on).

## How it works

`place-window.sh <package path>` is run by a script Alfred runs, just before the Alfred UI object opens the window. It reads the window's saved frame from Alfred UI's defaults (`NSWindow Frame <package name>-<SHA-1 of its path>` in `com.runningwithcrayons.Alfred-UI`), which has to happen before the window opens, as AppKit saves over it then. That takes about 0.02 s, the only wait it adds to opening a window. It then starts `place-window.js` in the background with the path and the frame, with its output on `/dev/null` so Alfred doesn't wait for it, and returns. With no saved frame (a window's first opening), it does nothing.

`place-window.js` leaves its process group (`setsid`), so stopping the script that started it doesn't stop it. It checks that the screen the frame was saved on is still connected: a screen counts as the saved one if its frame holds the saved visible frame (which changes with the menu bar and Dock) and the window's centre. If none does, as when that display is unplugged or the displays are arranged differently, it leaves the window where AppKit put it. Otherwise it finds the Alfred UI process launched with the package's path (`ps`), waits up to 10 s for its window (`CGWindowListCopyWindowInfo`, which needs no permission), and moves the window to its saved top left through the Accessibility API, checking up to five times while AppKit may still be placing it. AppKit then saves the moved frame. A window already in place is left alone: one restored on the active screen it was saved on, or one that was already open, whose saved frame is where it is.

It needs Alfred's Accessibility permission. A script Alfred runs, and the background processes it starts, have it; a window's own scripts are run by Alfred UI, which doesn't, which is why the move starts from the script before the window opens. Without the permission, `place-window.js` does nothing, and windows open where AppKit puts them.

The window shows on the active screen for about 0.1 s before it moves. Only its position changes, never its size.

JXA can't build the pointer `AXValueCreate` reads a `CGPoint` from; `NSValue`'s `getValue:size:` into an `NSMutableData`'s `mutableBytes` works.

## Using it

Copy both files into the workflow's scripts folder (see [Shared scripts](../../README.md#shared-scripts)), and run `place-window.sh` from the Run Script that comes before the Alfred UI object, on every route into it. Give it the package's path exactly as Alfred opens it: absolute, with no `..`, and with symlinks unresolved, since the saved frame is keyed on that path (Alfred UI standardises it, so `/private/tmp/…` is hashed as `/tmp/…`). An Alfred UI object's relative path is relative to `$alfred_preferences/workflows/$alfred_workflow_uid`, the workflow's folder as Alfred sees it, not the path it links to.

## Testing

`shared/test/place-window.sh` tests reading a saved frame and where a window goes back to. Moving a real window needs Alfred: with two displays, leave the window on the one that isn't active, close it, and open it again from Alfred on the other; it should show there briefly, then move back. Check also that a window left on a display that's since been unplugged opens on the active one and stays there.
