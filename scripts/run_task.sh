#!/usr/bin/env bash
# One task, from a fresh start to its end, with nobody looking on:
#   run.sh --task FILE [--model NAME] [--effort LEVEL] [--context TOKENS] [--until COMMAND]
# FILE holds the instructions, the agent's first message. COMMAND decides the
# end: the run stops when it exits 0. If the agent comes to rest before that,
# it is reminded to go on. Without --until, the run ends when the agent rests.
# The provider's key comes from the environment (KIMI_API_KEY, ...). Memory and
# state stay in this checkout and in $XDG_STATE_HOME.
set -euo pipefail
root=$(cd -- "$(dirname -- "$0")/.." && pwd)
task="" until="" model="" effort="" context=""
while [ $# -gt 0 ]; do
    case "$1" in
        --until) until=$2; shift 2 ;;
        --model) model=$2; shift 2 ;;
        --effort) effort=$2; shift 2 ;;
        --context) context=$2; shift 2 ;;
        *) task=$1; shift ;;
    esac
done
[ -s "$task" ] || { echo "usage: run.sh --task FILE [--model NAME] [--effort LEVEL] [--context TOKENS] [--until COMMAND]" >&2; exit 2; }
task=$(realpath -- "$task")
cd "$root"

export USER=${USER:-$(id -un)}
export METTACLAW_INSTANCE=${METTACLAW_INSTANCE:-$(basename "$root")}
state=${XDG_STATE_HOME:-$HOME/.local/state}/$METTACLAW_INSTANCE
cetta=${CETTA_BIN:-${CETTA_ROOT:-$root/.runtime/cetta}/cetta}
[ -x "$cetta" ] || { echo "no engine at $cetta; build it with ./scripts/build_cetta.sh, or name one in CETTA_BIN" >&2; exit 1; }
engine=$(dirname -- "$(realpath -- "$cetta")")
logs=$state/logs
mkdir -p "$state/mail" "$state/ledger" "$logs"

./initialize.sh > "$logs/initialize.log" 2>&1
set -a; . ./.env; set +a
export METTACLAW_SKIP_INITIALIZE=1 METTACLAW_SKIP_CONFIG=1 CETTA_ROOT=$engine CETTA_BIN=$cetta
export METTACLAW_NATIVE_LEDGER=1 METTACLAW_OBSERVED_STRATEGY=1
export METTACLAW_ENGINE_STATE_PATH=$state/engine METTACLAW_LIFECYCLE_PATH=$state/lifecycle.json
export METTACLAW_COGNITIVE_HEALTH_PATH=$state/cognitive-health.json
export METTACLAW_INPUT_LEDGER_SOCKET=$state/ledger/ledger.sock
export METTACLAW_MAIL_SOCKET=$state/mail.sock METTACLAW_MAIL_NAME=$METTACLAW_INSTANCE METTACLAW_MAIL_SPACE=agent-mail
export CETTA_SHARED_MAIL_SOCKET=$METTACLAW_MAIL_SOCKET
if [ -n "$model" ]; then export SYNTHETIC_MODEL=$model; fi
if [ -n "$effort" ]; then export METTACLAW_REASONING_EFFORT=$effort; fi
if [ -n "$context" ]; then export METTACLAW_CONTEXT_WINDOW_TOKENS=$context; fi

# Coding sessions and the browser run beside the agent. Without systemd a small
# stand-in keeps track of them.
systemctl --user show-environment > /dev/null 2>&1 || export PATH="$root/scripts/without-systemd:$PATH"

# The task's end stops the agent even in the middle of a model call.
agent=""
stop() {
    trap - EXIT
    local pids; pids=$(jobs -p; [ -z "$agent" ] || pgrep -P "$agent" || true)
    kill $pids 2>/dev/null || true
    for _ in $(seq 50); do kill -0 $pids 2>/dev/null || break; sleep 0.1; done
    kill -KILL $pids 2>/dev/null || true
}
trap stop EXIT
trap 'exit 143' TERM; trap 'exit 130' INT
CETTA_DB_SOURCE=$state/ledger/store CETTA_DB_SOCKET=$METTACLAW_INPUT_LEDGER_SOCKET \
    "$engine/cetta-value-worker" --value-bytes 268435456 --serve --lang petta \
    "$root/src/input_ledger_server.metta" db-server:configuration > "$logs/ledger.log" 2>&1 &
"$engine/cetta-space-service" --socket "$METTACLAW_MAIL_SOCKET" --data "$state/mail" > "$logs/mail.log" 2>&1 &
ready() { [ -S "$METTACLAW_INPUT_LEDGER_SOCKET" ] && [ -S "$METTACLAW_MAIL_SOCKET" ]; }
for _ in $(seq 300); do ready && break; sleep 0.1; done
ready || { echo "the ledger or the mailbox did not start; see $logs" >&2; exit 1; }

console() {
    "$cetta" --no-results --lang petta --profile extended --import-mode ancestor-walk \
        scripts/agent_console_cetta.metta --agent "$METTACLAW_MAIL_NAME" --root "$root" --state "$state" \
        --client-state "$state/terminal-client" --dir "$state/display" --json "$@"
}
console --submit-file "$task" >> "$logs/submit.log" 2>&1
printf '{"schema": 1, "state": "running"}' > "$METTACLAW_LIFECYCLE_PATH"
start() { ./run.sh run.metta >> "$logs/agent.log" 2>&1 & agent=$!; started=$SECONDS; }
start

finished() { [ -n "$until" ] && bash -c "$until" > /dev/null 2>&1; }
# At rest until input, or out of steps. A rest with a time of its own is a choice, and is left alone.
working=${METTACLAW_WORKING_SET_PATH:-$root/memory/working_set.json}
resting() {
    local until
    until=$(grep -oE '"(rest_until|deadline)": *[0-9]+' "$working" 2> /dev/null | grep -oE '[0-9]+$' | sort -n | tail -n 1)
    [ "${until:-0}" -le "$(date +%s)" ] && grep -qE '"rest_await_input": *true|"loops": *0[,}]' "$working" 2> /dev/null
}
printf 'The task is not finished yet. Keep working toward its goal; read the instructions again if you need them.\n' > "$state/continue.txt"
while ! finished; do
    # A crash is not the end of the task. One that comes within a minute would only come again.
    if ! kill -0 "$agent" 2>/dev/null; then
        [ $((SECONDS - started)) -ge 60 ] || { echo "the agent stops as soon as it starts; see $logs/agent.log" >&2; exit 1; }
        start
    fi
    for _ in $(seq 15); do sleep 2; if finished; then exit 0; fi; done
    if resting; then
        [ -n "$until" ] || exit 0
        console --submit-file "$state/continue.txt" >> "$logs/submit.log" 2>&1
    fi
done
