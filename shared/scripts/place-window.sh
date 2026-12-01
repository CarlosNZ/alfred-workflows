#!/bin/sh
# Puts the Alfred UI window about to open from the package at $1 back on the
# screen it was left on, when AppKit would open it on the active screen
# instead. Run it just before the window opens, from a script Alfred runs:
# it reads the window's saved frame, which AppKit saves over once the window
# opens, and starts place-window.js in the background to move the window.
# See shared/docs/window-positions.md in the alfred-workflows repo.
#
# $1 is the package's path exactly as Alfred opens it: absolute, with no
# "..", and symlinks unresolved, as AppKit keys the saved frame on it.
#
# Copied from the repo's shared/scripts by `bin/wf sync-scripts`: edit it
# there, not in a workflow.

bundle=$1
[ -n "$bundle" ] || exit 0
name=$(basename "$bundle" .alfredui)
hash=$(printf %s "$bundle" | /usr/bin/shasum -a 1 | cut -c1-40)
frame=$(/usr/bin/defaults read com.runningwithcrayons.Alfred-UI "NSWindow Frame $name-$hash" 2>/dev/null) || exit 0
# With no output, so Alfred doesn't wait for it.
/usr/bin/osascript -l JavaScript "$(dirname "$0")/place-window.js" "$bundle" "$frame" </dev/null >/dev/null 2>&1 &
