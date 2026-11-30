#!/bin/sh
# Only record calls for the isolated deployment-watch repository.
set -eu
[ "$PWD" = "$WATCH_ROOT" ] || exit 99
[ "$1" = --user ] || exit 99
printf '%s\n' "$*" >> "$WATCH_CALLS"

case "$2" in
    is-active)
        [ "$#" = 4 ] && [ "$3" = --quiet ] && [ "$4" = fixture-agent.service ]
        ;;
    stop|start)
        [ "$#" = 3 ] && [ "$3" = fixture-agent.service ] || exit 99
        git rev-parse HEAD >> "$WATCH_HEADS"
        ;;
    show)
        [ "$3" = fixture-agent.service ]
        cat "$WATCH_PROPERTIES"
        ;;
    *) exit 99 ;;
esac
