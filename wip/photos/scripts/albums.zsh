#!/bin/zsh
# Script Filter: albums matching $1.
exec ${0:A:h}/run-helper.zsh albums "$1" "$keyword_albums"
