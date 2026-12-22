# A forecast beside the action

The [metadata](../../../identity/default-metadata.md) gives the model one example. Every turn it describes what it could do in English and predicts its own affect at the next observation. One move can be enough. Two different replies might both use the same tool.

Each row in Ψ pairs a move with a partial vector of levels in [−1, 1]. A single entry such as `Cn:.9` forecasts connection at 0.9 and leaves eight levels unknown. Giving all nine uses exactly the same notation. Neither the order of the rows nor the number of entries ranks the moves. The actual calls and their arguments show the choice.

Δ is optional. It records how a previous move fared when evidence arrives. A delivery receipt alone leaves a person’s reaction unknown. The usual ⋄ stays on outgoing messages. On a step with no message it accompanies Ψ.

## What the runtime does

One model response carries the records and calls. Balanced angle brackets belong to a record, so a forecast can quote an earlier ⋄ or a pair such as ⟨x, y⟩.

Native tools supply their own arguments, so nothing written beside them can run and nothing there is refused. Every record is kept in the agent’s history, also one that was never closed or that quotes a single ⟩. Words between the records reach nobody, and the agent is told so.

In the text form the commands follow the records. There an incomplete or misplaced Ψ or Δ produces a notice and prevents command recovery from those words.

An explicit record can follow its step across a model switch while the step remains in context.

Quoted arguments remain literal. An agent could copy metadata into a message, so use a test recipient for trials. The runtime has no score threshold, enforced option count, or extra model call for missing forecasts.

## Checking the prediction

Compare a forecast with a later observation on the dimensions it specified. Record coverage alongside error. An agent can read its own earlier prediction, so check the external result separately. A useful test changes the fact that should change the choice and inspects what the agent actually did.

[Reader and replay tests](../../../tests/unit/tool_turns.metta) · [Metadata tests](../../../tests/unit/identity_files.metta)
