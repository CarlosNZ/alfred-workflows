# Shared helpers, sourced by all the scripts.

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
VENDOR="$ROOT/vendor"
# The vendored jq comes first, so every macOS runs the same jq (/usr/bin/jq
# only ships from macOS 15, and its version follows the OS).
export PATH="$VENDOR/jq/bin:/usr/bin:/bin:$PATH"

# The workflow's icon, in the workflow folder (the bundle's parent).
WORKFLOW_ICON="$(dirname "$ROOT")/icon.png"

# The panel and the Script Filter both run with the workflow's cache folder,
# so they share artwork and app lookups.
CACHE="${alfred_workflow_cache:-$HOME/Library/Caches/net.smithnz.carl.nowplaying}"
mkdir -p "$CACHE"

# The adapter's stderr from the latest load_track, empty when it had none.
ADAPTER_STDERR="$CACHE/adapter-stderr"

# Settings chosen in the panel itself (the layout) persist in the workflow's
# data folder.
DATA="${alfred_workflow_data:-$HOME/Library/Application Support/net.smithnz.carl.nowplaying}"

# Print the saved layout: "portrait" (the default) or "landscape".
current_layout() {
  local layout
  layout=$(cat "$DATA/layout" 2>/dev/null)
  case "$layout" in
    landscape) echo landscape ;;
    *) echo portrait ;;
  esac
}

# Print the window's starting size for layout $1, as JSON. Landscape's height
# makes the artwork's cell square, so it's taller by the inset that clears
# the window buttons. See "Layouts" in DEVELOPMENT.md.
layout_size() {
  case "$1" in
    landscape) echo "{\"width\": 620, \"height\": $((316 + $(landscape_inset)))}" ;;
    *) echo '{"width": 340, "height": 540}' ;;
  esac
}

# Succeed when the window has window buttons (the `window_buttons`
# preference, on by default), rather than being borderless. The panel's
# scripts don't see the workflow's preferences, so window.sh saves it to
# $CACHE/window-buttons.
has_window_buttons() {
  [ "$(cat "$CACHE/window-buttons" 2>/dev/null)" != false ]
}

# Print how far the landscape content is inset from the top: LANDSCAPE_INSET
# to clear the window buttons, or 0 for a borderless window, which has none.
landscape_inset() {
  has_window_buttons && echo "$LANDSCAPE_INSET" || echo 0
}

# Print the `content` view for layout $1, as JSON: the artwork, the text
# (text_view, for kind $2: "track", the default, or "idle") and the controls
# (progress and buttons), from parts/art.json and parts/controls.json,
# arranged for that layout. The idle kind has no controls. The three image
# views of parts/art.json get the workflow's icon, at the size the pulse's
# images will have. See "Layouts", "Default app" and "Artwork" in
# DEVELOPMENT.md.
#
# In points: the space between the content and the window's edges, the top
# row's distance from the top edge, its height and the gap below it in each
# layout, the inset that clears the window buttons in landscape, and how far
# the idle text is raised in each layout. See "Layouts" in DEVELOPMENT.md.
PANEL_MARGIN=16
TOPROW_TOP=8
TOPROW_HEIGHT=28
PORTRAIT_GAP=6
LANDSCAPE_GAP=14
LANDSCAPE_INSET=16
IDLE_LIFT_PORTRAIT=40
IDLE_LIFT_LANDSCAPE=18
content_view() {
  jq -n --arg layout "$1" --argjson margin "$PANEL_MARGIN" --argjson row "$TOPROW_HEIGHT" \
     --argjson rowtop "$TOPROW_TOP" --argjson pgap "$PORTRAIT_GAP" \
     --argjson lgap "$LANDSCAPE_GAP" --argjson inset "$(landscape_inset)" --slurpfile art "$ROOT/parts/art.json" \
     --argjson text "$(text_view "${2:-track}")" --slurpfile controls "$ROOT/parts/controls.json" \
     --arg kind "${2:-track}" --argjson plift "$IDLE_LIFT_PORTRAIT" --argjson llift "$IDLE_LIFT_LANDSCAPE" \
     --arg icon "$WORKFLOW_ICON" --argjson iconsize "$IDLE_ART_SIZE" \
     --argjson appsize "$APP_ART_SIZE" '
    ($art[0]
     | (.components[] | select(.id == "art") | .image) = {type: "file", src: $icon}
     | (.components[] | select(.id == "idleart") | .components[]
        | select(.id == "idleartimage") | .image)
         = {type: "file", src: $icon, size: {width: $iconsize, height: $iconsize}}
     | (.components[] | select(.id == "appart") | .components[]
        | select(.id == "appartimage") | .image)
         = {type: "file", src: $icon, size: {width: $appsize, height: $appsize}}) as $art
    | ($kind == "idle") as $idle
    | (if $idle then [] else $controls end) as $controls
    | {left: $margin, right: $margin, bottom: $margin} as $sides
    | {id: "content", type: "view"}
    + if $layout == "landscape" then {
        layout: "grid", rows: 1, cols: 2, spacing: 20,
        constraints: {insets: ($sides + {top: ($margin + $inset)})},
        components: [$art, {
          type: "view", layout: "border", spacing: 14,
          constraints: {insets: {top: ($rowtop + $row + $lgap - $margin - $inset)}},
          components: ([
            $text + {constraints: ({region: "centre", position: "centre", stretch: "horizontal"}
              + if $idle then {insets: {bottom: (2 * $llift)}} else {} end)}
          ] + [$controls[] + {constraints: {region: "bottom"}}])
        }]
      } else {
        layout: "border", spacing: 14,
        constraints: {insets: ($sides + {top: ($rowtop + $row + $pgap)})},
        components: [$art + {constraints: {region: "centre"}}, {
          type: "view", layout: "inline", direction: "vertical", spacing: 24,
          constraints: ({region: "bottom"} + if $idle then {insets: {bottom: $plift}} else {} end),
          components: ([$text] + $controls)
        }]
      } end'
}

