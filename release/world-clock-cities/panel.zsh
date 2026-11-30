#!/bin/zsh -f
# Gives a city its own Alfred UI package for its detail window, a window of
# its own, and prints its path for the Alfred UI object to open. The inline
# view's packages are built by results.js (inlinePackages in lib/detail.js).
#
# The city comes from the result's variables (see detailVariables in
# lib/detail.js): $detail_slug names it, $detail_city is its record and
# $detail_clock_change says whether the view has a line for a clock change.
# $detail_launch is "window" when a detail window was asked for, by its key in
# the results or from the inline view; without it this prints nothing, and the
# Alfred UI object opens nothing. If the city has no picture yet, it starts a
# fetch for it alone, from $detail_picture_city, so the view gets it within
# seconds (see fetch-pictures.js).
#
# Each city has a package in the cache, named after it (e.g.
# panels/20-window.alfredui). It holds a link to detail.js (the pulse
# script), a link to appicon.png (the window's app icon), the city's record in
# city.json, and a link to the window's layout: the variant of lib/panel.js's
# layout for whether there's a picture slot and a clock change line, and the
# window's preferences (window buttons, corner radius and transparency), built
# into panels/layouts/ the first time it's needed and again whenever
# lib/panel.js or lib/format.js changes. A changed preference takes effect in
# a detail window the next time it opens. Alfred keeps one window per package
# path, so each city gets one detail window, and opening one that's already
# open brings its window to the front, keeping the layout it opened with; so
# an open detail window's layout link is left alone, since its pulse sizes the
# window from it (windowResize in detail.js). The mode and typed time aren't
# the package's: every view follows the results' latest, from
# panels/shown-time.json (saveShownTime in lib/detail.js). frameautosave is
# keyed on the path too, so each detail window keeps its own position.

emulate -L zsh
setopt err_exit no_unset
zmodload -F zsh/stat b:zstat
zmodload -F zsh/datetime p:EPOCHSECONDS

slug=${detail_slug:-}
[[ ${detail_launch:-} == window ]] || exit 0
[[ $slug =~ '^[A-Za-z0-9_-]+$' ]] || { print -u2 "panel.zsh: bad city slug '$slug'"; exit 1 }
clock_change=${detail_clock_change:-0}
[[ $clock_change == 1 ]] || clock_change=0

workflow=${0:A:h}
cache=${alfred_workflow_cache:-$HOME/Library/Caches/net.smithnz.carl.worldclockcities}
package=$cache/panels/$slug-window.alfredui
images=$cache/images

# Whether the view has a picture slot, as pictureState in lib/pictures.js
# decides it: yes if the picture is there, or might arrive soon (the slot
# shows "Loading…" meanwhile); no if the setting is off, there's no picture to
# find, or a fetch is waiting out a failure.
waiting() {
  local file
  for file; do
    [[ -e $file ]] && (( $(zstat +mtime -- $file) > EPOCHSECONDS )) && return 0
  done
  return 1
}
picture=1
if [[ ${download_thumbnails:-1} == 0 || -e $images/$slug.none ]]; then
  picture=0
elif [[ ! -e $images/$slug.jpg ]] && waiting $images/.backoff $images/$slug.failed; then
  picture=0
fi

# Prints $1 if it's a whole number from 0 to $3, else the default $2.
number() {
  if [[ $1 == <-> ]] && (( $1 <= $3 )); then print -r -- $(( $1 )); else print -r -- $2; fi
}

# The window's preferences, from the workflow's User Configuration, with
# their defaults (see shared/userconfig/window.json in the repo), which go
# into the variant: detail.js's arguments, and the variant's name. The radius
# only matters without window buttons.
buttons=1
[[ ${window_buttons:-1} == 0 ]] && buttons=0
radius=$(number "${corner_radius:-}" 16 32)
transparency=$(number "${transparency:-}" 45 100)
variant=window-$picture-$clock_change
if (( buttons )); then variant+=-buttons; else variant+=-r$radius; fi
variant+=-t$transparency

# The layout, built by detail.js (which runs lib/panel.js) when it's missing
# or older than lib/panel.js or lib/format.js, so editing the layout's
# constants, or the time formats its time labels are sized for, takes effect
# the next time a view opens. Written to a temporary file then moved into
# place, so Alfred never reads half a file.
layout=$cache/panels/layouts/$variant.json
if [[ ! -e $layout || $layout -ot $workflow/lib/panel.js || $layout -ot $workflow/lib/format.js ]]; then
  mkdir -p ${layout:h}
  $workflow/detail.js ui $picture $clock_change $buttons $radius $transparency > $layout.tmp.$$
  mv -f $layout.tmp.$$ $layout
fi

mkdir -p $package
# Relinked every time, so the links follow the workflow folder if it moves,
# and the window opens with the layout for the city as it is now. Except for a
# window that's open: its Alfred UI process (or its pulse) has the package's
# path in its arguments.
if ! pgrep -qf -- $package; then
  ln -sfh $layout $package/ui.json
fi
ln -sfh $workflow/detail.js $package/detail.js
ln -sfh $workflow/appicon.png $package/appicon.png
# Rewritten every time, so the record follows changes in Clock and the typed
# time. Written to a temporary file then moved into place, so the pulse never
# reads half a file.
print -rn -- $detail_city > $package/city.json.tmp
mv -f $package/city.json.tmp $package/city.json
# The cheap checks here, so a view of a city that has its picture (or has
# none to find) doesn't start osascript; fetch-pictures.js checks the rest.
if [[ ${download_thumbnails:-1} != 0 && -n ${detail_picture_city:-} && ! -e $images/$slug.jpg && ! -e $images/$slug.none ]]; then
  # In the background and with no output, so Alfred opens the window without
  # waiting for it.
  $workflow/fetch-pictures.zsh --view $detail_picture_city < /dev/null &> /dev/null &!
fi

print -rn -- $package
