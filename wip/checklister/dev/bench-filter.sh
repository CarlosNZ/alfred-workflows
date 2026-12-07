#!/bin/zsh -f
# Times the Script Filters on folders of copies of Scratch'n'Stick's example
# notes, a third of them with tasks, run from the shell rather than Alfred:
#
#   bench-filter.sh [<number of notes> ...]     default: 6 100 500 2000
#
# For each folder size, the median of several runs of:
#   lists                  filter.js lists, as when `checklists` opens
#   lists, cached          filter.sh lists, opened again with nothing changed
#   tasks rerun            filter.js tasks, a rerun with `list` and `order` set
#   tasks rerun, cached    filter.sh tasks, the same with nothing changed
#   tasks after a change   filter.sh tasks, after the note's time changes
#   alltasks               filter.js all, as when `alltasks` opens
#   alltasks, cached       filter.sh all, a rerun with `order` set and nothing
#                          changed
#   alltasks keystroke     filter.sh all, with a new query each time, which
#                          reuses the checklists it read
#   alltasks after a change  filter.sh all, after a note's time changes
#
# The cached runs are what Alfred gets; the filter.js ones are what it would
# get with no cache. See "The rerun cache" in dev/docs/rerun.md.

emulate -L zsh
zmodload zsh/datetime zsh/mathfunc
here=${0:A:h}
scripts=${here:h}/scripts
examples=(${here:h:h:h}/*/scratch-n-stick/examples/*.md(N))
(( $#examples )) || { print -u2 "Scratch'n'Stick's examples aren't in this repo"; exit 1 }
sizes=($@)
(( $#sizes )) || sizes=(6 100 500 2000)
runs=15
work=$(mktemp -d)
trap "rm -rf ${(q)work}" EXIT

export alfred_workflow_data=$work/data alfred_workflow_cache=$work/cache
export alfred_preferences=$work/no-alfred keyword_lists=checklists

# Runs the command `runs` times, after `before` each time if it's set, and
# prints the median and slowest time in ms.
timed() {
  local label=$1; shift
  local -a times
  local i start
  for i in {1..$runs}; do
    [[ -n ${before-} ]] && eval $before
    start=$EPOCHREALTIME
    "$@" >/dev/null 2>&1
    times+=$(( int((EPOCHREALTIME - start) * 1e6) ))
  done
  times=(${(on)times})
  printf "  %-24s %7.1f ms  (slowest %.1f)\n" $label $(( times[(runs + 1) / 2] / 1e3 )) $(( times[-1] / 1e3 ))
}

for size in $sizes; do
  export notes_folder=$work/notes-$size
  rm -rf $notes_folder $alfred_workflow_data $alfred_workflow_cache
  mkdir -p $notes_folder
  for i in {1..$size}; do cp $examples[$(( (i - 1) % $#examples + 1 ))] $notes_folder/note-$i.md; done
  # note-1 is the first example, the welcome note, which has tasks.
  order=$(list=note-1 $scripts/filter.js tasks "" | sed -n '2s/.*"order":"\([^"]*\)".*/\1/p')
  # Older times, so the cache isn't refused for being made in the same second.
  $scripts/filter.js lists >/dev/null
  touch -t 202001010000 $notes_folder/*.md $notes_folder $alfred_workflow_data/state.json
  print "$size notes"
  timed "lists" $scripts/filter.js lists
  $scripts/filter.sh lists >/dev/null; $scripts/filter.sh lists >/dev/null
  timed "lists, cached" $scripts/filter.sh lists
  export list=note-1 order
  timed "tasks rerun" $scripts/filter.js tasks ""
  $scripts/filter.sh tasks "" >/dev/null; $scripts/filter.sh tasks "" >/dev/null
  timed "tasks rerun, cached" $scripts/filter.sh tasks ""
  before="touch $notes_folder/note-1.md" timed "tasks after a change" $scripts/filter.sh tasks ""
  unset list order
  timed "alltasks" $scripts/filter.js all
  export order=$($scripts/filter.js all | sed -n 2p | plutil -extract variables.order raw -o - -)
  touch -t 202001010000 $notes_folder/*.md $notes_folder $alfred_workflow_data/state.json
  $scripts/filter.sh all >/dev/null; $scripts/filter.sh all >/dev/null
  timed "alltasks, cached" $scripts/filter.sh all
  n=0
  keystroke() { $scripts/filter.sh all "x$(( ++n ))" }
  timed "alltasks keystroke" keystroke
  before="touch $notes_folder/note-1.md" timed "alltasks after a change" $scripts/filter.sh all
  unset order
done
