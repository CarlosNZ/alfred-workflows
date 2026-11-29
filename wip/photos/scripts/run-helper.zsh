#!/bin/zsh
# run-helper.zsh <mode> [input] [keyword]: runs the Photos Workflow helper app and prints its
# Alfred JSON. See dev/helper/main.swift for the modes.
#
# The helper is launched through LaunchServices (open), not run directly, so macOS treats it
# as an app of its own: the Photos permission belongs to the helper, as Alfred can't ask for
# one. Its stdout is a named pipe, read until the helper closes it, which it does as soon as
# it has answered, before any work it carries on with. (open -W can't be used to wait: it
# fails when the app exits within a few milliseconds.)
workflow=${0:A:h:h}
cache=${alfred_workflow_cache:?}
mkdir -p "$cache"
pipe=$(mktemp -u "$cache/pipe.XXXXXX")
mkfifo "$pipe" || exit 1
trap 'rm -f "$pipe"' EXIT INT TERM
log=/dev/null
[[ ${alfred_debug:-} == 1 ]] && log="$cache/helper.log"
# -n: a new instance each time, so input is never handed to an instance that's still running.
open -n -g -a "$workflow/Photos Workflow.app" -o "$pipe" --stderr "$log" \
  --args "$1" "$cache" "${@:2}" || exit 1
# The alarm ends the read if the helper never opens the pipe; asking for access waits for the
# user, so it gets longer.
timeout=30
[[ $1 == authorize ]] && timeout=600
perl -e 'alarm shift; exec @ARGV' $timeout cat "$pipe"
