#!/bin/zsh
# Script Filter: photos matching $1.
exec ${0:A:h}/run-helper.zsh photos "$1" "$keyword_photos"