# Print the text view for kind $1, as JSON: "track" is the title, artist
# and album labels (parts/text.json), which status messages use too; "idle"
# is for when nothing is playing (parts/idle.json): the default app's icon,
# with "No media playing" over it and the `opendefault` button over both, so
# a click opens the app, and below that a hint to click the icon. With no
# default app, the icon and button are hidden and the hint is empty.
# `stroked` outlines "No media playing", IDLE_STROKE points wide. See
# "Default app" in DEVELOPMENT.md.
IDLE_STROKE=1.5
text_view() {
  if [ "$1" = idle ]; then
    jq -c --arg app "$(default_app)" --argjson r "$IDLE_STROKE" "$JQ_APPNAME"'
      def stroked($label):
        ([[-1, -1], [0, -1], [1, -1], [-1, 0], [1, 0], [-1, 1], [0, 1], [1, 1]][] as [$x, $y]
        | (if $x != 0 and $y != 0 then 0.7 else 1 end * $r) as $d
        | $label + {colour: "rgb(0, 0, 0, 1)", opacity: 0.75, constraints: ($label.constraints + {
            stretch: "horizontal",
            insets: {bottom: ($label.constraints.insets.bottom - $y * $d),
                     left: ([2 * $x * $d, 0] | max), right: ([-2 * $x * $d, 0] | max)}})}
        | del(.id, .accessibility)),
        $label;
      ($app | appname) as $name
      | ("Open \($name)") as $tip
      | .components |= map(
        if .id == "hint" then
          .text = (if $app == "" then "" else "Click the icon to open \($name)" end)
        else .components |= (map(
          if .id == "idleicon" then
            if $app == "" then .hidden = true
            else .image = {type: "fileicon", src: $app, size: {width: 112, height: 112}} end
          elif .id == "idletext" then [stroked(.)]
          elif .id == "opendefault" then
            if $app == "" then .hidden = true
            else .tooltip = $tip | .accessibility = {label: $tip} end
          else . end) | flatten)
        end)' "$ROOT/parts/idle.json"
  else
    jq -c . "$ROOT/parts/text.json"
  fi
}

# Read JSON Actions on stdin and add a `replace` of the `content` view when
# the kind of text it shows should change to $1 ("track" or "idle"; see
# text_view). The kind last drawn is in $CACHE/content-kind; window.sh and
# layout.sh build the content with the kind recorded there. See "Default
# app" in DEVELOPMENT.md.
with_content() {
  local state="$CACHE/content-kind"
  if [ "$(cat "$state" 2>/dev/null || echo track)" = "$1" ]; then
    cat
  else
    printf '%s' "$1" > "$state"
    jq -c --argjson view "$(content_view "$(current_layout)" "$1")" '.replace.ids.content = $view'
  fi
}

# Print the kind of text the `content` view last drawn shows (see
# with_content).
content_kind() {
  [ "$(cat "$CACHE/content-kind" 2>/dev/null)" = idle ] && echo idle || echo track
}

