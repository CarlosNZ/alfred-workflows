#!/bin/zsh -f
# Draws the result icons in icons/, 256 px, from Lucide's sources in
# dev/lucide/, each in its colour (see "Icons of its own" in DESIGN.md).
# Needs rsvg-convert (Homebrew's librsvg).

emulate -L zsh
setopt err_exit
here=${0:A:h}
icons=${here:h}/icons

# The icon's file, its Lucide source and its colour.
specs=(
  open      square          777777
  done      square-check    6AAE7A
  untick    list-restart    E59A5C
  clear     list-x          D9625B
  add       circle-plus     0A84FF
  list      list-checks     777777
  no-lists  list            777777
  error     triangle-alert  E5484D
)

tmp=$(mktemp -d)
trap "rm -rf ${(q)tmp}" EXIT
for name source colour in $specs; do
  sed "s/currentColor/#$colour/" $here/lucide/$source.svg | rsvg-convert -w 256 -h 256 -o $tmp/$name.png
  mv -f $tmp/$name.png $icons/$name.png
done
