#!/bin/zsh
# Runs the chosen result's action, from its `action` variable.
#   reveal     $1 is a photo's local identifier: show it in Photos
#   authorize  ask macOS for Photos access, then reopen Alfred on the search $1
#   settings   $1 is a System Settings URL: open it
case ${action:-} in
  reveal)
    # Photos' AppleScript media item ids are PhotoKit local identifiers.
    osascript -e 'on run argv' -e 'tell application "Photos"' -e 'activate' \
      -e 'spotlight media item id (item 1 of argv)' -e 'end tell' -e 'end run' "$1"
    ;;
  authorize)
    ${0:A:h}/run-helper.zsh authorize
    osascript -e 'on run argv' -e 'tell application id "com.runningwithcrayons.Alfred" to search (item 1 of argv) & " "' \
      -e 'end run' "$1"
    ;;
  settings)
    open "$1"
    ;;
esac
