#!/bin/zsh -f
# Draws the result icons in icons/, 256 px, from Lucide's sources in
# dev/lucide/, each in its colour (see "The result icons" in dev/docs/icons.md).
# Needs rsvg-convert (Homebrew's librsvg).

emulate -L zsh
setopt err_exit
here=${0:A:h}
icons=${here:h}/icons

# The icon's file, its Lucide source and its colour. A grey icon is drawn
# twice, as <file>-light.png and <file>-dark.png, in macOS's
# secondaryLabelColor for each appearance: black at 49.8% and white at 54.9%.
specs=(
  open      square          grey
  done      square-check    6AAE7A
  untick    list-restart    E59A5C
  clear     list-x          D9625B
  add       circle-plus     0A84FF
  list      list-checks     grey
  no-lists  list            grey
  error     triangle-alert  E5484D
)

tmp=$(mktemp -d)
trap "rm -rf ${(q)tmp}" EXIT

# draw <file> <source> <colour> <opacity>: the opacity is on a group, not the
# strokes, so where strokes overlap they aren't darker. The group opens after
# the line holding only the <svg> tag's closing ">", as lucide-static writes it.
draw() {
  grep -q '^>$' $here/lucide/$2.svg || { print -u2 "make-icons: $2.svg isn't laid out as lucide-static's are"; exit 1; }
  sed -e "s/currentColor/#$3/" -e "s|^>\$|><g opacity=\"$4\">|" -e "s|</svg>|</g></svg>|" $here/lucide/$2.svg |
    rsvg-convert -w 256 -h 256 -o $tmp/$1.png
  mv -f $tmp/$1.png $icons/$1.png
}

for name source colour in $specs; do
  if [[ $colour == grey ]]; then
    draw $name-light $source 000000 0.498
    draw $name-dark $source FFFFFF 0.549
  else
    draw $name $source $colour 1
  fi
done
