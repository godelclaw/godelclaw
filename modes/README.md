# Iter and Omega modes

Iter and Omega are selectable cognitive loops in MeTTaClaw. Each configured instance keeps its own identity, credentials,
process and mode state. A single instance can switch qualified loops without
sharing its state with another instance.
Supervised, both make the agent's native provider call (CeTTa's `llm:v1:`
library), preserving each core's structured-call protocol.

Start with the [project README](../README.md) for installation and the
[service guide](../systemd/README.md) for supervised deployment. This guide
describes the mode interfaces, pinned sources, compatibility adapters and
verification scope for this revision.

## Standalone terminal launches

From a clean checkout, build CeTTa with `--profile native --prolog 0`.
Select the `cetta` executable in that bundle. `cetta-value-worker` and `lib/`
are resolved beside it. Both modes use native provider, state and tool coordination.
Iter can also explicitly launch an external Python coding tool. Omega's
standalone launch needs no Python runtime, SDK or separate service.

```sh
export CETTA_BIN=/path/to/native-cetta/cetta
./run.sh --mode iter
./run.sh --mode omega
```

Configure the model endpoint before starting:

| Mode | Upstream configuration retained |
|---|---|
| ITER | `LLM_MODEL`, `BASE_URL`, `AI_API_KEY`, plus upstream parameters (`MAX_TOKENS`, `MAX_SKILLS`, `MAX_CONTEXT_TRANSFORMATIONS`, `MAX_TOOLS`, `TOOL_CHOICE`, window sizes, and opt-in `LLM_BACKUP_MODEL`, unset by default). |
| Omega core | `OMEGA_provider` and `OMEGA_model`. `OpenAIAPI` uses `OMEGA_openaiapi_url`, `OMEGA_openaiapi_model`, and the key variable named by `OMEGA_api_token_var` (default `OPENAIAPI_API_KEY`). The launcher also accepts `ASICloud`, `Anthropic`, and `OpenAI` with their provider-specific API keys. |

The two commands select the standalone profile explicitly. They do not read
an instance's identity, model-selection file, pause latch, or Telegram inbox,
even when invoked from a configured service's environment. ITER keeps the
upstream request and tool-return protocol. Its terminal channel forwards
worker output at the foreground checkpoint because upstream workers suppress
stdout. Omega keeps its pinned core loop, terminal transport, local text memory
and the upstream NAL and PLN libraries. Its shell and MeTTa tools execute with
the launcher's account permissions. Use a trusted endpoint, prompt and working
directory. Upstream Chroma and plugin startup are outside this profile.

`OMEGA_CORE=upstream` runs upstream Omega's own core instead, with its own data beside
the other's:

```sh
OMEGA_CORE=upstream ./run.sh --mode omega
```

It is upstream's MeTTa as authored, at `88c84bee21`. `omega/port/src/` has its Python
functions in MeTTa, each tested against what upstream's answered, and
`omega/port/stage.metta` makes `omega/staged/`, the copy that runs. It reads Omega's own
settings, each as `OMEGA_<setting>`, with upstream's providers `OpenAIAPI`, `ASICloud`,
`Anthropic`, `OpenAI`, `OpenRouter` and `ASIOne`. As an agent's mode it uses the agent's
channel, model route and history (`omega/port/src/godelclaw.metta`).

State is outside the checkout and survives restart. Use `--state-dir PATH`
for a separate instance, and `--prompt FILE` to append your own instructions
when seeding new state. Existing prompts, tools, channels and memory files
are retained. Add-on experimentation should use a separate state directory.
The retired Python launcher remains available at `cefcf3dc74`, and the
independent core fixtures with upstream's Python at tag `omega-port-2026-12-09`,
for historical comparisons. `conformance/scenarios.json` keeps the frozen
specifications.

Direct launcher calls accept `--profile standalone` or `--profile supervised`.
Without an explicit profile, a configured Telegram socket selects supervised
operation; otherwise startup selects the terminal. The existing agent service
launcher requests the supervised profile explicitly.

The native test drives the real terminal launcher, a scripted HTTP provider and
restart from the same state. It checks reply IDs and physical file writes. Run
from the checkout with a scratch directory for logs and a short socket directory.

```sh
cc -O2 tests/fixtures/native_http_peer.c -o /path/to/scratch/http-peer
export NATIVE_TEST_HTTP_FIXTURE=/path/to/scratch/http-peer
export NATIVE_TEST_CORE=/path/to/native-cetta
export NATIVE_TEST_RUNTIME_ROOT="$PWD"
export NATIVE_TEST_ARTIFACTS=/path/to/scratch/results
export NATIVE_TEST_MODE_SOCKET_ROOT=/short/socket/directory
"$NATIVE_TEST_CORE/cetta" --lang petta --profile extended --import-mode ancestor-walk \
  scripts/test_standalone_modes_cetta.metta
```

### Iter settings and local models

The current control pin uses 20 fast autonomous steps, a one-second slow
wait, 10 tool calls per reply, 100,000 characters per tool result and 20,000
output tokens per request. At 100 messages the loop retains 30, then applies
a separate one-million-character window and drops orphaned tool results.
Reaching the fast-step limit preserves the task. A retained call named
`nop` signals that the agent is finished, even if dispatch fails.

By default the character window counts the full JSON representation of
each message, including inline Base64 images. Set `ITER_IMAGE_PAYLOAD_CHARS`
to a nonnegative integer to cap the charge for each `data:image/…;base64,`
payload in an `image_url` part. For example, with `4096`, a longer payload
counts as 4,096 characters. The URL header, captions, detail and other
metadata still count in full. An ordinary URL or text that looks like an
image gets no discount. The image sent and saved stays intact. The separate
`IMAGE_PRESERVE_MESSAGES` cleanup still retires old images. Unset the
allowance to restore upstream accounting. Choose it for the model and
resolution in use. This estimate cannot guarantee a token budget.

From a project directory you can give Iter a file and an independent check.

```sh
godelclaw --mode iter --model kimi:k3.1-pro --task instructions.md --until 'make test'
```

