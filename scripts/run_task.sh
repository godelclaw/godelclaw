#!/usr/bin/env bash
# An agent in this terminal, without any service to set up:
#   run.sh --chat      talk with it; it stops when you leave, and remembers.
#                      One that is at work on a task goes on with it.
#   run.sh --task FILE [--until COMMAND]      one task, with nobody looking on
#   both take [--model NAME] [--effort LEVEL] [--context TOKENS]
# FILE holds the instructions, the agent's first message. COMMAND decides the
# end: the run stops when it exits 0. If the agent comes to rest before that,
# it is reminded to go on. Without --until, the run ends when the agent rests.
# The provider's key comes from config/secrets.env or from the environment
# (KIMI_API_KEY, ...). Memory and state stay in this checkout and in
# $XDG_STATE_HOME.
set -euo pipefail
root=$(cd -- "$(dirname -- "$0")/.." && pwd)
task="" chat="" until="" model="" effort="" context=""
while [ $# -gt 0 ]; do
    case "$1" in
        --chat) chat=1; shift ;;
        --task) task=${2:-}; shift; [ $# = 0 ] || shift ;;
        --until) until=$2; shift 2 ;;
        --model) model=$2; shift 2 ;;
        --effort) effort=$2; shift 2 ;;
        --context) context=$2; shift 2 ;;
        *) chat="" task=""; break ;;
    esac
done
[ -n "$chat" ] || [ -s "$task" ] || { echo "usage: run.sh --chat | --task FILE [--until COMMAND]   [--model NAME] [--effort LEVEL] [--context TOKENS]" >&2; exit 2; }
[ -z "$task" ] || task=$(realpath -- "$task")
cd "$root"

export USER=${USER:-$(id -un)}
export METTACLAW_INSTANCE=${METTACLAW_INSTANCE:-$(basename "$root")}
state=${XDG_STATE_HOME:-$HOME/.local/state}/$METTACLAW_INSTANCE
cetta=${CETTA_BIN:-${CETTA_ROOT:-$root/.runtime/cetta}/cetta}
[ -x "$cetta" ] || { echo "no engine at $cetta; build it with ./scripts/build_cetta.sh, or name one in CETTA_BIN" >&2; exit 1; }
engine=$(dirname -- "$(realpath -- "$cetta")")
logs=$state/logs
mkdir -p "$state/mail" "$state/ledger" "$state/display" "$logs"

./initialize.sh > "$logs/initialize.log" 2>&1
set -a; . ./.env; [ ! -f config/secrets.env ] || . config/secrets.env; set +a
export METTACLAW_SKIP_INITIALIZE=1 METTACLAW_SKIP_CONFIG=1 CETTA_ROOT=$engine CETTA_BIN=$cetta
export METTACLAW_NATIVE_LEDGER=1 METTACLAW_OBSERVED_STRATEGY=1
export METTACLAW_ENGINE_STATE_PATH=$state/engine METTACLAW_LIFECYCLE_PATH=$state/lifecycle.json
export METTACLAW_COGNITIVE_HEALTH_PATH=$state/cognitive-health.json
export METTACLAW_INPUT_LEDGER_SOCKET=$state/ledger/ledger.sock
export METTACLAW_MAIL_SOCKET=$state/mail.sock METTACLAW_MAIL_NAME=$METTACLAW_INSTANCE METTACLAW_MAIL_SPACE=agent-mail
export CETTA_SHARED_MAIL_SOCKET=$METTACLAW_MAIL_SOCKET METTACLAW_STREAM_DIR=$state/display
console() {
    "$cetta" --no-results --lang petta --profile extended --import-mode ancestor-walk \
        scripts/agent_console_cetta.metta --agent "$METTACLAW_MAIL_NAME" --root "$root" --state "$state" \
        --client-state "$state/terminal-client" --dir "$state/display" "$@"
}
# One agent to a checkout: two would write the same memory. A chat begun while
# it works joins it, and leaves it working.
exec 9> "$state/lock"
if ! flock -n 9; then
    [ -n "$chat" ] || { echo "An agent is already at work in this checkout; ./run.sh --chat talks with it. What it does is in $logs/agent.log" >&2; exit 1; }
    console --chat
    if flock -n 9; then echo "The agent has finished its work."; else echo "The agent goes on working."; fi
    exit
fi
# A model named here is the agent's from now on, as /model makes it; without
# one, the choice made last holds.
choice=${METTACLAW_MODEL_STATE_PATH:-$root/memory/persistent.metta}
if [ -n "$model" ]; then
    sed -i '/^[[:space:]]*(active-model[[:space:]]/d' "$choice"
    printf '(active-model %s)\n' "$model" >> "$choice"
fi
chosen=$(sed -nE 's/^[[:space:]]*\(active-model[[:space:]]+([^[:space:]()]+).*/\1/p' "$choice" | head -n 1)
export SYNTHETIC_MODEL=${chosen:-${SYNTHETIC_MODEL:-}}
if [ -n "$effort" ]; then export METTACLAW_REASONING_EFFORT=$effort; fi
if [ -n "$context" ]; then export METTACLAW_CONTEXT_WINDOW_TOKENS=$context; fi

# Without the key of the model's provider nothing can begin.
case "${SYNTHETIC_MODEL:-}" in
    deepseek:*) key=DEEPSEEK_API_KEY ;; kimi:*) key=KIMI_API_KEY ;; openai:*) key=OPENAI_API_KEY ;;
    claude-*) key=ANTHROPIC_API_KEY ;; chatgpt:*|local:*) key="" ;; *) key=SYNTHETIC_API_KEY ;;
esac
if [ -n "$key" ] && [ -z "${!key:-}" ]; then
    echo "The model ${SYNTHETIC_MODEL:-} needs $key, in the environment or in config/secrets.env. Another model: --model NAME, for instance deepseek:deepseek-flash, kimi:k3.1-pro or claude-opus-5-5." >&2
    exit 1
fi

# Coding sessions and the browser run beside the agent. Without systemd a small
# stand-in keeps track of them.
systemctl --user show-environment > /dev/null 2>&1 || export PATH="$root/scripts/without-systemd:$PATH"

# The task's end stops the agent even in the middle of a model call, and what
# its launcher is only starting at that moment: they are one process group.
agent=""
stop() {
    trap - EXIT
    local all; all="${agent:+-$agent} $(jobs -p)"
    kill -- $all 2>/dev/null || true
    for _ in $(seq 50); do kill -0 -- $all 2>/dev/null || break; sleep 0.1; done
    kill -KILL -- $all 2>/dev/null || true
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

printf '{"schema": 1, "state": "running"}' > "$METTACLAW_LIFECYCLE_PATH"
start() { setsid ./run.sh run.metta >> "$logs/agent.log" 2>&1 9>&- & agent=$!; started=$SECONDS; }
if [ -n "$chat" ]; then start; console --chat; exit; fi
console --json --submit-file "$task" >> "$logs/submit.log" 2>&1
start
echo "The agent is at work with ${SYNTHETIC_MODEL}; what it does is in $logs/agent.log"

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
        console --json --submit-file "$state/continue.txt" >> "$logs/submit.log" 2>&1
    fi
done
