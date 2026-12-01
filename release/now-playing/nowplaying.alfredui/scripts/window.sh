#!/bin/bash
# Builds the panel's window definition from the workflow's preferences and
# the saved layout, and writes it to $CACHE/window.json, which ui.json's
# `window` loads. A Run Script object runs it before every route into the
# Alfred UI object. See "Building the window from the preferences" in
# DEVELOPMENT.md.
#
# Preferences (User Configuration, as environment variables):
#   window_buttons  "1" for a title bar with window buttons, "0" borderless
#   corner_radius   0-32, the borderless window's corner radius
#   transparency    0-100; the tint's alpha is (100 - transparency) / 100
#   rotate_button   "shown", "fade" or "hidden": the rotate button's fade
#   default_app     the app shown when nothing is playing
# window_buttons, rotate_button and default_app are also saved to $CACHE for
# the panel's scripts, which don't get the preferences.
#
# Test it on its own:
#   window_buttons=0 corner_radius=24 transparency=30 ./scripts/window.sh
#   jq '. | del(.root)' ~/Library/Caches/net.smithnz.carl.nowplaying/window.json

. "$(dirname "$0")/lib.sh"

# Print $1 if it's a whole number from 0 to $3, else the default $2.
number() {
  case "$1" in
    ''|*[!0-9]*) echo "$2" ;;
    *) [ "$1" -le "$3" ] && echo "$1" || echo "$2" ;;
  esac
}

buttons=$([ "${window_buttons:-1}" = 0 ] && echo false || echo true)
radius=$(number "${corner_radius:-}" 16 32)
transparency=$(number "${transparency:-}" 45 100)
layout=$(current_layout)
rm -f "$CACHE/toprow-app"
touch "$CACHE/rotate-shown"
# Forget the bundle IDs that had no app, so each open looks them up afresh
# (app_path in lib.sh).
find "$CACHE" -maxdepth 1 -name 'app-*' -empty -delete
printf '%s' "${default_app:-}" > "$CACHE/default-app"
printf '%s' "$buttons" > "$CACHE/window-buttons"
printf '%s' "${rotate_button:-fade}" > "$CACHE/rotate-button"
kind=$(content_kind)

# Write to a temporary file and move it into place, so Alfred never reads a
# half-written window definition.
out="$CACHE/window.json"
jq --argjson buttons "$buttons" --argjson radius "$radius" --argjson t "$transparency" \
   --argjson toprow "$(toprow_view "" "$layout")" \
   --argjson content "$(content_view "$layout" "$kind")" --argjson size "$(layout_size "$layout")" '
  (if $buttons then . else . + {borderless: true, cornerradius: $radius} end)
  | .size = $size
  | .root.background = "rgb(18, 18, 20, \((100 - $t) / 100))"
  | .root.components |= map(
      if .id == "toprow" then $toprow
      elif .id == "content" then $content
      else . end)
' "$ROOT/window.json" > "$out.tmp" && mv "$out.tmp" "$out"

# Put the panel back on the screen it was left on. The path is the one Alfred
# opens the bundle by, through the workflows folder, as the saved frame is
# keyed on it. See "Window" in DEVELOPMENT.md.
if [ -n "${alfred_preferences:-}" ] && [ -n "${alfred_workflow_uid:-}" ]; then
  "$ROOT/scripts/place-window.sh" "$alfred_preferences/workflows/$alfred_workflow_uid/nowplaying.alfredui"
fi
