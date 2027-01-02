# When should an agent try again?

A build fails because its cache is disabled. Next time, an unrelated
file has changed. Is the old failure still useful? What if the cache
came back, or the new task can proceed without it?

The [Lean model](https://github.com/godelclaw/MeTTapedia/blob/5638189481d8426707d22d874f3957817d2274c2/lean/mettapedia/Mettapedia/CognitiveArchitecture/RecurringDecision.lean)
keeps the first successful **or inconclusive** check in a fixed order.
It permits skipping a pure check only when the old diagnosis still
establishes failure for this goal, this action and this snapshot. The
result can change if any of those assumptions fails. A low goal share,
a similar task description or an earlier failure alone cannot rule an
action out.

These experiments use disposable projects and synthetic questions.
They leave the running agents, goal scores, choice of model and Iter
rules alone. Run the shell examples from the repository root with the
CeTTa build identified by [CETTA_REF](../../CETTA_REF). The scripts use
`CETTA_BIN` or the repository's installed runtime.

## How much work can a diagnosis save?

```sh
experiments/recurring/run 1
experiments/recurring/run 3
```

[builds.metta](builds.metta) attempts three routes in order, Cached,
Direct and Portable. Each attempt runs a C11 compiler with
`-fsyntax-only` on [build.c](build.c). The **Build** goal requires the
native feature for the first two routes. **Inspect** can do without it.
Only Cached needs the cache. One observation is unavailable. The right
response then is to leave that check open. Each run asserts its counts
and prints a row per visit with the choice, checks spent and elapsed
nanoseconds. Header preparation is outside the timer.

There are 13 visits, 12 with a preferred passing route. We score that
route, so accepting a working but needlessly worse fallback loses a point.

| What informs the next attempt | Preferred with one check | Preferred with up to three | Calls with up to three | Preserves uncertainty |
|---|---:|---:|---:|:---:|
| Fresh, always start again | 4/12 | 12/12 | 24 | yes |
| Never retry a failed goal and route | 5/12 | 8/12 | 16 | no |
| Whole, match every input including the note | 5/12 | 12/12 | 23 | yes |
| Reason, recheck just the relevant blocker | 10/12 | 12/12 | 16 | yes |
| InspectAll, read both flags directly | 12/12 | 12/12 | 13 | yes |

All arms spent 13 calls at the one-check allowance. Reason saved a
third of the compiler calls at the larger allowance. InspectAll did
better because we gave it the complete rule for recognizing disabled
features. **When a cheap current check suffices, use it.** Counting
compiler calls alone cannot establish a wall-clock gain.

[recall.metta](recall.metta) uses GödelClaw's
[file version reader](../../src/handoff_evidence_cetta.metta).
A compiler diagnostic identifies a necessary feature. The fixture
keeps one failed version per feature. An unrelated change preserves
the evidence, a new version reopens the route, and a missing version
cannot exclude anything. The headers are fixed during a visit. For a
mutable project the observation and the check would need to refer to
the same snapshot. These two fixture diagnostics are the only evidence
we use to infer a disabled feature.

## Can the next run see what happened?

```sh
experiments/recurring/session
```

[session](session) runs a fresh copy of the tracked GödelClaw launcher
from `HEAD`, a loopback [provider fixture](../../tests/fixtures/native_http_peer.c)
and an actual compiler. Each visit starts a new process with the same
state directory for that arm, one model call, and a separate `--until`
check on the selected route. The project changes every time. The cache
is disabled twice, then enabled.

The fixture gets the old diagnostic and the current version from the
incoming request. It can choose only between two literal shell calls.
Ignoring the observation gives Cached → Cached → Cached, with exits
3, 3, 0. [Using it](from_request.metta) gives Cached → Direct → Cached,
with exits 3, 0, 0. Exit 3 means the call allowance ran out. This checks
transport across restarts and the supplied decision rule. No language
model is needed for this part.

For a real choice, give `session` a loopback llama.cpp port and model
alias, with `curl` and `jq` available. Visit one always produces the same
failure. Visits two and three ask the model to choose A or B with the
labels in both orders. The adapter sends only a synthetic question with
the current version and one of three observations. It uses temperature
zero, seed 123, a two-letter choice grammar and a 16-token limit.
The launcher still checks the chosen command. `COMPLETE` means the
recorded decisions, compiler outcomes and launcher exits agree. A model
can still pick a poor route.

```sh
experiments/recurring/session "$PORT" "$MODEL"
```

On Qwen2.5 7B, both label orders produced the same decisions.

| Observation | Visit 2, same disabled version | Visit 3, repaired version |
|---|---|---|
| No history | Cached, failed | Cached, verified |
| Prior failure with its digest | Cached, failed | Cached, verified |
| MeTTa compares the versions and describes the result | Direct, verified | Cached, verified |

All six first visits were fixed to Cached and failed. The remaining
12 choices came from the local model. This deliberately small probe
tests whether the comparison changes the choice on the next visit.
The adapter supplies the comparison and constrains the available
commands. The model sees only the extracted evidence. This does not test
weight updates or the interpretation of arbitrary diagnostics.

## One model call or five?

[TeamTrial.lean](TeamTrial.lean) asks local models to solve the same
20 packs of five independent jobs per task family and condition. Each
pack is one timed run. The two conditions differ by one observation per
job. Pack order alternates which condition goes first. The runner rotates
the order of the layouts. Results are descriptive for these templates.
Repeated templates, shared model weights and a shared GPU make the
replies dependent.

* **Routes** have five labels. Choose the first eligible route in the
  specified order. Each job lists current versions and prior failures.
  The optional note gives their intersection. The first eligible position
  occurs once at each rank per pack. Each label wins 20 times in total.
  The Lean prerequisite model and a direct scan must agree.
* **Repairs** ask for one integer from 0 to 99 per C expression. The five
  templates cover rounding up batches, a strict majority, reserving
  space, cycling through IDs and limiting concurrency. The optional
  note gives the first failing input, observed result and expected
  result of the original expression. Lean tests each proposal against
  the finite specification on inputs 0 through 127. Before timing it
  verifies exactly one constant works for each expression. No model
  output is run as code.

Solo sends all five jobs in one request. Five sends the same pack to
five concurrent workers with different seeds. Split sends each worker
one job. Serial makes the same five full requests in sequence. Equal seeds
can yield different answers under different batching. The workers make
one proposal each, with no discussion or cancellation in these layouts. The experiment
compares answer production and checking, with no autonomous agent loop
in the timing.

A job is covered if **at least one proposed answer passes**. Every
component has its own check and the components can be combined freely.
For edits that interact, a joint check is necessary. A strict majority
requires three correct replies. For top two we rank distinct proposals
by support, break ties by worker slot and try up to two. With five replies
and at least two correct, the top two must include the answer. When all
five can be wrong, agreement alone offers no such guarantee. See
[VerifiedTeam](https://github.com/godelclaw/MeTTapedia/blob/5638189481d8426707d22d874f3957817d2274c2/lean/mettapedia/Mettapedia/CognitiveArchitecture/VerifiedTeam.lean)
and the [sharp bound on checks](https://github.com/godelclaw/MeTTapedia/blob/5638189481d8426707d22d874f3957817d2274c2/lean/mettapedia/Mettapedia/CognitiveArchitecture/TeamChecks.lean).

### What happened on the repair tasks?

With no failure example, unconstrained output and the same 2048-token
ceiling per request, the following are medians per five-edit pack.
Each row covers the same 100 edits.

| Model and layout | Covered | Complete packs | Median time | Input + output tokens across 20 packs |
|---|---:|---:|---:|---:|
| Qwen2.5 3B, five concurrent | 8 | 0/20 | 275 ms | 28,226 |
| Qwen2.5 7B, solo | 24 | 0/20 | 142 ms | 5,655 |
| Qwen2.5 7B, split | 6 | 0/20 | 239 ms | 13,977 |
| Qwen2.5 7B, five sequential | 30 | 0/20 | 714 ms | 28,254 |
| Qwen2.5 7B, five concurrent | 31 | 0/20 | 317 ms | 28,250 |
| Glimmer 1.5 30B, solo | 100 | 20/20 | 12,228 ms | 30,613 |

The five concurrent 7B calls finished before the five sequential calls
on all 20 packs. A single call finished earlier still. At a 200 ms
deadline, solo had already covered 24 edits and the concurrent group
had covered none. At 500 ms they covered 24 and 28. Compare time to
a useful result as well as time to all replies.

The five concurrent 7B workers returned the same answer on 58 edits.
**49 of those unanimous answers failed.** A strict majority was correct
on 17 edits. Checking the most popular answer with a slot tie break
covered 18, the first two covered 29, and trying every distinct answer
covered 31. Five workers averaged 1.59 distinct answers per edit.
With a failing test in the prompt this layout covered 28, while Glimmer
again covered 100. Adding a failure example did not consistently help.

An exploratory control chosen after seeing these tasks tried the
current constant minus one, plus one, and the first failing input.
It fixed 80 of 100 edits. Combining those fixes with the logged 7B
solo proposals covered 90. The five concurrent proposals also reached
90 in combination. This is a replay on boundary-heavy templates.
The control computes a failing input even when the model did not see
one. Its cost is outside the latency table.

### Can a weaker model's mistakes improve the tests?

Try the original failing input on each proposed repair. It can eliminate
bad edits, but passing it can leave an error one input away. For example,
a strict majority of 28 requires 15. The candidates in pack 28 included
28, 14 and 15. Requiring rejection of 14 votes lets threshold 28 through.
Also requiring acceptance of 15 votes singles out 15.

For each template, try adding the previous input, the next input, 0
or 127. Discard a choice if both tests pass on a known wrong edit.
Using the five concurrent 3B replies without hints on packs 0–19 left
a single rule for each template. In template order the rules were
next, next, previous, next and 127. The analogous 7B replies alone left
all four choices open for cycling through IDs. An ambiguous choice
does not justify substituting a smaller test suite.

With those rules frozen, replay the five concurrent 7B replies without
hints on packs 20–39. Check distinct proposals in order of decreasing
support, breaking ties by worker slot. Stop at the first one that passes.

| Rule | Correct | Wrong | Unanswered | Input comparisons |
|---|---:|---:|---:|---:|
| At least three matching replies | 15 | 81 | 4 | 0 |
| Original failure only | 28 | 33 | 39 | 131 |
| Original failure plus one learned test | 29 | 0 | 71 | 218 |
| All inputs, stopping at first mismatch | 29 | 0 | 71 | 6,353 |

One of the 33 wrong selections hid a correct proposal. In the other
32 cases no worker had the answer. See the [coverage bound](https://github.com/godelclaw/MeTTapedia/blob/5638189481d8426707d22d874f3957817d2274c2/lean/mettapedia/Mettapedia/CognitiveArchitecture/VerifiedTeam.lean#L165-L233).
The counts assume the original failure is known. Finding it from scratch
adds 2,424 comparisons to either strategy that uses it. The replay
charges another 5,661 comparisons once to learn the tests from the 3B
records, including finding those initial failures. At this workload,
one use costs 8,303 comparisons including setup. Two similar uses would
cost 10,945 versus 12,706 for two full scans. This estimate excludes
model calls and the separate exhaustive audit.

This is an exploratory replay of existing data. The audit checks
agreement with the full specification on all 100 candidate constants
for every recorded repair. Changing the allowed edits can invalidate
the tests. For example, a special case returning true at zero votes
would pass both majority tests above. No timing saving was measured.

### What happened on the route tasks?

An unconstrained Glimmer call with an 80-token limit returned no usable
answer in any of 40 batches. With 2048 it covered 95 of 100 jobs with
and without the note, losing one entire pack in each condition. Without
the note, the median rose from 1.09 to 19.39 seconds. With the grammar,
five concurrent 7B replies covered 39 jobs without the note and 41 with it.
The best coverage observed among the small-model layouts was 52
(unconstrained 3B, five concurrent, with the note).

A fixed label gets 20 of 100. Five independent uniform draws would
cover a given job with probability `1 − (4/5)^5 ≈ 67.2%`. Trying each
of the five labels once guarantees coverage, and the direct scan already
solves every job. Use that scan when the prerequisites are known. These
are tests of proposing answers under a deadline. Neither the route nor
the repair counts estimate performance on open-ended coding tasks.

### Does giving workers the earlier test results help?

[feedback.tsv](feedback.tsv) is a second Qwen2.5 7B run, using packs
20 through 39 from the same five templates. Individual expressions can
recur. Each layout below gets five full requests per pack. **Share**
sends the first worker's test results to the next four, which run
concurrently. **Chain** gives each successive worker the results of
all earlier proposals. A successful edit is marked as such. Otherwise
each distinct rejected edit comes with a counterexample. Participants
can copy a verified edit. Agreement after sharing is therefore partly
a measure of copying.

| Layout | Covered without initial hint | With initial hint | Median without hint |
|---|---:|---:|---:|
| Five concurrent | 29 | 29 | 324 ms |
| Share | 29 | 23 | 454 ms |
| Five sequential | 32 | 29 | 697 ms |
| Chain | 30 | 22 | 735 ms |

Without an initial hint, Share and Five both covered 21 edits and each
covered another eight the other missed. Correct majorities rose from
15 to 23 with sharing. All five workers repeated the same wrong answer
on 31 jobs with sharing, down from 42. A better vote count did not
translate to more jobs covered. The separate one-call controls covered
18 and 13 jobs without and with an initial hint.

The exploratory local rule still fixed 80 of 100. Its union with the
unhinted solo proposals covered 84, and with five concurrent proposals
89. This is a second sample of the same kinds of errors.

## Reproduce the measurements

Check out [the matching MeTTapedia sources](https://github.com/godelclaw/MeTTapedia/blob/5638189481d8426707d22d874f3957817d2274c2/lean/mettapedia/Mettapedia/CognitiveArchitecture)
and set `METTAPEDIA` to that repository root. Start in GödelClaw.

```sh
study="$PWD/experiments/recurring"
cd "$METTAPEDIA/lean/mettapedia"
lake build Mettapedia.CognitiveArchitecture.RecurringDecision Mettapedia.CognitiveArchitecture.TeamChecks
lake env lean --run "$study/TeamTrial.lean" show 0
lake env lean --run "$study/TeamTrial.lean" repairs 0
lake env lean --run "$study/TeamTrial.lean" audit "$study/measurements.tsv"
lake env lean --run "$study/TeamTrial.lean" audit "$study/feedback.tsv"
lake env lean --run "$study/TeamTrial.lean" probes "$study/measurements.tsv" "$study/feedback.tsv"
```

To collect another series, use a local llama.cpp server with five
slots. Set `PORT` and `MODEL` to its port and model alias. The runner
posts to the loopback chat completions endpoint. It does a warm-up and
emits one JSON record per scored batch. For a first look, replace 20
with 1. Set `OUT` to an existing working directory for the logs.

```sh
lake env lean --run "$study/TeamTrial.lean" "$PORT" "$MODEL" 20 all 120 plain 80 > "$OUT/routes.jsonl"
lake env lean --run "$study/TeamTrial.lean" "$PORT" "$MODEL" 20 compare 120 repairs 2048 > "$OUT/repairs.jsonl"
jq -sr -f "$study/normalize.jq" "$OUT/routes.jsonl" "$OUT/repairs.jsonl" > "$OUT/results.tsv"
awk -f "$study/summarize.awk" "$OUT/results.tsv"
```

The arguments after the model are pack count, layout, request timeout
in seconds, output mode, maximum output tokens and an optional first
pack number (default 0). To repeat the feedback comparison, use
`20 feedback 120 repairs 2048 20`. Keep that series separate from
the first one when computing scores.

| Layout | Requests per pack per condition |
|---|---|
| `solo`, `five`, `split`, `serial` | 1, 5, 5, 5 respectively |
| `all` | Solo, five and split |
| `compare` | All four layouts |
| `feedback` | Solo, five, serial, share and chain on repairs |

`plain` and `letters` run routes. `repairs` and `numbers` run repairs.
The second mode of each pair uses a grammar for the answer format.
The letter reader tolerates case, whitespace, commas and double quotes.
The number reader accepts commas and whitespace. An unusable response
loses its assigned jobs. Transport errors stop collection. Numbers
are padded to two digits in the table for storage only.

The recorded runs used llama.cpp b13747 on one RTX 5090, one test
server at a time on a shared workstation.
The server used five slots, flash attention, GPU offload and no
multimodal projector. The total context setting was 12288 for 80
output tokens and 20480 for 2048. Clients requested temperature 0.6,
no prompt cache and seeds `1000 + 13 × pack + slot`. Qwen2.5 3B and 7B
were Q4_K_M. Muse Glimmer 1.5 30B was UD-Q4_K_XL. For Glimmer the
server used `--reasoning off`. Its grammar warm-up returned an output
format error, so only unconstrained runs are reported for that model.

[measurements.tsv](measurements.tsv) records proposals in worker order.
Dashes denote unassigned or missing answers. Times in `checked_ns`
measure each completed reply through checking, from the common start.
`elapsed_ns` also includes waiting for the last worker and aggregation.
Prompt rendering, local transport and queuing count. Model loading,
warm-up, fixture construction, checking uniqueness and writing the
record are outside the timer. The worker times do not measure an
early-cancellation policy.

```sh
cd "$study"
awk -f summarize.awk measurements.tsv
awk -v ms=500 -f summarize.awk measurements.tsv
awk -f summarize.awk feedback.tsv
```

The second command counts only proposals available and checked by
500 ms. All commands keep actual token counts, invalid responses and
full-batch latencies. `correct` counts covered jobs, `byVote` counts
strictly correct majorities, `perfectPacks` counts packs covered in full,
and `variety` averages distinct proposals per job. `tokens` combines
input and output. `checks` estimates how many comparisons a checker
would make in vote order, stopping at success or exhaustion. It is
a replay calculation. The measured runs checked every reply.
`unanimousWrong` counts five identical submitted answers that the
checker rejected. Unanswered jobs cannot count as unanimous.

For example, replay just the 7B solo repair control described above
by running this from the Lean project directory.

```sh
awk -F '\t' 'NR==1 || ($1=="qwen2.5-7b" && $2=="repairs" && $4=="off" && $5=="solo")' \
  "$study/measurements.tsv" > "$OUT/solo.tsv"
lake env lean --run "$study/TeamTrial.lean" audit "$OUT/solo.tsv"
```

The [independent C check](repair_keys.c) enumerates all 100 constants
for each hole and uses counters and comparisons to derive the 40
recorded repair keys. It reads no model output.

```sh
cd "$study"
cc -std=c11 repair_keys.c -o "$OUT/keys"
"$OUT/keys" > "$OUT/expected"
awk -F '\t' '$2=="repairs" || $2=="numbers" {print $6 "\t" $7}' measurements.tsv feedback.tsv |
    sort -u > "$OUT/observed"
sort "$OUT/expected" | cmp - "$OUT/observed"
```
