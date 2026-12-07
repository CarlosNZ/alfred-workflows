#!/bin/zsh -f
# Script Filter for every keyword:
#
#   filter.sh lists
#   filter.sh tasks <query>
#   filter.sh all <query>
#   filter.sh add
#
# Prints filter.js's last output again while nothing it depends on has
# changed, so the 0.2 s reruns of `tasks` and `alltasks` don't start osascript
# each time.
# See "The rerun cache" in dev/docs/rerun.md.
#
# The cache, filter-<mode> in the workflow's cache folder, is five lines:
#   the key: the mode, query and variables the output was made for (the
#   Universal Action's text quoted, as it can have line breaks), and
#   Checklister's version
#   the time, in whole seconds, the stamp was taken
#   the stamp (see stamp_paths)
#   the paths filter.js said the output depends on, tab-separated, the notes
#   folder first
#   the output

emulate -L zsh
setopt extended_glob
zmodload -F zsh/stat b:zstat
zmodload -F zsh/files b:zf_mv b:zf_mkdir
zmodload zsh/datetime zsh/mapfile

mode=$1 query=${2-}
cache=${alfred_workflow_cache:?}/filter-$mode
key=$mode$'\t'$query$'\t'${(qqqq)add_text-}$'\t'${list-}$'\t'${order-}$'\t'${done_order-}$'\t'${notes_folder-}$'\t'${alfred_theme-}$'\t'${alfred_workflow_version-}

# Sets REPLY to the name and modification time of the newest note in the
# folder given first, then the modification times of the paths given, "-"
# for a missing one; and `latest` to the newest of those times. Times are in
# whole seconds.
stamp_paths() {
  local -a newest=($1/(#i)*.md(N.om[1])) t
  local p
  REPLY=${newest:t} latest=0
  for p in $newest "$@"; do
    zstat -A t +mtime -- $p 2>/dev/null || t=(-)
    REPLY+=" $t"
    [[ $t == - ]] || (( t <= latest )) || latest=$t
  done
}

typeset -a lines paths
typeset stamp= now=$EPOCHSECONDS
if [[ -r $cache ]]; then
  lines=("${(@f)mapfile[$cache]}")
  paths=(${(ps:\t:)lines[4]})
  if (( $#paths )); then
    stamp_paths $paths
    stamp=$REPLY
    # A time in the second the cache was made could change again within that
    # second, unseen, so a cache is only used once all its times are older.
    if [[ $lines[1] == "$key" && $lines[3] == "$stamp" ]] && (( latest < lines[2] )); then
      print -r -- $lines[5]
      exit
    fi
  fi
fi

# For `alltasks`, filter.js reuses the checklists it last read while this
# stamp is unchanged. See "The checklists cache" in dev/docs/rerun.md.
export filter_stamp=$stamp filter_paths=${(pj:\t:)paths} filter_latest=${latest-0} filter_now=$now
output=$(${0:A:h}/filter.js $mode $query)
print -r -- ${output#*$'\n'}

# The stamp was taken before filter.js read anything, so a change while it ran
# shows at the next run. It's left empty, never matching, when filter.js
# depended on other paths than the ones stamped; the next run stamps those.
typeset found=${output%%$'\n'*}
[[ -n $found ]] || exit
[[ $found == "${(pj:\t:)paths}" ]] || stamp=
zf_mkdir -p ${cache:h}
print -r -- $key$'\n'$now$'\n'$stamp$'\n'$output > $cache.$$ && zf_mv -f $cache.$$ $cache
