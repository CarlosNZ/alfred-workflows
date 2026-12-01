#!/bin/bash
# Button handler: performs the action, then re-polls so the panel updates
# immediately instead of waiting for the next pulse.
# Test it on its own:  ./scripts/control.sh playpause | jq

. "$(dirname "$0")/lib.sh"
JUMP=15   # seconds jumped back or forward

# Read the player state every 0.1s or so, for up to about 1.5s, until a jq
# test is true of it. The arguments are jq's: options, then the test.
wait_until() {
  local i
  for i in {1..18}; do
    adapter get --no-artwork --now | jq -e "$@" && return
    sleep 0.05
  done
}

# Seek $1 seconds from the current position (negative to go back), clamped
# to the track, and wait for the player to report the new position. Does
# nothing without a duration (e.g. live streams). Jumps run one at a time,
# under a lock (a directory, as mkdir is atomic). See "Jumping back and
# forward" in DEVELOPMENT.md.
jump() {
  local lock="$CACHE/jump.lock" held="" to i
  for i in {1..50}; do
    mkdir "$lock" 2>/dev/null && held=1 && break
    # No jump holds the lock this long: a killed one left it.
    [ -n "$(find "$lock" -maxdepth 0 -mtime +3s 2>/dev/null)" ] && rmdir "$lock" 2>/dev/null
    sleep 0.1
  done
  to=$(adapter get --no-artwork --now --micros | jq -r --argjson d "$1" '
    select(.durationMicros > 0)
    | [(.elapsedTimeNowMicros // .elapsedTimeMicros // 0) + $d * 1000000, .durationMicros]
    | min | [., 0] | max | floor')
  if [ -n "$to" ] && adapter seek "$to"; then
    # A playing track has moved on from the target by the time since the seek.
    wait_until --argjson to "$to" --argjson at "$(jq -n now)" '
      (.elapsedTimeNow // 0) - $to / 1000000 - (if .playing then now - $at else 0 end)
      | fabs < 1'
  fi
  [ -n "$held" ] && rmdir "$lock" 2>/dev/null
}

# jq: what a command can change, as [playing, track, position in seconds].
JQ_SNAPSHOT='[.playing, ([.title, .artist, .album] | join("|")), (.elapsedTimeNow // 0)]'

# Send MediaRemote command $1 (see the adapter README's `send` table), then
# wait for the player to publish a change: playing or paused, another track,
# or an earlier position (previous restarting the track). Sends nothing when
# nothing is playing. See "Play/pause, next and previous" in DEVELOPMENT.md.
send_and_wait() {
  local before
  before=$(adapter get --no-artwork --now | jq -c "values | $JQ_SNAPSHOT")
  [ -n "$before" ] || return
  adapter send "$1"
  wait_until --argjson b "$before" "$JQ_SNAPSHOT"' as $n
    | $n[0] != $b[0] or $n[1] != $b[1] or $n[2] < $b[2] - 1'
}

case "$1" in
  playpause) send_and_wait 2 ;;   # kMRTogglePlayPause
  next)      send_and_wait 4 ;;   # kMRNextTrack
  prev)      send_and_wait 5 ;;   # kMRPreviousTrack
  back)      jump "-$JUMP" ;;
  forward)   jump "$JUMP" ;;
esac >/dev/null 2>&1

# The command has waited for the player to publish its new state.
exec "$(dirname "$0")/poll.sh"
