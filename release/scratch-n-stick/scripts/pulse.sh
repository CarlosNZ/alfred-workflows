#!/bin/zsh -f
# A sticky window's pulse, while Checklister is installed: pulse.sh <id> <form>.
# Runs window.js refresh only when the note's file has changed since the
# window last loaded or saved it: its signature, "<inode>:<mtime>:<size>
# <path>" (noteFileSignature in lib.js), differs from <cache>/state/<id>.disk,
# or that is missing. "none" there means the note had no file, so there's
# nothing to watch. Nothing runs while the window is asking what to do or is
# closing. It runs every few seconds in every such window, so it's zsh with
# builtins only. See "Changes made elsewhere" in dev/docs/windows.md.

setopt extended_glob

# The ID arrives escaped as it is in the window (see escapeForAlfredUi in
# lib.js).
id=${1//(#b)\{$'⁠'(var|const|value|data):/\{$match[1]:}
form=$2
[[ -n $id && $id != .* && $id != */* && -n ${alfred_workflow_cache:-} ]] || exit 0
state_path=$alfred_workflow_cache/state/$id
state=$(<$state_path.json) 2>/dev/null || exit 0
[[ $state == *'"form":"'$form'"'* ]] || exit 0
[[ $state == *'"conflict":'* || $state == *'"gone":'* || $state == *'"closed":'* ]] && exit 0

if [[ -r $state_path.disk ]]; then
  recorded=$(<$state_path.disk)
  [[ $recorded == none ]] && exit 0
  file=${recorded#* }
  zmodload -F zsh/stat b:zstat
  typeset -A info
  if zstat -L -H info -- $file 2>/dev/null; then
    [[ "$info[inode]:$info[mtime]:$info[size] $file" == $recorded ]] && exit 0
  fi
fi
exec "${0:A:h}/window.js" refresh "$1" "$form"
