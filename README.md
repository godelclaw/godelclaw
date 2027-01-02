# GödelClaw

<img width="900" alt="GödelClaw — Proof-Guided Recursive Agency" src="assets/godelclaw-banner.png" />

GödelClaw is an extensible agent framework written in MeTTa. It combines
cognitive loops, tool use, communication channels and persistent memory. You
can run your own instance, choose its identity and model, and extend its tools
without tying the framework to a particular bot or person.

This fork builds on [patham9/mettaclaw](https://github.com/patham9/mettaclaw),
whose compact agent core was inspired by Nanobot. It adds CeTTa execution,
selectable Iter and Omega loops, independent channel controls, and an optional
execution gateway.

**[How GödelClaw works](docs/design/README.md)** explores the Gödel machine
idea, follows a turn through the runtime, and shows how an agent can change
what it will see next.

## Start

To try the decision rules without a model key, [run upstream Iter as a GSLT](#run-upstream-iter-as-a-gslt).

On Ubuntu 24.04 or newer:

```sh
sudo apt install build-essential git pkg-config python3 \
  libgmp-dev libcurl4-openssl-dev libpcre2-dev libsqlite3-dev libyaml-dev
git clone https://github.com/godelclaw/godelclaw.git
cd godelclaw
./scripts/build_cetta.sh            # CeTTa, the MeTTa engine it runs on
export DEEPSEEK_API_KEY=...         # or KIMI_API_KEY, ANTHROPIC_API_KEY, OPENAI_API_KEY
./run.sh --chat --model deepseek:deepseek-flash
```

Ctrl-D ends the conversation. To use the same installation from another
directory, put a link on your PATH, then run either loop in a project.

```sh
mkdir -p "$HOME/.local/bin"
ln -s "$PWD/run.sh" "$HOME/.local/bin/godelclaw"
export PATH="$HOME/.local/bin:$PATH"
cd /path/to/your/project
godelclaw --chat --model deepseek:deepseek-flash
godelclaw --mode iter --chat --model deepseek:deepseek-flash
godelclaw --task instructions.md --until 'make test'
godelclaw --mode iter --model deepseek:deepseek-flash --task instructions.md --until 'make test'
```

`--chat` waits for input before the first model call. In Iter it also
waits for the next message after a retained `nop`. For autonomous Iter
leave off `--chat`.

The current directory is the project. `--repo DIR` selects another one.
Shell commands, relative file names and the check run there. Each project
gets its own session under the user state directory. Two paths ending in
the same folder name stay separate. Use `--state-dir DIR` to choose a
session explicitly. A new directory starts fresh. The default loop run
inside its own installation keeps that installation's memory. A second
`--chat` can join a running default task in the same session.

`--until` checks the project before startup and after each saved batch
of actions. A zero exit verifies the task. The next model call waits for
the check. Its output is in `logs/check.log` in the session directory.
Without a check, an untimed rest ends the run without verifying the result.
An explicit timed rest keeps its timer. Add `--max-calls 60` or
`--timeout 1200` to bound submissions or elapsed seconds. Retries count.
The same task file, contents, check, project and loop resume the same
allowance and deadline in that session. For a new budget choose a fresh
`--state-dir`. Exit 3 means the call allowance ran out, 124 means the
deadline passed, and 130 or 143 means interruption.

With `--effort high`, the agent can choose less reasoning for one
routine decision by running `echo low > "$GODELCLAW_RUN_DIR/next-effort"`
in a task. The following decision returns to the configured effort.
This keeps the same model, conversation and tools. For a known sequence
of actions, a [conditional plan](modes/README.md#conditional-plans)
can branch on the results without making any model calls.

## Run upstream Iter as a GSLT

What happens to an unfinished task when Iter pauses? Try the same turn
twice, changing only the `nop` signal. From this checkout,
install the [build dependencies](#get-started) and run

```sh
./scripts/build_cetta.sh   # once
./.runtime/cetta/cetta --lang petta --no-results modes/iter/demo.metta
./.runtime/cetta/cetta --lang petta --no-results modes/iter/demo.metta nop
```

The demo tells Iter it has reached the default 20-step limit. Both runs
choose `Rest`. The last line shows what happens on the next quiet poll.

| Signal | Last line | Next action |
|---|---|---|
| Off | `Poll Quiet Off Focus -> Prepare Continue Focus Advance` | Continue the user task |
| On | `Poll Quiet On Focus -> Prepare Select Auto Advance` | Pick an autonomous task |

As in the [pinned Python loop](modes/README.md#what-the-rules-guarantee),
any retained call named `nop` signals that the agent is finished. A tool
error is still reported. Use `--until 'make test'` to keep the task open
until an independent check passes.

[Prove both paths in Relay](proofs/README.md#prove-a-whole-turn) using
the GSLT source. The [proof guide](proofs/README.md) explains why one
bit suffices to resume this decision and what changes under `--until`.

### Follow an Iter request and its reply

Copy [Iter.module](modes/iter/Iter.module) and [demo.metta](modes/iter/demo.metta)
together to experiment. CeTTa compiles the module directly. The demo supplies
the observations, so the pair runs without a provider or saved agent state.

```sh
./.runtime/cetta/cetta --lang petta --no-results modes/iter/demo.metta loop
```

Watch `StartTurn` return a prompt with `Ask (r. (Response r))`. The first reply fills
`r` with `Length`, so Iter asks for a shorter answer. Two more replies
lack tool calls. The fourth supplies `Calls` and the loop selects `Execute`.
Iter keeps asking until it gets a call or the provider fails. In this
example `Tally Off On -> Burst On` records a call named `nop`.
The `Execute` result carries a second function.
`AfterTools` applies it to the batch result and the clock limit.

To run a whole turn **inside Transform**, [compile and replay the
observations](modes/README.md#run-a-turn-in-transform). Change the retained call
from an ordinary tool to `nop` to switch the next prompt from `Continue` to `Select`.

To see **what the model receives**, [print three requests](modes/README.md#how-iter-builds-a-prompt).
The `Context` theory in [Iter.module](modes/iter/Iter.module) chooses the
sections, message roles, retry notices and sequence of context edits. The
[MeTTa renderer](modes/iter/context.metta) fills the slots with actual data.
There is also a [comparison with the original MeTTa inner loop](modes/README.md#read-iter-as-a-petta-program).

To run the rules **without a MeTTa process**, try the [native Iter
example](examples/iter_native/README.md). CeTTa reads `Session.module`
and its `Iter.module` import directly. You can supply observations on
standard input or use the Python host for model requests, tools and files.

To ask the controller **why it chose to pause**, try [Iter in
Relay](examples/iter_relay/README.md). Run `./run study` and `./run swapped`
there. The second experiment exchanges two arguments in a continuation.
The same mathematical proof still checks, but the executed decision changes.
Run `./run foundations` to check [Iter in dependent types and sets](proofs/README.md#two-proofs-of-the-same-turn),
including what happens when a new user task and a retained `nop` share a turn.
Run [`./run handoff`](examples/iter_relay/README.md#resuming-after-a-rule-change)
to resume a saved batch in a fresh process after changing a rule.
An edit that forgets earlier calls passes every single-call test from
a clear start. The pair `[nop, other]` exposes it.

### What GödelClaw adds

[AgentRuntime.module](src/AgentRuntime.module) imports Iter's `Loop`.
GödelClaw supplies chat, task verification, credits and recovery.
[This example](examples/iter_host.metta) follows a reserved `nop` through
two outcomes. A returned call leads to an independent task check. A restart
with no reply marks the reserved effect uncertain and the next call unissued.

```sh
./.runtime/cetta/cetta --lang petta --no-results examples/iter_host.metta
```

In `./run.sh --mode iter`, the MeTTa host starts the live session.
[`ih:start`](src/iter_session.metta) hands control to the `Live` theory.
A [five-line Transform driver](src/iter_driver.tcalc)
keeps running the rules until they yield an operation. For example, an
`AskProvider` request carries the function that will handle its reply.
MeTTa sends the request, keeps the prompt and tools while it waits, and
returns the observed reply to that function. The rules choose what happens
next, including when to retry, check the task or start another cycle.

[Run the live loop without a model](modes/README.md#run-the-live-loop-in-transform)
to see a failed check keep the same task in focus across a pause.
Or [run with a model](#run-iter-or-omega-at-a-terminal).

## Build a plan from possible outcomes

Run this example with the same CeTTa bundle.

```sh
./.runtime/cetta/cetta --lang petta --no-results examples/intentions/strategy.metta
```

[Strategy.module](examples/intentions/Strategy.module) gives two problems
the same search rules. CeTTa can choose a move when it can build a
continuation for **every** listed reply within the remaining depth.
[The driver](examples/intentions/strategy.metta) prints the resulting plan
and plays sample replies through it. It makes no model calls or external
requests.

* A failed submission settles the grade. To diagnose it, the plan asks
  to replay the drafts. A working draft and a missing solution can get
  the same grade.
* A lost reply leaves two plans that guarantee settlement or handoff
  within three moves. Both inspect first. If inspection is inconclusive,
  one asks for review and the other checks once more. Neither can
  guarantee settlement alone within this bound.

The guarantees depend on the listed outcomes. Try removing the
`PassBack` rule and rerun the example. Both three-move plans disappear.
The example is independent of the running Iter controller.

## What it is made of

`main` is the tested, shareable runtime. The matching CeTTa source is pinned
in [CETTA_REF](CETTA_REF) and published in
[godelclaw/CeTTa](https://github.com/godelclaw/CeTTa).
The installer and container build read that same pin.

The integrated engine includes Prime's weighted evaluation, cost observations
and parallel workers alongside the native agent I/O libraries. Agent loops
continue to use CeTTa's PeTTa language profile. Run Prime programs explicitly
with `--lang prime`; see the engine's
[Prime examples](https://github.com/godelclaw/CeTTa/tree/experimental/examples/prime).
Integrating these mechanisms does not itself select an attention policy or
change how the model orders its tools.

Native mail between CeTTa agents uses `(mail-send "name" "text")`. Arrivals
enter a turn as `[mail from NAME; id=…] TEXT`; reply with `mail-send`.
The mailbox is MeTTa over the C named-space service, without Python mailbox
handlers or bridge daemons. Set `METTACLAW_MAIL_SOCKET` to the service socket
and `METTACLAW_MAIL_NAME` to the agent's recipient name; agents sharing a
store use the same `METTACLAW_MAIL_SPACE` (default `agent-mail`). The loop
checks mail when receiving activity and wakes from a native revision watch
while idle. A delivery remains recoverable until its turn commits. Reusing
the optional third send argument retries the same occurrence: identical
content is a duplicate, changed content is a conflict. SWI-PeTTa reports
that mail is unavailable; there is no Python mailbox fallback.

For agents running under another OS account, the service owner grants shaped
append access to `agent-mail` and write access to that account's `mail@LOGIN`
reply inbox. The CLI is a CeTTa program, `scripts/claw_mail_cetta.metta`; a
core engine without Python or Prolog runs it. Install it and the optional
Claude Code skill from this checkout, naming that engine. For Codex, see
[Receive Clawmail in Codex](#receive-clawmail-in-codex) below:

```sh
sh scripts/install_claw_mail.sh --engine /path/to/cetta
mkdir -p "${XDG_CONFIG_HOME:-$HOME/.config}/godelclaw"
cp config/mail.example.toml "${XDG_CONFIG_HOME:-$HOME/.config}/godelclaw/mail.toml"
```

Use `--no-skill` on the installer to install only the CLI.
The CLI is installed as a content-addressed snapshot with a launcher that names
the engine; later checkout edits do not change the running command. Reinstall
with `--force-links` to select an updated snapshot. Bare recipients use
`agent-mail`; `ACCOUNT/AGENT` addresses that account's reply inbox, matching the
native agent's mail route syntax.

Edit that private file for your socket. It accepts `socket`, `space` and
optional `agent` strings; a `cetta` entry from older configurations is accepted
and unused, since the launcher names the engine. A relative socket path resolves
beside the config; `~` and environment variables expand locally. `--config` or
`CLAW_MAIL_CONFIG` selects another file. The `--socket` argument and
`CETTA_SHARED_MAIL_SOCKET` override the configured socket. Add `~/.local/bin` to
PATH if needed. The Claude skill links to this checkout; keep it at a stable location.

```sh
export CLAW_MAIL_AGENT=review-42
claw-mail whoami
claw-mail send receiver "Please review the change."
claw-mail inbox
claw-mail wait --forever
claw-mail ack DELIVERY_ID
```

Use a distinct sender name per concurrent task. An explicit positional name
still works and overrides the default: `claw-mail send other-task receiver
"text"`, `claw-mail wait other-task`, `claw-mail ack other-task DELIVERY_ID`.
Environment variables must be inherited by each tool shell, or passed with each
command. The receiver replies with `(mail-send "ACCOUNT/review-42" "reply")`.
The account is authenticated by the kernel; the task name is self-declared.

`inbox` previews ready and pending mail without taking or acknowledging it.
`--limit` caps previews; `inbox --count` prints only the total. Counts and bodies
come from one checked revision; concurrent changes cause a read retry.
`next` takes the next delivery immediately. `wait` uses native notifications;
`--timeout 120` bounds waiting, while `--forever` or `--timeout 0` waits until a
delivery or persistent failure. Brief transport outages are retried with capped
backoff; `--retry-limit` controls consecutive failures. Neither command
acknowledges mail. Handle the message before calling `ack` with its delivery ID.

A delivery prints a short terminal-safe summary followed by its JSON result;
`--json` selects JSON only. Exit status is 0 for a successful operation, 1 for a
transport or mailbox failure, 2 for invalid arguments, 3 for an empty bounded
wait, and 4 when a newer waiter supersedes this one. The wait budget covers
notifications; transport calls have separate
bounded timeouts. Acceptance means stored, not read or answered. Send prints its
ID before contacting the service; use `send --id ID` with identical content to
retry the same occurrence. With the pinned service, duplicate detection also
survives pickup consuming the pending record. Changed content remains a conflict.

The [claw-mail skill](.claude/skills/claw-mail/SKILL.md) teaches Claude Code to
start `claw-mail wait --forever` using its Bash tool's `run_in_background: true`.
Claude Code can notify the session when it finishes; a detached shell alone
cannot wake a model. Waiting does not request a language model, while handling
arrivals uses normal turns. A shell cron check also costs no model turn unless
it invokes the model. Background waiting avoids repeated empty checks.

The optional [SessionStart hook example](config/claw-mail-hooks.example.json)
runs `claw-mail inbox --notice`: silent when empty, one line when mail is waiting.
Set a default agent name before enabling it, and merge the example's `hooks`
entry into your own Claude settings without replacing unrelated entries. The
installer does not enable hooks. See the official [skill installation](https://code.claude.com/docs/en/skills)
and [hook settings](https://code.claude.com/docs/en/hooks) for how Claude Code treats them.

The same client works directly or in a container. A container can mount the
socket's directory at a chosen location and configure that visible socket path;
no matching host pathname is required. Peer permissions follow the host UID
mapping, so a separate container does not automatically create a separate mail
identity. Instance paths and credentials belong in private configuration.

### Receive Clawmail in Codex

`claw-mail-codex` delivers letters into a Codex conversation by itself, also while
the conversation is idle. It is one Python 3 file without dependencies, for Linux and
a Codex CLI with a shared app server (tested with 0.180.0). Install it with the mail
client and the [Codex skill](scripts/claw_mail_codex.skill):

```sh
sh scripts/install_claw_mail.sh --engine /path/to/cetta --codex
```

`--codex-only` leaves an existing `claw-mail` alone and needs no engine. The skill
goes under `$CODEX_HOME/skills` (default `~/.codex/skills`); `--no-skill` keeps your
own. The installer changes no Codex settings and starts nothing.

Put it in front of your usual command, with the ID of the conversation, or type it
inside an open one:

```sh
claw-mail-codex review-42 codex resume CONVERSATION_ID
!claw-mail-codex review-42             # inside Codex
claw-mail-codex review-42 --off        # letters wait in the inbox again
```

Choose one inbox name for each conversation; others write to `ACCOUNT/review-42`.
A letter arrives between turns and starts one, as a message from `/root/clawmail`
with its sender and the commands for answering and acknowledging it. It is never
typed in as your prompt, and you do not see it. The next letter follows once this one
is acknowledged. When a turn fails, for example because the account's limit is
reached, it is begun again after 1, 2, 4 and up to 60 minutes. Waiting costs no model
turn; each letter costs one.

Two things to know:

- After `/new`, type `!claw-mail-codex review-42` again. Letters stay with the
  conversation that they were set up for.
- No letters arrive if Codex runs without its shared app server, which options such
  as `-c` and `--profile` turn off. Put those settings into `config.toml`.

The log is `${XDG_STATE_HOME:-~/.local/state}/claw-mail-codex/NAME.log`.

[Get started](#get-started) · [Modes](#choose-a-cognitive-mode) ·
[Service setup](systemd/README.md) · [Mode internals and verification](modes/README.md) ·
[Execution gateway](src/execution_gateway/README.md)

## Run ITER or Omega at a terminal

The engine is built without Python and Prolog, which the agents do not need. One
with both comes from `./scripts/build_cetta.sh --profile python`: it uses
SWI-Prolog where it finds it, `--prolog 1` insists on it and `--prolog 0` leaves
it out. Such a CeTTa can call Prolog through `lib_prolog`.
Core upstream modes remain available through the separate SWI-PeTTa backend;
full native settings and ECAN features require CeTTa.

These launch paths use a Python-disabled [CeTTa](https://github.com/godelclaw/CeTTa)
engine. [Install its packages](#get-started) first. Provider calls, mode state,
memory and tool coordination are native. Telegram and a service installation are optional. An explicitly
requested Python coding tool still runs Python as an external program.

Iter mode runs the [executable GSLT controller](modes/README.md#executable-iter-controller).
Choose a named provider with `--model`, configure a [local model](modes/README.md#iter-settings-and-local-models),
or set `LLM_MODEL`, `BASE_URL` and `AI_API_KEY` for your endpoint. Use
`--protocol chat-completions` for a Chat Completions endpoint. The default
for a bare model name is `responses`.

```sh
git clone https://github.com/godelclaw/godelclaw.git
cd godelclaw
./scripts/build_cetta.sh
export CETTA_BIN="$PWD/.runtime/cetta/cetta"
./run.sh --mode iter
```

Use `./run.sh --mode iter --chat` to wait for input before the first
request and between tasks. Plain `--mode iter` can start autonomous work
immediately. Both use the terminal for input and replies.

Omega's standalone **core** retains the pinned loop, NAL and PLN, `OMEGA_*`
configuration, terminal I/O, history and local text recall. This profile
excludes embedding-backed recall and optional upstream plugin startup. For an
OpenAI-compatible local endpoint, run

```sh
OMEGA_provider=OpenAIAPI OMEGA_model=your-model \
OMEGA_openaiapi_url=http://localhost:11434/v1 OPENAIAPI_API_KEY=dummy \
  ./run.sh --mode omega
```

`OMEGA_CORE=upstream` in front of that command runs upstream Omega's own core,
with its Python functions in MeTTa ([the port](modes/omega/port/README.md)).

The default Omega provider and model remain those of the pinned source.
No framework identity or instance configuration is loaded by these commands.
Iter derives the session directory from the canonical project path. Omega
keeps `$XDG_STATE_HOME/mettaclaw/<checkout-name>/standalone`. Pass
`--state-dir ./my-state` to select an existing session, including one made
by an earlier release. `--prompt ./my-prompt.txt` adds instructions when
creating new mode state.
Ctrl-C stops the foreground launch. See [mode details](modes/README.md#standalone-terminal-launches)
for scope, supported providers and verification.

## Use a local model

Telegram's `/models` menu reads the current instance's provider catalogs,
subscription choice and local settings. **Refresh** rereads the menu. Cloud
catalogs update in the background when due. Each instance keeps its own
selection in memory and applies a change on the next model request.

For a local Chat Completions server listening on loopback, add
`config/model-menu.json` in the instance you want to configure. The following
example also hides Synthetic and stops its catalog refreshes.

```json
{
  "hide_synthetic": true,
  "local_models": [
    {
      "id": "local:example",
      "label": "Example model",
      "port": 8080,
      "context": 32768,
      "output": 4096,
      "tools": true
    }
  ]
}
```

Choose **Local providers** in `/models` or send `/model local:example`.
The same model works with `./run.sh --chat --model local:example`. The server
must accept the model name after `local:` at
`http://127.0.0.1:8080/v1/chat/completions` without a cloud credential.
Use a unique ID for each local model, set the context window and reply limit
in tokens, and enable `tools` only if the server supports native tool calls.
An entry describes a configured destination and doesn't start a server or
check whether it is running. Omit `hide_synthetic` to keep Synthetic available.
This file is ignored by Git.

By default, the local server chooses its reasoning effort. The client sends
no effort override and records `default` in the usage line; that does not tell
you which level the server chose internally.

If the server supports the `low`, `high`, `xhigh` reasoning profile, add
`"reasoning_effort": "xhigh"` to that model's entry to opt in. The available
settings are `default`, `low`, `high` and `xhigh`. The entry supplies the
preference when the caller uses its default; a lower caller ceiling still
wins (`medium` maps to `low`). For example, a caller requesting `max` with
an `xhigh` entry sends `xhigh`. The setting applies to turns, compaction and
structured calls. Keep the output limit large enough for both reasoning
and the final answer or tool calls. Structured callers should use
`reasoning.effort` for the ceiling, not competing thinking controls in
`extensions`, `extra_body` or `chat_template_kwargs`.

## Choose a cognitive mode

### Container quick start

The container bundles the same pinned CeTTa engine and services. Its terminal
entrypoint runs Iter or Omega core, as described above, under an unprivileged
account. Supply your provider configuration at runtime and retain state on a
volume:

```sh
docker build -t godelclaw .
docker run --rm -it --env-file provider.env -v godelclaw-state:/state godelclaw iter
docker run --rm -it --env-file provider.env -v omega-state:/state godelclaw omega
```

For Iter, `provider.env` contains `LLM_MODEL`, `BASE_URL` and `AI_API_KEY`.
For Omega, use its `OMEGA_*` settings and the selected provider's key, shown
above. Each mode retains separate state. Pass `--state-dir /state/another-agent`
after the mode name for another identity. Credentials and live state are outside
the image. The framework's Telegram deployment uses the [service setup](systemd/README.md)
and full runtime dependencies; the terminal container does not start it.

A **mode** selects the agent's loop; a **model** selects its LLM; an **engine**
selects the MeTTa evaluator. These are independent choices.

`/quota` and `(llm-quota)` report only the selected provider. Use `/quota all`
or `(llm-quota "all")` to include other configured providers, with the selected
provider first when supported. Neither command displays or refreshes Synthetic
quota. This does not change model selection or the model catalog.

DeepSeek reports prepaid balances and Kimi Code reports usage windows and
resets. A refresh waits up to two seconds for observations; a failed refresh
preserves the last known figure with its age. For Anthropic, OpenAI and
ChatGPT the local counts show this agent's calls, new input, cached input and
output. Those counts do not measure an account's remaining plan allowance.

| Mode | Behavior |
|---|---|
| `godelclaw` | The framework loop: event-armed activity, persistent lifecycle state and renewal through Iter-inspired transformations. |
| `coding` | The framework loop with a coding-oriented, high-reasoning preset. |
| `iter` | The [executable Iter controller](modes/README.md#executable-iter-controller), with native tool calls, ordered transformations and autonomous renewal. |
| `omega` | The pinned [Omega](https://github.com/BGI-Foundry/Omega) core, with command-text dispatch and explicit adapters for its evaluator and services. |

Use `/modes` and `/mode iter`, `/mode omega` or `/mode godelclaw` through the
channel you configured for yourself. `/models` and `/model` manage the LLM separately;
`/engines` and `/engine` manage the evaluator. Selection persists across restarts,
and changing a mode requests a supervised restart of cognition. The menu shows
a pending selection separately from the running loop.

Iter and Omega have their own pacing, context handling and mode state. In
particular, Iter can keep renewing work without new human input; the framework's
fuel policy does not automatically impose a quota on upstream modes. Choose a
mode with the intended provider usage in mind. Switching modes preserves each
mode's files without merging its history into another mode.

See the [mode guide](modes/README.md) for upstream pins, provider differences,
compatibility aliases, conformance results and the adapter ledger.

The task transcript carries the originating request, later input, ordered tool
calls and their results. A continued task keeps its earlier evidence across
turns and restarts. New chat input adds conversation context; continued work
emphasizes the task history. `(task-history "task-id")`, `(task-read "record-id"
0)` and `(request-read "request-id" 0)` recover original evidence.

CeTTa modules expose a live settings catalogue:

```metta
(settings)                                      ; every loaded provider
(settings "attention")                          ; values and documentation
(setting "attention" "seed-similarity-weight")   ; inspect one
(setting "attention" "seed-similarity-weight" 0.7)
(setting "context" "task_tokens" 24000)
```

Each entry includes its current value, default, unit, mathematical domain,
persistence and description. The prompt lists registered namespaces and keys.
`help "settings"`, `help "setting"` and `help "attention-policy"` use this
same native catalogue. A newly loaded module registers its controls directly;
there is no second list of setting names to update. Registration is keyed and
idempotent; replacing a descriptor changes the catalogue revision immediately.
Existing provider readers/writers remain responsible for effects and storage.

Native components can also declare their command API once. The attention
component's `CommandSpec` facts generate its prompt entries, help and argument
checks; newly imported declarations appear automatically. `(help "api")`
describes this protocol. See [component APIs](src/api/README.md) for the
declaration format and the optional `.module` metadata-layer pilot.

The registration protocol is ordinary MeTTa data:

```metta
!(import! &self ./src/settings_registry.metta)
(SettingSpec 1 "my-module" "gain" 1 "multiplier" Nonnegative "persistent"
     "How much this module amplifies its input."
     my-module:read-setting my-module:write-setting)
```

Static descriptors are data facts in the module. A `(SettingsProvider "namespace"
producer)` fact can instead name a zero-argument function returning descriptors
computed from an existing schema. `(settings:register descriptor)` replaces a
descriptor at runtime. The catalogue revision is a metadata fingerprint.

The reader accepts a key; the writer accepts a key and a value. Supported domains
are `Nonnegative`, `(Interval low high)`, `(IntegerFrom low)`, `(Choice values)`
and `Text`. Numeric domains require finite numbers; numeric strings are accepted
by `setting`. The provider advertises whether values are persistent or session
state. Importing a provider makes its descriptors and current values discoverable
in the same process. Providers must register again when their modules load after
restart. ECAN retains fields belonging to temporarily absent providers as inert
snapshot data, so losing a provider does not stop ordinary recall.

CeTTa semantic recall also has an agent-owned ECAN attention layer, implemented
in MeTTa inside godelclaw. `(query "phrase" 20 "similarity")` preserves native
similarity ordering; `"attention"` prioritizes propagated attention; `"hybrid"`
combines normalized similarity and activation. Omitting the mode uses the
persistent policy (initially hybrid, with 80% similarity weight).

`(attention-policy)` shows the settings. For example,
`(attention-policy "mode" "similarity")`,
`(attention-policy "similarity-weight" 0.6)` and
`(attention-policy "sti-half-life" 900)` change them without restarting.
`(help "attention-policy")` describes every setting, including the three
half-lives, consolidation, exposure, co-use learning, candidate pools and spread.
Zero half-life disables that horizon's decay. Zero exposure or read stimulus
disables that signal; zero co-use weight disables learning; zero spread rounds
uses the seeds directly. These are adjustable work settings, never execution
permissions. Count zero retrieves all current records.

Returned results receive a weak exposure stimulus. An explicit `memory-read`
receives a stronger stimulus and consolidates STI into slower MTI/LTI traces.
Each new pulse sends `recall-spread` (initially 0.2) one hop through normalized
links, keeping the remainder at its source. Incoming activation does not trigger
another pulse, reward usefulness or consolidate neighbouring memories. Query
exposure blends a baseline with positive query similarity using
`exposure-similarity-weight` (initially 0.5). Zero disables either signal.

The graph starts lazily: recalled items acquire up to `bootstrap-neighbours`
(initially 3) outgoing associations to semantically related current candidates.
These use memory-to-memory cosine, `bootstrap-min-similarity` (0.25) and
`bootstrap-weight` (0.1). Initializing an endpoint twice does not add its weight
again, and existing explicit or learned links are preserved. Initialization
markers survive restart. Zero neighbour count or weight disables initialization.
Initialization reuses the requested candidate pool rather than building a
full-store graph upfront; these are initial retrieval associations,
not evidence that the memories are true or that they helped the agent.

`(attention-use "id" [amount])` is optional stronger feedback. Distinct explicit
reads/uses in the same model turn teach bidirectional links once per pair; search
result co-occurrence does not. `(attention-link "from" "to" weight)` sets a
directed link (zero removes it). Repeating a link replaces its weight. The agent
can inspect `(attention-focus [count])` and `(attention-last)` without adding
stimulus; the latter explains component scores without memory text.

Queries combine a similarity pool and attention focus, then spread over current
linked records with normalized outgoing weights and restart. The seed similarity/importance
blend is independently adjustable through `seed-similarity-weight` (default 0.5).
Restart zero is a finite walk without restart; restart one retains the seeds.
Dangling nodes keep
their mass. Spread is synchronous, defaults to two rounds, and can discover IDs
outside both initial pools. It is a finite approximation, without a floating-point
convergence certificate or a universal claim of better recall. Importance is
separate from confidence and evidential support; co-use is an attention signal.
Pins, task obligations and instructions are outside this ranking.

Only IDs, attention values, links, settings and a timestamp are saved atomically
in `METTACLAW_ATTENTION_PATH` (default: `attention.metta` beside the engine-state
file, or beside the memory backend configuration for standalone use).
Forgetting removes attention and incident links as well as the searchable memory;
attention cannot recreate retired records. Damaged attention state is preserved
for inspection and retrieval falls back to similarity. `attention-last` reports
attention persistence failures. After repairing or editing the snapshot,
`(attention-reload)` reloads it without restarting. The separate SWI-PeTTa backend keeps its existing
similarity retrieval; ECAN is native to the CeTTa path.

Multiple instances can share a reviewed runtime release while keeping their own
models, prompts, memories, settings and `src/instance_hooks.metta`. The development
command `python3 scripts/sync_instances.py --status` compares the common files;
`--apply` builds and activates them at both agents' turn boundaries. Without
either flag it prepares the release and backups without activation.
Applying an already current release leaves the running agents in place.

The host configuration defaults to `~/.config/godelclaw/instances.json`; use
`config/instances.example.json` as its shape. Set the instance roots, state paths,
services, offline `checks`, and the reviewed current hashes in `expected` (JSON
null means absent). `config/runtime-files.json` is the common file selection;
include new runtime dependencies there when shipping a component. Credentials,
identity files and personal state do not belong in that selection. The existing
grouped updater backs up files, checks the staged runtime, restarts configured
control responders, and restores the previous group if activation fails. A
successful update advances the expected hashes for the next update. Local edits
are reported rather than overwritten. An optional `shared_environment` with
`path` and `source` installs one qualified engine environment for both services
and rolls it back with the code.

CeTTa also provides hierarchical memory in MeTTa over native named spaces.
Committed turns are linked automatically to their existing task identity and
the configured project. `(memory-open "id" 2)` expands a project or topic
through its children to original episodes. `(memory-find "phrase" "root")`
performs literal search across original bodies as well as summaries. Existing
embedding recall remains available through `query`; literal search is not a
replacement for semantic retrieval.

`(memory-node "id" topic "Title" "Text" ("child-id"))`,
`(memory-link "parent" "child")` and `(memory-summary "id" "Interpretation")`
maintain agent-authored views. Summary freshness compares source, membership
and child-summary revisions; it does not certify prose accuracy. Old node
versions remain accessible through `(memory-original "id" revision)`.
`(memory-retire "id" ["reason"])` removes a node from recall and prompt context
while retaining its original versions. Capture and restart preserve retirement;
an explicit `memory-node` with an active kind restores it.
`(memory-focus "id" depth)` persists a context focus and expansion default;
an empty ID follows the current task. `(memory-window characters)` changes the
prompt excerpt size (default 8000 characters, zero unlimited). Excerpts name
their recovery command. Both settings survive restart.

Native memory workspaces combine contexts without moving or copying original
memories. The initial workspace, `all`, preserves broad retrieval. For example:

```metta
(workspace "research" ("group:lab" "person:alex" "task:*") () "task:proof")
(workspace "research")
(workspace-exclude "research" "task:administration")
(workspace-preview)
(workspace-query "all" "earlier finding" 20 "similarity")
(workspace-undo)
```

The four-argument form defines a workspace; the one-argument form selects it.
Selectors are `kind:ID`, `kind:*`, `all`, or `@another-workspace`. Includes form
a union; exclusions take precedence within that workspace. Nested views retain
their own exclusions. Overlap selects a memory once, before top-k ranking.
`task:*` includes future task memberships. Arbitrary context kinds are allowed.
An empty inclusion list selects nothing. An empty home follows the current turn;
a concrete home adds that membership to new memories. Turn capture automatically
records the active task and, for a message of yours from Telegram, the reply channel.
People and groups can be assigned as homes or added explicitly:

```metta
(workspace-tag "memory-id" ("group:lab" "person:alex"))
(workspace-tag "memory-id" ("group:lab") "remove")
(workspace-include "research" "@another-workspace")
(workspace-include "research" "@another-workspace" False)
(setting "workspace" "selector" "hybrid")
(setting "workspace" "cross-links" "inside")
```

`workspace-query` temporarily overrides the workspace. Ordinary `query` follows
the persistent selection; an explicit query mode overrides its ranking preference.
`cross-links=inside` spreads within the selected view, renormalizing each source's
remaining outgoing links; a dangling source retains its mass. `linked` permits
traversal through other contexts, while results still match the selected view.
The attention bank is shared; workspace preferences do not duplicate its funds.
Similarity fallback uses the same selection. Direct reads by ID remain available.
These are retrieval views, not access-control boundaries or physical store merges.

Definitions, selection, preferences and undo history persist in `workspaces.metta`
beside the native attention snapshot (`METTACLAW_WORKSPACES_PATH` overrides it).
Context memberships live beside native memory records and are committed with new
remember intents, before embedding. Existing untagged memories remain in `all`;
there is no inferred backfill. Inspection and previews do not stimulate attention.
The component's declarations generate discovery, help and argument checks.

`METTACLAW_HIERARCHY_SOCKET` defaults to the native mail socket, and
`METTACLAW_HIERARCHY_SPACE` defaults to a separate per-instance memory space.
`METTACLAW_MEMORY_PROJECT` defaults to `runtime`. No new daemon, automatic
model call, command gate, or Python memory implementation is added. The initial
qualification is for CeTTa's PeTTa language lane. SWI-PeTTa reports the native
hierarchy unavailable; its existing memory tools are retained. Historical
SQLite task records are preserved and remain available through the existing
task-history/read commands; this package starts native capture rather than
backfilling them. Metadata snapshots and literal search scan their current
scope; large-corpus indexing is separate work.

Native semantic memory exposes stable IDs, revisions, timestamps, distances and
text through `(query "phrase" [count])`. Count defaults to `maxRecallItems`;
zero asks for all records. `(memory-read "id")`, `(memory-edit "id" "text")`
and `(forget "id" ["reason"])` let an agent refine its own collection.
`memory-history` retains previous documents and intentions. Forgetting removes
the active record and cancels queued replacements; late embedding results cannot
recreate it. An explicit edit can restore that ID.

Remember and edit save a native write intent before asking the embedding daemon.
`MemoryQueued` means retained but not yet indexed. Native HTTP completions and
retry timers participate in the existing idle wait, with no model polling or
settlement commands. `(memory-pending)` inspects status; `(memory-retry)` retries
now. `METTACLAW_MEMORY_RETRY_SECONDS` defaults to 30 and
`METTACLAW_MEMORY_EMBED_TIMEOUT_SECONDS` to 180; both are adjustable. There is no
retry-count limit. `(memory-health)` exercises embedding and actual retrieval.
The configured native collection and original IDs stay in place, independent of
migration report files. SWI-PeTTa keeps the existing embedding adapter and
ID-based read/forget controls; native edit/history/retry storage requires CeTTa.
Chroma rollback mirrors are marked stale after native
changes rather than presented as current copies.

The dispatcher executes emitted commands in order and records a result for each.
A failed read, unknown tool, changed goal, new message, or bookkeeping update does
not discard later commands. `/stop` interrupts unexecuted work. The model chooses
which decisions require another observation; the host does not guess dependencies.
Interrupted actions retain an explicit unknown outcome and are not automatically
replayed. They do not prevent fresh work.

`(context-policy)` shows the task context target. `(context-policy 65536)` changes
it and persists the choice. The default is 32,768 estimated tokens, within the
selected model's remaining capacity. Estimates are calibrated against provider
usage separately for each model. Older call/result pairs remain on disk with
retrieval pointers. Compaction does not mark work complete. Notes are optional
working aids; there is no pending-command or resolution chore.

`(topic-select "research")` and `(topic-note "...")` retain named notes. Historical
background model results remain readable with `model-jobs` and `model-result`;
the unused background execution and adoption machinery has been removed.

The agent chooses its goals. A task it takes on beyond the conversation is a goal,
written with `(goal-write ...)`, and `(goal-focus "name")` chooses the one being
worked on. `(goal-edit "name" "note" "blocked-by")` changes the note, or what the goal
waits for, and leaves the rest; `until-2027-01-15` ends by itself on that day. Notes are
shown whole, and again only when one changed. At each wake the goal kernel decays every goal's short-term importance
and raises the goals worked on since the last one inside the goal budget, so
current work stays above what is idle. Failed attempts count: attention follows
effort, not success. A rest can name the goals its work was for. When it names
none, the raise goes to the focus, whatever the work served, so the agent
changes the focus when it switches work. Decay alone cannot do
that: whatever is worked on, attention evolves the same way, and no work lifts a
goal over one that is ignored ([MeTTapedia](https://github.com/godelclaw/MeTTapedia),
`CognitiveArchitecture/GoalAttention.lean`). Goals are also nodes of the memory
attention graph: each links to the memories nearest its name and note, and the goals
a stretch of work was for link to the memories it used, so that link strengthens with
use. Each wake spreads the memories used since the last one, with the goals worked on,
over memories and goals with restart, and every other goal gains the attention that
reaches it. A goal that no used memory reaches gains nothing and fades, while one the
work keeps reaching keeps a floor. The goals worked on pay their memories one exposure
between them, which keeps them warm in recall. Recall itself never passes through a goal
(`CognitiveArchitecture/GoalAttentionSpreading.lean`, `GoalAttentionPass.lean`).

When an agent has goals in area `Root`, it can report how the current
batch relates to each. In `(goal-intent "care~.8 learning~.9")`, the two
scores are independent. Use the actual root names and numbers from 0 to 1.
An omitted root has no observation. An explicit zero is an observation.
The goal view labels a one-batch declaration as the last report. It also
shows how many consecutive wakes each unreported root has gone unrated.

For work that keeps the same purpose, set a focus and use
`(goal-intent "@ care~.8 learning~.9")`. This form applies to worked
batches while that focus holds, even across a restart. Changing, clearing
or dropping the focus ends the binding. Returning to it does not restore
the previous declaration.

The allocation form `(goal-intent "care 3, learning 1")` still assigns
75% and 25% and persists until replaced. A new declaration replaces the
previous one. `(goal-intent "")` clears the declaration. An allocation
persists across focus changes.

A declaration says what the work is meant to serve. It applies to a batch
that dispatches a command beyond `rest`, `nop`, `goals`, `goal-focus` or
`goal-intent`.

What came of the work is said at its end. In
`(rest 600 "read the replies" "learning: partly")` the third argument names
the goals the work since the last rest was for, and whether it helped them:
yes, partly, no or not yet. For each root the goal view shows the share of
recent work that helped it. A report that gives a result for a root counts 1,
one half or 0 for the roots it names and 0 for the others, and earlier ones
fade by 2% each time. "Not yet" counts nothing for its root. A rest without a
report changes no share, nor does one that names no root or follows no new
work, and before its first result a root has no share. The shares tell the
agent what came of its work; they choose nothing for it
(`CognitiveArchitecture/OutcomeStrength.lean`).

[When should an agent try again?](experiments/recurring/README.md)
follows a compiler failure across restarts and compares one model
call with five workers. These are isolated experiments.

`(goal-drop "name" "reason")` retires a
goal separately from achievement (reason `solved`, which needs a verified date) and
keeps it in the compost log across restart. A delivered answer
settles an unambiguously corresponding arrival automatically and resumes its waiting parent;
this is conversation workflow, not proof that the underlying task was achieved.
Replies do not settle unrelated arrivals combined in the same request.

`(rest 60 (shell "printf ready"))` schedules the command without a model call.
The quoted form `(rest 60 (quote (shell "printf ready")))` remains accepted.
`(rest 60 "review the result")` retains a note for the next waking. A third
argument reports what came of the work, as above. Rest banks
remaining burst energy. A bare `(rest)` ends on the next activity that can wake
the agent or at the next life heartbeat, whichever comes first: every 30 minutes
unless `METTACLAW_HEARTBEAT_INTERVAL_SECONDS` sets another interval, and never
when it is 0. A timed rest keeps its deadline across earlier heartbeats. Timers
survive restart. A due command withheld by your `/stop` stays pending and
runs once after start; an action interrupted while running is reported as
unknown and is not replayed.

## Get started

For CeTTa, install GCC, Make, `pkg-config`, GMP, libcurl, PCRE2, SQLite and
libyaml before the first build. Python 3.11+ runs the build tools; the
agent core does not embed Python. Prolog is optional. On Ubuntu 24.04 or newer:

```sh
sudo apt install build-essential git pkg-config python3 libgmp-dev \
  libcurl4-openssl-dev libpcre2-dev libsqlite3-dev libyaml-dev
```

`./scripts/build_cetta.sh` fetches the
exact [CETTA_REF](CETTA_REF), builds the Python-disabled engine and native services,
and installs their libraries/tools together under `.runtime/cetta`. Signing in
with a ChatGPT subscription needs `--profile native-agent` instead, with cJOSE
0.8.1 or newer, Jansson and OpenSSL. The builder also
writes a revision and artifact manifest. `--source PATH` uses an existing
checkout at that revision; `--prefix PATH` selects another destination.
`--ref COMMIT` is an explicit choice to build a different revision.

The optional [PeTTa engine](https://github.com/trueagi-io/PeTTa) needs its own
checkout and Python bridge. [Mode details](modes/README.md) describe scope and
upstream pins.

### 1. Clone and initialize

```sh
git clone https://github.com/godelclaw/godelclaw.git
cd godelclaw
./scripts/build_cetta.sh
./initialize.sh
```

The cognitive core and execution gateway run on the native engine. The
established console frontend and some companion services still use Python.
See the runtime roles in [the release selection](config/runtime-files.json)
and [the migration inventory](config/native-migration.json).

Initialization creates local configuration and seeds the runtime files. It does
not start an agent or register a Telegram bot.

### Compare two releases with shadow evaluation

Use release directories produced by `scripts/build_runtime_release.py` and
manifest-pinned CeTTa bundles. The baseline engine may be Python-enabled so a
native port can be compared directly against the Python-host release it
replaced (for example `26fdb55a` / `a342f0c2` on `f6339988`); the candidate
engine must stay Python-disabled. The command runs before instance
configuration is loaded. It needs Linux user namespaces, Bubblewrap, jq and GNU
time.

```sh
./run.sh --shadow-eval \
  --baseline /path/to/baseline-release \
  --baseline-engine /path/to/baseline-cetta-bundle \
  --candidate /path/to/candidate-release \
  --candidate-engine /path/to/candidate-cetta-bundle \
  --suite scripts/shadow_replay.metta --pairs 3 --output ./shadow-run
```

The default replay (`scripts/shadow_hierarchy.metta`) exercises each release's
hierarchy implementation: equal bodies with distinct identities, append,
reorder, retirement, and versioned readback after a real store restart.
`scripts/shadow_replay.metta` ports the full historical-failure and
receipt-confusion replay natively: it runs recorded model responses through
each release's real `cetta_bootstrap.metta`, parser, and `addition-effect-broker`
/ `run-command-batch-once` path with only the effect provider replaced by a
disposable `tmux -L` world (`src/shadow_effect_cetta.metta` on the Python-free
candidate, `src/effect_backend.py` on a Python-host baseline), and captures
prepared wire requests (tokens and cache layout) across protocols.

Each trial uses a fresh writable `/work` directory, a private network
namespace, and hash-checked application and engine files mounted read-only (a
Python-enabled baseline mounts its manifest `python_prefix` read-only at
`/python`; the Python-free candidate never sees `/python` or Python env vars).
Timing order alternates between pairs.

A custom `--suite DRIVER.metta` runs from `/app` against the selected release,
with its engine under `/sdk`. An optional `--input FILE` gives each driver the
same read-only bytes at `SHADOW_INPUT`. A driver that needs generated
configuration can copy `/app` into `/work` for initialization. Write a JSON
report to `SHADOW_REPORT` with `schema: 1`, `complete: true`, a boolean
`checks_passed`, and a nonempty `observations` array of strings, plus optional
structured `outputs`, `effects`, `wire_requests`, and `metrics` sections.

The output includes both release and engine identities (including
`python_enabled`), input hashes, individual observations, timings, peak process
RSS, per-pair `differences` (`observations`, `outputs`, `effects`,
`wire_requests`, `timing`), and top-level `summary` in `report.json`. Exit
status 0 requires matching observations and structured sections with passing
checks on both sides. Status 1 records a difference or failed check and status
2 records an incomplete run.

### 2. Configure your instance

| File | What to configure |
|---|---|
| `config/local.toml` | Evaluator paths, Python environment, provider endpoint/model, channel and storage locations. Seeded from [the defaults](config/default.toml). |
| `config/secrets.env` | Provider credentials, bot token, the owners' IDs and allowed chats. See [the field examples](config/secrets.env.example). |
| `memory/soul.md` | Identity and values. Initialization seeds the [default soul](identity/default-soul.md). |
| `memory/agents.md` | Working conventions. The [starter file](identity/default-agents.md) invites the agent to learn each person's preferred level of detail. |
| `memory/memory.md` | Optional observations worth carrying between conversations. |
| `memory/people.md` | Optional notes about people and their preferences. Include the source and circumstances when they matter. |
| `memory/metadata.md` | Optional replacement for the [output formats](identity/default-metadata.md). |
| `.env` | Generated settings. Edit `config/local.toml` to change them. |

The default `[identity]` settings give the agent read-only access to the
soul and metadata. The agent can evolve its working conventions and any
enabled notes. Each file accepts `invited`, `allowed` or `read-only`.
The file tools enforce these settings. The instance records changes it
observes at turn boundaries in `identity/changes.jsonl`, keeping the previous
text locally.

To enable either reference file, give its path under `[paths]` in
`config/local.toml`. Leave a path empty to disable it.

```toml
[paths]
memory_notes_path = "$ROOT/memory/memory.md"
people_path = "$ROOT/memory/people.md"
```

In structured Gödelclaw turns the model receives the current observations
in a separate assistant message after the cached history. These notes are
instance-wide. Include only material suitable for every conversation and
provider used by that instance. Empty or absent notes contribute nothing.
`identity.note_bytes` sets an optional limit per file after comment removal.
Zero includes the whole file. An oversized note yields a size notice and
the file stays intact. The notes have separate source labels and use the
`identity.memory_notes` and `identity.people` settings.

An agent can keep a question open across turns. To opt in, create
`memory/inquiry/cues.json` in the private instance before starting it.
Use neutral IDs. Keep the question and its evidence in separate notes.

```json
[{"id":"Q17","state":"open","when":[["blue lantern","west gate"],["east arch"]],"unless":[["rehearsal"]]}]
```

In this example a single message must contain both “blue lantern” and
“west gate”, or “east arch”. “Rehearsal” excludes that message. Matching
ignores case and separates words at punctuation. `(inquiry-match)` checks
the index. `(inquiry-match "East arch")` previews IDs and group numbers.
Invalid rows and duplicate IDs disable matching until corrected.

Only the default local console and direct messages from one person on
Telegram can trigger cues. To choose the sender independently of outgoing
replies, put that person's numeric ID on one line in `telegram-sender`
beside `cues.json`. This grants no new access. An absent file uses the
primary chat if configured. An empty or invalid file disables Telegram cues.
Groups, Telegram forwards, mixed batches, peer mail and timers are
excluded. The turn receives each
matching ID once in `possible_inquiries` alongside the reference notes.
The matcher never opens the underlying notes or infers an outcome.
Changing a state to `muted` or `resolved` takes effect on the next turn.

Use `<!-- reason -->` beside a line or on its own in any of the five files.
The prompt reader omits complete non-nested HTML comments. An unmatched
opener remains literal. Comments stay in the source and its change history.
In `agents.md`, `## @model exact-name` starts guidance for that exact model
selection. The next level-two heading ends the section. An ordinary
level-two heading resumes shared guidance.

Coding sessions use `identity/coding-instructions.md` and coding guidance.
New Iter and Omega prompts receive the comment-filtered personal soul when
the selected mode uses one. Existing mode prompts stay in their own state.

`agent.reasoning_effort` sets how hard the model thinks: `default` (the
provider's own default) or `low`, `medium`, `high`, `xhigh` or `max`. It is a
ceiling: Claude, Kimi and Synthetic models are each sent the strongest level
they accept up to it (current Claude models take all five and Claude Haiku 4.5
none, Kimi K3 takes `low`, `high` and `max`, Synthetic routes stop at `high`),
so switching among them never sends a refused level. OpenAI and ChatGPT
models, whose levels vary by model, are sent the level as configured. Each
call's usage line (`llm-usage.jsonl` in the state directory) records the
effort sent and the thinking tokens the provider reports, and the agent reads
its own recent calls with `(llm-usage)`.

Use the configuration command to inspect, validate or change a nonsecret
setting while preserving the other settings:

```bash
scripts/config_ctl check
scripts/config_ctl get agent.llm_timeout_seconds
scripts/config_ctl --dry-run set agent.llm_timeout_seconds 300
scripts/config_ctl set agent.llm_timeout_seconds 300
```

The command returns JSON, serializes concurrent edits, validates before writing,
and replaces each file atomically. It writes the authoritative TOML first and
then generates `.env`; startup regenerates `.env` even when initialization is
skipped. Existing processes adopt settings at their next normal restart. Keys
absent from the default configuration and credential fields are rejected;
credentials stay in `config/secrets.env`. Direct TOML edits can be validated
with `check` and applied to the generated file with `render`.

For CeTTa, `paths.cetta_root` defaults to the generated `.runtime/cetta` bundle.
Create a matching `.venv` or set `paths.petta_py_env` to your Python environment,
and start with
`METTACLAW_ENGINE=cetta`. A standard venv works: create it with the Python
version recorded in the bundle's manifest, install dependencies there, and
set `paths.petta_py_env` to that venv. The launcher supplies its dependencies
alongside the base standard library for embedded Python.
For the optional PeTTa engine, also set `paths.petta_root`. The default provider adapter uses an OpenAI-compatible
endpoint via `agent.synthetic_base_url`, `agent.synthetic_model` and
`SYNTHETIC_API_KEY`. The Anthropic adapter uses `ANTHROPIC_API_KEY`; its selectable
model list can be supplied through `ANTHROPIC_MODELS`.

Telegram requires your own bot token and explicitly allowed people and chats.
For its default private destination, configure
`METTACLAW_TELEGRAM_PRIMARY_CHAT_ID`. Who else may reach the agent, and how
each message may wake it, is the access policy's: the owners, allowed
chats, wake peers and `telegram.allow_private` give its defaults, and an
optional facts file, `METTACLAW_ACCESS_POLICY_PATH`, states the rest
(see `config/access.metta.example`). The framework also has IRC and Mattermost
adapters; the supplied Iter/Omega integration currently requires the independent
durable Telegram services described below.

Configuration, credentials, conversations and runtime state are ignored by Git.
Keep each instance's files separate. Public prompts and examples belong in the
source tree only when they are intended for reuse.

Ordinary initialization preserves existing private files. Explicit
`initialize.sh --force` restores the soul and working template after
saving edited copies beside them.

### 3. Install dependencies and check imports

After editing the configuration, regenerate it and use the configured Python
interpreter:

```sh
./initialize.sh
set -a
. ./.env
set +a
"$PETTA_PY_ENV/bin/python3" -m pip install -r requirements.txt
METTACLAW_ENGINE=cetta ./run.sh smoketest.metta
```

The smoke check imports the library and exits without starting the cognitive
loop. Embedding-backed memory needs additional configuration; see
[Memory](#memory).

### 4. Run the framework or set up supervised modes

For the default framework loop, launch from your configured checkout:

```sh
METTACLAW_ENGINE=cetta ./run.sh
```

For Iter/Omega, set up the durable channel and independent command responder
first, then supervise cognition so mode changes can restart it. Follow the
[service setup guide](systemd/README.md). These channel/control services use
CeTTa even when the selected cognitive evaluator is PeTTa.

For automatic startup after reboot, install and enable the cognition, socket,
transport and command-responder units, then enable user lingering if they must
start before interactive login. The [boot and recovery checks](systemd/README.md#start-at-boot-and-check-recovery)
also distinguish a running process from successful provider and input handling.

Use one checkout/configuration and one set of state directories and sockets per
instance. Names such as `research` and `assistant` are examples you choose, not
identities built into the cognitive modes. Some older named service files and
the peer-control helper are deployment-specific; the service guide distinguishes
them from the reusable templates.

## Services and execution

```mermaid
flowchart LR
  chat[Telegram] <--> transport[Durable channel service]
  transport <--> control[Command responder]
  transport <--> loop[Cognitive loop]
  loop <--> provider[Provider adapter]
  loop --> tools[Mode tools]
  loop -. optional .-> gateway[Execution gateway]
  gateway --> workers[Tool workers]
```

The durable channel owns Telegram polling, delivery and recovery. The independent
command responder handles your settings without an LLM call, so changing a
mode or inspecting health does not wait for a cognitive turn. Message adapters
retain sender, chat, thread, reply and forwarding metadata. Group destinations
are explicit; reading a group message does not change the default send target.

For direct bot conversations, enable BotFather's bot-to-bot mode on both bots
and declare the other bot's numeric ID with the native service's `--peer ID`.
That one declaration permits the private chat and wakes the client when the
peer writes, without giving the peer your commands. The startup adapter maps
`METTACLAW_TELEGRAM_WAKE_IDS` to these declarations. Native clients use the
service's routing and delivery receipts rather than a second destination
allowlist.

CeTTa's [durable MeTTa/rho service host](https://github.com/godelclaw/CeTTa/blob/9a5355309c57d94e99e5a279e088b69cbe4486d8/docs/durable/README.md)
records inputs, proposed effects and delivery receipts at its commit boundary.
The channel clients use its CWP socket protocol. Accepting a send request is
distinct from confirming delivery; uncertain effects remain available for
reconciliation.

The optional [execution gateway](src/execution_gateway/README.md) runs tool
workers in a separate process with a SQLite queue and receipts. The current
integration exposes a small set of read tools. Provider calls and other tools
retain their own adapters; the gateway is not a universal execution path.
Its prototype transport is JSON over Unix sockets, with no native rho bridge
qualified yet. Each instance uses its own gateway configuration and queue.

Every provider call is native, in [`native_llm.metta`](src/native_llm.metta),
on an HTTP-enabled CeTTa build: CeTTa submits one asynchronous request, and
CeTTa's shared `llm`, `llm:command`, `llm:compat` and `llm:io` libraries
construct requests and decode Chat Completions, Anthropic Messages or OpenAI
Responses. This requires the versioned `llm:v1:` API and owner-selected
`io:wait`, progress observations and independent HTTP timeout settings in the
chosen CeTTa build. Supervised Iter and Omega use the same call.
Their standalone terminal launches use native adapters with each mode's
own provider settings.
Python still supplies provider configuration and credential scope. The native
call path owns policy admission, call leases, cooldowns and usage writes in
MeTTa, as transactions of the agent's native ledger store; this is not yet a
Python-free deployment.

The native library preserves ordered items and parts, call IDs, optional usage,
raw completion reasons and native reasoning attachments. Imported modes still
receive their existing chat projection or command text; those formats separate
text, reasoning and tools and lose some ordering and metadata. The structured
host result also exposes the complete `llm_result`, but mode histories have not
been converted to lossless native replay. Anthropic effort is sent through
`output_config`; its signed reasoning blocks are kept for the next tool turn.
Anthropic system blocks use ephemeral caching; OpenAI Responses uses a stable
prompt cache key. A truncated command-text reply is recorded as a failed turn
and is not executed. A truncated or unfinished tool batch is rejected before
the imported loop can dispatch it. Iter retains its upstream structured-call
protocol. Command wire layouts and compatible-provider reasoning options remain
explicit compatibility policies rather than defaults of the generic codec.

Each native plan has one local submission authority and a session epoch.
Waiting consumes only its own HTTP handle; unrelated completions remain queued.
Terminal observations cannot trigger another request. Cancellation and timeout
still do not prove that the remote provider did no work. The library does not
retry requests or execute tools. Chat Completions streaming is assembled into a
complete, validated result before publication; partial text and tools do not
authorize actions. A soft wait retains the original call, while connection,
initial silence, subsequent silence and an absolute transport backstop have
separate limits. Read-only topic workers and the independent controls can
continue while the foreground waits. See the
[model request lifetime guide](docs/model-waits/README.md) for configuration,
bounded late evidence, recovery and offline checks.

Internal completion notices also carry occurrence IDs. New events with equal
text remain distinct; replaying a checkpointed receipt does not wake cognition
again. These IDs are settled locally rather than sent to Telegram.

The experimental native activity worker
([`activity_worker_main.metta`](src/activity_worker_main.metta), over
[`activity_worker_cetta.metta`](src/activity_worker_cetta.metta)) can serve
CeTTa's independent durable activity host. Each captured model request runs
the native client in its own process. Tools come from a fixed
host registry; model text never dispatches a tool. An interactive lane retains
configured process capacity and managed request/token headroom while background
activities wait. Legacy unscoped model calls remain single-flight and cannot
overlap these scoped calls on the same admission ledger.

The worker records a start before launching a process and a result before
publishing it under its original CWP1 identity. After a crash, a saved result is
recovered; a start without a result becomes unknown and is never resubmitted.
Transport failures after submission likewise retain uncertainty and deny an
identical managed request. Cancellation revokes the continuation's authority;
it does not claim that a remote provider stopped. Every child runs under the
controller's lifetime, so its whole process tree ends with the controller.
Registered tools must remain in their owned process tree; arbitrary daemonizing
tool trees are not qualified.

Private worker payloads retire after the native `STORED` receipt, including
cleanup interrupted by a crash. Retained worker results are configurable,
and pending work is never pruned. The adapter checks its engine, code, tool
and configuration fingerprint at each launch. Run it from an immutable release;
this check is not an atomic hot-code loader.

The offline integration replay uses the actual C coordinator, isolated native
LLM processes and a delayed local Chat Completions server. It submits a delayed
tool and model together, then new input, a short model request and periodic work.
It also kills the coordinator and workers and checks late and lost replies:

```sh
CETTA_ACTIVITY_SERVICE=/path/to/activity-service NATIVE_TEST_CORE=/path/to/bundle \
  TEST_REPOSITORY=$PWD METTACLAW_INPUT_LEDGER_SOCKET=/path/to/scratch/l.sock \
  /path/to/bundle/cetta --lang petta --import-mode ancestor-walk --quiet tests/unit/activity_runtime.metta
```

Without `CETTA_ACTIVITY_SERVICE` each of its claims reports itself skipped.
`scripts/test_units_cetta.metta` passes its own `CETTA_ACTIVITY_SERVICE` and
`CETTA_ACTIVITY_REPLAY_SECONDS` to this unit, so the unit suite runs the
replay whenever a coordinator is named.

No paid calls occur. The native service, continuation
policy and build instructions are in CeTTa's
[durable activity host](https://github.com/godelclaw/CeTTa/tree/feature/durable-responsive-activities-20261012/docs/durable).
The live foreground loop has not been migrated to this adapter. Immutable full
context snapshots, action receipts and durable Telegram replies still need
integration before replacing that loop.

Native requests carry `(http:credential "ALIAS")`, never a bearer token atom.
The host authorizes the alias through `CETTA_IO_AUTH_<ALIAS>_URL_PREFIX`,
`_HEADER`, `_ENV` and `_PREFIX`. The native worker resolves the environment-owned
key for that scope, refuses credential redirects and duplicate credential
headers, and blocks a response containing the key. The client configures these
aliases from the chosen provider; custom aliases require host configuration.
The native soft wait defaults to 120 seconds, with a 1,800-second hard backstop.
A response may be up to 64 MiB, streamed or buffered. Configure this through
`config/local.toml`; `METTACLAW_LLM_RESPONSE_BYTES` sets any bound from 1 KiB to
the engine's largest string.
The transport byte cap is not a guarantee that the JSON codec accepts every
body below it. Parser work and depth limits can reject a smaller body; these
remain an explicit qualification limit for large contexts and replies.

### Replies and watches in the default loop

```metta
(send "Here is the result.")
(send "mail:reviewer" "Please check the result.")
(watch "changes" "python3 -u changes.py")
(watch "changes" "python3 -u changes.py" "reply")
```

A plain `send` answers the person. A terminal session replies to its own
console. A private Telegram request keeps its own address. Autonomous messages
use the configured primary chat when available. Address other destinations explicitly with
`terminal`, `telegram:CHAT_ID`, `mail:NAME`, `mail:ACCOUNT/AGENT`, or the
configured `irc` or `mattermost` channel. The older `mail-send` and
`send-telegram-chat` commands still work. Acceptance into an inbox or
outgoing queue does not establish that somebody read the message.

A watch runs a foreground command in the project. Flush each report as
one newline-terminated UTF-8 line on standard output. Put diagnostics on
standard error. By default the agent sees new lines together as an observation.
For direct reporting, supply a destination as for `send`. The special
destination `reply` binds the person's address when the watch starts.
The loop forwards each line there when it next checks jobs, without a model call. Only select direct reporting
for output intended for that recipient.

Reusing a name replaces the watch. The agent resumes registered watches
on restart, so the program should retain any source position it needs.
An observed exit ends the watch and reports its status. Use `jobs` to
find the job ID, `job-output` to inspect output and the latest receipt,
and `job-stop` to withdraw it. Both accept the watch name or job ID.
An ordinary `background` job runs once.

### Provider calls and tools

The native Responses decoder accepts JSON replies and collected SSE bodies. It
keeps the terminal Response object, including ordered output, opaque reasoning,
tool-call identities and usage. Stream deltas remain provisional; a truncated
or failed stream returns a failure. So does an incomplete one, except in a turn
of an OpenAI model: there the calls it had finished run. In such a turn the
commands are function tools, and every answer goes back word for word, with its
encrypted reasoning. Other API-key requests retain their request format.

`src/chatgpt_plan_cetta.metta` is an explicit, pure request profile for the
[ChatGPT-plan Responses route](https://developers.openai.com/siwc/token-sharing-open-source/preview-limitations).
It uses array input, `stream: true` and `store: false`, and omits the ordinary
encoder's `max_output_tokens`. A turn's functions go as an `additional_tools`
item at the start of `input`; coding sessions still send theirs in `tools`.
Other documented incompatible options return a named error. Eligible ChatGPT
subscriptions use the public Responses endpoint through native browser OAuth,
independently of API-key billing. This profile currently supports the
**godelclaw command loop**; the separate Iter/Omega structured-tool profiles
retain their existing providers.

Build CeTTa with `ENABLE_HTTP=1 ENABLE_SIWC=1` and cJOSE 0.8.1 or newer; see
CeTTa's `docs/siwc/README.md` for dependencies and the standalone MeTTa sign-in
command. The pinned-engine builder exposes this as
`./scripts/build_cetta.sh --chatgpt`. From a running native command loop:

```metta
(chatgpt-login)                         ; owned pending handle
(chatgpt-login-status id)               ; browser link, then validated result
(chatgpt-accounts)                      ; registration metadata, never tokens
(chatgpt-policy "account" "r_...")     ; explicitly choose a registration
(chatgpt-models)                        ; account-visible slugs in server order
(llm-set-model "chatgpt:returned-slug")  ; use one of those slugs next turn
```

Choose a returned slug with the existing model setting as `chatgpt:slug`.
For example, `/model chatgpt:gpt-6.3-astra` selects Astra when available.
Successful `(chatgpt-models)` discovery also updates the local menu and
`(llm-models)` for that registration. Until discovery, the menu
offers an offline list. Switching registrations ignores the earlier catalog.
Opening the menu never waits for a ChatGPT request or switches the model.
The command and settings catalogues discover this component when native LLM
support loads. `(settings "chatgpt")` exposes persistent account, sign-in,
model-list deadline and response-size controls; zero deadline means unlimited.
Per-inference deadlines retain the normal native LLM wait settings.

The callback listens on loopback before the browser link is exposed. The
process owning the sign-in handle must stay alive until consent completes;
the standalone MeTTa example does this. On a remote machine, forward its
loopback port to the browser host before opening the link. A returning login
uses `(chatgpt-login "r_...")`; `(chatgpt-logout "r_...")` revokes and clears
the session while retaining its registration identity.

Native C owns token exchange, signed identity checks, protected atomic storage
and serialized rotating refresh. MeTTa and the existing Python host receive only
account metadata and an `SIWC:registration` alias. OAuth never reads another
application's credentials. HTTP credential scope and reflection checks also
apply to these aliases. An ambiguous refresh is reported without replaying the
old refresh token; reauthorization recovers that registration. A quota failure
after stream deltas remains a failed call. There is no automatic account,
model or provider fallback. Synthetic-provider tests cover the complete flow;
real-account qualification requires browser consent and an actual inference.

Provider accounting records usage and results without request, token, or failure
quotas. Actual transport failures and provider rate limits can delay retry.
`Retry-After` takes precedence over fallback pacing. Parse errors and tool errors
return immediately. A length-limited response retains complete commands.

Reasoning uses the provider default unless the agent or instance selects an
explicit effort. The stable prompt prefix requests caching on providers that
support it; measured usage reports actual cache hits, not an assumed guarantee.

Shell uses MeTTa over CeTTa's native process library. The agent waits for a
command 120 seconds, with `(shell "command" 600)` ten minutes, with zero to its
end. A command that takes longer is not killed: it goes on as a background job,
the agent gets what it has printed so far, and is woken when it ends. Standard
output and error share one file, complete. Background descendants do not delay
a finished shell's return. Native progress updates keep long calls visible to
the service watchdog without Python process polling.
`read-lines` preserves complete lines and defaults to 2,000 lines.
CeTTa dispatches each command in MeTTa, in emitted order, retaining one result
per command and continuing after ordinary tool errors. Retrying the same turn
returns its cached results without repeating effects. The separate SWI-PeTTa
backend keeps its existing dispatcher. CeTTa clocks, strings and timer-based
pauses use native libraries, including the mailbox's disconnected-store pause.
`read-file` uses CeTTa's native file library on CeTTa and a Python I/O adapter
on SWI-PeTTa. Both use the same MeTTa presentation, preserve complete file
contents (including long lines and NULs), replace malformed UTF-8, and distinguish
empty files from failed reads. The optional byte limit defaults to 2000000;
zero means unlimited, and exceeding the limit returns a reason instead of
truncated text. `read-lines`, `ls-tree`, `grep-files`, `write-file`, `append-file` and
`edit-file` also select native CeTTa I/O or the SWI-PeTTa Python backend through
that shared MeTTa interface. Line windows stream universal newlines and preserve
complete lines; directory listing and search expose pagination. Native search
uses PCRE2 with Unicode properties, supports lookarounds and named groups, skips
binary files, and reports read errors. PCRE2 is a separate regex dialect from
Python `re`; exotic pattern extensions can differ. Invalid patterns are searched
literally in both backends. Writes replace files atomically, retain permissions,
and return content hashes and collision-free backup paths. Exact edits require
one occurrence, and append retains the existing bytes. Energy settings reuse
atomic state replacement, preserving unknown JSON fields and existing file
permissions; concurrent saves are last-writer-wins. `tmux-windows`, `tmux-peek`
and `tmux-send` use MeTTa over CeTTa's native process and timer libraries, with
the Python adapter retained for SWI-PeTTa. Paste and Enter remain separate
events, and process arguments are passed literally without a shell. `tmux-peek` includes
scrollback.

Background jobs on CeTTa use native asynchronous process handles, persistent
output files and a shared completion wait. `(background "command" [seconds])`
has no deadline unless selected. `(job-output "id" [bytes])` reads progress,
and `(job-stop "id" [signal])` signals the owned process. Interrupted jobs
retain their output and report an unknown exit; they are not automatically
restarted. Existing numeric job identities remain readable.

Telegram arrivals, native mail, job completions, timers and actual control-file
changes wake the same native wait. Waiting does not consume another caller's
result. Scheduled commands run when their timer expires without a model call.
CeTTa Iter transformations run in fresh CeTTa workers, and syntax checks parse
source without executing its bang forms. SWI-PeTTa retains its separate worker.

Pins, context targets, topics, task-history selection, paging and compaction
are MeTTa on CeTTa. Existing files and SQLite rows stay in place, preserving
call IDs, request ancestry, corrections and original outputs. Native CeTTa
reads SQLite through its C library; this changes policy/backend ownership,
not the database format. Embedded Python and CeTTa must use the same shared
SQLite library (`SQLITE_PROVIDER=system`) while grandfathered journal writers
remain. Those writers and runtime-observation adapters are still Python.

The live pins context view reads and formats its body in native MeTTa on
CeTTa. Python remains the SWI backend and the fallback for unavailable native
views. Both routes use one Python change-marker owner at the context boundary,
so switching backends preserves the same changed/unchanged sequence. The
native port preserves the existing view policy and is qualified against the
Python reader; it is not a speed optimization.

Pins have no automatic count or text limit. `context-policy` adjusts the task
context target. Native `(task-read "id" offset [page-bytes])` defaults to 8192
bytes and `(task-history "request" offset [count])` defaults to 20 entries;
count zero retrieves all entries. These are presentation windows, not storage
limits. Compacted evidence has explicit recovery links and is never deleted.

In full context mode, the working conversation spans task frames. Incoming
requests and tool results retain their original order and identities when
focus changes; task ancestry still controls task-specific retrieval. Complete
transcript chunks remain stable for provider caching. The current request-status
index is emitted once as `TASK_REQUESTS` blocks before volatile turn sources;
`TASK_CONTEXT` keeps focus, notes, window state and a source/count reference.
Every selected entry remains present, including processed inputs whose work
has not been explicitly settled. Completed index groups and transcript chunks
retain separate Responses input items as the conversation grows. Cache reuse
still depends on the provider's eligible boundaries and available entries.
At the model-window
threshold, a tool-free model call folds older records into a handoff. The
summary and its source frontier are published together in one SQLite
transaction. Preparation makes at most one summary call. A failed handoff
leaves the frontier unchanged and shows an explicit **unfolded history** range
alongside the recent records that fit. Retrieve omitted evidence before relying
on it; a status reply from this incomplete view cannot automatically close the
current request. True metadata/newest-record overflow still withholds the turn.
Original records remain available through `task-history`, `task-read` and
`request-read`. Deterministic rejection of an unchanged batch waits for a change;
received transient provider failures retain backoff, jitter and Retry-After.

On first start, an existing installation with no continuity checkpoint begins
with recent records and an explicit **not summarized** archive gap, without a
provider call. Previously published handoffs remain intact. An ordinary summary
failure never invokes this migration or advances its frontier. Working metadata
keeps unresolved requests (including messages whose delivery is processed but
whose work is not addressed) and the focus, with short excerpts. Closed input
bodies remain in the archive. Compaction and coding call receipts have durable
purpose labels; they count toward accounting without becoming unfinished user
turns. The native view is built once and ordering lookups use indexed keys.

`work` starts an independent coding session with an append-only transcript,
plan and steering inbox. `work-status`, `work-steer`, `work-stop` and
`work-resume` connect it to the agent loop. Sessions run until a complete
model reply calls no tools, with no step cap. New guidance received during
that final reply continues the same session. A resumed session retains its
evidence and reports interrupted tool effects as uncertain instead of
replaying them. Coding calls share the account's provider ledger while
keeping their own call identities and health state. Structured sessions use
the selected API provider or the native ChatGPT subscription route.

Before its first model call, a coding session loads repository instructions
natively. It finds the nearest ancestor containing a root marker (`.git` by
default), then visits directories from that root to the workspace. Each directory
selects its first regular file from `AGENTS.override.md`, `AGENTS.md`, then the
configured fallback filenames. An empty project override still takes precedence.
Without a root marker, only the workspace is searched. More local instructions
take precedence for files in their scope; the task follows the loaded guidance.

Optional agent-wide instructions come first, from `paths.coding_guidance_dir`
(default `$ROOT/identity`, empty to disable). This layer selects the first
nonempty `AGENTS.override.md` or `AGENTS.md`. Repository discovery can be configured
with `coding.project_root_markers` and `coding.project_doc_fallback_filenames`;
an empty marker list disables ancestor discovery. The loader does not import
another coding client's personal configuration.

The session saves the complete decoded text, source paths and text hashes in
`guidance.json` before publishing the initial transcript. Invalid UTF-8 is
decoded with replacement characters, as in the reference. Resume uses this
snapshot, and compaction retains its instruction message verbatim. Unreadable
instructions or a conflicting snapshot produce an explicit failure before a
model call. Legacy transcripts acquire guidance once, after their existing
history. New sessions read current files. Discovery covers the initial
workspace chain; instructions below that directory still need to be read when
working in those subdirectories.

The discovery reference is [Codex at `6aaac69480`](https://github.com/openai/codex/blob/6aaac69480/codex-rs/core/src/agents_md.rs).
Tests exercise its scope, override and fallback rules through the native session
and scripted providers. Complete text and visible read failures deliberately
replace that reference's optional byte clipping and skipped read errors.

A finished session commits its pending report before attempting notification.
Immutable messages and matching mailbox acceptance receipts live in the session's
`report-outbox`; acceptance means handed to the mailbox, not read by the recipient.
Retries preserve the message identity and do not rewrite a resumed worker's state.
Historical sessions without a delivery record are not mailed again.

The optional `deploy/systemd/godelclaw-work-delivery@.timer` runs
`work_delivery_main.metta` independently of model turns. Install its matching
service template in the user service directory and provide
`~/.config/godelclaw/runtime.env` plus `work-delivery-NAME.env`. The latter names
`METTACLAW_WORK_ROOT` (the installed instance), `METTACLAW_INSTANCE` (the same scope
prefix as its worker), and the matching Python embedding environment. It may also
set `METTACLAW_WORK_MAIL`, `METTACLAW_MAIL_NAME` and `METTACLAW_MAIL_SPACE`.
Enable it with `systemctl --user enable --now godelclaw-work-delivery@NAME.timer`.
Its scan observes worker scopes and retries report mail; it makes no model calls
and never reruns coding tools.

Deterministic request errors such as HTTP 400 retain the input and a structured
reason in the cognitive receipt. They wait for a new message, another model,
configuration or release identity. Clock ticks do not resend that rejected
request. `/activity` shows the blockage and the independent control plane queues
one notice to you. Authentication and transient provider failures retain their
own recovery and backoff.
For a recognized context-size rejection, the native full-window path first
tries a checkpoint compaction. Only a changed checkpoint permits another turn
request or another repair. Older segments may keep folding while that frontier
advances. A failed compaction or a view with no older history leaves the actual
blockage visible, without resending the unchanged request.

Credential redaction, configured chat permissions, occurrence identities for
message delivery, memory supervision, and `/stop` remain in place.
An uncertain Telegram delivery never causes an automatic resend and does not
block new messages to that chat.

Offline checks include real evaluator dispatch, failed reads followed by useful
work, long-running shells, commands that go on as jobs and timer restoration:

```sh
CETTA_BIN=/path/to/cetta python3 -m unittest discover -s tests -p 'test_command_dispatch_engine.py'
```

Use the Python environment linked into CeTTa for native checks. The native
provider boundary, its protocols and its recovery from local storage faults are
checked by `scripts/test_provider_native.metta`, with the engine bundle in
`NATIVE_TEST_SDK` and `NATIVE_TEST_CORE`, an artifacts directory in
`NATIVE_TEST_ARTIFACTS`, and the HTTP peer built from
`tests/fixtures/native_http_peer.c` in `NATIVE_TEST_HTTP_FIXTURE`.

The native unit suite, `scripts/test_units_cetta.metta`, runs every
registered unit in its own process with the bundle's engine, space service
and value worker (`NATIVE_TEST_CORE`), and counts exact passes. A requirement
that never ran fails the suite; one that a host cannot exercise prints its
reason and is listed at the end:

```sh
NATIVE_TEST_CORE=/path/to/bundle NATIVE_TEST_ARTIFACTS=/path/to/artifacts \
  /path/to/bundle/cetta --lang petta --import-mode ancestor-walk --quiet scripts/test_units_cetta.metta
```

The source audit, `scripts/audit_native_runtime.metta`, also verifies a
bundle when `NATIVE_CORE_PREFIX` names it: a python-disabled native agent
whose executables are the bytes its build manifest records. An altered or
missing executable is an error; the audit's unit checks the bundle under test.

## Memory

The framework exposes `(remember string)` and `(query string)` for deliberate
long-term memory use. The native memory service holds the memories and their
similarity index. The agent can use different MeTTa representations within those
memories.

Embedding-backed recall uses the configured Qwen-compatible embedding service.
The launcher defaults to `http://127.0.0.1:8876`; the service itself is not
installed by this repository. Configure `METTACLAW_EMBED_ENDPOINT` and the
matching model/protocol before using these skills.

Iter retains its experience and transformations. Omega loads its NAL and PLN
libraries and uses local text recall in standalone mode or the configured
semantic-memory service under supervision. The [mode documentation](modes/README.md#production-modes)
details these boundaries.

## Verification and development

The pure instruction-scope library resolves settings by key over a validated
ancestor chain supplied nearest-first. A nearer definition overrides that key;
other keys remain inherited, and results identify their defining directory.
`src/instruction_scope.metta` implements the policy, with an executable probe in
`tests/instruction_scope_probe.metta`. The corresponding Lean module is
`Mettapedia.CogArch.Agent.InstructionScope`: it proves precedence, inheritance,
extension stability and defining-scope provenance. Filesystem discovery and
revision-consistent capture remain separate from this policy.

Small checks that use fixtures instead of a live provider:

```sh
for unit in loop_controls mode_channel_boundary public_tree_audit; do
  NATIVE_UNIT="tests/unit/$unit.metta" "$CETTA_BIN" --lang petta --profile extended \
    --import-mode ancestor-walk --quiet scripts/test_units_cetta.metta || exit 1
done
```

The [controller checks](modes/README.md#checking-and-changing-the-rules)
compare native Iter decisions with pinned upstream code and the executable
Lean model. The [archived comparison](modes/README.md#differential-qualification-against-upstream)
includes both modes and their historical evaluators. These checks cover
specific transitions and scenarios under documented host assumptions.

To contribute, keep changes focused and include the relevant fixture or test
command. Changes to a vendored core should update its source pin, manifest and
adapter ledger together. Keep provider credentials and runtime state local.
Before publishing from an authoring clone, enable the existing audit hook:

```sh
git config core.hooksPath .githooks
cetta --no-results --lang petta --profile extended --import-mode ancestor-walk scripts/audit_public_tree.metta --history
```

The audit checks tracked runtime paths and locally configured private values.
It complements review of the actual diff; it does not infer whether a deployment
story is appropriate public documentation.

## Executable retry/wake model

`verification/RetryWake.module` owns the 24 reconciliation transitions and
10 state classifiers. The native module reader supplies the typed rules and
origins; `scripts/generate_retry_wake.metta` derives the disjoint MeTTa equations
and JSON manifest natively. `scripts/generate_retry_wake.py` and the small Python
model remain references. The MeTTa entry
`(gc:decide failed submitted)` returns
`(GcModelDecisionV2 failed submitted uncertain)`; unknown states are explicitly
inapplicable. Load this pure view with
`(import! &self "./verification/RetryWakeModel.metta")`.

```sh
"$CETTA_BIN" --lang petta --profile extended --import-mode ancestor-walk --quiet \
  scripts/generate_retry_wake.metta --check
python3 scripts/generate_retry_wake.py --cetta "$CETTA_BIN" --output .runtime/retry-wake --check
python3 scripts/check_retry_wake.py --cetta "$CETTA_BIN" --output .runtime/retry-wake \
  --models "$METTAPEDIA_ROOT/lean/pettaclaw" --toolchain v4.33.1
```

The native compiler interface is `rwc:read-module` in
`scripts/retry_wake_compiler.metta`. It returns `RetryWakeModelV1` with the
raw-module SHA-256, ordered request/call vocabularies, 24 transitions and 10
classifiers, or `RetryWakeRefusedV1`. Its exact shape is
`(RetryWakeModelV1 DIGEST REQUESTS CALLS TRANSITIONS ACTIVE TERMINAL)`;
transitions are `(RetryWakeTransitionV1 REQUEST CALL RESULT ORIGIN-ID)` and
classifiers are `(RetryWakeClassifierV1 STATE BOOL)`. Each transition retains
its originating rule ID. `rwc:model-metta`, `rwc:model-json` and `rwc:artifacts`
render the two native artifacts without writing; the CLI verifies the running
bundle against `CETTA_REF`, then writes them or checks them without writing.
Unknown states remain `GcModelInapplicableV2`; no catch-all transition is
generated. As in the Python reference, output files are written separately,
not as a multi-file transaction.

Unlike the Python generator, the native entrypoint takes only an optional
`--check`: the running process is already the selected engine, so it needs no
`--cetta` argument and no temporary export directory. It does not regenerate
`src/retry_wake_model.py`. The Python checker, its callers and the stream-event
generator are unchanged.

The Python checker command checks the actual encoded transition function in HOL,
checks Megalodon conversion where supported, and compares all module rows with
the Lean model. It also
requires exact conclusions and empty proof contexts, tests changed answers,
and reuses a case to catch leaked theorem names. This is finite model and
implementation correspondence, not whole-host verification.

HOL supports this model in HE, PeTTa and Prime. Megalodon supports HE and PeTTa;
the current Prime namespace reader changes its dotted wire constructor names,
which the probe reports as unsupported. MM0 has no audited encoding of this
transition theory yet. Neither backend is counted as checked when unavailable.
The earlier reflexivity-only demonstration has been replaced.

### Provider usage history

Each admitted model call retains an append-only history in the provider ledger:
the provider and session, actual wire model, purpose, submission, outcome and
reported token counts. Agent turns, coding work and compaction remain distinct.
Native calls also pin the observed wake source and process-local turn ID before submission,
so a heartbeat can be distinguished from a human message or continuation.
Those labels contain no message text; older records remain unrecorded.
Cache usage describes the actual run; running the same task again can cost a
different amount.
Usage observations are keyed by call ID, so replaying a completion does not add
its usage twice. This history survives the short admission-accounting window.
It contains no prompts, responses or credentials.

Anthropic requests also record the encoded system blocks' byte counts, hashes,
prefix hashes and cache lifetimes. Native full-context prompts put completed
transcript chunks before current project facts, so a source revision does not
invalidate the history prefix. Earlier stable regions and the history before
its newest block receive cache checkpoints, within the provider's four-slot
limit. A shared prefix alone does not establish a cache hit: a prior request
must have written an unexpired entry within a breakpoint's lookback window.
`[context] anthropic_cache_ttl` defaults to `"5m"`; `"1h"` is available for
agent turns spaced farther apart, with a higher cache-write price. Coding
requests retain their own cache settings. Actual read/write counters remain
the evidence that caching worked.

The native path uses `src/llm_policy_cetta.metta` and
`src/native_lifetime_cetta.metta`, through `src/llm_accounting_cetta.metta`.
Completion commits usage, request state and the native receipt together before
publishing commands. Epoch checks reject foreign callbacks; replayed completions
cannot publish twice. The native path keeps a received answer in its owned
continuation when a local write fails. A fresh read resolves an ambiguous
commit: a matching call, epoch and exact answer permit publication; an active
pending row permits another local write; an unavailable read keeps the answer
waiting. None of these paths sends another provider request. A conflicting
receipt is reported and stops a coding retry. `/activity` distinguishes
`recording-result` from waiting for a provider. This uses the existing ledger;
no second journal or schema migration is required.

The recovery model assumes faithful ledger observations and a live continuation
while local recording retries. A crash before any durable write can still lose
an answer held only in memory; the existing interrupted-call recovery reports
that outcome as unknown and does not automatically replay that call. This is
not an exactly-once guarantee for external effects.

`tests/native_completion_recovery_cases.metta` exercises refused writes, a long
ledger outage, lost commit acknowledgement, duplicate publication, a
conflicting receipt and the real coding retry boundary; the faults are injected
by `tests/completion_fault_guest.metta`. `tests/unit/completion_recovery_cases.metta`
checks the ledger's receipt query against the cases compiled from MeTTapedia's
`lean/pettaclaw/LlmCompletionRecovery.lean`. To compile that model and check the
fixture, set `RECOVERY_MODEL` to that file and run:

```sh
cetta --no-results --lang petta --profile extended --import-mode ancestor-walk \
  scripts/check_completion_recovery_model.metta --model "$RECOVERY_MODEL"
```

Claim identities remain in the history after terminal receipt pruning, allowing
late usage to be attributed without accepting a foreign epoch or replaying work.
Malformed counters remain unknown; exact JSON counts can exceed SQLite's legacy
INTEGER column without losing digits. Provider wire validation remains separate.

Export a read-only report with:

```sh
"$CETTA_BIN" --no-results --lang petta --profile extended --import-mode ancestor-walk \
  scripts/usage_report_cetta.metta --socket "$METTACLAW_INPUT_LEDGER_SOCKET" \
  --since 2026-10-24T00:00:00Z --timezone UTC
```

Reports group calls by admission day, instance, session, provider, model,
purpose and wake source. Cache reads and reported cache writes are counted
separately. They distinguish known counts from calls with missing usage; failed
requests that may have reached a provider remain unknown. A late usage receipt
can update the accounting without committing a failed turn. Monetary cost stays
unpriced until a provider bill or a separate, versioned price valuation is
attached. An older ledger without this history is reported as untracked, rather
than as zero spend. Reading a report cannot create or migrate a ledger.
MeTTa callers can import `src/usage_report_cetta.metta` and call
`(ur:report socket since until timezone)` for the same report as data.

The native storage target is an application-level knowledge store: typed MeTTa
facts and queries, captured views, atomic changes with durable receipts, and
explicit recovery outcomes. Ownership, accounting and execution invariants
define its behavior. SQLite's formatting, column affinity and row-number
allocation are not requirements for new native operations. Preserve historical
identities and payloads through migration mappings and offline source evidence.

`knowledge_store_cetta.metta` supplies the first application-neutral interface:
typed facts with ground occurrence identities, explicit point observations,
ordered edits and durable command receipts. A receipt commits with its edits;
repeating its identical command returns the original answer. Present and absent
facts both contribute read dependencies. Payloads, including expression syntax
and variables, remain inert. Native storage errors and uncertain outcomes remain
distinct from missing facts or receipts. Recovery synchronizes a fresh view
before resolving a receipt. Matching queries and disk-backed secondary indexes
remain separate additions to this initial point interface.

The point interface runs inside a trusted storage owner; it is not an agent
access-control boundary. An authenticated broker must check the requested
right and include its complete authorization dependencies in the same scoped
commit as application data. A captured snapshot or a receipt does not confer
authority. Revocation invalidates a prepared write when its grant changes;
already submitted work still needs a narrow evidence-only settlement path.
`kb:observe-bound` retains the actual opaque captured view with its points
and dependencies. `kb:scopes-on` refuses a different view or unbound read
keys. This in-process observation is not a serialized access capability.

`provider_domain_cetta.metta` implements typed attempt ownership, usage and
completion over those facts. Completion observes five facts; a late usage
update observes three and does not depend on the changing active lease. It
resolves the registered transport and usage on the same captured view.
Unknown counters can be enriched without becoming zero. Usage and answer
evidence follow the physical transport submission; a changed ownership token
does not create another charge or grant a first completion again. Conflicting
reports remain in immutable
command receipts for reconciliation. A usage conflict does not discard a
received answer. A new delivery for an already completed call reports
`ProviderAlreadyCompletedV2`, separately from a first completion and a receipt
replay. Its pure usage boundary reuses `usage_evidence_cetta.metta` and preserves
the normalized evidence alongside typed counters. Invalid counts, including
nonfinite floats, become explicit unknowns before JSON normalization; they do
not strand a received answer. The submitted-attempt fact
must originate with the trusted
transport owner. Admission, transport integration, complete readers and migration
are still required before this inactive application slice can be selected.
The native tests exercise stale decisions, concurrent independent changes,
inert data, actual write/synchronization failures, worker death and readback.
`tests/check_provider_domain_contract.metta` audits the corresponding Lean laws
and replays their focused trace through the actual MeTTa/store boundary. This
is finite conformance evidence, with interpreter and I/O assumptions explicit.

`provider_admission_cetta.metta` adds local admission and monotone provider
cooldowns. It records call metadata, initial ownership, requested output and
admission evidence atomically with its command receipt. Managed requests
observe the provider's transport deadline; upstream requests bypass it.
Explicit integer wall-clock nanoseconds preserve exact deadline boundaries.
There are no work quotas. Admission creates no transport-submission fact;
replay, readback and already-admitted outcomes cannot grant a first admission
again. A repeated logical request with refreshed clock/process observations
returns its original admission terms and current lease without changing them;
a different request still conflicts. An authenticated broker can supply an
intact bound observation through `pa:execute-scoped`; the API checks its view
before using the dependencies, and does not itself authenticate a caller.
Real transport integration, migration and complete
reporting remain required before selecting this inactive application.
`tests/check_provider_admission_contract.metta` audits the pure deadline laws and
compares their decisions and cooldown updates with the native program.

`provider_policy_cetta.metta` is an additive, storage-independent policy reader:
`provider-policy:resolve` consumes decoded native JSON and explicit
`ProviderPolicyAbsentV2` / `(ProviderPolicyValueV2 text)` environment values;
`provider-policy:load` reads only the policy path, profile and cooldown
environment variables. It preserves profile/cooldown precedence, refuses
selected invalid values and malformed selected objects, and returns exact
integer nanosecond cooldowns without work quotas. No caller is wired to it.
Mode names must be native strings; a symbol is explicitly refused instead of
silently selecting a different default.
`tests/unit/provider_policy.metta` resolves the 13 supplied model cases
(`tests/fixtures/provider_policy_cases.json`), the full precedence matrix and
every invalid shape in-process. It runs each real load in a fresh engine
process with exactly its environment and files. The offline Python
reference's answers for those loads were recorded once in
`tests/fixtures/provider_policy_loads.json`. `PROVIDER_POLICY_CASES` can select
a different pinned fixture, and `PROVIDER_POLICY_EVIDENCE` names a directory
for an `observations.jsonl` of every outcome.

`provider_claims_cetta.metta` adds transport resource claims: activity exclusion,
declared capacity and an interactive reserve over a compact active frontier.
Claim, frontier, point index and receipt publish atomically. A dispatch intent
registers the physical submission before external I/O; it is not evidence of
provider acceptance or a reusable send capability. Independent dispatches do
not observe an unrelated call's frontier. `provider_settlement_cetta.metta`
publishes answer, usage, terminal ownership, released capacity and receipt in
one commit. Known process exit before intent releases unsent work; after intent
it preserves an unknown external outcome. Unavailable process observations
never establish death. The trusted process boundary must supply incarnation
identities, not bare reused PIDs. Late evidence can be recorded without a new
completion or send. Fault tests exercise failed writes, lost acknowledgements
and worker death; `tests/check_provider_claims_contract.metta` audits scheduling
and recovery laws and replays their cases through the native definitions, and
`tests/check_provider_termination_contract.metta` replays the model's terminal
resource projections through actual native commits.
These remain inactive application modules. Real clock/process acquisition,
one-send transport execution, complete readers and migration are separate
qualification gates. The pure kernels themselves perform no external effect.

The domain, admission, claim and settlement claims are native units
(`tests/unit/provider_{domain,admission,claims,settlement}.metta`). The four
contract checkers take a Lean binary and the matching MeTTapedia model
(`Mettapedia/Machines/NativeProvider{Domain,Admission,Claims}.lean`; the
termination checker reads the claims model). Run them from the repository root:

```sh
cetta --lang petta --profile extended --import-mode ancestor-walk \
  tests/check_provider_domain_contract.metta --lean LEAN --model MODEL --output RECEIPT
```

Each pins its programs, model and compiler by SHA-256 before and after the
replay, and works in a private temporary directory that it removes.

The inactive SQLite-free provider-store modules are migration experiments,
not a selected runtime backend. `provider_store_cetta.metta` preserves typed
records and insertion identities. `provider_index_store_cetta.metta` commits
primary records and their derived indexes atomically; its checkpoint entry
requires the captured epoch and revision. The record-only checkpoint writer
refuses an indexed store, preventing mixed writers from leaving stale indexes.
These record operations use the old checkpoint's decoded column values. They
do not define the new provider API or authorize a live migration. The native
application must check its ownership, identity and accounting invariants
against a captured view and preceding changes before atomic publication.

`provider_constraint_store_cetta.metta` is an inactive compatibility study for
already-bound records. It preserves nullable unique identities, checks required
fields, and sees the latest same-plan replacement or tombstone. Its bounded
candidate pages keep negative bucket reads and every inspected primary row;
publication combines those reads with the caller's complete transition reads.
The module retains the original view through planning and scoped commit.
It does not apply input affinity, implement SQL conflict clauses such as
`OR IGNORE`, or supply missing caller observations. Derived sequence metadata
does not replace a captured table-maximum observation. This remains an inactive
building block; complete kernel, receipt and migration qualification is pending.
`tests/check_provider_constraint_contract.metta` compares an audited Lean model's
constraint witness with actual MeTTa commits and SQLite's recorded observations. Separate
negative controls remove absence or primary-body dependencies and expose the
duplicates those weaker checks permit.

`provider_index_query_cetta.metta` provides bounded candidate pages in signed
ordinal order. Its predicates compare complete CAV1 values, including kind;
they are not SQLite affinity or NULL comparison rules. Hashes locate candidates
only. Every inspected primary row, even a filtered-out candidate, joins the
query's read dependencies. Continuations bind the query and captured revision;
an empty page can still have a continuation. Mutation planning for a transition
must retain that original view and include all of its query dependencies.

`provider_order_cetta.metta` observes a table's maximum signed ordinal through a
backward range seek, without loading its record body. Its read scope includes
that key and all possible later keys. Changes below the maximum can therefore
proceed independently; inserting a higher key or deleting the retained maximum
invalidates the observation. An empty table records the whole negative range.
`tests/check_provider_order_contract.metta` compares the actual commit witness
with the corresponding Lean maximum model.

The provider store, index-store, order, constraint and knowledge-store claims
are native units (`tests/unit/provider_{store,views,index_store,order,constraint_store}.metta`
and `tests/unit/knowledge_store.metta`). The constraint claims replay SQLite's
verdicts and resulting rows on the frozen schema, recorded once in
`tests/fixtures/provider_constraint_reference.json`; every layout is computed
from rows with the store library's own encoder. The Lean correspondence check in
`tests/check_provider_index_contract.metta` replays the actual collision/conflict
witness. It establishes finite conformance to a checked model, not a proof of
the C implementation or filesystem. Complete transition/read-path migration,
large-record streaming beyond the CAV1 convenience frame and live cutover
remain separate qualification gates.

`sql_value_cetta.metta` is a retained compatibility experiment for binary64-to-text
conversion in MeTTa, pinned to SQLite 3.53.2's default numeric text rules. Its native inputs
are exact binary64 parts and integer divmod; it calls neither SQLite nor
Python. The conversion preserves signed infinities, binds NaN as null and
renders either sign of zero as `0.0`. This is an inactive compatibility helper,
not a requirement for the new provider application or a selected runtime path.
`tests/test_sql_value_cetta.py` compares real MeTTa results against the SQLite
oracle. `tests/check_sql_value_contract.metta` replays the checked Lean integer
power trace; full binary64/parser/C refinement remains a separate obligation.

## Illustrations

The upstream examples show memory recall, tool use and learning in a grid-world
adapted from [NACE](https://github.com/patham9/NACE).

![MeTTaClaw in the NACE grid-world](https://github.com/user-attachments/assets/c6c01839-234d-4505-baf6-4f2f3787c7b9)

Long-Term Memory Recall:

<img width="638" height="125" alt="image" src="https://github.com/user-attachments/assets/0d4817ed-e743-4e44-8bd4-a10e27ea6380" />

Tool use:

<img width="1323" height="188" alt="image" src="https://github.com/user-attachments/assets/18ef19c4-010a-4c94-84ce-bb49277dccfc" />

Shell output of the actual invocation of the generated MeTTa code:

<img width="416" height="486" alt="image" src="https://github.com/user-attachments/assets/f5b27205-cdb2-47e7-821a-ffd93b3dd7c6" />

System also added it into its Atom Space storage (embedding vector omitted):

<img width="379" height="69" alt="image" src="https://github.com/user-attachments/assets/6aa59deb-33b4-42b9-a535-ae153b4b7a18" />

## Source edits

File tools write directly with their ordinary backup and error reporting.
There is no proposal/promotion workflow. Historical proposals are retained as
records; they are not automatically applied after removing the old machinery.

## Runtime observations in managed context

The managed strategy adds one bounded `RUNTIME_STATE` packet after replaceable
request transformations. It reports recorded provider/retry state, pending
turn settlement, local channel readiness, messages awaiting processing,
recent command receipt counts and reasons, persisted memory-index sequence
gap.
The packet is limited to 2,400 characters; full details remain available through
`vitals`, `command-receipts`, `model-jobs` and `llm-quota`.

Missing, malformed, stale or unsupported readings remain explicitly unknown.
Local channel readiness does not establish remote network reachability. Inbox
ages use message timestamps in the last complete service scan; processing is
distinct from answering. Failed or truncated scans remain unknown. A persisted
index sequence gap is distinct from a count of missing memories. Receipt counts
describe a recent bounded window, including records covering command batches.
Returned provider or command data does not prove task completion.

These observations grant no tool authority and acknowledge no messages or
receipts. The packet informs the model and does not gate execution. Strict standalone Iter/Omega profiles retain their existing context.

## Opt-in model-written work commentary

Managed command-mode calls can set `METTACLAW_MODEL_COMMENTARY=1` to advertise
one provider-native `metta` tool. Its typed `program` string is the only native
command authority; ordinary assistant text is optional work commentary. The
older explicit JSON envelope with `commentary` and `commands` string fields
remains a compatibility path when a provider does not offer tools. A single
whole JSON code fence is accepted as compatibility framing. Terminal validation
and the complete native-tool or envelope schema apply before commands are released.
Rejected replies retain their public answer as evidence. The next preparation
reports the format error and its receipt ID; `(model-result "id" offset)` pages
through the public text without provider reasoning. A rejected reply executes
no commands and leaves its input unsettled. A later accepted reply clears the
format reminder.
The authored commentary goes to the configured local public worklog; only the
native tool's `program` (or compatibility `commands`) string continues to the
ordinary command parser and effect broker.
Structured coding-mode calls retain their existing contract. Turns whose
commands are function tools themselves, as those of Claude, Kimi, DeepSeek and
OpenAI models are, publish no commentary. The feature is off by default and does
not send commentary to a chat channel.

Publication captures the worklog sharing epoch before the provider call.
Output from an earlier sharing epoch is dropped after an off/on cycle. Sink
failures do not fail a provider call. Reasoning payloads, command arguments,
and tool results are not used as commentary sources. Authored commentary is
not a success receipt or an automatic confidentiality guarantee: the model
must write it for the audience that can see the viewer.

On a native CeTTa build providing `io:http-read`, the compatibility JSON path
can publish its first complete `commentary` string before provider completion
for streaming Chat Completions (`METTACLAW_LLM_STREAM=1`) and Responses calls.
The observer reads bounded, non-consuming text snapshots from the existing
owned HTTP request; it never submits a second request or releases commands.
This compatibility observer is separate from the live display below.

Early commentary is provisional and can remain visible if the provider later
fails or truncates the response. Final command validation is independent:
malformed envelopes, unfinished completions, refusals and tool-call output
release no commands. Legacy parenthesized command batches remain accepted
only after normal completion. Neither a displayed note nor a returned command
batch is evidence that any tool or task succeeded.

### Live display

For a local cache diagnosis, create `request-capture/control.json` beside the
cognitive health file, containing `{"remaining": 2, "purpose": "turn"}`. The
native host saves that many final encoded request bodies in the same directory,
with call identities for comparison against usage. This is disabled when the
control file is absent or its count is zero. Headers are excluded; prompt text
is sensitive, so remove the captures after comparing them. Capturing does not
send additional requests or change their contents.

Set `paths.stream_dir` in private `config/local.toml` to enable the local
display stream. Run `scripts/worklog_view_cetta.metta --dir DIRECTORY` with CeTTa; select
an agent and its coding children with `--session NAME`. `--once --full` reads
retained text and `--json` exposes the typed observation records. Nothing of
the stream is automatically sent to Telegram or the public notes feed.

Responses requests include `reasoning.summary=auto`. Anthropic uses readable
summarized thinking while preserving signatures in provider replay. Compatible
Chat Completions exposes authored text and tool proposals; arbitrary reasoning
fields are not treated as documented summaries. Deltas remain provisional until
the existing terminal validator accepts the reply. The display cannot execute
commands or acknowledge input. A malformed or failed stream can leave a visibly
interrupted prefix, but grants no tool authority.

Coding commands use the existing asynchronous native process owner. Output is
decoded incrementally and retained in session execution artifacts. `exec_command`
accepts `yield_time_ms`; `exec_poll` and `exec_cancel` use the returned execution
identity and never restart it. A restarted worker reports unowned work as
uncertain. Sessions pin source imports, instructions and the engine on launch;
steering and transcript recovery continue through the ordinary session files.
Interactive stdin/PTY operations are not supplied by this file-backed route.

`scripts/worklog_control_cetta.metta on|off --dir DIRECTORY` changes the local display
epoch. Queued observations from an earlier epoch are discarded. The writer has
a bounded asynchronous queue and reserved terminal slots; display overload is
reported as a gap, with final transcript/output artifacts retained. Viewport
and display-cache limits do not limit task context. A closed viewer needs no
model turn and does not stop inference or commands.

`modes/protocol/StreamEvents.module` defines the finite display lifecycle.
`scripts/generate_stream_events.py` elaborates it with CeTTa and emits the
MeTTa/Python tables and `verification/StreamingIO.lean`. Lean checks absorption,
start witnesses, monotone cursors and replay idempotence; executable tests compare
all table rows with the actual viewer reducer and native table. This is not a
proof of the operating system, provider, complete parser or dispatcher.
`tests/test_streaming_*.py` exercises delayed providers/processes, UTF-8 splits,
terminal reconciliation, ownership loss, epochs and queue pressure.

### Small checked architecture model

`verification/CommentaryBoundary.metta` uses the native HOL Light kernel to
check command selection and commentary noninterference for a small, typed,
Church-encoded envelope model. The reported sequents have no hypotheses or
axiom dependencies. This is **not** a refinement proof of the JSON parser,
HTTP transport, dispatcher, or running agent, nor a confidentiality theorem.

With a Python/HTTP-enabled CeTTa and its matching Python environment, run:

```sh
PYTHONPATH=src:tests python scripts/check_commentary_boundary.py --cetta "$CETTA_BIN"
```

The checker authenticates the exact two conclusions, hypotheses and axiom
lists, rejects forged-result controls, records model/implementation hashes,
and runs 180 finite implementation correspondence cases. These tests connect
the model to selected parser outcomes; they do not prove universal runtime
correspondence. `tests/test_commentary_boundary_hol.py` covers authentication
and the native model check.

## Credits and license

This fork builds on [patham9/mettaclaw](https://github.com/patham9/mettaclaw).
Zar is the lead human contributor to this fork; Oruži is the collective
attribution for collaborating AI agents. The Git history retains authorship
and the progression of the work.

Iter and Omega retain their upstream licenses and exact source manifests under
[`modes/`](modes/README.md). See [LICENSE](LICENSE) for this repository's license.

Public tool-receipt notices are diagnostic-only and disabled by default. Set
`METTACLAW_PUBLIC_TOOL_RECEIPTS=1` explicitly to publish them; the private command
records remain available without publishing notices or computing public receipt IDs.
Authored model commentary uses the separate `METTACLAW_MODEL_COMMENTARY=1` path.
