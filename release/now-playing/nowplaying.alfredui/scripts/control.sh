#!/bin/bash
# Button handler: performs the action, then re-polls so the panel updates
# immediately instead of waiting for the next pulse.
# Test it on its own:  ./scripts/control.sh playpause | jq

. "$(dirname "$0")/lib.sh"
JUMP=15   # seconds jumped back or forward

# Seek $1 seconds from the current position (negative to go back), clamped
# to the track. The adapter's `seek` takes an absolute position in
# microseconds, so it's worked out from `get --now --micros`. Does nothing
# without a duration (e.g. live streams), as there's no timeline to seek in.
#
# The player takes a moment (up to about 0.7s for Spotify) to report the new
# position, and a jump started before then would start from the old one, so
# quick repeated clicks would jump only once. So each jump waits, up to 1.5s,
# until the reported position is within a second of where it seeked to, and
# jumps run one at a time, under a lock (a directory, as mkdir is atomic).
# The panel's buttons run their scripts asynchronously, so a click can start
# while a jump is still running.
jump() {
  local lock="$CACHE/jump.lock" to i
  for i in {1..50}; do mkdir "$lock" 2>/dev/null && break; sleep 0.1; done
  to=$(adapter get --no-artwork --now --micros | jq -r --argjson d "$1" '
    select(.durationMicros > 0)
    | [(.elapsedTimeNowMicros // .elapsedTimeMicros // 0) + $d * 1000000, .durationMicros]
    | min | [., 0] | max | floor')
  if [ -n "$to" ] && adapter seek "$to"; then
    for i in {1..15}; do
      adapter get --no-artwork --now --micros \
        | jq -e --argjson to "$to" '(.elapsedTimeNowMicros // 0) - $to | fabs < 1000000' && break
      sleep 0.1
    done
  fi
  rmdir "$lock" 2>/dev/null
}

# Print what a command can change, as JSON: whether it's playing, the track,
# and the position in seconds.
snapshot() {
  adapter get --no-artwork --now \
    | jq -c '[.playing, ([.title, .artist, .album] | join("|")), (.elapsedTimeNow // 0)]'
}

# Send MediaRemote command $1 (see the adapter README's `send` table), then
# wait, up to about 1.5s, for the player to publish a change: playing or
# paused, another track, or an earlier position (previous restarting the
# track). See "Play/pause, next and previous" in DEVELOPMENT.md.
send_and_wait() {
  local before i
  before=$(snapshot)
  adapter send "$1"
  [ -n "$before" ] || return
  for i in {1..15}; do
    snapshot | jq -e --argjson b "$before" \
      '.[0] != $b[0] or .[1] != $b[1] or .[2] < $b[2] - 1' && break
    sleep 0.05
  done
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
