#!/bin/sh
set -eu

if [ "$#" -lt 3 ] || [ "$2" != "--" ]; then
    printf '%s\n' 'Usage: qualification_slot.sh LOCK -- COMMAND [ARG...]' >&2
    exit 2
fi

lock=$1
shift 2

# The lock owner waits in the kernel and releases the slot when the gate exits.
# The command's children do not inherit the descriptor.
exec flock --exclusive --close -- "$lock" sh -c '
    printf "%s\n" QUALIFICATION_SLOT_ACQUIRED
    exec "$@"
' qualification "$@"
