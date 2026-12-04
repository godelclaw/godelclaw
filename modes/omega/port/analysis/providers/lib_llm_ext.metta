; Port status of providers/lib_llm_ext.py (modes/omega/port/src/lib_llm_ext.metta).

(OmegaPoint "providers/lib_llm_ext.py" "_reply_or_limit_notice" one-notice-per-question
  "A user message makes a notice due; sending the user anything settles it, and an answer cut at the output limit while it is due carries the marker once."
  (Test "tests/unit/omega_port_channels.metta" limit-notice-matches-upstream))

(OmegaPoint "providers/lib_llm_ext.py" "_retrying" what-is-tried-again
  "Three attempts in all.  A failure is worth another one when the connection failed or the status is 409, 429 or at least 500, but not when the request timed out (the client's own timeout, or 408, 504, 524), and not when the wait would pass a minute since the first attempt.  The wait is the provider's Retry-After as float() reads it, never negative, else 0.5 s doubling."
  (Test "tests/unit/omega_port_llm.metta" conversations-match-upstream))
(OmegaPoint "providers/lib_llm_ext.py" "AIProvider._timeout_reply" one-notice-per-run
  "A timed-out request is answered with a send command that tells the user; the next ones only with an error, until the provider answers or a user message without the marker arrives.  Each notice carries the time and a rising count, because send drops a message equal to the last."
  (Test "tests/unit/omega_port_llm.metta" conversations-match-upstream))
(OmegaPoint "providers/lib_llm_ext.py" "AIProvider.convert_request" request-shape
  "The messages in order, every tool as a strict function whose parameters are all text and required, and a tool call required; a provider's own fields go into extra_body, which joins the posted object."
  (Test "tests/unit/omega_port_llm.metta" requests-match-the-openai-clients))
(OmegaPoint "providers/lib_llm_ext.py" "AIProvider.convert_response" answer-shape
  "Each tool call with its arguments decoded; arguments that are not JSON or not an object are that call's own error, and any other failure is the whole answer's.  No calls and finish_reason length mean the output limit was reached."
  (Test "tests/unit/omega_port_llm.metta" conversations-match-upstream))
(OmegaPoint "providers/lib_llm_ext.py" "_stable_cache_key" prompt-cache-key
  "The provider, the model and 24 hexadecimal digits of the SHA-256 of the system prompt up to ' HISTORY: ', so requests that share the prompt share its cache."
  (Test "tests/unit/omega_port_llm.metta" requests-match-the-openai-clients))

(PortStatus "providers/lib_llm_ext.py" "_log_raw" (Ported "lib_llm_ext._log_raw"))
(PortStatus "providers/lib_llm_ext.py" "_log_chat_completion" (Ported "lib_llm_ext._log_chat_completion"))
(PortStatus "providers/lib_llm_ext.py" "_log_responses_completion" (Ported "lib_llm_ext._log_responses_completion"))
(PortStatus "providers/lib_llm_ext.py" "_sends_to_user" (Ported "lib_llm_ext._sends_to_user"))
(PortStatus "providers/lib_llm_ext.py" "_reply_or_limit_notice" (Ported "lib_llm_ext._reply_or_limit_notice"))
(PortStatus "providers/lib_llm_ext.py" "llmLimitNotice" (Ported "lib_llm_ext.llmLimitNotice"))
(PortStatus "providers/lib_llm_ext.py" "_is_timeout_error" (Ported "lib_llm_ext._is_timeout_error"))
(PortStatus "providers/lib_llm_ext.py" "_llm_timeout_command" (Ported "lib_llm_ext._llm_timeout_command"))
(PortStatus "providers/lib_llm_ext.py" "_is_transient_error" (Ported "lib_llm_ext._is_transient_error"))
(PortStatus "providers/lib_llm_ext.py" "_retry_delay" (Ported "lib_llm_ext._retry_delay"))
(PortStatus "providers/lib_llm_ext.py" "_retrying" (Ported "lib_llm_ext._retrying"))
(PortStatus "providers/lib_llm_ext.py" "_stable_cache_key" (Ported "lib_llm_ext._stable_cache_key"))
(PortStatus "providers/lib_llm_ext.py" "_merge_dicts" (Ported "py.dict-put"))
(PortStatus "providers/lib_llm_ext.py" "AIProvider.__init__" (Ported "lib_llm_ext.AIProvider"))
(PortStatus "providers/lib_llm_ext.py" "AIProvider._start_of_turn" (Ported "lib_llm_ext.AIProvider._start_of_turn"))
(PortStatus "providers/lib_llm_ext.py" "AIProvider._answered" (Ported "lib_llm_ext.chat-answered"))
(PortStatus "providers/lib_llm_ext.py" "AIProvider._timeout_reply" (Ported "lib_llm_ext.AIProvider._timeout_reply"))
(PortStatus "providers/lib_llm_ext.py" "AIProvider._ensure_client" (Ported "lib_llm_ext.AIProvider._ensure_client"))
(PortStatus "providers/lib_llm_ext.py" "AIProvider._create_client" (Ported "lib_llm_ext.AIProvider._create_client"))
(PortStatus "providers/lib_llm_ext.py" "AIProvider.is_available" (Ported "lib_llm_ext.AIProvider.is_available"))
(PortStatus "providers/lib_llm_ext.py" "AIProvider.convert_message" (Ported "lib_llm_ext.AIProvider.convert_message"))
(PortStatus "providers/lib_llm_ext.py" "AIProvider.convert_tool_call" (Ported "lib_llm_ext.AIProvider.convert_tool_call"))
(PortStatus "providers/lib_llm_ext.py" "AIProvider.convert_tool" (Ported "lib_llm_ext.AIProvider.convert_tool"))
(PortStatus "providers/lib_llm_ext.py" "AIProvider.convert_request" (Ported "lib_llm_ext.AIProvider.convert_request"))
(PortStatus "providers/lib_llm_ext.py" "AIProvider.convert_response" (Ported "lib_llm_ext.AIProvider.convert_response"))
(PortStatus "providers/lib_llm_ext.py" "AIProvider.chat" (Ported "lib_llm_ext.AIProvider.chat"))
(PortStatus "providers/lib_llm_ext.py" "AIProvider.stop" (Ported "lib_llm_ext.AIProvider.stop"))
(PortStatus "providers/lib_llm_ext.py" "initLocalEmbedding" (Ported "lib_llm_ext.initLocalEmbedding"))
(PortStatus "providers/lib_llm_ext.py" "useLocalEmbedding" (Ported "lib_llm_ext.useLocalEmbedding"))
(PortStatus "providers/lib_llm_ext.py" "AbstractAIProvider.__init__" (Ported "lib_llm_ext.AIProvider"))
(PortStatus "providers/lib_llm_ext.py" "AbstractAIProvider.name" (Ported "py.attr"))
(PortStatus "providers/lib_llm_ext.py" "AbstractAIProvider.is_available" (Dropped "an interface without a body; every provider has its own"))
(PortStatus "providers/lib_llm_ext.py" "AbstractAIProvider.chat" (Dropped "an interface without a body; every provider has its own"))
(PortStatus "providers/lib_llm_ext.py" "AbstractAIProvider.stop" (Dropped "an interface without a body; every provider has its own"))
