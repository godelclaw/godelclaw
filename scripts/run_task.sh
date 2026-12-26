#!/usr/bin/env bash
# A terminal session in the caller's project. The installed service has
# its own launcher and is never started or switched by this command.
set -euo pipefail
app=$(cd -- "$(dirname -- "$0")/.." && pwd -P)
. "$app/scripts/project.sh"
usage() {
    echo 'usage: run.sh --chat | --task FILE [--until COMMAND] [--mode iter] [--model NAME] [--repo DIR] [--state-dir DIR] [--max-calls N] [--timeout SECONDS]' >&2
    exit 2
}
task="" chat="" until="" model="" effort="" context="" requested_state="" calls="" seconds="" protocol="" mode=default
# A terminal started by another agent owns its own input and budget.
unset GODELCLAW_CHAT GODELCLAW_RUN_DIR GODELCLAW_TASK_FILE GODELCLAW_UNTIL GODELCLAW_SUBMISSION_ID
repo=$PWD
args=()
while [ "$#" -gt 0 ]; do
    if [ "$1" = --chat ]; then chat=1; shift; continue; fi
    [ "$#" -gt 1 ] && [ -n "$2" ] || usage
    case "$1" in
        --mode) mode=$2 ;;
        --task) task=$2 ;;
        --until) until=$2 ;;
        --repo) repo=$2 ;;
        --state-dir) requested_state=$2 ;;
        --model) model=$2 ;;
        --effort) effort=$2 ;;
        --context) context=$2 ;;
        --protocol) protocol=$2 ;;
        --max-calls) calls=$2 ;;
        --timeout) seconds=$2 ;;
        --prompt|--engine) args+=("$1" "$2") ;;
        *) usage ;;
    esac
    shift 2
