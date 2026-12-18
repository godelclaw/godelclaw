#!/bin/sh
set -eu

root=$(cd -P "$(dirname "$0")/.." && pwd)
# A compiler with new warnings can still build an installation.
export CETTA_WERROR=
# As many compilers at once as there are processors, and as free memory holds
# at two gigabytes each, unless BUILD_JOBS says otherwise.
if [ -z "${BUILD_JOBS:-}" ]; then
    BUILD_JOBS=$(getconf _NPROCESSORS_ONLN 2>/dev/null || echo 1)
    room=$(awk '/^MemAvailable:/ { print int($2 / 2097152) }' /proc/meminfo 2>/dev/null || :)
    if [ -n "$room" ] && [ "$room" -lt "$BUILD_JOBS" ]; then BUILD_JOBS=$room; fi
    if [ "$BUILD_JOBS" -lt 1 ]; then BUILD_JOBS=1; fi
fi
export BUILD_JOBS
engine=${CETTA_BOOTSTRAP_BIN:-${CETTA_BIN:-}}
if [ -z "$engine" ]; then
    if [ -x "$root/.runtime/cetta/cetta" ]; then
        engine=$root/.runtime/cetta/cetta
    else
        engine=$(command -v cetta || :)
    fi
fi

if [ -z "$engine" ]; then
    source=$root/.build/CeTTa
    revision=$(tr -d '\r\n' < "$root/CETTA_REF")
    if ! printf '%s\n' "$revision" | grep -Eq '^[0-9a-fA-F]{40}$'; then
        printf '%s\n' 'CETTA_REF must name a full engine commit.' >&2
        exit 2
    fi
    revision=$(printf '%s' "$revision" | tr 'A-F' 'a-f')
    if [ ! -e "$source/.git" ]; then
        mkdir -p "$source"
        git -C "$source" init -q
        git -C "$source" remote add origin https://github.com/godelclaw/CeTTa.git
        git -C "$source" fetch --depth 1 origin "$revision"
        git -C "$source" checkout --quiet --detach FETCH_HEAD
    fi
    if [ "$(git -C "$source" rev-parse HEAD)" != "$revision" ] || ! git -C "$source" diff --quiet HEAD --; then
        printf '%s\n' 'The bootstrap source must be clean at CETTA_REF.' >&2
        exit 2
    fi
    # The settings of the native profile (scripts/cetta_build_profile.metta): what
    # is built here to run the builder is then what the builder would build.
    flags="BUILD=core ENABLE_HTTP=1 ENABLE_DURABLE=1 ENABLE_SQLITE=1 SQLITE_PROVIDER=system ENABLE_MANAGED_SYMBOLS=1 ENABLE_LIB_PROLOG=0 ENABLE_JSON_GSLT=1 ENABLE_SIWC=0 CETTA_TEST_ISOLATED=1"
    make -C "$source" -j "$BUILD_JOBS" $flags all
    paths=$(make -C "$source" --no-print-directory -s $flags \
        --eval 'show-bootstrap-path:;@printf "%s\n" "$(BIN)"' show-bootstrap-path)
    case "$paths" in /*) engine=$paths ;; *) engine=$source/$paths ;; esac
    export CETTA_STDLIB="$source/lib"
fi

exec "$engine" --no-results --lang petta --profile extended --import-mode ancestor-walk "$root/scripts/build_cetta.metta" "$@"
