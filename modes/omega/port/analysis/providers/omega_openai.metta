; Algorithmic points and port status of providers/omega_openai.py (modes/omega/port/src/omega_openai.metta).

(OmegaPoint "providers/omega_openai.py" "OpenAIProviderImpl.chat" a-run-of-timeouts-lasts
  "An answer does not end a run of timeouts, as it does for the chat API: only a new user message does."
  (Test "tests/unit/omega_port_llm.metta" conversations-match-upstream))
(OmegaPoint "providers/omega_openai.py" "OpenAIProviderImpl.convert_request" prompt-cache-retention
  "The prompt cache key is the configured one or the shared key, and GPT-5.5 and GPT-5.4 models ask for a 24 h cache."
  (Test "tests/unit/omega_port_llm.metta" requests-match-the-openai-clients))

(PortStatus "providers/omega_openai.py" "OpenAIProvider.__init__" (Ported "py.new!"))
(PortStatus "providers/omega_openai.py" "OpenAIProvider.start" (Ported "omega_openai.start"))
(PortStatus "providers/omega_openai.py" "OpenAIProvider.stop" (Ported "lib_llm_ext.delegate-stop"))
(PortStatus "providers/omega_openai.py" "OpenAIProvider.chat" (Ported "lib_llm_ext.delegate-chat"))
(PortStatus "providers/omega_openai.py" "loadOmegaPlugin" (Ported "omega_openai.loadOmegaPlugin"))
(PortStatus "providers/omega_openai.py" "OpenAIProviderImpl.convert_message" (Ported "omega_openai.convert_message"))
(PortStatus "providers/omega_openai.py" "OpenAIProviderImpl.convert_tool_call" (Ported "omega_openai.convert_tool_call"))
(PortStatus "providers/omega_openai.py" "OpenAIProviderImpl.convert_tool" (Ported "omega_openai.convert_tool"))
(PortStatus "providers/omega_openai.py" "OpenAIProviderImpl.convert_request" (Ported "omega_openai.convert_request"))
(PortStatus "providers/omega_openai.py" "OpenAIProviderImpl.log_usage_statistics" (Dropped "Nothing calls it."))
(PortStatus "providers/omega_openai.py" "OpenAIProviderImpl.convert_response" (Ported "omega_openai.convert_response"))
(PortStatus "providers/omega_openai.py" "OpenAIProviderImpl.chat" (Ported "omega_openai.chat"))
