# Appraisal in one model response

This branch is an experiment. Its default identity files are unchanged.

A move describes something the agent might do. Both offering to lead a walk and asking someone else to lead could use the same message command. Pairing an English description with a forecast preserves that difference. The star states an intention. Only the calls and their results establish what actually happened.

## Try it in a fresh test instance

Copy the default metadata into the instance’s `memory/metadata.md` if it has no override. Append the section below. In native tool mode omit the example command line beginning with `((read-file`. That mode carries calls separately.

```text
## Appraisal
Start every answer with an <appraisal> record for your own history, followed by your calls. Keep the record outside their arguments. For example
<appraisal>
⋄⟨Cn:.4 C:.7 Ct:.5 I:.9 J:.5 A:.6 S:.8 Co:.3 Sp:.6⟩
Δ The file list turned up two drafts.
Ψ *read the newer draft | Cn:.5 C:.6 Ct:.8 I:.9 J:.6 A:.7 S:.8 Co:.8 Sp:.3
Ψ ask which draft | +Cn −A
</appraisal>
((read-file "draft.md"))
⋄ is your state now. Use Δ only for an observed consequence. Pair your choice (*) and genuine alternatives in English with your own expected affect next turn. Give all nine forecast levels for your choice and directions for other moves. Omitted values are unknown. Keep ⋄ on outgoing messages.
```

The example shows the hybrid format. To compare it with forecasts of all nine levels for each move, expand the second row to nine labeled levels too. To try just directions, use signed labels on both rows. Change the example and the corresponding instruction together.

## What sees the record

The metadata goes into the standing instructions. The model generates the record and calls in one response. It can omit a forecast or disagree with its own ratings. The runtime neither selects the highest number nor requests another generation if the record is missing.

* **Native calls.** The assistant text stays separate from the calls. The leading block is excluded from undelivered prose notices. Other prose still generates the usual notice.
* **Text commands.** The reader removes one complete leading block before looking for commands. With an unfinished opening block it recovers no commands. Stray unquoted markers also suppress text command recovery. Quoted examples inside arguments remain literal data.
* **Replay.** The first recorded step holds the block with its answer. The original native response goes back to the same model. When the runtime reconstructs calls for a different model it includes the explicit block. Replay lasts as long as that history remains in view. No new tools or separate memory store are involved.

The envelope provides no confidentiality guarantee. A model can still put material in a message argument. Test with fictional situations and a local recipient. Existing outbound affect samples still come from sent messages. The block alone neither updates those samples nor trains a policy.

## What to check

Keep the first question fixed, vary the next observation, and compare with ordinary answers from the same model. Check the recipient’s message, the next request and the outcome separately. Include cases with no feedback. A correction can clarify what the speaker wanted without saying how they felt. Forecasts and later self-ratings come from the same model and can echo one another.

The native tests in [tool_turns.metta](../../../tests/unit/tool_turns.metta) cover both ways of issuing commands, malformed blocks, literal examples and switches between conversation formats. [identity_files.metta](../../../tests/unit/identity_files.metta) checks the line breaks in the metadata example.