# Run the vendored adapter. The adapter requires absolute paths, hence $ROOT.
# Set ADAPTER=/path/to/mock to test without the real thing.
adapter() {
  if [ -n "${ADAPTER:-}" ]; then
    "$ADAPTER" "$@"
  else
    /usr/bin/perl "$VENDOR/mediaremote-adapter.pl" "$VENDOR/MediaRemoteAdapter.framework" "$@"
  fi
}

# Print the top row's `app` view (icon and name) as JSON, from
# parts/toprow.json, showing app $1 (an app path; empty hides both). A click
# on the view opens or focuses the app (openapp.sh).
app_view() {
  jq -c --arg app "$1" "$JQ_APPNAME"'
    .components[] | select(.id == "app")
    | (if $app == "" then . else .events = [{triggers: "clicked",
        action: {type: "script", src: "./scripts/openapp.sh", args: [$app], async: true}}] end)
    | .components |= map(
        if .id == "appicon" then
          . + (if $app == "" then {hidden: true}
               else {hidden: false, image: {type: "fileicon", src: $app, size: {width: 26, height: 26}}} end)
        elif .id == "appname" then
          .text = ($app | appname)
        else . end)' "$ROOT/parts/toprow.json"
}

# Print the properties of the top row's `rotate` button for layout $1, as
# JSON: it shows the current layout's shape with a rotate arrow, and switches
# to the other layout when clicked (layout.sh toggle).
rotate_button() {
  case "$1" in
    landscape) jq -nc '{image: {type: "symbol", src: "rectangle.landscape.rotate"},
                        tooltip: "Switch to portrait (⌘R)", accessibility: {label: "Switch to portrait"}}' ;;
    *) jq -nc '{image: {type: "symbol", src: "rectangle.portrait.rotate"},
                tooltip: "Switch to landscape (⌘R)", accessibility: {label: "Switch to landscape"}}' ;;
  esac
}

# With the `rotate_button` preference at "fade" (the default), the rotate
# button fades from START_OPACITY to END_OPACITY over FADE_DURATION seconds
# after the panel opens or switches layout, and is hidden at the end of the
# fade when END_OPACITY is 0. The fade starts at the modification time of
# $CACHE/rotate-shown, which window.sh and layout.sh touch. "shown" keeps it
# at START_OPACITY and "hidden" hides it; window.sh saves the preference to
# $CACHE/rotate-button. See "Layouts" in DEVELOPMENT.md.
START_OPACITY=1
END_OPACITY=0.25
FADE_DURATION=300

# Print the rotate button's `opacity` and `hidden` at this point in its fade,
# as JSON. A FADE_DURATION of 0 puts it at the end straight away.
rotate_fade() {
  local to="$END_OPACITY" dur="$FADE_DURATION"
  case "$(cat "$CACHE/rotate-button" 2>/dev/null)" in
    shown) to="$START_OPACITY" ;;
    hidden) to=0 dur=0 ;;
  esac
  jq -nc --argjson start "$(stat -f %m "$CACHE/rotate-shown" 2>/dev/null || date +%s)" \
     --argjson from "$START_OPACITY" --argjson to "$to" --argjson dur "$dur" '
    (if $dur > 0 then [(now - $start) / $dur, 1] | min else 1 end) as $f
    | {opacity: ($from + ($to - $from) * $f), hidden: ($to == 0 and $f == 1)}'
}

# Read JSON Actions on stdin and add the rotate button's fade to the update.
with_rotate_fade() {
  jq -c --argjson fade "$(rotate_fade)" '.update.ids.rotate = $fade'
}

# Print the top row (parts/toprow.json) as JSON, with the `app` view showing
# app $1 and the `rotate` button set for layout $2, as far into its fade as
# it is now.
toprow_view() {
  jq -c --argjson app "$(app_view "$1")" --argjson rotate "$(rotate_button "$2")" \
     --argjson margin "$PANEL_MARGIN" --argjson top "$TOPROW_TOP" --argjson fade "$(rotate_fade)" '
    .constraints.insets = {top: $top, left: $margin, right: $margin}
    | .components |= map(
      if .id == "app" then $app
      elif .id == "rotate" then . + $rotate + $fade
      else . end)' "$ROOT/parts/toprow.json"
}

