; Algorithmic points of src/providers.py, checked against the records' source hashes.

(OmegaPoint "src/providers.py" "llmResponseToSExpr" call-ids-agree
  "The parsed commands carry exactly the call ids that llmResponseCalls lists for the same response, in the same order. The loop appends one tool message per parsed command after the assistant message that lists those calls, so a dropped, extra or reordered id leaves a call unanswered or answers one that was never made."
  (Model "Mettapedia.Protocols.Agents.OmegaLoop.tool_calls_answered")
  (Counterexample "Mettapedia.Protocols.Agents.OmegaLoop.disagreement_leaves_unanswered"))

(OmegaPoint "src/providers.py" "getTools" tools-from-skills
  "One tool per (name description parameters) skill, in order, each parameter a tool parameter of that name; the reprs the loop logs are the classes' __repr__ texts."
  (Test "tests/unit/omega_port_providers.metta" tools-match-upstream))
(OmegaPoint "src/providers.py" "LLMRequest.with_tools" last-name-wins
  "The request keeps every tool, but tool_by_name is a dict built in order, so a call is checked against the later of two tools of one name."
  (Test "tests/unit/omega_port_providers.metta" answers-match-upstream))
(OmegaPoint "src/providers.py" "_validate_response" empty-answer
  "An answer with no calls, no error and no reached output limit becomes the error 'List of tool calls is empty'; one that reached the limit stays an empty answer."
  (Test "tests/unit/omega_port_providers.metta" answers-match-upstream))
(OmegaPoint "src/providers.py" "_validate_response" call-checks
  "A call not already failed must name a tool of the request ('Unknown tool: <repr>') and carry each of its parameters in order, set ('... is not set: tool: <repr>, parameter: <repr>') and a str ('... is not a string: ...'); the first failure is the call's error, and arguments the tool does not name are ignored."
  (Test "tests/unit/omega_port_providers.metta" answers-match-upstream))
(OmegaPoint "src/providers.py" "llmToolCallToSExpr" call-rendering
  "(\"id\" (\"name\" \"argument\" ...)): the arguments of a good call in the tool's parameter order; a failed call keeps every argument, a non-str one as json.dumps(ensure_ascii=False) writes it, inside (Error command \"error\").  _metta_string escapes only '\"' and '\\', so a newline stays a newline."
  (Test "tests/unit/omega_port_providers.metta" answers-match-upstream))
(OmegaPoint "src/providers.py" "llmResponseToSExpr" answer-rendering
  "A failed answer is (Error () \"error\"); otherwise every call's S-expression, side by side without a separator, in one list."
  (Test "tests/unit/omega_port_providers.metta" answers-match-upstream))

(PortStatus "src/providers.py" "getTools" (Ported "providers.getTools"))
(PortStatus "src/providers.py" "_validate_response" (Ported "providers._validate_response"))
(PortStatus "src/providers.py" "_metta_string" (Ported "providers._metta_string"))
(PortStatus "src/providers.py" "llmToolCallToSExpr" (Ported "providers.llmToolCallToSExpr"))
(PortStatus "src/providers.py" "llmResponseToSExpr" (Ported "providers.llmResponseToSExpr"))
(PortStatus "src/providers.py" "llmRequestMessage" (Ported "providers.llmRequestMessage"))
(PortStatus "src/providers.py" "llmToolCallResponseMessage" (Ported "providers.llmToolCallResponseMessage"))
(PortStatus "src/providers.py" "llmToolCallMessage" (Ported "providers.llmToolCallMessage"))
(PortStatus "src/providers.py" "llmRequest" (Ported "providers.llmRequest"))
(PortStatus "src/providers.py" "llmResponseIsEmpty" (Ported "providers.llmResponseIsEmpty"))
(PortStatus "src/providers.py" "llmResponseCalls" (Ported "providers.llmResponseCalls"))
(PortStatus "src/providers.py" "llmResponseIsError" (Ported "providers.llmResponseIsError"))
(PortStatus "src/providers.py" "llmResponseGetError" (Ported "providers.llmResponseGetError"))
(PortStatus "src/providers.py" "llmToolCallGetName" (Ported "providers.llmToolCallGetName"))
(PortStatus "src/providers.py" "llmToolCallGetId" (Ported "providers.llmToolCallGetId"))
(PortStatus "src/providers.py" "llmToolCallGetArguments" (Ported "providers.llmToolCallGetArguments"))
(PortStatus "src/providers.py" "llmToolCallIsError" (Ported "providers.llmToolCallIsError"))
(PortStatus "src/providers.py" "llmToolCallGetError" (Ported "providers.llmToolCallGetError"))
(PortStatus "src/providers.py" "registerLLMProvider" (Ported "providers.registerLLMProvider"))
(PortStatus "src/providers.py" "llmProviderStart" (Ported "providers.llmProviderStart"))
(PortStatus "src/providers.py" "llmProviderChat" (Ported "providers.llmProviderChat"))
