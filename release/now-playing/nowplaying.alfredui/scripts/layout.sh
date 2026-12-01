#!/bin/bash
# Switches the open panel between the portrait and landscape layouts, and
# saves the choice for window.sh. Run by the rotate button with "toggle";
# also takes "portrait" or "landscape". See "Layouts" in DEVELOPMENT.md.
# Test it on its own:  ./scripts/layout.sh toggle | jq 'del(.replace)'

. "$(dirname "$0")/lib.sh"

case "$1" in
  portrait|landscape) layout="$1" ;;
  toggle) [ "$(current_layout)" = landscape ] && layout=portrait || layout=landscape ;;
  *) echo "usage: layout.sh toggle|portrait|landscape" >&2; exit 1 ;;
esac

mkdir -p "$DATA"
echo "$layout" > "$DATA/layout"
touch "$CACHE/rotate-shown"

# Deep merge (*): poll.sh can also `replace` (the top row's app view), and
# the rotate button is added to its `update` ids rather than replacing them.
jq -nc --argjson content "$(content_view "$layout" "$(content_kind)")" --argjson size "$(layout_size "$layout")" \
   --argjson rotate "$(rotate_button "$layout")" --argjson poll "$("$(dirname "$0")/poll.sh")" '
  {replace: {ids: {content: $content}}, window: {resize: $size}}
  * $poll * {update: {ids: {rotate: $rotate}}}'