# Read JSON Actions on stdin and add a `replace` of the top row's `app` view
# when the app it shows should change to $1 (an app path, or empty for none).
# The view is replaced, not updated, so that it's measured with the name in
# place. The app last drawn is in $CACHE/toprow-app, which window.sh removes,
# so a newly opened panel gets its app on the first pulse. See "Playing app"
# in DEVELOPMENT.md.
with_toprow() {
  local state="$CACHE/toprow-app"
  if [ -f "$state" ] && [ "$(cat "$state")" = "$1" ]; then
    cat
  else
    printf '%s' "$1" > "$state"
    jq -c --argjson view "$(app_view "$1")" '.replace.ids.app = $view'
  fi
}

# Print the artwork view's image for SF Symbol $1, as JSON.
symbol_image() {
  jq -nc --arg sym "$1" '{type: "symbol", src: $sym, size: {width: 96}}'
}

# Print the default app's path (the `default_app` preference), or nothing
# when it isn't set or doesn't exist. The panel's scripts don't see the
# workflow's preferences, so window.sh saves it to $CACHE/default-app.
default_app() {
  local app
  app="$(cat "$CACHE/default-app" 2>/dev/null)"
  [ -n "$app" ] && [ -e "$app" ] && printf '%s' "$app"
}

# Print an update that shows a status message instead of a track: title $1,
# subtitle $2 and image $3 (JSON, e.g. from symbol_image) as the artwork.
# Pass it through with_content track and with_toprow "".
show_message() {
  jq -nc --arg t "$1" --arg s "$2" --argjson img "$3" '{update: {ids: {
    art:       {image: $img, hidden: false},
    idleart:   {hidden: true},
    appart:    {hidden: true},
    title:     {text: $t},
    artist:    {text: $s},
    album:     {text: ""},
    progress:  {progress: 0, hidden: true},
    elapsed:   {text: "", hidden: true},
    duration:  {text: "", hidden: true},
    playpause: {image: {type: "symbol", src: "play.fill"}}
  }}}'
}

# Print the update for when nothing is playing: the workflow's icon (the
# `idleart` view, IDLE_ART_SIZE points at most) in place of the artwork. The
# idle text needs no update. Pass it through with_content idle and
# with_toprow "". See "Default app" in DEVELOPMENT.md.
IDLE_ART_SIZE=256
idle_update() {
  jq -nc '{update: {ids: {art: {hidden: true}, idleart: {hidden: false}, appart: {hidden: true}}}}'
}

# Print the update ids that show the track's artwork, as JSON: the artwork
# file $1, else the icon of the playing app $2, else the workflow's icon.
# Either icon goes in the `appart` view, APP_ART_SIZE points at most. See
# "Artwork" in DEVELOPMENT.md.
APP_ART_SIZE=256
app_art() {
  jq -nc --arg art "$1" --arg app "$2" --arg icon "$WORKFLOW_ICON" --argjson size "$APP_ART_SIZE" '
    {idleart: {hidden: true}}
    + if $art != "" then
        {art: {image: {type: "file", src: $art}, hidden: false}, appart: {hidden: true}}
      else
        {art: {hidden: true}, appart: {hidden: false},
         appartimage: {image: (if $app != "" then {type: "fileicon", src: $app} else {type: "file", src: $icon} end)
                              + {size: {width: $size, height: $size}}}}
      end'
}

# Pulse intervals in seconds: fast while a track is loaded, playing or paused
# (see "Pulse interval" in DEVELOPMENT.md for why paused too), slower when
# nothing is playing. PULSE_TRACK must match "interval" in ui.json.
PULSE_TRACK=1
PULSE_IDLE=3

# Read JSON Actions on stdin and add a "pulse" action setting the interval to
# $1 seconds. It's sent on every poll: see "Pulse interval" in DEVELOPMENT.md.
with_pulse() {
  jq -c --argjson i "$1" '. + {pulse: {src: "./scripts/poll.sh", interval: $i, intervalmode: "delay"}}'
}

# jq definition: `appname` turns an app's path into its name, the file name
# without .app (empty for an empty path).
JQ_APPNAME='def appname: split("/") | last // "" | rtrimstr(".app");'

