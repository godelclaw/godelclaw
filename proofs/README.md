# When can the agent move on?

A retained batch contains two calls, `nop` followed by `read`. The first call
was rejected. The clock reaches its limit. What happens next?

* **Iter** pauses and marks the burst finished. On a quiet poll it
  selects a new task. It counts the retained name, even on a rejected call.
* **GödelClaw with `--until`** keeps the pause and the clock reset,
  keeps the task in focus and requests an independent check.

Both cases end in a pause. A log that records only pauses loses the
distinction. Try the [two runs](../README.md#run-upstream-iter-as-a-gslt)
or check the proofs below.

## Prove a whole turn

From the repository root, [build CeTTa](../README.md#get-started) once.
These commands use the [pinned engine](../CETTA_REF) and need no model,
credentials or Lean installation.

```sh
./scripts/build_cetta.sh
cetta=./.runtime/cetta/cetta
"$cetta" --quiet --lang relay \
  --relay-text trace modes/conformance/IterTrace.module \
  --relay-text source modes/iter/Iter.module proofs/Turn.metta
```

Expect `[(Turns (Ordinary True) (Nop True))]`.
[Turn.metta](Turn.metta) asks for paths between states in
[IterTrace.module](../modes/conformance/IterTrace.module), which imports
[Iter.module](../modes/iter/Iter.module). The input is a user task, a
truncated reply, a retry with a tool call, a full clock and a quiet poll.
Only the retained name changes.

```text
                     ordinary call  ->  Continue  Focus
User -> retry -> call
                     nop            ->  Select    Auto
```

Relay finds a derivation and checks it again for each path. The same
evidence must fail if the next prompt is swapped. This proves two paths
through the rules. The observations come from the example.

### What survives a rule change?

[Revision.metta](Revision.metta) edits the source in memory. A truncated
reply now asks for an ordinary retry instead of a shorter response.
Both versions still reach `Continue Focus` on the next quiet poll.

```sh
"$cetta" --quiet --lang relay \
  --relay-text trace modes/conformance/IterTrace.module \
  --relay-text source modes/iter/Iter.module proofs/Revision.metta
```

| First reply | Replay the original proof after the edit | Find and check a new proof |
|---|---|---|
| `Length` | Rejected | Checked |
| `Empty` | Checked | Checked |

The `Length` proof used the changed rule. The `Empty` proof never
needed it. Comparing the final prompt alone would miss this difference.

## Run the induction proofs

The following checks cover batches and histories of arbitrary finite length.

```sh
"$cetta" --quiet --lang relay proofs/Iter.metta
"$cetta" --quiet --lang relay proofs/GodelClaw.metta
"$cetta" --quiet --lang relay proofs/History.metta
```

Look for `Checked` on all five Iter laws, both host laws and `exact-cut`.
A missing result or `InvalidSignature` is a failure. The first example
prints `Boundary Rest Off On` and `Boundary Rest On On`. The fields
are pace, start a fresh burst, and reset the clock.

## Proofs about Iter

[Iter.metta](Iter.metta) is an executable Relay definition of the batch
decision. The proofs use the very same `scan` and `decide` that the
examples evaluate. Its input has **already passed the call cap**.
`On` records a call named `nop`. `Off` covers every other name.

| What can we conclude? | Proof and scope |
|---|---|
| A later call cannot erase a retained `nop`. | [`stays-on` and `nop-anywhere`](Iter.metta#L38-L76) cover arbitrary prefixes and suffixes, with either value of the clock flag. |
| A batch can be split anywhere. | [`resume`](Iter.metta#L54-L64) gives the same flag after resuming from the prefix summary as after scanning the whole batch. |
| Exactly one bit of the prefix matters for pacing. | [`sufficient` and `necessary`](Iter.metta#L78-L115) show that two prefixes give the same decision for every common suffix and clock flag **if and only if** their flags agree. An empty suffix already distinguishes opposite flags. |
| Cutting a transcript removes just the leading tool results left at the cut. | [`exact-cut`](History.metta) proves this for Relay's `skip-tools` with arbitrary payloads. The first ordinary message and everything after it survive intact. The proof assumes a cut has been chosen. |

For example, `[nop, read]` and `[read, read]` end with the same call.
Remembering only that last call gives the wrong answer for one of them.
The bit summarizes this decision only. A transcript still needs the
call IDs, outcomes and message order.

The separate [Lean model][behavior] connects these observations to more
of the [pinned Python loop][python]. [`tally_names`][names] relates the
fold to a search over names. [`ignored_suffix` and `outcome_blind`][cap]
explain why a `nop` **beyond** the cap cannot count, and why changing
only tool results makes no difference. [`focus_since_task`][focus] assumes
no newer user input. [`fast_bound`][pace] bounds completed cycles without
a pause or new task, with no bound on provider calls or wall time.

### Does the returned function use the proved arguments?

[Iter in Relay](../examples/iter_relay/README.md#what-relay-proves) checks
the general split-batch result and the limits of observing pace alone.
Run `./run swapped` in that directory. The experiment keeps `Tally` and
`Finish` intact but changes `RunCalls` to return a function that passes
the clock where the retained-name bit belongs. Checking just the two
tables would miss it. [The handoff check](../examples/iter_relay/Law.metta)
runs actual batches until the controller proposes saving the decision.
These are finite checks connecting the implementation to the induction.

### Which edits preserve a suspended batch?

Run [the handoff experiment](../examples/iter_relay/README.md#resuming-after-a-rule-change)
to compare a saved function with one created after an edit.
The [Lean reader](../modes/conformance/IterRevision.lean) checks whether
the receiver agrees with the original pace, fresh-burst flag and clock
reset for every remaining list of retained names up to a given cap.
It takes a deterministic one-bit transition table and two final
observations at a fixed clock flag.

* [`difference_none` and `difference_shortest`](https://github.com/godelclaw/MeTTapedia/blob/97b7bfae1b917681b4eb156a234333699e3f57c8/lean/mettapedia/Mettapedia/Machines/IterRevision.lean)
  give a complete comparison and a shortest counterexample of at most
  two names whenever the tables differ from the chosen starting states.
* [`safe_iff`, `may_iff` and `must_iff`](https://github.com/godelclaw/MeTTapedia/blob/97b7bfae1b917681b4eb156a234333699e3f57c8/lean/mettapedia/Mettapedia/Machines/IterStream.lean)
  transfer the three [open-stream checks](../examples/iter_relay/README.md#checking-the-open-stream)
  between finite prefixes of arbitrary length and a five-state graph.
  Relay separately checks the actual graph edges and finite evidence.

The bridge from the running program to these mathematical inputs is a
test. Neither the Relay evaluator nor its serialization is verified by
the Lean theorems.

### Two proofs of the same turn

A user arrives when the counter is one step from its limit. Iter
resets the counter, asks the model and gets a retained `nop`. Does
it wait? **Yes.** Resetting the counter only clears the clock as a
reason to wait. The call still ends this burst.

```sh
./examples/iter_relay/run foundations
# Also check the Megalodon sources in a separate MeTTapedia checkout.
./examples/iter_relay/run foundations "$METTAPEDIA"
```

The first command runs these two files directly under Relay. To see the
proofs without the Python launcher, run them from the repository root.

```sh
"$cetta" --quiet --lang relay proofs/Foundations.metta
"$cetta" --quiet --lang relay proofs/IterSets.metta
```

For concrete values, run [Pacing.metta](Pacing.metta),
[Checkpoints.metta](Checkpoints.metta) or [Truth.metta](Truth.metta)
in place of `Foundations.metta`. The examples evaluate three turns,
recover a committed user, assistant and tool row after a partial turn,
and count two successes and four failures in opposite orders.

1. **Dependent types.** [Pacing.metta](Pacing.metta) defines a countdown
   for a positive limit. At limit 50 the initial countdown is 49.
   `same-turn` covers a retained `nop` anywhere in the batch on a user
   turn. `bounded-fast-run` counts the autonomous turns before the wait
   if input and `nop` stay absent. Its index counts completed turns.
2. **Sets.** [IterSets.metta](IterSets.metta) treats entire sets of
   turns at once. Let N mark retained `nop` calls, U new user tasks
   and L turns that would hit the old limit. The wait set is
   **N ∪ (L ∖ U)**. On U, waiting is equivalent to membership in N.
   For quiet turns, the same nonempty pause set L can arise with
   N empty or N = L. The two interpretations give different fresh
   bursts. Each of five HOTG proof articles must replay at its own
   conclusion and fail at `Falsehood`.

The connection is pointwise. `turn-marks` proves that the decision made
by the typed function has the predicted wait and fresh bits for every
input, countdown and retained-name bit. The set proof works with arbitrary
sets of turns. Neither proof assumes the other as an axiom.

The [dependent checks](Foundations.metta) name 58 results, including
supporting lemmas and the existing `exact-cut`. Five deliberately wrong
predictions must fail specifically because the endpoints differ.

| What else does Relay check? | What is represented? |
|---|---|
| [Evidence](Truth.metta) | Rational odds coordinates round-trip and negating twice is the identity. Processing two batches of binary observations in either order gives the same exact counts. The historical four-decimal scorer can distinguish them. |
| [Cleanup](Cleanup.metta) and [startup](Startup.metta) | An untouched recent suffix survives. After removing orphan results, a length-based cleanup is stable across a second startup if the two cleaners are idempotent. This is a pure policy. The running loops schedule cleanup by buckets. |
| [History](Rows.metta), [pairing](Pairing.metta) and [checkpoints](Checkpoints.metta) | A saved user row or complete assistant and tool block survives rollback of an arbitrary appended suffix. Pairing concerns adjacent roles. Tool IDs and filesystem durability are outside this model. The set proof uses indexed occurrences, while the list proof also preserves order. |
| [Caps](Caps.metta) and [windows](Window.metta) | Kept and omitted lengths sum to the original. A count cut retains at most its allowance and drops leading orphan results. At zero allowance this is different from Python's `[-0:]`. |
| [Transcript](Transcript.metta) | Keeping the last k rows after each chunk agrees with keeping them after concatenation, including k = 0. Rows are represented newest first in this file. |
| [Provider fallback](Fallback.metta) | At most two attempts per request. A refusal with a distinct backup uses the second result. If both calls throw, the first exception survives. The input already classifies the two providers as distinct or unavailable for fallback. |

With a [MeTTapedia checkout][iter-egal], the optional third check reads
all five Megalodon documents in Relay. CeTTa's Megalodon kernel checks
321 theorems over the Egal preamble. Relay builds additional closed proof
terms and checks the expected conclusions, including a contradiction from
each of the two wrong answers to the user-plus-`nop` example. The DTT and
HOTG files above independently cover selected properties. They share
CeTTa and do not translate every arithmetic lemma.

[Compare the programs](../examples/iter_relay/README.md#compare-both-upstream-branches)
for the finite checks linking these models to upstream behavior.

[iter-egal]: https://github.com/godelclaw/MeTTapedia/tree/fba6558a71d2966a642b1ca261aa1b6ee032bd06/megalodon/iter

## Proofs about GödelClaw

[AgentRuntime.module](../src/AgentRuntime.module) imports
[Iter.module](../modes/iter/Iter.module). The host decides whether to
keep a task open. [GodelClaw.metta](GodelClaw.metta) likewise imports
the Relay decision and applies `keep-task` afterward.

| What can we conclude? | Proof and scope |
|---|---|
| A checked task can pause without changing tasks. | [`checked-nop` and `checked-limit`](GodelClaw.metta#L10-L26) show that a retained `nop` and a full clock both give `Boundary Rest Off On` while a check is required. At the limit the boundary alone cannot reveal whether `nop` occurred. |
| Focus can survive repeated pauses. | [`after_finish`, `keeps_focus` and `resume`][checked] prove this in the Lean model of checked sessions. The [host](../src/project_task_cetta.metta) runs the operator's command. Its exit status is only as meaningful as the command. |
| Grants, charges and receipts have different roles. | [`conservation` and `issue_iff`][funds] count debits on successful finite runs and require the matching grant and credit. [`report_once`][report] rules out a second immediate report. They assume the host supplies the correct occurrence. |
| Pausing an operation requires more than the last receipt. | [`handoff_iff` and `compose_iff`][handoff] characterize what must cross the wait for every possible reply. The continuation, unspent funds and receipt history matter. [Restart accounting][restart] assumes the recorded model balance is restored. |
| A plan can pause between observations. | [`handoff`, `budget` and `append`][plans] bound the number of requests and preserve the trace on resumption. A terminal observation leaves no active request. |

## Check the turn rules with OSLF

The finite `TurnDecisions` theory includes the judgment that distinguishes
quiet polls and notices from new user tasks. These questions read the
[executable source](../modes/iter/Iter.module) directly. Each must return
`"answer":"established"`.

```sh
turn=modes/iter/Iter.module#TurnDecisions
"$cetta" --oslf "$turn" \
  '(everyOf Instruction (or (not (built Poll (is User) top top)) (and (dia top) (box (is (Prepare Direct Focus Reset))))))' \
  '(Poll User Off Focus)' 1
"$cetta" --oslf "$turn" \
  '(everyOf Instruction (or (not (built Poll (is Notice) top top)) (and (dia top) (box (not (built Prepare (is Direct) top top))))))' \
  '(Poll Notice On Auto)' 1
"$cetta" --oslf "$turn" \
  '(everyOf Instruction (or (not (built Response top)) (dia top)))' \
  '(Response Length)' 1
"$cetta" --oslf "$turn" \
  '(everyOf Instruction (or (not (built Finish (is On) top)) (and (dia top) (box (is (Boundary Rest On On))))))' \
  '(Finish On On)' 1
```

In order, a user task always takes focus and resets the clock, a notice
can wake the loop without starting a user task, every classified provider
reply has a next step, and a retained `nop` forces a fresh burst even at
the limit. Each `dia top` requires a step. Each `box` checks every possible
successor. Deleting a required rule cannot pass vacuously.

The last argument gives one transition. The `everyOf` quantifier ranges
over the whole instruction sort of the selected theory. On the recursive
`Loop` that enumeration is unbounded, so OSLF reports `suspended`. The
two paths above use explicit observations and remain checkable.

## Check a prompt and an edit

These are one-step checks on two concrete inputs to
[`Iter.module#Context`](../modes/iter/Iter.module). The first asks whether
an overflow selects the filename index and inserts a capacity warning.
The second asks whether a failed transformation keeps the previous
request and still visits the remaining plugin.

```sh
context=modes/iter/Iter.module#Context
"$cetta" --oslf "$context" \
  '(and (dia top) (box (built Recipe (is (Add Project (Add PromptFile (Add Channels (Add Descriptions (Add Names (Add Skills EndSections))))))) (is (Splice Base (AsUser Hint (AsUser ToolErrors (AsUser ToolLimit (AsUser TransformLimit (AsUser MemoryLimit (AsUser SkillLimit EndRows)))))))) top top)))' \
  '(Compose On)' 1
"$cetta" --oslf "$context" \
  '(and (dia top) (box (is (Applied Keep (RunEdit NoEdits)))))' \
  '(AfterEdit Off (Plugin NoEdits))' 1
```

Both should return `established`. The [test](../tests/unit/iteration_module.metta)
changes `Names` to `Contents` in the overflow rule and requires the first
answer to become `refuted`. These checks assume the host reports the
overflow and validation bits correctly. They cover the plan. The
[request comparison](../modes/README.md#read-iter-as-a-petta-program)
checks actual rendered messages on a fixture.

## Check the GSLT source and the running rules

```sh
"$cetta" --lang petta --profile extended --import-mode ancestor-walk \
  --no-results scripts/generate_iteration.metta
"$cetta" --quiet --lang relay \
  --relay-text source modes/iter/Iter.module \
  --relay-text runtimeSource src/AgentRuntime.module \
  --relay-text image src/iteration_rules.metta proofs/Replay.metta
```

Expect `ITER_RULES_CURRENT` followed by nine groups reporting `True`.
The first command recompiles the source in memory and compares the
results byte for byte with the [live program](../src/iteration_rules.metta)
and [prompt program and phrases](../modes/iter/context_rules.metta).
[Replay.metta](Replay.metta) uses the source texts and the live program
as separate inputs.

1. For every pair of flags to `Tally` and `Finish`, Relay evaluates the
   proved functions. It also checks the batch continuation for both
   settings of the host's check flag.
2. Relay finds a derivation in the relevant GSLT module and replays
   it at the claimed endpoint. The same derivation must fail at a
   different endpoint.
3. It runs the compiled Transform program with the corresponding
   permission, credit and history and checks the returned receipt.

This covers 16 batch transitions and five examples of polling, retry,
dispatch, requesting a check and charging a model call. Four further
paths follow `Live` to the next host operation. `Verification` checks
that a passing check stops the session and a failing one resumes the
given continuation. `Continuation` checks that `Length` yields a shorter
request and `Calls` yields a tool batch, including the functions that
resume them. The [scripted host](../modes/README.md#run-the-live-loop-in-transform)
exercises two successive turns of that same program.

The [shared path reader](Paths.metta) uses `guest:paths`. It checks the
judgment premises within each rewrite without preparing a separate
interface for querying judgments.
The [proof test](../tests/unit/iter_proofs.metta) runs all six examples,
including the revision experiment, with the supplied engine.

The deployed [adapter](../src/iteration.metta) runs Transform. Relay
and Lean are independent checks. The universal proofs apply to the
definitions in their respective languages. The [comparisons with Python,
Lean and plain MeTTa](../modes/README.md#optional-checks-against-the-mathematical-models)
and the replays above are finite. A general proof that compilation
preserves the source relation, faithful reporting of every external
event and exactly-once execution of tools remain open.

## A comparison with Pi-Lean

Pi-Lean [proves a rule about its shipped Lean function][pi-batch].
Its batch flag is true exactly when the batch is nonempty and every
finalized result requests termination. Iter asks whether **any retained name** is `nop` to decide
the next burst. These are different decisions on different inputs.

Pi-Lean also [checks call IDs in the transformed transcript][pi-history].
`exact-cut` only addresses the leading results. It cannot repair a
duplicate or missing ID inside the suffix. A related [information-loss
example][results] shows why even the number of calls and a flat list of
results can leave two possible groupings. Per-call lengths suffice
when the results stay in order.

[python]: https://github.com/patham9/iter/blob/d207c43eed3b41888cb9ad48d1bb057b2f2a9a4c/iter.py#L405-L444
[behavior]: https://github.com/godelclaw/MeTTapedia/blob/e9737e8cdb0e375a4517d63eaeb71253c57b53a8/lean/mettapedia/Mettapedia/Machines/IterBehavior.lean
[names]: https://github.com/godelclaw/MeTTapedia/blob/e9737e8cdb0e375a4517d63eaeb71253c57b53a8/lean/mettapedia/Mettapedia/Machines/IterBehavior.lean#L68-L74
[cap]: https://github.com/godelclaw/MeTTapedia/blob/e9737e8cdb0e375a4517d63eaeb71253c57b53a8/lean/mettapedia/Mettapedia/Machines/IterBehavior.lean#L157-L173
[focus]: https://github.com/godelclaw/MeTTapedia/blob/e9737e8cdb0e375a4517d63eaeb71253c57b53a8/lean/mettapedia/Mettapedia/Machines/IterBehavior.lean#L146-L155
[pace]: https://github.com/godelclaw/MeTTapedia/blob/e9737e8cdb0e375a4517d63eaeb71253c57b53a8/lean/mettapedia/Mettapedia/Machines/IterBehavior.lean#L175-L198
[checked]: https://github.com/godelclaw/MeTTapedia/blob/e9737e8cdb0e375a4517d63eaeb71253c57b53a8/lean/mettapedia/Mettapedia/Machines/IterBehavior.lean#L360-L410
[funds]: https://github.com/godelclaw/MeTTapedia/blob/e9737e8cdb0e375a4517d63eaeb71253c57b53a8/lean/mettapedia/Mettapedia/Machines/IterController.lean#L187-L207
[report]: https://github.com/godelclaw/MeTTapedia/blob/e9737e8cdb0e375a4517d63eaeb71253c57b53a8/lean/mettapedia/Mettapedia/Machines/IterController.lean#L208-L218
[handoff]: https://github.com/godelclaw/MeTTapedia/blob/e9737e8cdb0e375a4517d63eaeb71253c57b53a8/lean/mettapedia/Mettapedia/Machines/IterBehavior.lean#L461-L506
[restart]: https://github.com/godelclaw/MeTTapedia/blob/e9737e8cdb0e375a4517d63eaeb71253c57b53a8/lean/mettapedia/Mettapedia/Machines/IterBehavior.lean#L412-L424
[plans]: https://github.com/godelclaw/MeTTapedia/blob/e9737e8cdb0e375a4517d63eaeb71253c57b53a8/lean/mettapedia/Mettapedia/Machines/Intention.lean#L62-L90
[results]: https://github.com/godelclaw/MeTTapedia/blob/e9737e8cdb0e375a4517d63eaeb71253c57b53a8/lean/mettapedia/Mettapedia/Protocols/Agents/CallResults.lean#L47-L86
[pi-batch]: https://github.com/aws-samples/sample-minimal-lean-agent/blob/642ebb3282f7edf9b2e52e40a557e1824af61006/proofs/LeanAgentProofs/ToolCalls.lean#L91-L98
[pi-history]: https://github.com/aws-samples/sample-minimal-lean-agent/blob/642ebb3282f7edf9b2e52e40a557e1824af61006/proofs/LeanAgentProofs/Transcript.lean#L846-L858
