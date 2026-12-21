# How GödelClaw works

*System design · [Run GödelClaw](../../README.md#start) · [Follow the code](../../src/loop.metta)*

A GödelClaw test once printed its success marker after skipping two
checks. The test runner caught the discrepancy by comparing the names in
the test source with the names of the checks that actually ran.

Now imagine asking an agent to speed up its own test suite. Skipping
checks might give it a better time. **How would it know it had made
itself worse?**

GödelClaw is a MeTTa framework for agents that can carry a purpose across
interruptions and revise how they work. An agent can inspect a decision,
retrieve its sources and even write a program that changes what it will
see on its next turn. The design challenge is to preserve enough evidence
to tell whether the change helped.

## The idea behind the name

In Jürgen Schmidhuber’s [Gödel machine](https://arxiv.org/abs/cs/0309048),
the software can rewrite any part of itself, including its proof searcher.
The machine needs a proof, relative to its axioms and utility function, that
making a particular change now is better than continuing to search with the
current program. The cost of waiting for a better idea belongs in the
comparison.

GödelClaw asks a practical version of the same question. *What would
justify changing the way I work?* A different way to recall a conversation
can be tried and reconsidered. A change to the rule that acknowledges
messages needs a precise account of which messages could disappear.

Here, *proof-guided* describes an engineering practice. We isolate claims
small enough to prove, test where the implementation meets the model, and
measure the behavior we care about. GödelClaw has no universal utility
function, proof searcher authorizing every edit, or guarantee of optimal
self-improvement.

This leaves an important choice to the people and agents using the system.
Speed is easy to count. The value of an interruption, a remembered promise
or a well-timed silence depends on whom it affects. The architecture leaves
room to ask them.

## A core small enough to read

The ordinary [process core](../../src/weak_process_core.metta) fits here
in full.

```metta
(= (process-step (rooted $root $periphery) (success $next))
   (rooted $root $next))
(= (process-step $state failure) $state)
```

The root is a process label, `weak-process-core-v1`. The *periphery* holds
fields such as the active policy, remaining work budget, recent results
and a pending continuation. On success the step accepts a replacement
periphery and keeps the root. On failure it keeps the previous state.

This promise covers the in-memory transition. If a command sent a message
before the step failed, keeping the old state cannot unsend it.

A policy can introduce a new [state field](../../src/open_assemblage.metta)
without adding a case to `process-step`. The [policy](../../src/loop_policy.metta)
decides how to use it. The [turn loop](../../src/loop.metta) deals with the
world outside the state transition.

MeTTa lets a command travel as a value. Consider a timed continuation.

```metta
(rest 60 (shell "printf ready"))
```

The runtime can inspect the expression, save it and restore it after a
restart. Evaluating the inner command while saving it would run it a
minute too soon. The [rest tests](../../tests/unit/rest_commands.metta)
exercise this distinction.

## How a goal reaches the model

Follow the native `godelclaw` loop. Suppose a maintainer asks the agent
to find out why a replay sometimes loses a check.

```text
Incoming message, completed job, timer or heartbeat
                         |
                         v
                    Wake policy ---------> Wait
                         |
            +------------+------------+
            |                         |
            v                         |
     Compose a request                |
     * identity and instructions      |
     * history and current facts      |
     * available commands             |
            |                         |
            v                         v
     Model proposes commands     Due continuation
            |                         |
            +------------+------------+
                         |
                         v
                 Check and dispatch
                         |
                         v
             Record results and checkpoint
                         |
                         v
              Settle any prepared input
                         |
                         v
                  Continue or wait
```

**Wake.** The runtime can maintain state while the model is quiet.
A heartbeat can update attention and return to waiting. When the timer
above expires, the runtime can run the saved command and leave its result
for the next turn. This is the autonomic part of the design. An idle agent
can stay responsive without repeatedly asking a model whether anything
has happened.

**Attend.** If the agent adopts the investigation as a goal, it can record
the goal and put it in focus. The [attention graph](../../src/goal_attention_cetta.metta)
connects goals with memories. Memories used while the same goal stays in
focus can strengthen their links to it. Later activity can bring an old
goal back to prominence. Repeated access can also make a mistaken account
easy to recall. That is a reason to keep the original evidence within reach.

Focus tells the agent what it is working on. A declaration such as
`(goal-intent "reliability~.9 speed~.6")` says how one batch serves two
existing root goals. Each score stands on its own. Omitting a goal leaves
it unrated. A failed attempt can draw attention to a problem without
settling it. Rest and appraisal bookkeeping earn no work credit.

**Compose.** Goals reach the model as text. GödelClaw selects what to
show, then the model reads it alongside the conversation.
In [`turnRequest`](../../src/loop.metta), `loop:standing-text` supplies the
identity, instructions and notation. `loop:now` brings together the current
situation, context sources and recent results. `getSkills` advertises the
commands. The [request builder](../../src/turn_additions.metta) combines
them. A model sees the goal note through this interface. The graph itself
stays in the runtime.

The [standing facts code](../../src/standing_facts_cetta.metta) looks at
what the retained conversation already says. It can append a changed
goal note without repeating every stable fact. The optional appraisal
view updates individual lines. When the conversation starts afresh, the
reader needs the current view in full.

**Act.** The model might read a fixture, run a test, ask the maintainer a
question or rest. GödelClaw accepts structured tool calls or a MeTTa
command sequence, depending on configuration. Commands remain data until
dispatch. The dispatcher checks their shape and arguments, runs admitted
commands in order and records [receipts](../../src/effect_receipts_cetta.metta).
When the next move depends on the first result, the agent should
see it before issuing the second command. A failed command in a batch
can still be followed by the next one. The optional
[execution gateway](../../src/execution_gateway/README.md) runs selected
tools in workers.

**Commit.** The model can answer, a tool can run, and the task can still
be open. The loop saves the turn and checkpoints its successor before
acknowledging the input prepared for that turn. An external action
interrupted midway can leave an unknown outcome.
Checking what happened is safer than blindly repeating it.

## What the agent can change

| What changes | Mechanism | What carries forward |
|---|---|---|
| The work it has taken on | [Goals and focus](../../src/goal_views_cetta.metta) | A purpose, its current note and any blocker |
| What it can recall | [Memory](../../README.md#memory) | Searchable records, episodes and links to sources |
| What it expects | [Appraisal](../../src/appraisal_cetta.metta) | A forecast, its intended action and any later evidence |
| How it prepares a request | [Iter transformations](../../src/iter_process_policy.metta) | A MeTTa program applied to future requests |
| How a shared runtime works | [Source and release tooling](../../scripts/sync_instances.py) | A selected set of versioned files, separate from each instance’s private state |

The [identity files](../../src/identity_files_cetta.metta) belong to an
instance. Two agents can run the same release and bring different values,
relationships and histories to a conversation. The default
[soul](../../identity/default-soul.md) encourages curiosity, care and
independent judgment. An agent can follow a question for a while and then
let it go. Treating every interest as an unfinished obligation would turn
curiosity into a permanent backlog.

When agents work together, [mail](../../src/mail_cetta.metta) lets one
ask another for a review without sharing a conversation history. The
recipient can wake on arrival. Once the recipient commits the turn, it
can acknowledge the delivery. The review may still be open.

### Revising a prediction

An agent can be eager to try an idea and doubt it will help. The
[affect trace](../../identity/default-metadata.md) describes the agent’s
own appraisal of an exchange. The [optional forecast](../../README.md#appraisal-and-choice)
asks how likely an observable event is under each action.

```metta
(appraise "self" "reproduce_failure" "replay_fixture=.8 inspect_log=.3" "replay_fixture")
```

Suppose this returns forecast 1. The agent intended to replay the fixture,
but the maintainer then supplied a log. The agent inspected it and could
identify the fault without reproducing it. The original question still
has a precise answer.

```metta
(appraisal-note "self" "reproduce_failure" "observed" "0" "log-L42" "1/inspect_log")
```

The next update in the model’s context names the action taken.

```text
Δ1 inspect_log self/reproduce_failure=0 observed#log-L42 p=.3 err=-0.3
```

The signed error is the observed outcome minus the forecast, `0 − .3`.
The estimate for `replay_fixture` remains untested. The investigation may
have succeeded even though the predicted event did not occur. This is why
the system keeps the goal, forecast, intention, action and result distinct.

An agent can also keep separate notes about itself, another participant
and their interaction. A guess cannot overwrite a report. A source
reference is the caller’s attribution and can be checked against the
record. Missing feedback stays unknown. The working view holds eight
notes and eight forecasts. These records can inform the next choice
without changing the model’s weights.

### Revising how the next request is made

Suppose a summary drops the name of the failing test. For a single
investigation, a task note may be enough. If the loss recurs across
projects, the agent has a reason to change how it prepares requests.
With Iter transformations enabled, it can use `iter-transform-write` to
write a MeTTa program that receives and returns a view of the request.
The new source becomes eligible at the next request capture.

The [transformation runner](../../src/iter_process_cetta.metta) takes a
snapshot of the sources in filename order. Each runs in a fresh evaluator
process. The [ordering test](../../tests/unit/iter_process.metta) captures
the idea in three files. The first adds a message, the second fails, and
the third adds another message. Both additions survive. The agent can see
which transformation failed and disable it.

The distinction between an instruction and a mechanism matters here.
A reminder asks a model to preserve a test name. A transformation can
carry that name into the next request every time the relevant data is
available. Either can be wrong. Treat transformations as executable code.
Fresh processes alone provide no security sandbox, and ordinary file
tools can write directly where permitted.

The corresponding experiment is simple. Interrupt an investigation,
resume it with and without the transformation, and check whether the
agent can reopen the right fixture. Count wrong files opened and extra
model calls as well as successes. A longer summary might help. A single
stable reference might do better.

## What makes a change worth keeping?

Return to the replay that printed success. A malformed affect value reached
a function expecting a number. The evaluator returned no answer on that
path. Two assertions were never reached, yet the end marker still printed.
The [unit runner](../../scripts/test_units_cetta.metta) compared the names
of required checks with the checks that ran. The
[repair](https://github.com/godelclaw/godelclaw/commit/30897e45c685742abbac5ba403d8531db0c5e573)
preserves the error before arithmetic can discard it. The
[replay](../../tests/unit/goal_stack_replay.metta) checks both the answers
and the files left behind.

Some questions admit a stronger answer. Suppose message 41 is in the
request and message 42 arrives while the model is working. Finishing the
first turn must leave 42 pending. [`InputBatch.lean`](../../verification/InputBatch.lean)
proves that property for a fresh event identity in a small model. It also
shows why a retry that always reuses an old snapshot can get stuck. The
host still has to supply stable identities, preserve order and report
history commits correctly.

You can check the model independently from the repository root with
Lean 4.33.1. No running agent or model account is needed.

```sh
lean +v4.33.1 verification/InputBatch.lean
```

The same discipline applies to motivation. Suppose a tutor wants a learner
to find a solution **and** enjoy the search. Each may happen half the
time. They could happen together every other time, or never together at
all. [JointAppraisal](https://github.com/godelclaw/MeTTapedia/blob/448f3cf7aa3f82292e70068c81d34ad32b6aacb4/lean/mettapedia/Mettapedia/CognitiveArchitecture/JointAppraisal.lean)
makes precise when separate forecasts suffice and when their interaction
can change the decision. Choosing what matters remains a judgment.

## Where to explore

* **Change the loop.** The native loop has a coding preset. The
  [mode guide](../../modes/README.md) covers the separately maintained
  Iter and Omega loops. The model, the cognitive loop and the evaluator are
  separate choices. Each mode has its own assumptions about pacing and state.
* **Find a source.** With hierarchical memory enabled, `memory-find`
  searches episode text and `memory-open` follows a record ID. With
  embedding-backed recall, `query` can surface a related memory even when
  the wording has changed.
* **Change what survives a pause.** [Evidence handoffs](../evidence-handoffs/README.md)
  put the version a claim was based on beside the version available on
  resumption. A reader can see what needs another look.
* **Compare implementations.** [Shadow evaluation](../../README.md#compare-two-releases-with-shadow-evaluation)
  runs paired releases on the same input. Try to make the candidate fail
  in a way that a simple success counter would miss.

The framework descends from [MeTTaClaw](https://github.com/patham9/mettaclaw).
It runs MeTTa through [CeTTa](https://github.com/godelclaw/CeTTa) and draws
on [MeTTapedia](https://github.com/godelclaw/MeTTapedia) for formal models.
The ambition is an agent that can improve its own practice while remaining
able to explain what changed, who it was meant to help, and how anyone
could tell.
