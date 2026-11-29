#!/bin/zsh -f
# A closed sticky window's forget timer: forget.sh "<closed> <seconds> <state>",
# one argument, as the `forget` External Trigger passes it. After <seconds>,
# deletes the state file <state> if its `closed` is still <closed>.
# runningForgetTimers finds running timers by this name and argument, so keep
# both. See "Reopening after a restart" in dev/docs/windows.md.

read -r closed seconds state_path <<< "$1"
[[ -n $state_path && $closed == <-> && $seconds == <-> ]] || exit 1
# zselect waits within this process (its -t is in hundredths of a second), so
# a timer is one process, and killing it leaves nothing behind.
zmodload zsh/zselect
zselect -t $(( seconds * 100 ))
state=$(<$state_path) 2>/dev/null || exit 0
[[ $state == *\"closed\":${closed}[,\}]* ]] && rm -f -- $state_path
exit 0