# jq definitions for formatting times: `clock` turns seconds into m:ss, or
# h:mm:ss from an hour. `position` is the playback position clamped to
# 0…duration, from the adapter's JSON.
JQ_TIME='
  def pad: tostring | if length < 2 then "0" + . else . end;
  def clock: floor as $s
    | if $s >= 3600 then "\($s / 3600 | floor):\($s % 3600 / 60 | floor | pad):\($s % 60 | pad)"
      else "\($s / 60 | floor):\($s % 60 | pad)" end;
  def position: [.elapsedTimeNow // .elapsedTime // 0, .duration // 0] | min | [., 0] | max;
'

# Seconds a new track's artwork is fetched on every poll.
ART_WAIT=10

# Read the player state into these variables:
#   state  "error", "idle" (nothing playing) or "track" (a track is loaded,
#          playing or paused)
#   rc     the adapter's exit code, when state is "error"; its stderr is in
#          $ADAPTER_STDERR
#   info   the adapter's JSON (metadata only, with elapsedTimeNow)
#   art    the cached artwork file, or empty
#   app    the player's app path, or empty
load_track() {
  info="" art="" app="" rc=0

  # Cheap call every time: metadata only, no base64 artwork. --now adds
  # elapsedTimeNow, the current playback position.
  info="$(adapter get --no-artwork --now 2>"$ADAPTER_STDERR")"
  rc=$?

  # Non-zero exit is fatal (stderr lines with exit 0 are documented as harmless).
  if [ $rc -ne 0 ]; then
    state="error"
    return
  fi

  if [ -z "$info" ] || [ "$info" = "null" ]; then
    state="idle"
    return
  fi
  state="track"

  # The artwork file is named for the track and the image (a hash of each),
  # so an image view never shows a stale cached image. An empty .seen file
  # marks when the track was first seen. See "Artwork" in DEVELOPMENT.md.
  local key seen f
  key="$(jq -r '[.bundleIdentifier, .title, .artist // "", .album // ""] | join("|")' <<<"$info" | shasum | cut -c1-16)"
  seen="$CACHE/art-$key.seen"
  if [ ! -e "$seen" ]; then
    rm -f "$CACHE"/art-*                         # the previous track's
    : > "$seen"
  fi
  for f in "$CACHE"/art-"$key"-*; do
    [ -s "$f" ] && art="$f"
  done

  # Only a new track pays for the full (artwork-carrying) call, on each poll
  # of its first ART_WAIT seconds: its artwork can arrive late, or change.
  if [ -n "$(find "$seen" -mtime "-${ART_WAIT}s" 2>/dev/null)" ]; then
    local mime="" data="" ext new tmp="$CACHE/tmp-art.$$"
    { read -r mime; read -r data; } < <(adapter get 2>/dev/null \
      | jq -r '.artworkMimeType // "image/jpeg", .artworkData // empty' 2>/dev/null)
    if [ -n "$data" ]; then
      ext="${mime#image/}"; [ "$ext" = "jpeg" ] && ext="jpg"
      new="$CACHE/art-$key-$(printf '%s' "$data" | shasum | cut -c1-8).$ext"
      # Decoded elsewhere and moved into place, so an overlapping poll never
      # reads part of an image, and a failed decode leaves none.
      if [ ! -s "$new" ]; then
        if printf '%s' "$data" | base64 --decode > "$tmp" 2>/dev/null && [ -s "$tmp" ]; then
          mv "$tmp" "$new"
        else
          rm -f "$tmp"; new=""
        fi
      fi
      if [ -n "$new" ]; then
        for f in "$CACHE"/art-"$key"-*; do
          [ "$f" = "$new" ] || rm -f "$f"
        done
        art="$new"
      fi
    fi
  fi

  # The parent comes first: see "Playing app" in DEVELOPMENT.md.
  local id
  while IFS= read -r id; do
    app="$(app_path "$id")"
    [ -n "$app" ] && break
  done < <(jq -r '.parentApplicationBundleIdentifier, .bundleIdentifier | strings' <<<"$info")
}

# Print the path of the app with bundle ID $1, or nothing. Lookups are cached
# per bundle ID, an empty file meaning no app: see "Playing app" in
# DEVELOPMENT.md for when one is looked up again.
app_path() {
  [ -n "$1" ] || return 0
  local appfile path=""
  appfile="$CACHE/app-$(printf '%s' "$1" | tr -c 'A-Za-z0-9.-' '_')"
  if [ -f "$appfile" ]; then
    path="$(cat "$appfile")"
    [ -n "$path" ] || return 0
  fi
  if [ ! -d "$path" ]; then
    path="$(osascript -l JavaScript "$ROOT/scripts/apppath.js" "$1" 2>/dev/null)"
    [ -d "$path" ] || path=""
    # Moved into place, so an overlapping poll never reads a lookup that's
    # still running as no app.
    printf '%s' "$path" > "$appfile.$$" && mv "$appfile.$$" "$appfile"
  fi
  [ -z "$path" ] || printf '%s\n' "$path"
}
