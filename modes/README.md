# Iter and Omega modes

Iter and Omega are selectable, differentially qualified cognitive loops in
MeTTaClaw. Each configured instance keeps its own identity, credentials,
process and mode state. A single instance can switch qualified loops without
sharing its state with another instance.
Supervised, both make the agent's native provider call (CeTTa's `llm:v1:`
library), preserving each core's structured-call protocol.

Start with the [project README](../README.md) for installation and the
[service guide](../systemd/README.md) for supervised deployment. This guide
describes the mode interfaces, pinned sources, compatibility adapters and
verification scope on `main`.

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
| ITER | `LLM_MODEL`, `BASE_URL`, `AI_API_KEY`, plus upstream parameters (`MAX_TOKENS`, `MAX_SKILLS`, `MAX_CONTEXT_TRANSFORMATIONS`, `MAX_TOOLS`, `TOOL_CHOICE`, window sizes, and opt-in `LLM_BACKUP_MODEL`, unset/off by default); the pinned defaults apply when absent. |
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
`iter-coding` maps to `coding`. The current `iter` selection runs the qualified
behavior-preserving MeTTa port of the pinned upstream core.

The running process keeps its original mode until it checkpoints and exits;
a newer selection never becomes a policy inside the old loop. Startup consumes
only the previous restart request, before selecting its engine and mode.
Unexpected evaluator exits preserve the selected engine and report failure.
Automatic framework fallback to PeTTa is opt-in via
`METTACLAW_ENGINE_FALLBACK=petta`; an explicit `/engine petta` remains available.

