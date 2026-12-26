#!/usr/bin/env bash
set -euo pipefail
runtime_root="$(cd -- "$(dirname -- "$0")/.." && pwd)"
repo=""
model="" effort="" context=""
mode=""
profile="auto"
state=""
prompt=""
while [ "$#" -gt 0 ]; do
    case "$1" in
        --mode) mode="${2:?missing mode}"; shift 2 ;;
        --profile) profile="${2:?missing profile}"; shift 2 ;;
        --state-dir) state="${2:?missing state directory}"; shift 2 ;;
        --model) model="${2:?missing model}"; shift 2 ;;
        --effort) effort="${2:?missing effort}"; shift 2 ;;
        --context) context="${2:?missing context}"; shift 2 ;;
        --repo) repo="${2:?missing repository}"; shift 2 ;;
        --prompt) prompt="${2:?missing prompt}"; shift 2 ;;
        --engine) [ "${2:-}" = cetta ] || { echo 'modes require CeTTa' >&2; exit 2; }; shift 2 ;;
        *) echo "unknown mode argument: $1" >&2; exit 2 ;;
    esac
done
case "$mode" in iter|omega) ;; *) echo 'choose --mode iter or omega' >&2; exit 2 ;; esac
case "$profile" in auto|standalone|supervised) ;; *) echo 'unknown mode profile' >&2; exit 2 ;; esac
if [ "$profile" = auto ]; then
    if [ -n "${METTACLAW_TELEGRAM_SERVICE_SOCKET:-}" ]; then profile=supervised; else profile=standalone; fi
fi
if [ "$profile" = standalone ] && [ "$mode" = iter ]; then
    repo=${repo:-$PWD}
    [ -d "$repo" ] || { echo "not a project directory: $repo" >&2; exit 2; }
fi
repo="$(realpath -m -- "${repo:-$runtime_root}")"
if [ "$profile" = supervised ] && [ -z "${METTACLAW_TELEGRAM_SERVICE_SOCKET:-}" ]; then
    echo 'supervised mode requires its independent channel service' >&2; exit 2
fi
if [ -n "$prompt" ]; then
    [ "$profile" = standalone ] && [ -r "$prompt" ] || { echo '--prompt requires a readable standalone prompt' >&2; exit 2; }
    prompt="$(realpath -- "$prompt")"
fi
# A terminal launch never takes an instance's mode engine.
engine="${CETTA_BIN:-}"
if [ "$profile" = supervised ]; then engine="${METTACLAW_MODE_CETTA_BIN:-$engine}"; fi
if [ -z "$engine" ] && [ -x "$runtime_root/.runtime/cetta/cetta" ]; then engine="$runtime_root/.runtime/cetta/cetta"; fi
if [ -z "$engine" ] && [ -n "${CETTA_ROOT:-}" ]; then engine="$CETTA_ROOT/cetta"; fi
[ -n "$engine" ] && [ -x "$engine" ] || { echo 'set CETTA_BIN to an installed native runtime' >&2; exit 2; }
engine="$(realpath -- "$engine")"
if [ "$profile" = standalone ]; then
    # Its value worker and libraries come from the same bundle as the engine.
    sdk="$(dirname -- "$engine")"
    if [ ! -x "$sdk/cetta-value-worker" ] || [ ! -d "$sdk/lib" ]; then
        echo 'standalone modes need cetta, cetta-value-worker and lib in one bundle' >&2
        exit 2
    fi
    export CETTA_ROOT="$sdk" CETTA_STDLIB="$sdk/lib"
    export CETTA_VALUE_WORKER_BIN="$sdk/cetta-value-worker"
fi
if [ -z "$state" ]; then
    if [ "$profile" = standalone ] && [ "$mode" = iter ]; then
        . "$runtime_root/scripts/project.sh"
        state=$(project_state "$repo")
    elif [ "$profile" = standalone ]; then
        state="${XDG_STATE_HOME:-$HOME/.local/state}/mettaclaw/$(basename "$repo")/standalone"
    elif [ -n "${METTACLAW_MODE_STATE_ROOT:-}" ]; then
        state="$METTACLAW_MODE_STATE_ROOT"
    else
        state="$(dirname "${METTACLAW_ENGINE_STATE_PATH:?missing instance state}")/modes"
    fi
