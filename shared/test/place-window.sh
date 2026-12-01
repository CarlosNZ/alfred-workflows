#!/bin/zsh -f
# Tests place-window.js's reading of a saved frame and where it puts a window
# back, with three screens laid out as main display, a laptop below it and a
# portrait monitor to its right. Moving a real window is checked by hand; see
# shared/docs/window-positions.md.

emulate -L zsh
script=${0:A:h:h}/scripts/place-window.js
failures=0

expect() {
  if [[ $2 == "$3" ]]; then
    print -r -- "ok    $1"
  else
    print -r -- "FAIL  $1"$'\n'"      got:      $2"$'\n'"      expected: $3"
    (( failures++ ))
  fi
}

# Evaluates the JavaScript expression $1 with place-window.js loaded, `point`
# giving where the window saved as its argument goes back to.
positions() {
  osascript -l JavaScript -e '
    ObjC.import("Foundation");
    function run(argv) {
      const source = $.NSString.stringWithContentsOfFileEncodingError(argv[0], $.NSUTF8StringEncoding, null).js;
      (0, eval)(source.replace(/^#!.*/, ""));
      const screens = [
        { x: 0, y: 0, width: 3440, height: 1440 },
        { x: 1920, y: -982, width: 1512, height: 982 },
        { x: 3440, y: -944, width: 1440, height: 2560 },
      ];
      const point = (text) => JSON.stringify(restorePoint(parseSavedFrame(text), screens));
      return new Function("point", "screens", `return (${argv[1]});`)(point, screens);
    }' $script "$1"
}

expect "a saved frame is read" "$(positions 'JSON.stringify(parseSavedFrame("4504 -868 360 279 3440 -944 1440 2530 "))')" '{"window":{"x":4504,"y":-868,"width":360,"height":279},"screen":{"x":3440,"y":-944,"width":1440,"height":2530}}'
expect "text that isn't a frame isn't read" "$(positions '[parseSavedFrame(""), parseSavedFrame("1 2 3 4"), parseSavedFrame("1 2 0 4 5 6 7 8"), parseSavedFrame("a b c d e f g h")].map(String).join(" ")')" "null null null null"
expect "on the portrait monitor, the top left from the top of the main display" "$(positions 'point("3600 1100 360 320 3440 -944 1440 2530")')" '{"x":3600,"y":20}'
expect "on the laptop, below the main display" "$(positions 'point("2000 -600 360 320 1920 -982 1512 949")')" '{"x":2000,"y":1720}'
expect "on the main display, whatever its menu bar and Dock leave" "$(positions 'point("1000 500 360 288 0 0 3440 1410")')" '{"x":1000,"y":652}'
expect "a screen that isn't connected (or has moved) has nothing to go back to" "$(positions 'point("-264 -487 360 288 -840 -982 1512 949")')" "null"
expect "nor does a window whose centre is off its screen" "$(positions 'point("3000 1100 360 320 3440 -944 1440 2530")')" "null"
expect "no saved frame, nothing to do" "$(positions 'point("")')" "null"

print
if (( failures )); then print "FAILED: $failures"; exit 1; else print "All passed"; fi
