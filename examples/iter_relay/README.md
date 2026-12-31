# Iter in Relay

A clock limit and a retained `nop` both make Iter pause. Only one starts a
fresh burst. With no new input, will Iter keep working on the same task?

One fast step counts a completed autonomous turn. Several tool calls in a
batch still count as one step. Asking again for a missing tool call happens
within that same turn. At the limit Iter waits for input and resets the
counter. A retained `nop` also asks Iter to select a new task on a quiet poll.

[Iter.metta](Iter.metta) is a resumable controller. It asks the actual
[Iter.module](../../modes/iter/Iter.module) for the next decision and can
inspect the derivations before committing. A separate [host](../iter_native/host.py)
can supply a model and tools. The regular GödelClaw launcher is unchanged.

## Try it

Run from this directory after [building CeTTa](../../README.md#get-started).
The launcher uses `CETTA_BIN`, then `CETTA_ROOT/cetta`, the repository's
`.runtime/cetta/cetta`, or `cetta` on PATH. Use the build at [CETTA_REF](../../CETTA_REF)
with its matching library. The launcher uses Python 3.10+ and the standard
library. The first call loads the guest theory and may take a little time.

```sh
./run study
./run changed
./run swapped
./run conflict
```

These four commands need no credentials, provider or C example build.
The last three edit a private copy of the rules for that run. Open
[index.html](index.html) locally to explore the recorded observations.

| Run | What decides a fresh burst? | What does the proof check say? |
|---|---|---|
| `study` | A retained call named `nop`, even if rejected | The primitive rules and the tested handoffs agree |
| `changed` | Any pause, including the clock limit | The `Finish` rule disagrees |
| `swapped` | The clock alone | Both primitives agree, the returned continuation disagrees |
| `conflict` | Two answers for a retained `nop` at the limit | Both witnesses replay. No save is issued |

### Where the decision happens

```text
Input User  →  AskFor Direct  →  Calls  →  RunTools
                                             │
                               Retained (Nop Read), at limit
                                             ↓
                              Invoke Nop  →  Invoke Read
                                             ↓
                          Save Rest On On  →  Poll  →  Select
```

Run `./run steps` to include a retry and see the continuations. Or run
`./run repl` and give two different replies to the same suspended request.

```metta
!(include "Iter.metta")
!(bind! &p (advance (start) (Input User)))
!(advance &p Length)
!(advance &p Calls)
```

The first answer requests a concise retry. The second offers a batch.
Neither exploration executes a tool. [Driver.module](Driver.module)
exposes one instruction or layout step as a judgment. [Kernel.metta](Kernel.metta)
supplies the imported source explicitly and collects its answers. The
controller requires one complete decision. In the conflict experiment
the last tool result has already arrived when the controller stops.
Stopping at this boundary cannot undo an effect.

To run the study directly, set `CETTA_BIN` to the executable and use

```sh
"$CETTA_BIN" --quiet --lang relay \
  --relay-text driver Driver.module \
  --relay-text rules ../../modes/iter/Iter.module study.metta
```

## What Relay proves

* `./run foundations` checks [dependent types and HOTG sets](../../proofs/README.md#two-proofs-of-the-same-turn)
  side by side. Both cover a new user task followed by a retained `nop`
  in the same turn. Add a [MeTTapedia](https://github.com/godelclaw/MeTTapedia/tree/fba6558a71d2966a642b1ca261aa1b6ee032bd06/megalodon/iter)
  checkout as the next argument to check the original five Megalodon
  documents and the additional Relay conclusions.
* `./run proofs` checks the [batch proofs](../../proofs/Iter.metta) and
  [two extensions](Law.metta). For every finite list of retained names,
  split anywhere, one bit records whether the prefix contained a `nop`.
  Scanning the remaining names from that bit gives the same fresh-burst
  decision as scanning the whole list.
* `./run impossible` checks [why no function of pace alone can always
  recover freshness](no-decoder.metta). At the limit both inputs give
  `Rest` but one requires `Off` and the other `On`.
* `./run claims` asks the active guest to replay evidence at a claimed
  endpoint. A rejected witness only rules out that particular justification.

The induction is about the pure functions. The connection to execution
is a finite check. For all four bit pairs, Relay compares `Tally` and
`Finish` with their normalized definitions. It also runs one- and two-call
batches from a user request through the actual `Execute` continuation to
`Save`. Swapping the arguments in `RunCalls` passes the first comparison
and fails the second. File I/O, arbitrary host implementations and restart
safety are outside the proof.

[Learning.metta](Learning.metta) tries three supplied explanations. It
asks about the two cases where they agree, then separates them and tests
a prediction if one explanation remains. The four measured rows are
checked against the current guest. The experiment supplies the candidate
family, intervention policy and proof terms.

`./run routes` tests which observations suffice to reuse a prompt direction.
A user task takes precedence. With no user task, a fresh burst selects a
task. Otherwise the current mode matters too. Across 144 ordered pairs
of states, 40 reuses agree with a fresh evaluation. Reusing the direction
still requires capturing new input and rebuilding the request.

### Resuming after a rule change

A sender stops at `RunTools`. It also saves a second example midway through
`[nop, other]`, with the clock full and the last result outstanding. The
[test harness](handoff.py) passes those two printed values to fresh CeTTa
processes. [Relay](Handoff.metta) resumes them under each edited theory,
using scripted tool results. No model requests or actual agent tools run.

```sh
./run handoff
# Optional independent check. METTAPEDIA points to the repository root.
./run handoff "$METTAPEDIA"
```

The second command uses the Lean toolchain in the
[matching MeTTapedia checkout](https://github.com/godelclaw/MeTTapedia/tree/97b7bfae1b917681b4eb156a234333699e3f57c8).
It builds the small controller dependency chain in a temporary directory.
The [Lean reader](../../modes/conformance/IterRevision.lean) gets the
observed tables without Relay's verdicts and computes its own witnesses.

| Receiving rule edit | What happens? |
|---|---|
| Swap the two arguments passed to `Finish` in `RunCalls` | The old function keeps the old order. A newly produced function gives different answers. |
| Select a new task at any pause | The change is visible only with a full clock and no retained `nop`. The outstanding result still gives a fresh burst. |
| Remember only the last name | From a clear start, every one-call test passes. The shortest failure is `[nop, other]`. The saved mid-batch example now pauses without starting a fresh burst. |
| Give two conflicting answers for `nop` at the limit | The full-clock table is unresolved. The pending invocation stops without a save. |

The received function captures its argument order. It still uses the
receiver's rules to tally calls and interpret `Finish`. For each clock
flag, Relay checks all four tally entries and both endings and replays
their derivations. When these yield a deterministic table, it tries
suffixes in order of length against the dependent functions. For two
deterministic one-bit tables, agreement on the empty suffix, two single
calls and four pairs implies agreement on every finite suffix.
[The proof](https://github.com/godelclaw/MeTTapedia/blob/97b7bfae1b917681b4eb156a234333699e3f57c8/lean/mettapedia/Mettapedia/Machines/IterRevision.lean)
allows changes to both tally and finish.
A first difference longer than the remaining call allowance is unreachable.
An immediate difference has length zero. For instance, with one slot left
the last-name edit preserves a clear start. It can already lose a
previously retained `nop` on the next ordinary call.

### Checking the open stream

[BatchStream.module](BatchStream.module) has two reading states
(`Clear`, `Seen`) and three saved outcomes (`More`, `Limited`, `Fresh`).
[Stream.metta](Stream.metta) checks the eight named edges against the
loaded rules and continuation. CeTTa and Relay replay evidence for each
verdict. To run just this check directly from this directory, use

```sh
"$CETTA_BIN" --quiet --lang relay \
  --relay-text driver Driver.module --relay-text rules ../../modes/iter/Iter.module \
  --relay-text page BatchStream.module prefixes.metta
```

Once a `nop` is seen, every later save starts a fresh burst. That claim
fails from `Clear`, although a fresh burst remains possible. An unlimited
source could keep sending calls forever, so unconditional completion fails
in this open model. The real batch has a call cap. The last-name edit
changes one edge, invalidates the old safety certificate and produces a
refutation on the updated graph.

[The Lean projection](https://github.com/godelclaw/MeTTapedia/blob/97b7bfae1b917681b4eb156a234333699e3f57c8/lean/mettapedia/Mettapedia/Machines/IterStream.lean)
preserves steps in both directions for arbitrary finite prefixes. It
transfers safety, possible reachability and forced reachability for
properties visible in the five states. The proof concerns the batch
decision. A recipient that also needs to issue a fixed list of calls
must retain the remaining work. These checks do not certify external
effects, arbitrary edits to the host, or crash recovery.

### What carries over to GödelClaw?

Check the effect of resuming the function that the running loop actually
returned. In a [checked task](../../modes/conformance/live.tcalc), the
same `nop` pauses Iter, but GödelClaw keeps focus until the independent
check passes. The [live-loop replay](../../modes/README.md#run-the-live-loop-in-transform)
feeds a failed check into that continuation, sees the same task continue,
then supplies a pass. That policy belongs to GödelClaw and stays out of
the upstream comparisons.

## Compare both upstream branches

Set `ITER_REPO` to a local Git checkout of
[patham9/iter](https://github.com/patham9/iter) containing both pinned commits.
The checks read the objects directly and verify their digests.

```sh
./run test
./run metta "$ITER_REPO"
./run python "$ITER_REPO"
# Or compare both references, including the difference in default pacing.
./run compare "$ITER_REPO"
```

| Behavior | [MeTTa branch](https://github.com/patham9/iter/blob/62f3b96ef89a4ad1f5abefc479d21435861d4d3a/iter.metta) | [Python branch](https://github.com/patham9/iter/blob/d207c43eed3b41888cb9ad48d1bb057b2f2a9a4c/iter.py) |
|---|---|---|
| Nonempty input | Starts a user task | May be a background notice |
| Fast-step pause | 50 | 20 by default |
| Retained calls | First 10 | First 10 by default |
| History count | At 30 keep 20 | At 100 keep 30 by default, plus a character budget |
| Restart | Load experience and start fresh | Restore saved loop state and pending input when available |

The [MeTTa adapter](MeTTaInputs.metta) accepts text and checks the clock
after incrementing it. The [comparison](references.py) runs the pinned
input and batch decisions on eight input cases and 24 batches, including
`nop` at positions ten and eleven. It also compares three ordered prompts
against the unchanged `LLMLoop` with [scripted ports](../../modes/conformance/iter_ports.metta).
The outer MeTTa loop, its foreign calls and its restart policy are outside
this fixture.

Eight more trials join input, clock update and retained call before
observing the next quiet poll. They compare the running Relay ports
against the dependent decision and counter, then the two upstream
branches at a common limit of 50. With their own defaults the branches
differ on four of the original 24 batch cases.

The [provider check](Providers.metta) compares six guest decisions
with Relay's typed routing function. Both upstream branches handle
fallback in `utils.py`. With scripted transport, each goes through
27 combinations of primary status, backup status and configuration.
The host comparison also checks which payload survives two exceptions.

Six count cuts exercise the MeTTa drop functions with supplied lengths
and the [dependent window](../../proofs/Window.metta). Python agrees on
the five positive cuts. For four user rows and zero retention it keeps
all four because `experience[-0:]` selects the whole list. The mathematical
cut keeps none. The test records the difference. Its small text rows
fit comfortably within the Python character budget.

The Python comparison needs the OpenAI client. It runs both loops with
a local scripted streaming provider, using the [same test](../iter_native/compare.py).
It compares nine requests and three checkpoints after normalizing timestamps.
The fixture deliberately sets short limits to exercise pauses and restarts.
These comparisons measure protocol behavior, not model performance.

## Run with a provider

[Ports.metta](Ports.metta) and [bridge.py](bridge.py) connect Relay to
the Python example's I/O. Only constructor labels cross the Relay pipe.
This path uses the Python branch's settings and persistence. The host
builds the prompt from the module's plan, runs the tools and performs I/O.
It needs `stdbuf` and the OpenAI client. `./run operations` compares all
37 operations on the [shared tape](../iter_native/observations.in), including
five complete request plans.

The example tools have the permissions of the account running them.
Use a trusted endpoint and a new working directory in a disposable environment.

```sh
python3 ../iter_native/prepare.py "$ITER_REPO" "$JOB"
BASE_URL=http://127.0.0.1:8080/v1 LLM_MODEL=my-model INIT_WAIT=0 \
  ./run live "$JOB"
```

Use Ctrl+C to stop. Repeat the last command with the same directory to resume.