fi
state="$(realpath -m -- "$state")"
mkdir -p -- "$state"
# OMEGA_CORE=upstream runs upstream Omega's own core, with its own data, in place of
# the one in modes/omega/native.
program="$mode/native_main.metta"
runtime="$state/$mode"
if [ "$mode" = omega ]; then
    case "${OMEGA_CORE:-native}" in
        native) ;;
        upstream) program=omega/upstream_main.metta; runtime="$state/omega-upstream" ;;
        *) echo 'OMEGA_CORE is native or upstream' >&2; exit 2 ;;
    esac
fi
# Runtime ownership: one live cognitive process for this mode state.
exec 9>>"$state/cognition.lock"
flock -n 9 || { echo 'this mode state already has a live cognitive owner' >&2; exit 2; }

if [ "$profile" = standalone ]; then
    while IFS= read -r name; do
        case "$name" in METTACLAW_*|CETTA_IO_AUTH_*) unset "$name" ;; esac
    done < <(compgen -e)
    if [ "$mode" = iter ]; then
        export METTACLAW_PROJECT_ROOT="$repo"
        export METTACLAW_MODEL_MENU_PATH="$runtime/model-menu.json"
        if [ ! -f "$METTACLAW_MODEL_MENU_PATH" ] && [ -r "$runtime_root/config/model-menu.json" ]; then
            export METTACLAW_MODEL_MENU_PATH="$runtime_root/config/model-menu.json"
        fi
        if [ -n "$effort" ]; then export METTACLAW_REASONING_EFFORT="$effort"; fi
        if [ -n "$context" ]; then export METTACLAW_CONTEXT_WINDOW_TOKENS="$context"; fi
        if [ -n "$model" ]; then export LLM_MODEL="$model"; fi
        case "${LLM_MODEL:-}" in
            local:*|kimi:*|deepseek:*|chatgpt:*|claude-*|openai:*) export SYNTHETIC_MODEL="$LLM_MODEL" ;;
            *) # Upstream Iter's bare model and custom endpoint.
                export SYNTHETIC_MODEL="openai:${LLM_MODEL:-mlx-community/gemma-4-26b-a4b-it-4bit}"
                export OPENAI_BASE_URL="${BASE_URL:-http://192.168.64.1:2277/v1}"
                export OPENAI_API_KEY="${AI_API_KEY:-dummy}" ;;
        esac
    elif [ "$program" = omega/native_main.metta ]; then
        case "${OMEGA_provider:-Anthropic}" in
            OpenAIAPI)
                export SYNTHETIC_MODEL="${OMEGA_model:-${OMEGA_openaiapi_model:-qwen3.5:9b}}"
                export SYNTHETIC_BASE_URL="${OMEGA_openaiapi_url:-http://localhost:11434/v1/}"
                token_variable="${OMEGA_api_token_var:-OPENAIAPI_API_KEY}"
                [[ "$token_variable" =~ ^[A-Za-z_][A-Za-z0-9_]*$ ]] || { echo 'invalid Omega credential variable' >&2; exit 2; }
                export SYNTHETIC_API_KEY="${!token_variable:-}" ;;
            ASICloud)
                export SYNTHETIC_MODEL="${OMEGA_model:-${OMEGA_asicloud_model:-minimax/minimax-m3}}"
                export SYNTHETIC_BASE_URL=https://inference.asicloud.cudos.org/v1
                export SYNTHETIC_API_KEY="${ASI_API_KEY:-}" ;;
            Anthropic)
                export SYNTHETIC_MODEL="${OMEGA_model:-${OMEGA_anthropic_model:-claude-opus-4-8}}" ;;
            OpenAI)
                export SYNTHETIC_MODEL="openai:${OMEGA_model:-${OMEGA_openai_model:-gpt-5.5}}" ;;
            *) echo 'unknown Omega provider' >&2; exit 2 ;;
        esac
    fi
fi
export METTACLAW_MODE_STATE_ROOT="$state"
export METTACLAW_MODE_RUNTIME="$runtime"
export METTACLAW_RUNTIME_ROOT="$runtime_root"
export METTACLAW_AGENT_ROOT="$repo"
export METTACLAW_ACTIVE_LOOP_MODE="$mode"
if [ "$program" = omega/upstream_main.metta ]; then
    # Its data, and as an agent the model route the agent selected.
    export OMEGA_DIR="$runtime/repos/Omega"
    if [ "$profile" = supervised ]; then export OMEGA_provider=godelclaw; fi
