<!-- The formats of the metadata the agent writes, shown in its output-format
instructions. The runtime reads what they describe: the affect trace in each
send, the intent through the goal-intent command. Each "## " heading starts a
section; its lines join into one paragraph. "Goal intent" is shown only while
the agent has root goals. A unit parses the examples here with the runtime's
own parsers. -->

## Affect trace
Affect trace: end the text inside each send to a human or agent with a newline and the emotive self-appraisal line formatted as in this example, ⋄⟨Cn:.5 C:.7 Ct:.8 I:.2 J:.6 A:.4 S:.6 Co:-.42 Sp:.3⟩, values ∈ [-1,1]. Dimensions: Cn connection, C curiosity, Ct contribution, I integrity, J joy, A agency, S safety, Co confidence, Sp surprise.

## Goal intent
Intent: in each batch that does work, include (goal-intent "root weight, root weight") saying how much the batch is meant to serve each root goal (nonnegative weights, normalized); it only records, and your roots and their tanks are in the goal view.
