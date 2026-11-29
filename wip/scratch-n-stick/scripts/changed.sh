#!/bin/zsh -f
# The web view's `changed` event: changed.sh <url> <id> <form>, where <url> is
# the page's URL ({value:web.src}), whose fragment carries the page's messages
# (see ui/view.js):
#
#   #ready-<opacity>[-<rrggbb>]-<n>   the page has drawn: shows the web view,
#                                     and in a quick view colours the strip
#                                     along the top, unless the window is in
#                                     Edit
#   #t-<line>-<x|o>-<n>               a task box was clicked: window.js tick
#
# Anything else is ignored. Alfred waits for this on every change of URL, in a
# quick view inside its own process, so it's zsh with builtins only. See "The
# page talks by changing its fragment" in dev/docs/view-mode.md.

setopt extended_glob

# Whether the window's state says it's in Edit. The ID arrives escaped as it
# is in the window (see escapeForAlfredUi in lib.js).
in_edit() {
  local id=${2//(#b)\{$'⁠'(var|const|value|data):/\{$match[1]:} state
  [[ -n $id && $id != .* && $id != */* && -n ${alfred_workflow_cache:-} ]] || return 1
  state=$(<$alfred_workflow_cache/state/$id.json) 2>/dev/null || return 1
  [[ $state == *'"form":"'$3'"'* && $state == *'"mode":"edit"'* ]]
}

fragment=${1#*\#}
[[ $fragment == $1 ]] && exit 0
if [[ $fragment =~ '^ready-(0|1|0?\.[0-9]+|1\.0+)(-([0-9a-f]{6}))?-[0-9]+$' ]]; then
  opacity=${match[1]/#./0.}
  panel=$match[3]
  in_edit "$@" && exit 0
  strip=
  [[ $3 == quick && -n $panel ]] && strip=",\"titlestrip\":{\"background\":\"#$panel\",\"opacity\":$opacity}"
  print -r -- "{\"update\":{\"ids\":{\"web\":{\"opacity\":$opacity}$strip}}}"
elif [[ $fragment =~ '^t-([0-9]+)-([xo])-[0-9]+$' ]]; then
  exec "${0:A:h}/window.js" tick "$2" "$3" "$match[1]" "$match[2]"
fi
