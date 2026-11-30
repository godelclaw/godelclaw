#!/bin/sh
set -eu

case "${0##*/}" in
    pkg-config)
        test "$*" = '--exists libpcre2-8'
        ;;
    python3)
        printf 'unexpected interpreter query\n' >> "$CETTA_BUILD_FIXTURE_CALLS"
        exit 24
        ;;
    python-config)
        case "$1" in
            --prefix) printf '%s\n' "$CETTA_BUILD_FIXTURE_SDK" ;;
            --includes) printf '%s\n' "-I$CETTA_BUILD_FIXTURE_SDK/include/python3.12" ;;
            *) exit 3 ;;
        esac
        ;;
    make)
        printf '%s\n' "$*" >> "$CETTA_BUILD_FIXTURE_CALLS"
        if [ "$1" = --no-print-directory ]; then
            for entry in engine space worker channel companion; do
                printf 'GODELCLAW_ARTIFACT=runtime/%s\n' "$entry"
            done
            exit 0
        fi
        mkdir -p runtime
        cp probe-engine.sh runtime/engine
        for entry in space worker channel companion; do
            printf 'fixture %s\n' "$entry" > "runtime/$entry"
            chmod 755 "runtime/$entry"
        done
        printf 'stale companion\n' > runtime/engine.proc-scope
        case "${CETTA_BUILD_FIXTURE_CASE:-healthy}" in
            missing) rm -- runtime/companion ;;
            inert) chmod 644 runtime/companion ;;
            tamper) printf 'changed during compilation\n' > src/input.c ;;
            bad-api)
                cat > runtime/engine <<'SH'
#!/bin/sh
case "$*" in
    *'sqlite:query'*) printf 'unavailable\n' ;;
    *'db:open'*) printf '%s\n' true StoreClosed true true ;;
    *'store:open'*) printf '%s\n' true StoreClosed ;;
    *) exit 8 ;;
esac
SH
                ;;
        esac
        ;;
    cetta|probe-engine.sh)
        case "$*" in
            *'sqlite:query'*) printf '%s\n' true '(sqlite:result ("value") ((7)) 0 0)' ;;
            *'db:open'*) printf '%s\n' true StoreClosed true true ;;
            *'store:open'*) printf '%s\n' true StoreClosed ;;
            *) exit 8 ;;
        esac
        ;;
    *) exit 4 ;;
esac