The [terminal launcher](../README.md#start) also accepts `--repo`,
`--state-dir`, `--max-calls` and `--timeout`. GödelClaw records the task
with its first saved input. With a completion check, a retained `nop` uses the
existing pause transition. The checkpoint keeps the task in focus until
the command returns zero. The check runs after saving the batch, so
restarting during the check preserves the results.

For a custom endpoint set `LLM_MODEL`, `BASE_URL` and `AI_API_KEY`, then
choose `--protocol responses` (the default) or `--protocol chat-completions`.
Named providers keep their existing routes. Iter defaults to `tool_choice=auto`
on Kimi and `required` on other routes. Set `TOOL_CHOICE` to override it.
Standalone Iter begins when
the ledger is ready. Set `INIT_WAIT` for an additional delay in seconds.
In supervised mode the instance's selected model applies.

For a **local** standalone endpoint, put a menu entry in
`standalone-state/iter/model-menu.json`. This example assumes a running
Chat Completions server on the given loopback port. Replace the model ID
and limits with those advertised by that server.

```json
{"local_models":[{"id":"local:example","port":8080,"context":32768,"output":4096,"tools":true}]}
```

```sh
LLM_MODEL=local:example ./run.sh --mode iter --state-dir standalone-state
```

A local request uses the menu's loopback port without a cloud credential.
The smaller of the requested and declared output limits applies. The row
can opt into `reasoning_effort`. An explicit lower caller ceiling wins.
A missing local row fails preparation. A backup requires a separate explicit
selection via `LLM_BACKUP_MODEL`.

## Select and operate a mode

| Command | Purpose |
|---|---|
| `/modes` | List cognitive loops and the active selection. |
| `/mode iter` | Request the Iter loop. |
| `/mode omega` | Request the current qualified Omega loop. |
| `/mode godelclaw` | Return to the framework loop. |
| `/models`, `/model` | Inspect or change the LLM independently of the loop. |
| `/engines`, `/engine` | Inspect or change the MeTTa evaluator. |

Mode changes persist and take effect through a supervised cognition restart.
The menus distinguish a requested mode from a running one. Older saved
names `agent`, `default`, `generic` and `claw23` map to `godelclaw`;
`iter-coding` maps to `coding`. The `iter` selection runs the native
controller and the host adapters described below.

The running process keeps its original mode until it checkpoints and exits;
a newer selection never becomes a policy inside the old loop. Startup consumes
only the previous restart request, before selecting its engine and mode.
Unexpected evaluator exits preserve the selected engine and report failure.
Automatic framework fallback to PeTTa is opt-in via
`METTACLAW_ENGINE_FALLBACK=petta`; an explicit `/engine petta` remains available.

Iter can renew its work after an idle boundary and make provider calls without
new input. Omega has its own wake rules. Framework fuel settings remain separate
from these loops. Optional managed admission limits and quota cooldowns apply
across modes. See the
[provider and policy guide](../README.md#provider-calls-and-tools).

## Executable Iter controller

[Run the two-file example](../README.md#run-upstream-iter-as-a-gslt) to see
the decision rules without a model or a running agent.

[Iter.module](iter/Iter.module) defines the controller as a graph-structured
lambda theory (GSLT). The `TurnDecisions` theory captures four decisions from
[Iter at d207c43](https://github.com/patham9/iter/blob/d207c43eed3b41888cb9ad48d1bb057b2f2a9a4c/iter.py#L343-L444).
`Poll` chooses the next task direction, `Fold` accepts or rejects a request
edit, `Response` interprets a reply and `Finish` decides when to pause.
A user task takes precedence. The other three poll rules require
`noTask(s)`, which holds for `Notice` and `Quiet`. An unrecognized
signal has no matching rule.

CeTTa's OSLF checker reads the finite `TurnDecisions` theory directly.
For either value of the pace limit, can the loop step after a retained
`nop`, and does every such step pause and start a fresh burst?

```sh
./.runtime/cetta/cetta --oslf modes/iter/Iter.module#TurnDecisions \
  '(everyOf Instruction (or (not (built Finish (is On) top)) (and (dia top) (box (is (Boundary Rest On On))))))' \
  '(Finish On On)' 1
```

The answer is `established`. Removing the `Nop` rule or returning
`Boundary Rest Off On` refutes the property. The [four OSLF checks](../proofs/README.md#check-the-turn-rules-with-oslf)
also cover user input, notices and replies. They run separately from the agent.
The recursive `Loop` adds infinitely many possible instructions. The same
universal query on `Loop` reports `suspended` with `sort-enumeration`.

`Loop` extends `TurnDecisions`. Its `Begin` rule turns `StartCycle` into
`Clean (Delay ReadInput)`. The request rules suspend with a function of
the next reply. Here is the part that resumes it.

```text
AskModel: Request ~> (Ask ^r.(Response r));
Answered(k:Call -> Instruction, next:Instruction):
  if ?k[r] ~> (Handle a), (Follow a) ~> next
  then (Received (Ask ^x.?k[x]) r) ~> next;
```

`StartTurn` produces the direction, clock and request function together.
When the provider answers, the premise `?k[r]` applies that function to
the observed reply. `Follow` chooses whether to run tools, ask again or
report failure. When calls arrive, `Execute` carries a function of two
observations. After the tools run, `AfterTools` applies that function
to the burst signal and clock limit.

```text
RunCalls: (Follow Dispatch) ~> (Execute ^n.^f.(Finish n f));
EndTurn(k:Bit -> Bit -> Instruction, next:Instruction):
  if ?k[b,f] ~> next then (AfterTools (Execute ^n.^x.?k[n,x]) b f) ~> next;
```

The fallback rules follow
[`utils.chat_completion`](https://github.com/patham9/iter/blob/d207c43eed3b41888cb9ad48d1bb057b2f2a9a4c/utils.py#L124-L143).
A distinct backup can be tried once per request. `Tally` remembers
whether any retained call was named `nop`. The host separately records
the outcome of each issued call as `Returned`, `Fault` or `Uncertain`.

### How Iter builds a prompt

The `Context` theory in [Iter.module](iter/Iter.module) extends `Loop`.
Its `Assemble` rule returns a request in four parts. The words in
[phrases.json](iter/phrases.json) supply the labels and notices.

```text
sections    project, prompt, channels, transformations, memory, skills
temporary   base notes, current hint, tool and capacity notices
before      system header, history, temporary
after       routing context, edited messages, transformation errors
```

An absent field contributes nothing. `Fits` selects memory contents,
including at the exact limit. `Overflow` selects names and adds a warning.
The host measures the files. It supplies channel names, the tool snapshot,
the clock and the values for the slots. Message text never becomes a rule.

Run this example from the repository root with the pinned CeTTa. It
prints three JSON arrays without sending a request.

```sh
./.runtime/cetta/cetta --lang petta --profile extended --no-results modes/conformance/iter_prompt.metta
```

The [fixture](conformance/iter_prompt.metta) follows the MeTTa branch of
Iter, which has no channels or skills section. The first request includes
the three characters `čaj`. A fourth character pushes memory over the
fixture limit on both retries. A length limit adds the concise-call hint.
The next reply has no tool call, so its hint replaces the first. Each
attempt keeps the same goal and base note. An edit appends `edited`, the
next fails, and `edit failed` goes last. Neither notice enters history.

The [renderer](iter/context.metta) resolves slots and walks the captured
transformation list. `SelectEdit` requests the next plugin or ends the pass.
`AfterEdit` uses `Fold` to install a valid pair of messages and tools or
keep the previous pair. Each plugin runs outside the search. The host
decides which files are available and validates their return values.
[Check two decisions directly with OSLF](../proofs/README.md#check-a-prompt-and-an-edit).

### Read Iter as a PeTTa program

The reverse experiment starts with [Patrick Hammer's MeTTa
implementation](https://github.com/patham9/iter/blob/62f3b96ef89a4ad1f5abefc479d21435861d4d3a/iter.metta#L202-L249).
The language definition is [PeTTa.module](https://github.com/godelclaw/CeTTa/blob/b450f5c69517e7dcb17b71eff373e366fe7584a9/langdef/basis/PeTTa.module).
Iter supplies equations to that evaluator. This optional comparison needs a
built CeTTa source tree at that revision, newer than the GödelClaw runtime pin.
Set `CETTA_SRC` to that tree and `ITER_REPO` to a Git checkout of patham9/iter.

```sh
python3 modes/conformance/check_iter_theory.py --cetta-source "$CETTA_SRC" --upstream "$ITER_REPO"
```

The [checker](conformance/check_iter_theory.py) extracts the unchanged
`LLMLoop` equation and helpers from a digest-checked file. [Scripted
ports](conformance/iter_ports.metta) stand in for imports, configuration,
text primitives, tools and the provider. It compares all three ordered
message lists with the example above and checks the final retained call
and history. It then compares ordinary PeTTa with execution through the
language definition. The four programs use fixed equations. They cover
the inner loop, leading tool results and the retained-name test,
[our plain controller](conformance/iter_plain.metta) and a version with
a competing rule. The checker requires four matches and zero refusals.

**What if the equations change during a call sequence?** The
[edit](conformance/iter_edit.metta) adds a second answer for a retained
`nop` at the pace limit and then removes it. Ordinary PeTTa and the
whole-file specialization both give one, two, then one possible decisions.
The specialization leaves the changeable function with the live space.
At `b450f5c69` the separate PeTTa step evaluator misses the extra answer
when the rule is added in place. Starting it on the new set of equations
recovers both answers. The test compares the available alternatives,
without requiring the same enumeration order.

Run the edit alone to see the difference. The first command is expected
to fail at that revision. The second requires a more recent tree with
[HE.module](https://github.com/godelclaw/CeTTa/blob/3e0f2db911be38326ce804ef441e186d581baac3/langdef/basis/HE.module)
and checks the same plain equations under HE's own semantics.

```sh
python3 modes/conformance/check_iter_theory.py --cetta-source "$CETTA_SRC" --live-steps petta
python3 modes/conformance/check_iter_theory.py --cetta-source "$HE_SRC" --live-steps he
```

To inspect an entire file, set `SOURCE` to its absolute path. Keep the
`--` separator so CeTTa reads the file as data. Add `emit` after the path
to print the specialized program.

```sh
reader="$PWD/modes/conformance/iter_space.metta"
(cd "$CETTA_SRC" && ./cetta --lang petta --profile extended --no-results "$reader" -- "$SOURCE")
```

At `b450f5c69`, the [reader](conformance/iter_space.metta) reports 47
equations in the pinned MeTTa file. Five stay with the host. Four use
`translatePredicate` and the outer `Loop` uses `cut`. Four import directives
also stay with the host. This static inspection does not run the imports,
the outer loop or any real I/O. Agreement on the scripted requests leaves
the full agent and arbitrary inputs unverified.

### Run a turn in Relay

The [Relay example](../examples/iter_relay/README.md) asks for derivations
of the same instruction and layout steps. A suspended request accepts
alternative replies without invoking a tool. In the conflict experiment
two different boundaries have replayable witnesses. Neither is committed.

Its [branch comparisons](../examples/iter_relay/README.md#compare-both-upstream-branches)
keep MeTTa Iter's text input and 50-step clock separate from Python Iter's
background notices and 20-step default. The Python I/O host is shared with
the native example. This is a standalone experiment outside the live mode.

### Run a turn in Transform

[IterTrace.module](conformance/IterTrace.module) imports the same `Loop`.
Its offline host reads [a list of observations](conformance/turn.input)
instead of calling a model or tools. CeTTa's compiler is written in MeTTa.
Once compiled, [one Transform rule](conformance/drive.tcalc) feeds each
returned state back to the same theory. The native runner drives the turn.
Run from the repository root after building CeTTa.

```sh
engine=./.runtime/cetta
work=$(mktemp -d)
"$engine/cetta" --lang petta --no-results "$engine/tools/compile_module.metta" \
  "$work/loop.tcalc" modes/conformance/IterTrace.module Replay
cat "$work/loop.tcalc" modes/conformance/drive.tcalc modes/conformance/turn.input > "$work/turn.tcalc"
"$engine/cetta" --lang tcalc --profile observe=run "$work/turn.tcalc" | grep -E '^\(state \(turn |^\(explored '
```

The first reply hits the length limit. The second proposes an ordinary
tool (`Retained Off`). The clock signal for `MAX_FAST_STEPS=0` forces
a pause. The next quiet poll says `Continue`. Change the name signal
to `Retained On` for `nop` and run again.

```sh
sed 's/"Off"/"On"/' modes/conformance/turn.input |
  cat "$work/loop.tcalc" modes/conformance/drive.tcalc - > "$work/nop.tcalc"
"$engine/cetta" --lang tcalc --profile observe=run "$work/nop.tcalc" | grep -E '^\(state \(turn |^\(explored '
```

Now the last prompt says `Select`. Each `turn` line shows one returned
state. Omit the filter to see internal steps, including the final request
for a transition at `End`. Check the last returned state as well as
`finished`. Supplying the wrong kind of reply can also leave the runner
with no next step.

To check the same program without the MeTTa evaluator, set `CETTA_SRC`
to a [CeTTa](https://github.com/godelclaw/CeTTa) source tree at the
revision in [CETTA_REF](../CETTA_REF). Its standalone C runner reads
only the compiled file.

```sh
make -C "$CETTA_SRC" runtime/tcalc/tcalc_main
"$CETTA_SRC/runtime/tcalc/tcalc_main" observe=run "$work/turn.tcalc" > "$work/standalone.out"
"$engine/cetta" --lang tcalc --profile observe=run "$work/turn.tcalc" | cmp - "$work/standalone.out"
```

The [longer test](../tests/unit/iteration_module.metta) runs 512 turns
in a single native invocation. Each pair starts a new task, retries
a truncated reply, then names an ordinary tool and `nop` on successive turns.

### Run the live loop in Transform

In `--mode iter`, GödelClaw starts in MeTTa and runs Transform between
operations. The [native example](../examples/iter_native/README.md)
loads the same Iter rules through CeTTa’s C library and uses a separate
session with terminal input or a Python host.

The [scripted host](conformance/live.tcalc) replaces the network, clock
and filesystem with a list of expected requests and replies. The controller
and [driver](../src/iter_driver.tcalc) are the ones used by `--mode iter`.
From the repository root, compile once and run the resulting Transform
program directly.

```sh
engine=.runtime/cetta
work=$(mktemp -d)
"$engine/cetta" --lang petta --no-results "$engine/tools/compile_module.metta" \
  "$work/live.tcalc" src/AgentRuntime.module Live
cat "$work/live.tcalc" src/iter_driver.tcalc modes/conformance/live.tcalc > "$work/session.tcalc"
"$engine/cetta" --lang tcalc --profile observe=final "$work/session.tcalc"
```

The first request hits its length limit. A shorter request gets no calls.
The next reply includes a `nop`. The project check fails, so a quiet poll
must produce `Continue`. The check passes after the following batch.
Look for this final state and `(finished true) (cycle false)`.

```text
(state (script (clauses)) (turn ("Yield" ("StopVerified"))))
```

Each row matches the expected operation on the left and resumes its
continuation `k` on the right. Try changing `"Continue"` to `"Select"` in
the **script**. The unconsumed row and the actual `AskProvider` request
will remain in the final state. To see the sequence of requests, run

```sh
"$engine/cetta" --lang tcalc --profile observe=run "$work/session.tcalc" |
  sed -n 's/^.*(turn ("Yield" ("\([^"]*\)".*/\1/p'
```

### How GödelClaw hosts Iter

[AgentRuntime.module](../src/AgentRuntime.module) imports `iter.Loop()`.
Its `Live` theory extends the decorated controller `Recorded`. The
[native entrypoint](iter/native_main.metta) calls [`ih:start`](../src/iter_session.metta).
It hands `Run (Evaluate (Enter …))` to [`iteration:effect`](../src/iteration.metta).
Each `Evaluate` asks for a decision with no spending authority. Transform
interprets the command and runs to the next `Yield`. A yield has no
outgoing rule until a host responds.

The MeTTa handler `ih:perform` does the requested work. For a provider
call, [`iter:prompt` and `iter:request`](iter/core.metta) prepare the
messages and capture the tools. While it waits, `ih:deliver` keeps those
values with the continuation for that request. Only the small observation
enters `@apply`. For example, resuming with `Length` makes Transform ask
for a shorter reply. A `Schedule` request gives the evaluator a chance to
run other work before the next cycle.

Compare the first operations without starting a session. An autonomous
session yields `CleanHistory`. A chat session yields `ReadPending`.

```sh
./.runtime/cetta/cetta --lang petta --import-mode ancestor-walk \
  -e '!(import! &self ./src/iteration.metta)' \
  -e '!(iteration:effect ("Run" ("Evaluate" ("Enter" ("Off")))))' \
  -e '!(iteration:effect ("Run" ("Evaluate" ("Enter" ("On")))))'
```

`SessionControl` handles chat, checked tasks and provider admission.
`Controller` handles issue, report, publication and delivery. `Tools`
requires issue to invoke a tool and report to resume its continuation.
`Recovery` walks the remaining positions after an interruption.
The [host](../src/iter_host_cetta.metta) owns JSON, transport, timers,
storage and the actual invocation. Run the [host example](../examples/iter_host.metta)
to compare a return with an interrupted call.

| Decision | Owner of the evidence | What the step can do |
|---|---|---|
| Start a cycle | Captured channel events and the saved clock | Follow a new task, continue the current one, select another or continue autonomous work |
| Assemble a request | Current memory size, direction, last reply and captured sources | Choose sections, warning positions and which messages each edit sees |
| Edit a request | One captured transformation | Install a valid result or keep the preceding version |
| Issue work | Caller holding a grant and a matching credit | Spend one credit of the named kind and record one reservation |
| Close a tool reservation | The pending occurrence | Record a returned value, fault or uncertain effect once |
| Publish a reply | The call owner after ledger settlement | Project measured usage, apply the appropriate reporting policy or suppress a replay |
| Inspect mail or a job | The delivery's recorded history and adapter | Present open work, recover a missing acknowledgment or wait for evidence |
| End a cycle | The retained names and the clock | Continue, rest at the pace limit, or begin a new burst after `nop` |

`Permit` uses the captured tool set to select the applicable rule.
`Pay` consumes one matching credit and `Log` carries the batch history
from one call to the next. For example, plain `inspect job` admits
three outcomes. A settled job with an acknowledgment grant admits only
`retire job`. An unknown ledger state selects `defer job`. Recovery spends
no new model credit. A grant in the theory describes a host check.
The host holds the actual handles and commits changes at the owning store.
The model assumes that host checks and occurrence identities are trustworthy.

Framework turns, optional model submission allowances and tool positions
are distinct accounts. The quantity reserved at submission and the measured
tokens reported at completion can differ. The native ledger remains the
source of usage evidence. The admission record and the sealed local request
use the same output limit. A receipt records the provider call ID, position,
digest of the captured component, remaining tool allowance and outcome.
These local fields stay out of subsequent provider messages.

The checkpoint contains the completed history and, while issuing a tool,
the assistant request and settled prefix of that batch. A restart can restore
the prefix, label the in-flight effect uncertain and label later calls unissued.
It never infers permission to rerun an effect from the lack of a reply.
External systems may have acted before a crash. The short transcript is
another view of the same numbered history. It preserves the roles of earlier
task text and confirmed built-in sends after experience trimming. A queued
send by itself supplies no proof of delivery.

### Scheduling and waiting

A recurring agent must return control to the evaluator between turns.
Recursive calls within one top-level expression can starve a waiting rule.
The framework commits a turn before scheduling its successor. While waiting
for a provider or the next input, the controller leaves a continuation in a
space. Calls to the finite, synchronous interfaces can still block.

* `(io:when-ready (io:ids ...) timeout-ms)` observes matching completions
  without taking them. A one-shot `await` takes the notification. A timeout
  for a progress check keeps the original provider call and its snapshot.
* A persistent `whenever` can consume equal-looking notices separately.
  Each result carries its own identity. The job writer retires when the
  terminal record is durable, and acknowledgment follows settlement.
* A channel result can wake Iter without becoming a user task. A batch
  with both keeps the individual roles. A user task takes precedence for
  scheduling. The supervised wait uses the channel's revision token.
* The scheduler is cooperative. An unbounded computation or a synchronous
  foreign call can still hold a worker. Simultaneous consumers can race.
  The pinned engine's `choose` gives priority to the first ready arm.

The design draws on [operational semantics as rewrites](https://arxiv.org/abs/1704.03080),
[capability policies](https://arxiv.org/abs/1307.7766) and
[stored RSpace continuations](https://github.com/F1R3FLY-io/f1r3node-rust/blob/49c8f5532ac7dd6a609a4f40b7fb97bec70bc571/rspace%2B%2B/src/rspace/rspace/ops_consume.rs#L96-L145).
[CHR propagation history](https://www.comp.nus.edu.sg/~gregory/papers/iclp2004a.pdf)
motivates distinguishing equal occurrences. [Erlang receive](https://www.erlang.org/doc/system/expressions.html#receive)
and [Go's scheduler](https://go.dev/src/runtime/HACKING#L158) illustrate
selective receipt and releasing a worker while a task waits.

Run the [timer example](../examples/parked_turns.metta) from the repository
root. It waits for 64 distinct receipts. Append `blocking` to compare with
one in-place sleep per request.

```sh
"$CETTA_BIN" --lang petta --profile extended --num-threads 1 \
  --import-mode ancestor-walk --no-results examples/parked_turns.metta
```

### What the rules guarantee

The [proof guide](../proofs/README.md) separates Iter's pacing decision
from GödelClaw's completion check. Run the Relay proofs there to compare
the two, then replay derivations from the source modules.

For an ordinary cycle without a GödelClaw completion check, the
[Lean model of Iter behavior](https://github.com/godelclaw/MeTTapedia/blob/e9737e8cdb0e375a4517d63eaeb71253c57b53a8/lean/mettapedia/Mettapedia/Machines/IterBehavior.lean)
separates the evidence the host supplies from the decision Iter makes.

* Each of the 22 possible inputs to `TurnDecisions` has exactly one answer.
  With the same observations, the three layers preserve that answer and
  spend no credits. Only `Fold` adds a history entry.
* New user input takes priority. A status notice has the same effect on
  task selection as a quiet poll, even though its contents can affect the
  model's response.
* `Upstream.focus_since_task` says the next quiet poll continues the
  latest user task exactly when no retained call has been named `nop`
  since it arrived. `outcome_blind` shows why a tool error cannot change
  that decision.
* Starting at zero, at most 19 completed cycles without new user input can
  pass without a pause at the default limit. A new task resets the count.
  The bound says nothing about wall time or the number of provider calls.

The [pinned Python loop](https://github.com/patham9/iter/blob/d207c43eed3b41888cb9ad48d1bb057b2f2a9a4c/iter.py#L405-L444)
checks the retained names. `tally_names` proves that counting names as
each call arrives makes the same decision. The cap applies first, so an
error cannot move call 11 into a batch of 10. A rejected proposal gets
a tool error without a reservation. With `--until`, GödelClaw keeps the
task in focus until the check passes.

The separate `SuccessfulNop.changes_iff` theorem describes an alternative.
Requiring a successful return would change the decision exactly when
the batch contains a `nop` but none of those calls succeeds.

For Chat Completions, GödelClaw receives each function call as a proposal.
Missing, empty or malformed arguments produce a tool error under the
original call ID. The other retained calls still run. The next request can show
the model both the proposal and its error.

After a reply without calls, Iter asks for a shorter answer if the
provider hit its output limit. Otherwise it reminds the model to call
a tool. The [request loop](https://github.com/patham9/iter/blob/d207c43eed3b41888cb9ad48d1bb057b2f2a9a4c/iter.py#L361-L403)
has no retry cap. GödelClaw counts every submission, including retries
and backup attempts, against any operator budget.

### Checking and changing the rules

The [generator](../scripts/generate_iteration.metta) calls
`gslt:compile-transform` on `Live` in [AgentRuntime.module](../src/AgentRuntime.module),
including its import of [Iter.module](iter/Iter.module). It appends the
[driver](../src/iter_driver.tcalc) and writes the [live program](../src/iteration_rules.metta).
It also compiles `Iter.module#Context` and packages the prompt phrases in
[context_rules.metta](iter/context_rules.metta). Layout queries use a separate
sort and have no authority to issue work.
[The adapter](../src/iteration.metta) uses `tcalc:outcomes-with` and the
same `outcomes=turn` profile for live resumptions and individual receipts.
CeTTa can reuse the parsed program. Each search has its own input and
budget. A live resumption requires a complete, acyclic search with one
closed yield. An open input, an ambiguous search or a missing yield stops
the handoff. In a separate receipt query, zero answers means refusal.
The two-file Iter demo compiles its source directly.
The host example and live sessions use the generated program.

Use the engine selected by [CETTA_REF](../CETTA_REF). To check the
generated files, run the command below. After editing a module or the phrases,
prefix it with `WRITE_ITER_RULES=1` to regenerate both files.

```sh
"$CETTA_BIN" --lang petta --profile extended --import-mode ancestor-walk \
  --no-results scripts/generate_iteration.metta
```

To measure the controller without a model, run the same 4,000 steps
twice. The first run reuses the parsed program. The second parses it
afresh at each step. Both must print `(PASS 4000-iter-steps)`.

```sh
time "$CETTA_BIN" --lang petta --no-results scripts/benchmark_iteration.metta
time env CETTA_TCALC_SESSION_ROOM=0 "$CETTA_BIN" --lang petta --no-results scripts/benchmark_iteration.metta
```

The [benchmark](../scripts/benchmark_iteration.metta) resumes a shortened
request and alternates a failed `nop` with an ordinary successful call. It checks the
remaining credit, the earlier receipt and which command follows the
independent task check. It includes no provider or tool I/O.

Append `live` to run 500 turns of a single session. Each turn uses the
continuation supplied by the preceding one. It crosses the same tool
and check boundaries and resumes the timer after each `nop`.

```sh
time "$CETTA_BIN" --lang petta --no-results scripts/benchmark_iteration.metta live
```

### Compare the two controllers

`--mode iter` uses GSLT. The [plain MeTTa reference](conformance/iter_plain.metta)
is a separate implementation of the decisions for comparison. Its
[test adapter](conformance/iter_plain_host.metta) keeps the same GödelClaw
host, prompt rules, tool admission, credits and receipts. To run the same benchmark
with each controller and compare both against the pinned Python source,
set `ITER_REPO` to an Iter checkout containing the pin. Use the compiled
`loop.tcalc` from the [replay](#run-a-turn-in-transform) to include the
standalone Transform run.

```sh
for host in src/iter_host_cetta.metta modes/conformance/iter_plain_host.metta
do
  time "$CETTA_BIN" --lang petta --profile extended --import-mode ancestor-walk \
    --no-results "$host" scripts/benchmark_iteration.metta
done
python3 modes/conformance/check_iter.py --upstream "$ITER_REPO" \
  --cetta "$CETTA_BIN" --trace "$work/loop.tcalc"
```

Several different calls can produce the same observations. The replay
checks that these agree on direction, pace and the next burst, then
runs each distinct stream once.

### Optional checks against the mathematical models

CeTTa builds and runs the controller on its own. The separate Lean
checks below cover the stated models and selected comparisons. They do
not verify the host or generate any part of the controller.

The [Lean controller](https://github.com/godelclaw/MeTTapedia/blob/e9737e8cdb0e375a4517d63eaeb71253c57b53a8/lean/mettapedia/Mettapedia/Machines/IterController.lean)
proves that each allowed step has a base transition and that debits and
recorded charges agree over successful finite runs. Disjoint accounts commute. Two
reports on the same pending occurrence can compete, and the first one closes
it. The recovery laws use the existing inbox model. [Selective readiness](https://github.com/godelclaw/MeTTapedia/blob/e9737e8cdb0e375a4517d63eaeb71253c57b53a8/lean/mettapedia/Mettapedia/Machines/SelectiveReadiness.lean)
models the first arrival on either side of registration. Its queue bound
assumes available capacity, finite service slots and a cost bound per slot.
A timeout already observed can change the outcome.

The [checked-task model](https://github.com/godelclaw/MeTTapedia/blob/e9737e8cdb0e375a4517d63eaeb71253c57b53a8/lean/mettapedia/Mettapedia/Machines/IterBehavior.lean#L349)
proves that a pause keeps a checked task in focus across any number of
completed batches. `after_finish` shows how the host keeps focus after
Iter makes its decision, leaving the pause, clock and resources intact.
The budget theorem assumes that the restarted owner
restores the recorded model balance. The native tests separately exercise
the launcher, checkpoint and provider.

The [suspension model](https://github.com/godelclaw/MeTTapedia/blob/e9737e8cdb0e375a4517d63eaeb71253c57b53a8/lean/mettapedia/Mettapedia/Machines/IterBehavior.lean#L433)
asks what a handoff must preserve for every possible reply. The
continuation must agree on every verdict, and the unspent funds and
prior receipts must survive. The original issue grant can expire.
Keeping just the latest reservation passes this check exactly when
the history was empty. These statements assume the owner identifies
the right occurrence and reports its verdict faithfully.

Use [this MeTTapedia revision](https://github.com/godelclaw/MeTTapedia/tree/e9737e8cdb0e375a4517d63eaeb71253c57b53a8)
for `METTAPEDIA`. Set `WORK` to a writable absolute path and `ITER_REPO`
to a Git checkout containing the Iter pin. Run from this repository's root.
The controller and behavior proofs need only the Lean toolchain specified
in MeTTapedia's `lean-toolchain` file.

```sh
(
  set -e
  app=$PWD
  cd "$METTAPEDIA/lean/mettapedia"
  export LEAN_PATH="$WORK/olean"
  mkdir -p "$LEAN_PATH/Mettapedia/Tools" "$LEAN_PATH/Mettapedia/Machines"
  for module in Tools/ExposedRepr Machines/AsyncWait Machines/AdmissionFrontier \
                Machines/CooperativeQueue Machines/EventPump Machines/IterController \
                Machines/IterBehavior Machines/Intention
  do
    lean -R . -o "$LEAN_PATH/Mettapedia/$module.olean" "Mettapedia/$module.lean"
  done
  lean -R . --run Mettapedia/Machines/IterControllerOracle.lean > "$WORK/iter.jsonl"
  lean -R . --run Mettapedia/Machines/IterControllerOracle.lean handoffs > "$WORK/handoffs.jsonl"
  lean --run "$app/modes/conformance/Intentions.lean" > "$WORK/intentions"
)
"$CETTA_BIN" --lang petta --profile extended --import-mode ancestor-walk \
  --no-results scripts/check_iteration.metta "$WORK/iter.jsonl" "$WORK/handoffs.jsonl"
"$CETTA_BIN" --lang petta --profile extended --import-mode ancestor-walk \
  --no-results modes/conformance/intentions.metta "$WORK/intentions"
LEAN_PATH="$WORK/olean" python3 modes/conformance/check_iter.py \
  --upstream "$ITER_REPO" --cetta "$CETTA_BIN" --lean-project "$METTAPEDIA/lean/mettapedia"
```

The first comparison checks all 22 standalone inputs, plus the set of distinct
plain successors and the decorated result for 1,416 controller inputs.
Different derivations of the same answer count as one successor.
It then compares 1,200 tool handoffs, including denials, older receipts
and mismatched credits. The next checks 253 plan decisions against Lean, including loops,
nested branches and every observation kind. The Python comparison runs
576 combinations of input, phase, clock and proposed calls
twice, with and without the built-in `nop` installed. Both controllers
must match the pin in both runs. The optional [Lean comparison](conformance/IterCycles.lean)
also evaluates the success-only alternative.
The same comparison checks the exact retry messages for up to twelve
consecutive replies without calls, zero call and pacing limits, and 156
history cleanups with Unicode text, images, tool results and different
retention settings. Omit `--lean-project` for the Python and CeTTa comparison
alone. These are finite reference checks.
The C engine, external effects and operating-system scheduling remain outside
the proofs.

## Conditional plans

Suppose you want to run the tests and see the first failure if they fail.
From a project with a `make test` target, try the [example](../examples/intentions/check.metta).
Set `APP` to the GödelClaw checkout and choose a new directory name for the logs.

```sh
"$APP/.runtime/cetta/cetta" --lang petta --profile extended --quiet \
  --import-mode ancestor-walk --no-results "$APP/examples/intentions/check.metta" trial
```

A passing run uses one action and leaves `trial/test.log`. On failure the
second action extracts a diagnostic into `trial/first.txt`, prints it and
returns control with a nonzero exit. No model or agent session is needed.

[Plan.module](intent/Plan.module) describes the decision. `Try` selects
one of two continuations. `While` repeats when the condition holds and
otherwise follows its fallback. `Ask` returns control. For example, the
test plan uses the first entry in a local table for testing, the second
for inspection. `Here` and `There` index that table.

```metta
("Try" ("Here") ("Ask") ("Try" ("There" ("Here")) ("Ask") ("Ask")))
```

The [runner](intent/intent.metta) asks the owner for a request before
each action, including a repeat. Each submission spends one action
credit and waits on its own reply in a space. The owner classifies
the observation. A discovery, interruption, terminal result or lost
answer stops the plan. A lost answer leaves an uncertain receipt.
Check the environment before deciding whether to repeat that action.
After a terminal observation the residual is `Ask`, so it cannot reissue
the action. Stopping before issue preserves the untried plan.
Receipts stay in memory for this invocation. The task's model-call allowance
and durable tool history remain separate.

The example compiles from source. For repeated runs with the same engine,
[compile.metta](intent/compile.metta) prints the Transform rules once.
The EnvTraverse image uses this at build time and reads the rules on each
invocation of its `advance` command.

Repeat only when the expected observation leaves the next decision
unchanged. A clear path can still be the wrong way to a remembered exit.
The [action model](https://github.com/godelclaw/MeTTapedia/blob/2b63dc86452ef90f261efbf3a50a59dbf63f5174/lean/mettapedia/Mettapedia/Machines/Intention.lean)
proves that splitting a sequence of observations and resuming its residual
preserves the trace. [Delegated choice](https://github.com/godelclaw/MeTTapedia/blob/2b63dc86452ef90f261efbf3a50a59dbf63f5174/lean/mettapedia/Mettapedia/CognitiveArchitecture/DelegatedChoice.lean)
characterizes when a cheaper decision loses no value and when reusing one
decision preserves every action. The [modal model](https://github.com/godelclaw/MeTTapedia/blob/2b63dc86452ef90f261efbf3a50a59dbf63f5174/lean/mettapedia/Mettapedia/CognitiveArchitecture/IntentionProgress.lean)
distinguishes a possible return from a guaranteed one. A finite credit
supply bounds actions. It cannot make an external request answer.

Two plans can each finish on their own and still cycle if an owner keeps
switching between them. The [revision theorem](https://github.com/godelclaw/MeTTapedia/blob/2b63dc86452ef90f261efbf3a50a59dbf63f5174/lean/mettapedia/Mettapedia/CognitiveArchitecture/IntentionRevision.lean)
gives a way to check a whole menu of choices. Some measure of remaining
work must decrease for every offered action and every possible response
until the boundary. When revising a plan after a handoff, pass its
remaining credits to the next invocation and keep the prior receipts.
A fixed allowance guarantees a handoff or a goal if each request settles.

## Channel and control boundary

The owner's controls are independent of the cognitive loop. Every production mode
uses an independently supervised durable Telegram service and command responder;
the launcher never starts a bot poller inside cognition. Instance templates are
provided alongside the existing single-agent units. Each instance has its own
credential, allowed chats, owners' IDs, inbox, outbox and model/mode selections.

The adapters preserve Telegram origin, sender, bot, chat, thread, reply and
forwarding metadata. `telegram` addresses the owner's private chat.
Group/thread destinations are explicit named channels learned from service-accepted
input. Iter uses upstream `send(channel, content)`; Omega advertises `send` and
`send-channel` as ordinary structured tools. The host
supplies the current routes on every provider request. Reading a group cannot
redirect a default send.

Mode sends first record a keyed durable intent. The independent responder submits
it to the transport, which returns delivery receipts and retains unknown outcomes without replay.
Submission acceptance is not delivery success. The service command format includes
the required `plain` field. Model selection is reloaded from agent-wide persisted
state before each provider request, including in an already-running process.
Inputs retained during a transport handover are acknowledged only after the
consuming mode checkpoints them.

The native unit driver runs the fixture-based boundary checks in
`tests/unit/mode_channel_boundary.metta`.
The real-service test `tests/test_telegram_metta_client.py` also checks controls with
no cognition running and a mode send whose delivery takes six seconds. Use its
documented `CETTA_CHANNEL_ROOT`, `CETTA_SERVICE_BIN` and `CETTA_BIN` variables.

**Recorded qualification (2026-10-20):** both standalone cores ran; the fixed
twelve-scenario matrix per mode, six semantic mutants, relevant upstream tests,
the `ToolCalls.module` schema, Lean models and generated observed-trace checks
passed. Omega uses an
explicit loader adapter for its pinned PeTTa v1.0.4 utility semantics. Vendored
files and existing upstream test files remain unchanged. The production loader
uses current evaluator semantics instead of the old utility reevaluation shim.

## Production modes

The existing `/modes` menu exposes `godelclaw`, `coding`, `iter` and `omega`.
`/mode iter` selects the native Iter controller.
`/mode omega` selects the current pinned native-tool loop. Mode changes persist
and request a supervised recycle.
The UI distinguishes the requested selection from the currently running loop.
`/mode godelclaw` returns to the framework loop.

`launch_native.sh` owns the mode state directory and launches the selected
MeTTa entrypoint there. Before changing directory it resolves the agent-wide
selections (loop mode, model, Anthropic usage and prompt) against the agent
root, as the framework loop sees them. `prepare_native.metta` seeds prompts
and mode data. Iter's
worker and Omega's host operations use the common native tool schema and I/O
helpers. The launchers and tests use PeTTa extended on CeTTa.

The historical two-engine tests, including the controlled 100-boundary Omega
run, are available alongside the retired host at `cefcf3dc74`.

For long-running Omega on CeTTa, use a build containing
[the suspended-cursor relocation fix](https://github.com/godelclaw/CeTTa/commit/b256939464c4b334016b8cc7500aa8933511d745).
Earlier builds can pass startup checks and then fail during evaluator cleanup.

Iter uses native tool-call JSON through the configured HTTP transport and
the configured provider/model. Anthropic messages translate native tool-use
IDs, argument objects, grouped tool results and token-limit stop reasons at
this boundary. The adapter uses the provider's reasoning effort field.
A response without a tool triggers another request. On provider failure,
plain Iter waits `ERROR_RECOVERY_TIME` before the next cycle. In a
supervised, chat or task session GödelClaw can lengthen the wait after
repeated failures and hold a refused request until it changes.

Omega uses the same canonical
`ToolSpecV1`/`ToolCallV1`/`ToolResultV1` theory at the provider boundary. Each
carrier is a MeTTa constructor around named `JsonObject`/`JsonPair` fields;
provider JSON is only a wire projection. Omega retains its own loop, message
history and dispatch policy. `metta` is one
ordinary tool whose `sexpression` argument is evaluated by Omega's existing
MeTTa implementation. Model selection and credential configuration remain host
adapters. The [project README](../README.md#services-and-execution)
describes the native and Python paths, their compatibility projections and limits.

Each configured agent uses a separate durable CWP Telegram service, with its own
client and `operator.sock` sockets and independent command responder. Bot identity, model
selection and the stop switch are instance-specific. Neither
transport nor controller is a child of the cognitive process.

Inputs are acknowledged after history checkpoints. Mode switches before a
checkpoint leave the input with its existing channel owner.

Supervised modes share the agent's memory. Omega reads and appends the
agent's history, the same file the framework loop writes. After each record
it appends one result line per call it ran (`HistoryResultV1`: the call's
place in the record, how it ended, how much of its text is kept, and the
text), in the same durable append. The framework loop and Iter read those
lines with the rest of the history; Omega's own HISTORY leaves them out, so
its prompt keeps the upstream shape and does not show other loops' results.
Iter adds each saved step to that history in the framework's record form,
with its results, and on entry receives what the other loops recorded since
it last ran. A mode that died mid-append leaves its payload in its record:
the loop that runs next completes it from there before it reads or writes,
so no record lands behind a partial one and nothing runs again. A loop reads
another mode's records only up to an append that is not whole, and stops at
a mode's record it cannot read. While a mode's record cannot be read, no
loop writes past it, since the append it names may still be completed in
place: the framework loop leaves that turn's record out of the history and
reports why, Iter keeps its records queued, and Omega waits before it takes
the next turn's input. An append that can never complete (other bytes at its
place, or a payload that fails its digest) holds no one: nothing is written
from it, and its owner abandons it when it next runs. A new record always
starts on a line of its own: after an abandoned append whose written part
ends inside a line, the next record begins with a line break, so it reads as
a record by itself, and the fragment stays where it was.

The launcher seeds [Iter's four terminal tools](iter/templates/) in a
new session. For supervised sessions GödelClaw also supplies
[`remember`, `query` and `episodes`](host_tools/) from the agent's semantic
memory and history. Existing tool files stay in place. Omega loads the
pinned upstream NAL and PLN libraries. Standalone launches keep their own
history and text recall.
Optional plugins and upstream Chroma startup remain outside these native modes.

The supervised process test uses scripted HTTP and CWP peers. Set the same
native bundle, checkout and scratch settings as above.

```sh
cc -O2 tests/fixtures/native_cwp_peer.c -o /path/to/scratch/cwp-peer
export NATIVE_TEST_CWP_FIXTURE=/path/to/scratch/cwp-peer
"$NATIVE_TEST_CORE/cetta" --lang petta --profile extended --import-mode ancestor-walk \
  tests/cognitive_mode_boots.metta
```

The test runs both actual loops, verifies provider protocol shapes, saved input,
restarts and cooperative exits. Runtime receipts contain event metadata, not
provider prompts or credentials.

Live verification on 2026-09-30 completed a real provider/tool turn, history
checkpoint and supervised restart in both modes on two independently configured
instances. Both returned to `godelclaw` afterward, including one retaining its
selected Claude model. This checked startup, turns and recovery, rather than
long-duration operation.

Signed thinking blocks are retained in Iter's existing `reasoning_details`
checkpoint field and passed back unchanged until its upstream context cleanup
prunes them.

Instance-specific deployment receipts and original-file backups are kept in
storage of the person who runs it, outside the published source tree.

## Pins and review locations

| Component | Exact source |
|---|---|
| Iter | [patham9/iter at d207c43](https://github.com/patham9/iter/tree/d207c43eed3b41888cb9ad48d1bb057b2f2a9a4c) and the [file manifest](iter/upstream-manifest.json) |
| Omega | `singnet/Omega` `94d7b9a2e1ef6b5873aee764ca1ef16de8dcd943` |
| Canonical call schema | `modes/protocol/ToolCalls.module`; exact digest recorded in each runtime adapter ledger |
| Omega reference evaluator | PeTTa v1.0.4 `7037f4c2ad378c52fc328004fe216d5118b674f0` |
| Current CeTTa runtime | [CETTA_REF](../CETTA_REF) selects the engine, grammar and services together. |
| Original CeTTa core qualification | `godelclaw/CeTTa` [`9a535530`](https://github.com/godelclaw/CeTTa/commit/9a5355309c57d94e99e5a279e088b69cbe4486d8), branch `qualify/upstream-core-tests-20260930`, with `src/library_proc.c` text-boundary support |
| Historical Lean models | `godelclaw/MeTTapedia` [`214423a38f`](https://github.com/godelclaw/MeTTapedia/commit/214423a38f062b746907e2652883f0887a2bc39e), `lean/pettaclaw/` on `main`; upstream `main` is merged there while `goertzel/proofs` remains separate |
| Offline core implementation | `modes/iter/`, `modes/omega/` and `modes/conformance/` in this repository |
| Native integration | [Iter core](iter/core.metta), [mode host](runtime_host_cetta.metta) and [framework loop](../src/loop.metta) |

Each upstream manifest records the file digests and which files ship with
the native adapter. Iter keeps the upstream license and prompt texts. Its
terminal UI, Python modules and optional extension installer remain upstream.

## Differential qualification against upstream

For the **current** Iter pin, use [the controller checks](#checking-and-changing-the-rules)
above. The archived full-loop comparison below used Iter
[`774f805`](https://github.com/patham9/iter/tree/774f805dd88f64f1b2ddbd55854319f6f1e7f78f)
with the [restart cleanup patch](https://github.com/godelclaw/iter/commit/cd7db8cef510ecbc151bee41c57359c234d1d66c).
Its 50-step fixtures describe that earlier version.

Check out the tag `omega-port-2026-12-09` to reproduce the archived Python
and PeTTa comparison. At that tag, with paths to the corresponding reference
checkouts and interpreter, run

```sh
python3 modes/conformance/qualify.py \
  --cetta "$CETTA_BIN" \
  --cetta-source "$CETTA_SOURCE" \
  --petta "$PETTA_REFERENCE_ROOT" \
  --python "$PETTA_PYTHON" \
  --formal-root "$FORMAL_ROOT" \
  --output "$QUALIFICATION_OUTPUT"
```

The output contains `qualification.json`, the binary digest and toolchain,
matrix summary, raw per-evaluator traces, mutant results and source-test logs.
Generated Lean replay and oleans remain in the formal worktree's `.build/`.
Lean checks run sequentially using the caller's environment.
No credentials, account settings, network providers or live channels are used.

`conformance/scenarios.json` freezes the twelve specifications per mode. The
memory specification has two threshold fixtures; restart specifications also
run a second fresh process against copied persisted state. Only fixture-root
paths are normalized. Roots have equal lengths, so source `CHARS_SENT` values
are compared intact. Clock and session IDs are explicitly controlled.

Mutants: Iter last-call-only `nop`, a 49-turn budget, and a nine-call cap;
Omega duplicate input rearming, inclusive wake comparison, and no decrement.
Each runs only the scenario that distinguishes it from the reference.

Omega's 6 current helper tests run unchanged with their fixture supplied
directly; no pytest install is required. Existing `src_skills.metta` and
`src_utils.metta` pass, with their complete output matching the pinned reference.
The native runtime copy uses the recorded legacy-semantics adapter below.
Focused controls also compare predicate reevaluation, ordered answers,
negation stopping at its first answer, computed skill names and held arguments.
UTF-8 locale is controlled on both evaluators. Iter has no upstream test suite
at this pin. The focused `lib/proc` text tests and original golden fixture pass.

Upstream audit (2026-09-30): freshly fetched trueagi-io/PeTTa main
`ae66fa8e41dcd5539d614706bd4e5cfb34f9608d` also fails Omega's unchanged
`src_utils.metta`. The input-demand migration was merged upstream in
[PR #212](https://github.com/trueagi-io/PeTTa/pull/212), on 2026-07-24.
Correcting only the old `Expression` annotation makes that suite pass on both
latest trueagi and in-house PeTTa. Empty-case reevaluation is a separate issue:
latest trueagi still reevaluates; in-house `5883475` changes it to once. The
Omega callers inspected do not demonstrate dependence on that second run;
the legacy side-effect probes here preserve an observed oracle behavior, not
an independently asserted Omega requirement. Machine-specific audit logs and
qualification receipts stay outside the published source tree.

## Entrypoints and host contracts

[GödelClaw's Iter entrypoint](iter/native_main.metta) loads
[the session adapter](../src/iter_session.metta). The host keeps
`prompt.txt`, `tools/`, `channels/`, `memory/`, `transformations/` and
`experience.json` in the session's `iter/` directory. Shell and Python
tools work in the project. See the [native extension guide](iter/reprogramming-native.txt)
for a minimal tool, a request transformation, and the difference between
task input and an observation. [Iter's loop](iter/core.metta) manages
prompt construction, history cleanup and request continuations.
[The host](../src/iter_host_cetta.metta) supplies the JSON and filesystem
operations and saves checkpoints. Tool workers execute
through `lib/proc`. The retired Python host and the offline reference fixtures
remain at tag `omega-port-2026-12-09`.

Omega's native entrypoint calls `(omega)` through `omega/native/bootstrap.metta`.
The adapted loop uses namespaced host operations and a private
`repos/Omega/memory/` directory. The vendored MeTTa and configuration stay here
unchanged; the historical comparison loader and the vendored Python remain at tag
`omega-port-2026-12-09`.

The production launcher uses distinct per-agent `modes/iter` and `modes/omega`
state roots. The fixture adapters remain isolated from production adapters.

## LLM boundary findings

Iter uses OpenAI-style chat messages, native tool-call IDs, reasoning
fields and finish reasons. See [settings](#iter-settings-and-local-models)
for tool choice by route. Plain text is marked undelivered. Replies
without calls trigger a new request. Calls are capped before dispatch,
and dispatch uses the loaded implementation snapshot, independently of schemas
modified by transformations. The fast-step limit preserves the current task.
Outside a checked task, any retained `nop` starts a new burst. The host
records tool outcomes independently of this scheduling signal.

Omega sends structured messages, schemas, token and reasoning limits and
receives ID-bearing calls. The canonical module theory keeps provider JSON,
Omega's Python objects and MeTTa dispatch as explicit projections rather than
one format silently becoming the others. Provider exceptions are contained as
an empty response by current upstream. Context is assembled before receiving
input; the signed loop counter decrements even while idle; wake comparison is
strict.

## Native Iter adapter and archival comparisons

The current native controller keeps the mode checkpoint, ledger, tool
workers and channel protocol. Its in-memory component snapshot owns both
the schema and the revision used to run a call. Transformations can change
the advertised request without installing code. Native skills are indexed
from their descriptions. The transcript projection keeps incoming text at
its original role. Dynamic component calls use `DYNAMIC_TIMEOUT`, which
defaults to 180 seconds.

### Archived comparison adapters

These rows describe the historical releases used for the frozen reference
matrix. The current native controller and reference checks are described above.

| Boundary | Treatment and evidence |
|---|---|
| Iter Python loop | Replaced by `core.metta`; the complete pinned Python loop is the offline oracle. Requests, ordered results, control and persistence match the fixed matrix. |
| Iter JSON representation | `Box` preserves opaque JSON/None; scalar comparisons use host JSON equality because PeTTa symbols and authored string literals have different native representations. |
| Iter helper functions and prompts | Pinned helper sections 0–3 and prompts reused unchanged. The offline oracle uses the pinned Python SDK interface; production selects the Python adapter or CeTTa's buffered `llm:v1:` library. |
| Iter worker launch | Existing `lib/proc` with the same five-second deadline, inherited environment and process group. A thin Python launcher redirects all streams to DEVNULL before exec, matching upstream worker streams. Embedded Python's `sys.executable` is replaced with the explicit host interpreter. |
| `lib/proc` text | Local minimal patch accepts Python/Prolog text atoms in PeTTa mode; HE retains grounded-string validation. `proc_text_boundary.metta` and original golden fixture pass. |
| Iter provider/channel/time | Scripted SDK-shaped replies, fake receive events and a fixed clock. The reference loop is observed at its existing loop boundary; test termination occurs after the requested iteration count. |
| Omega main launcher | The tiny upstream `run.metta`/`lib_omega.metta` aggregate is not used because it imports an absent `src/context.metta`; the unchanged current loop and its required modules are loaded explicitly. |
| Omega optional startup | Embedding initialization, security-policy application and plugin initialization are fixture no-ops. Real services/providers/plugins are not qualified here; each excluded source file is in the manifest. |
| Omega channels/provider | Fake qualification channels and canonical ID-bearing calls use the original current interfaces. Unknown tools, per-call errors, send suppression and history remain upstream control. TCP mocks are retained as source but not started. |
| Omega clock | Generated utility module substitutes only clock/sleep operations with controlled host bindings. Integer fixture timestamps model source comparisons; real-time/IO behavior remains a host assumption. |
| Omega v1.0.4 input annotations | Two declarations in generated runtime copies translate old held `Expression` inputs to current `Atom`, and old evaluated/unguarded `Atom` inputs to `%Undefined%`. Result types remain `Bool`. Source authority: PeTTa `7037f4c`, `src/translator.pl:349-369`. The reference keeps its original declarations. |
| Omega v1.0.4 Empty case | Only `empty-to-bool` receives a generated compatibility body: enumerate matching answers, then reevaluate its predicate under negation, stopping at the first answer. This preserves the old evaluator's observable second evaluation, including a predicate that becomes empty. Source authority: PeTTa `7037f4c`, `src/translator.pl:163-172`; `runtime-repros/legacy-input-demand.metta` checks effects and answer order against that oracle. Every translated form is recorded in `legacy-semantics-adapter.json`; no global evaluator policy changes. |
| Omega `joinPath` | Thin direct binding to unchanged `helper.joinPath`, replacing the source cross-`progn` variable binding at this host filesystem boundary. Both evaluators use this binding in core fixtures. |
| Omega prompt/history reads | CeTTa-only filesystem bindings preserve provider prompt fallback and byte-tail history reads. The reference executes the original memory functions. This avoids the native computed-library-path incompatibility. |
| Omega `string-replace` | CeTTa-only codec binding reproduces `split_string` separator-set semantics plus joining, including empty input. The oracle executes the original Prolog calls; `runtime-repros/empty-string-replace.metta` isolates the native failure. |
| Omega call codecs | `ToolCalls.module` names three MeTTa record carriers over a supplied JSON-value theory. `tool_protocol.py` maps provider JSON to `JsonObject`/`JsonPair` atoms and Omega objects; the adapter ledger records the schema digest and representation. |
| Omega restart/checkpoint | History persists; control resets. Test termination is a fixture-only exit at the upstream sleep boundary; provider failures follow current upstream containment. |
| Unadapted legacy probes | `runtime-repros/typed-predicate-test.metta` and `empty-string-replace.metta` retain the native incompatibility reproductions. The loader adapters preserve the required pinned behavior; this work does not claim that CeTTa generally implements the old dialect without them. |
| Other upstream material | Complete file-by-file manifest marks deployment, provider/channel, plugin, theory and ancillary material outside this isolated core. No agent add-ons are merged into either pinned source. |

## Archived Lean boundary and source references

`IterArchitecture.lean` reuses the transformation/snapshot/restart proofs and
adds selected properties for `nop` anywhere in a batch, budget continuation and
checkpoint rollback. `observedCycle` exposes requests, dispatch, save, wait and
recovery. Source: `iter.py` sections 3–4, particularly response capping,
snapshot dispatch, checkpoint assignments and final pacing branches.

`OmegaArchitecture.lean` models signed counters, input novelty, strict wake,
provider/dispatch order and history control. Selected properties prove duplicate
input does not rearm, deadline equality does not wake, provider failure is
contained without inventing a call, and dispatch preserves provider call IDs and
order. Source: `src/loop.metta`, `src/providers.py` and `src/memory.metta`.
Tool bodies, results and formatted history entries remain explicit opaque host
observations.

The generated replay checks observed control/action projections from both
evaluators, including restarts. New proofs contain no `sorry` or new declared
axioms; standard Lean logical dependencies are printed by the model files.
This proves properties of the executable models and tests correspondence at
that boundary. It is not a full verification of Python, MeTTa, real providers,
arbitrary tool bodies or OS/filesystem behavior.

## Verification scope

The archived qualification command exited zero. Reproducing it creates a
`qualification.json` with each stage's result, the evaluator digest and the
toolchain. Keep that receipt with the tested source revisions. The claims apply
to the listed adapters and scenarios, with the host assumptions stated above.

`launch_native.sh`, `runtime_host_cetta.metta` and the native provider and
channel modules implement mode startup and integration. The tests above use
local provider peers. Credentials use scoped host aliases. Keep generated
traces, state and build outputs in your own runtime or verification directories.