fi
export METTACLAW_MODE_PROFILE="$profile"
export METTACLAW_MODE_PROMPT_ADDITION="$prompt"
export METTACLAW_ENGINE=cetta METTACLAW_ACTIVE_ENGINE=cetta
export CETTA_BIN="$engine"
mkdir -p -- "$METTACLAW_MODE_RUNTIME"
if [ "$profile" = standalone ]; then
    export METTACLAW_ENGINE_STATE_PATH="$METTACLAW_MODE_RUNTIME/engine"
    export METTACLAW_MODEL_STATE_PATH="$METTACLAW_MODE_RUNTIME/model.metta"
    export METTACLAW_COGNITIVE_HEALTH_PATH="$METTACLAW_MODE_RUNTIME/health.json"
    export METTACLAW_LLM_COMPLETION_PATH="$METTACLAW_MODE_RUNTIME/completion.json"
    export METTACLAW_PROVIDER_OBSERVATION_PATH="$METTACLAW_MODE_RUNTIME/providers.json"
    export METTACLAW_LIFECYCLE_PATH="$METTACLAW_MODE_RUNTIME/lifecycle.json"
    export METTACLAW_RECYCLE_REQUEST_PATH="$METTACLAW_MODE_RUNTIME/recycle.requested"
    export METTACLAW_NATIVE_LEDGER=1
    # A Unix socket path holds at most 107 bytes. 128 bits of the state's
    # digest name its socket and leave the rest for the directory.
    state_digest="$(printf '%s' "$METTACLAW_MODE_RUNTIME" | sha256sum)"
    socket_name="mode-${state_digest:0:32}.sock"
    socket_fits() { [ "$(printf '%s/%s' "$1" "$socket_name" | wc -c)" -le 107 ]; }
    if [ -n "${XDG_RUNTIME_DIR:-}" ]; then
        socket_root="$XDG_RUNTIME_DIR"
    else
        # Without a runtime directory, a home too deep for the socket falls
        # back to a private directory under /tmp, as other tools do.
        socket_root="$HOME/.cache/godelclaw/run"
        socket_fits "$socket_root" || socket_root="/tmp/godelclaw-$(id -u)"
    fi
    if ! socket_fits "$socket_root"; then
        echo "the mode's ledger socket path is longer than 107 bytes: $socket_root/$socket_name" >&2
        echo 'set XDG_RUNTIME_DIR to a shorter directory' >&2
        exit 2
    fi
    mkdir -p -m 700 -- "$socket_root"
    if [ -L "$socket_root" ] || [ ! -O "$socket_root" ]; then
        echo "the mode's socket directory is not this user's own: $socket_root" >&2
        exit 2
    fi
    export METTACLAW_INPUT_LEDGER_SOCKET="$socket_root/$socket_name"
    export METTACLAW_LOOP_MODE_PATH="$state/selection.json"
    export METTACLAW_ANTHROPIC_USAGE_PATH="$METTACLAW_MODE_RUNTIME/anthropic-usage.json"
fi
# The loop runs in its mode-private directory. The agent-wide selections and
# history stay the agent's: resolve them here, as the framework loop sees them
# from the agent root, before changing directory.
if [ "$profile" = supervised ]; then
    for name in METTACLAW_LOOP_MODE_PATH:memory/loop_mode.json \
            METTACLAW_MODEL_STATE_PATH:memory/persistent.metta \
            METTACLAW_ANTHROPIC_USAGE_PATH:memory/anthropic_usage.json \
            METTACLAW_PROMPT_PATH:memory/soul.md \
            METTACLAW_HISTORY_PATH:memory/history.metta; do
        variable="${name%%:*}"
        value="${!variable:-$repo/${name#*:}}"
        case "$value" in /*) ;; *) value="$PWD/$value" ;; esac
        export "$variable=$(realpath -m -- "$value")"
    done
fi
unset PYTHONHOME PYTHONPATH PYTHONNOUSERSITE
. "$runtime_root/scripts/native_runtime_env.sh"
"$engine" --no-results --lang petta --profile extended --import-mode ancestor-walk "$runtime_root/modes/prepare_native.metta"
printf 'Starting %s (%s); state: %s\n' "$mode" "$profile" "$METTACLAW_MODE_RUNTIME"
cd -- "$METTACLAW_MODE_RUNTIME"
exec "$engine" --value-bytes 268435456 --no-results --lang petta --profile extended --import-mode ancestor-walk \
    "$runtime_root/modes/$program"