Iter renews its work after an idle boundary and can make provider calls without
new input. Omega keeps its own wake/counter behavior. Framework fuel settings remain separate from these loops. Optional managed
admission limits and quota cooldowns are shared across modes; repository
Iter/Omega defaults follow upstream without those added limits. See the
[provider and policy guide](../README.md#provider-calls-and-tools).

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
`/mode iter` selects the qualified Iter port; `iter` is no longer an alias.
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
this boundary. The native generic codec preserves forced tool choice; the
imported-mode adapter explicitly selects `auto-for-thinking` when translating
Iter's `enable_thinking` to Anthropic adaptive thinking. Iter's existing loop
retains its retry rule for responses with no tools. Omega uses the same canonical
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
a record by itself, and the fragment stays where it was. Iter's `remember`, `query` and `episodes` tools use the
agent's semantic memory and history, as Omega's do. Iter's experience and transformations stay its working
state. Omega loads the pinned upstream NAL and PLN libraries. Standalone
launches keep their own history and text recall.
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
| Iter | `patham9/iter` `774f805dd88f64f1b2ddbd55854319f6f1e7f78f`, with `godelclaw/iter` [`cd7db8c`](https://github.com/godelclaw/iter/commit/cd7db8cef510ecbc151bee41c57359c234d1d66c) (clean once after a restart) applied to `iter.py`; Python curses TUI files (`log.py`, `tools/ui.py`) vendored as non-core only |
| Omega | `singnet/Omega` `94d7b9a2e1ef6b5873aee764ca1ef16de8dcd943` |
| Canonical call schema | `modes/protocol/ToolCalls.module`; exact digest recorded in each runtime adapter ledger |
| Omega reference evaluator | PeTTa v1.0.4 `7037f4c2ad378c52fc328004fe216d5118b674f0` |
| Current CeTTa runtime | [CETTA_REF](../CETTA_REF), published on [cetta-ours](https://github.com/godelclaw/CeTTa/tree/cetta-ours); the installer builds this engine and its services together |
| Original CeTTa core qualification | `godelclaw/CeTTa` [`9a535530`](https://github.com/godelclaw/CeTTa/commit/9a5355309c57d94e99e5a279e088b69cbe4486d8), branch `qualify/upstream-core-tests-20260930`, with `src/library_proc.c` text-boundary support |
| Lean models | `godelclaw/MeTTapedia` [`214423a38f`](https://github.com/godelclaw/MeTTapedia/commit/214423a38f062b746907e2652883f0887a2bc39e), `lean/pettaclaw/` on `main`; upstream `main` is merged there while `goertzel/proofs` remains separate |
| Offline core implementation | `modes/iter/`, `modes/omega/` and `modes/conformance/` in this repository |
| Production mode integration | Runtime `main` |

The per-mode `upstream-manifest.json` lists **every tracked upstream file**, its
classification, whether it is vendored, and its digest or exclusion reason.
The vendored bytes are unchanged. Upstream's Python files are no longer vendored
here; the manifest keeps their digests, and they remain at tag
`omega-port-2026-12-09`. MIT and Apache licenses remain beside the respective
upstream copies.

### Iter task retention

The native port also includes the task-retention changes from
[Iter #24](https://github.com/patham9/iter/pull/24). The manifest records
the later commit for the vendored prompt. New instances receive its
verification instruction. Existing prompts stay in place.

Iter keeps up to 100,000 characters per tool output by default.
`RETURN_VALUE_PRESERVE` defaults to that limit plus 100 characters for
the step label. After the message-count cut, `MAX_EXPERIENCE_CHARS`
(default 1,000,000) limits the serialized working history by dropping
the oldest messages. The last message survives the size cut. Leading
tool results with no corresponding call are removed.

The native checkpoint also keeps the last ten incoming messages and
successful sends combined. Only entries evicted from working history
return to the model, with the original user or assistant role. In managed
mode a successful send means queued. This tail and the system prompt are
outside the history budget. The launcher defaults `DYNAMIC_TIMEOUT` to
180 seconds for Iter components. The shared provider transport retains
its own timeouts. The original qualification below covers the base pin.

## Differential qualification against upstream

The offline qualification runs these modes beside upstream's own Python and the
PeTTa reference evaluator. It needs upstream's Python, the vendored copies and
the Python fixtures, which left `main` after tag `omega-port-2026-12-09`; check
out that tag to run it. On `main` the modes are checked by their native tests
and the release gate. At the tag, using the pinned reference and the
corresponding CeTTa and Lean branches above, set the paths for your own
checkouts and interpreter:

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

Iter's entrypoint is `(iter:start)` in `iter/core.metta`. The host selects an
isolated working directory containing `prompt.txt`, `tools/`, `channels/`,
`memory/`, `transformations/` and `experience.json`. MeTTa owns control flow,
retry selection, dispatch policy, cleanup boundaries, checkpointing and pacing.
`host_cetta.metta` owns JSON and filesystem adapters. Tool workers execute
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

Iter uses OpenAI-style chat messages, `tool_choice="required"`, native tool-call
IDs, reasoning fields and finish reasons. Plain text is marked undelivered;
no-call replies trigger temporary retries. Calls are capped before dispatch,
and dispatch uses the loaded implementation snapshot, independently of schemas
modified by transformations. Budget exhaustion continues the current task;
`nop` anywhere in the batch starts a new burst after polling.

Omega sends structured messages, schemas, token and reasoning limits and
receives ID-bearing calls. The canonical module theory keeps provider JSON,
Omega's Python objects and MeTTa dispatch as explicit projections rather than
one format silently becoming the others. Provider exceptions are contained as
an empty response by current upstream. Context is assembled before receiving
input; the signed loop counter decrements even while idle; wake comparison is
strict.

## Divergence and add-on ledger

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

## Lean boundary and source references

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

The recorded qualification command exited zero. Reproducing it creates a
`qualification.json` with each stage's result, the evaluator digest and the
toolchain. Keep that receipt with the tested source revisions. The claims apply
to the listed adapters and scenarios, with the host assumptions stated above.

`launch_native.sh`, `runtime_host_cetta.metta` and the native provider and
channel modules implement mode startup and integration. The tests above use
local provider peers. Credentials use scoped host aliases. Keep generated
traces, state and build outputs in your own runtime or verification directories.
