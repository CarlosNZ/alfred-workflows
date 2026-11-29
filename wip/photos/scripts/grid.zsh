#!/bin/zsh
# Grid View input: the photos for $1, "album:<local id>" or "query:<search>".
exec ${0:A:h}/run-helper.zsh grid "$1"
