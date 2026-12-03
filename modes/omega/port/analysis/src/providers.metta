; Algorithmic points of src/providers.py, checked against the records' source hashes.

(OmegaPoint "src/providers.py" "llmResponseToSExpr" call-ids-agree
  "The parsed commands carry exactly the call ids that llmResponseCalls lists for the same response, in the same order. The loop appends one tool message per parsed command after the assistant message that lists those calls, so a dropped, extra or reordered id leaves a call unanswered or answers one that was never made."
  (Model "Mettapedia.Protocols.Agents.OmegaLoop.tool_calls_answered")
  (Counterexample "Mettapedia.Protocols.Agents.OmegaLoop.disagreement_leaves_unanswered"))