done
case "$mode" in default|iter) ;; *) usage ;; esac
case "$protocol" in responses|chat-completions) export OPENAI_PROTOCOL=$protocol ;; "") ;; *) usage ;; esac
[ -d "$repo" ] || { echo "not a project directory: $repo" >&2; exit 2; }
repo=$(cd -- "$repo" && pwd -P)
if [ -n "$task" ]; then
    [ -z "$chat" ] || usage
    case "$task" in /*) ;; *) task="$repo/$task" ;; esac
    [ -s "$task" ] && [ -f "$task" ] || usage
    task=$(realpath -- "$task")
else
    [ -z "$until$calls$seconds" ] || usage
    [ -n "$chat" ] || [ "$mode" = iter ] || usage
fi
[[ -z $calls || $calls =~ ^(0|[1-9][0-9]*)$ ]] || usage
[[ -z $seconds || $seconds =~ ^[1-9][0-9]*$ ]] || usage
root=$app
state=$(realpath -m -- "${requested_state:-$(project_state "$repo")}")
if [ "$mode" = default ]; then
    if [ "$repo" != "$app" ] || [ -n "$requested_state" ]; then
        root="$state/agent"
        project_home "$app" "$root"
        if [ -f "$app/config/model-menu.json" ]; then export METTACLAW_MODEL_MENU_PATH="$app/config/model-menu.json"; fi
    elif [ -n "${METTACLAW_INSTANCE:-}" ]; then
        # A named installation keeps its existing state and attached chat.
        state=${XDG_STATE_HOME:-$HOME/.local/state}/$METTACLAW_INSTANCE
    fi
    XDG_STATE_HOME=$(dirname "$state")
    METTACLAW_INSTANCE=$(basename "$state")
    export XDG_STATE_HOME METTACLAW_INSTANCE
fi
export METTACLAW_PROJECT_ROOT="$repo"
mkdir -p -- "$state"
if [ -n "$chat" ]; then export GODELCLAW_CHAT=1; fi
if [ "$mode" = iter ]; then
    # A named provider uses the same configured key as the other loop.
    # A bare LLM_MODEL continues to use Iter's own BASE_URL and AI_API_KEY.
    if [ -n "$model" ] && [ -f "$app/config/secrets.env" ]; then
        set -a; . "$app/config/secrets.env"; set +a
    fi
    launch=(bash "$app/modes/launch_native.sh" --profile standalone --mode iter --repo "$repo" --state-dir "$state" "${args[@]}")
    if [ -n "$model" ]; then launch+=(--model "$model"); fi
    if [ -n "$effort" ]; then launch+=(--effort "$effort"); fi
    if [ -n "$context" ]; then launch+=(--context "$context"); fi
    if [ -z "$task" ]; then exec "${launch[@]}"; fi
fi
# The task's end stops the agent even in the middle of a model call, and what
# its launcher is only starting at that moment: they are one process group.
agent="" timer="" checker=""
stop() {
    trap - EXIT
    local all=()
    mapfile -t all < <(jobs -p)
    if [ -n "$agent" ]; then all+=("-$agent"); fi
    if [ -n "$checker" ]; then all+=("-$checker"); fi
    if [ -n "$timer" ]; then all+=("-$timer"); fi
    if [ "${#all[@]}" = 0 ]; then return; fi
    kill -- "${all[@]}" 2>/dev/null || true
    for _ in $(seq 50); do kill -0 -- "${all[@]}" 2>/dev/null || break; sleep 0.1; done
    kill -KILL -- "${all[@]}" 2>/dev/null || true
}
trap stop EXIT
trap 'echo "Task cancelled" >&2; exit 143' TERM HUP
trap 'echo "Task cancelled" >&2; exit 130' INT
trap 'echo "Task deadline reached" >&2; exit 124' USR1
logs=$state/logs
mkdir -p "$logs"
if [ -n "$task" ]; then
    # The same instructions and check resume one run in this session.
    digest=$({ printf '%s\0' "$mode" "$repo" "$task" "$until"; cat "$task"; } | sha256sum)
    task_id=${digest:0:32}
    run=$state/runs/$task_id
    mkdir -p -- "$run"
    exec 8>>"$run/lock"
    flock -n 8 || { echo 'An agent is already at work in this checkout on this task.' >&2; exit 1; }
    export GODELCLAW_RUN_DIR=$run GODELCLAW_TASK_FILE=$task GODELCLAW_UNTIL=$until
    if [ -n "$calls" ] && [ ! -e "$run/submission-limit.json" ]; then
        printf '{"remaining":%s}\n' "$calls" > "$run/submission-limit.json"
    fi
    if [ -n "$seconds" ] && [ ! -e "$run/deadline" ]; then
        echo "$(( $(date +%s) + seconds ))" > "$run/deadline"
    fi
    if [ -f "$run/deadline" ]; then
        left=$(( $(<"$run/deadline") - $(date +%s) ))
        if [ "$left" -le 0 ]; then echo "Task deadline reached" >&2; exit 124; fi
        setsid bash -c 'sleep "$1"; kill -USR1 "$2"' timer "$left" "$$" 8>&- & timer=$!
    fi
fi
finished() {
    [ -n "$until" ] || return 1
    setsid bash -c 'cd -- "$1" && exec bash -c "$2"' check "$repo" "$until" > "$logs/check.log" 2>&1 8>&- 9>&- &
    checker=$!
    local result=0
    wait "$checker" || result=$?
    checker=""
    return "$result"
}
allowance() {
    if [ -f "$run/exhausted" ]; then
        echo "Task model-call allowance exhausted" >&2; exit 3
    fi
}
if [ "$mode" = iter ]; then
    if finished; then echo 'Task verified'; exit 0; fi
    allowance
    setsid "${launch[@]}" </dev/null 8>&- & agent=$!
    while kill -0 "$agent" 2>/dev/null; do allowance; sleep 0.2; done
    result=0
    wait "$agent" || result=$?
    allowance
    if [ "$result" != 0 ]; then echo "Iter stopped (exit $result)" >&2; fi
    exit "$result"
fi

cd "$root"

export USER=${USER:-$(id -un)}
cetta=${CETTA_BIN:-${CETTA_ROOT:-$app/.runtime/cetta}/cetta}
[ -x "$cetta" ] || { echo "no engine at $cetta; build it with ./scripts/build_cetta.sh, or name one in CETTA_BIN" >&2; exit 1; }
engine=$(dirname -- "$(realpath -- "$cetta")")
mkdir -p "$state/mail" "$state/ledger" "$state/display" "$logs"

export CETTA_BIN="$cetta"
./initialize.sh > "$logs/initialize.log" 2>&1
set -a; . ./.env; [ ! -f "$app/config/secrets.env" ] || . "$app/config/secrets.env"; set +a
export METTACLAW_SKIP_INITIALIZE=1 METTACLAW_SKIP_CONFIG=1 CETTA_ROOT=$engine CETTA_BIN=$cetta
export METTACLAW_NATIVE_LEDGER=1 METTACLAW_OBSERVED_STRATEGY=1
export METTACLAW_ENGINE_STATE_PATH=$state/engine METTACLAW_LIFECYCLE_PATH=$state/lifecycle.json
export METTACLAW_COGNITIVE_HEALTH_PATH=$state/cognitive-health.json
export METTACLAW_RECYCLE_REQUEST_PATH=$state/recycle.requested
# Keep Unix socket names short even with deeply nested project states.
sockets=$state
if [ "${#state}" -gt 84 ]; then
    short=$(printf %s "$state" | sha256sum)
    sockets="${XDG_RUNTIME_DIR:-/tmp}/gc-$UID-${short:0:24}"
    (umask 077; mkdir -p -- "$sockets/ledger")
fi
export METTACLAW_INPUT_LEDGER_SOCKET=$sockets/ledger/ledger.sock
export METTACLAW_MAIL_SOCKET=$sockets/mail.sock METTACLAW_MAIL_NAME=$METTACLAW_INSTANCE METTACLAW_MAIL_SPACE=agent-mail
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

CETTA_DB_SOURCE=$state/ledger/store CETTA_DB_SOCKET=$METTACLAW_INPUT_LEDGER_SOCKET \
    "$engine/cetta-value-worker" --value-bytes 268435456 --serve --lang petta \
    "$root/src/input_ledger_server.metta" db-server:configuration > "$logs/ledger.log" 2>&1 &
"$engine/cetta-space-service" --socket "$METTACLAW_MAIL_SOCKET" --data "$state/mail" > "$logs/mail.log" 2>&1 &
ready() { [ -S "$METTACLAW_INPUT_LEDGER_SOCKET" ] && [ -S "$METTACLAW_MAIL_SOCKET" ]; }
for _ in $(seq 300); do ready && break; sleep 0.1; done
ready || { echo "the ledger or the mailbox did not start; see $logs" >&2; exit 1; }

printf '{"schema": 1, "state": "running"}' > "$METTACLAW_LIFECYCLE_PATH"
start() { setsid ./run.sh run.metta >> "$logs/agent.log" 2>&1 8>&- 9>&- & agent=$!; started=$SECONDS; }
if [ -n "$chat" ]; then start; console --chat; exit; fi
echo "The agent is at work with ${SYNTHETIC_MODEL}; what it does is in $logs/agent.log"
if finished; then echo 'Task verified'; exit 0; fi
allowance
if [ ! -f "$run/submitted" ]; then
    GODELCLAW_SUBMISSION_ID="$task_id" console --json --submit-file "$task" >> "$logs/submit.log" 2>&1
    touch "$run/submitted"
fi
start
# At rest until input, or out of steps. A rest with a time of its own is a choice, and is left alone.
working=${METTACLAW_WORKING_SET_PATH:-$root/memory/working_set.json}
resting() {
    local until
    until=$(grep -oE '"(rest_until|deadline)": *[0-9]+' "$working" 2> /dev/null | grep -oE '[0-9]+$' | sort -n | tail -n 1)
    [ "${until:-0}" -le "$(date +%s)" ] && grep -qE '"rest_await_input": *true|"loops": *0[,}]' "$working" 2> /dev/null
}
printf 'The task is not finished yet. Keep working toward its goal; read the instructions again if you need them.\n' > "$state/continue.txt"
while :; do
    if ! kill -0 "$agent" 2>/dev/null; then
        allowance
        [ $((SECONDS - started)) -ge 60 ] || { echo "The agent stopped; see $logs/agent.log" >&2; exit 1; }
        start
    fi
    for _ in $(seq 15); do
        sleep 2
        if finished; then
            # A tool can create the expected file before its turn commits.
            # Give that turn a chance to settle its input before leaving.
            touch "$METTACLAW_RECYCLE_REQUEST_PATH"
            for _ in $(seq 50); do kill -0 "$agent" 2>/dev/null || break; sleep 0.1; done
            echo 'Task verified'; exit 0
        fi
        allowance
    done
    if resting; then
        [ -n "$until" ] || { echo 'Task at rest (no completion check)'; exit 0; }
        console --json --submit-file "$state/continue.txt" >> "$logs/submit.log" 2>&1
    fi
done
