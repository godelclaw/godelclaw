; Algorithmic points and port status of providers/openrouter.py (modes/omega/port/src/openrouter.metta).

(OmegaPoint "providers/openrouter.py" "OpenRouterProviderImpl._openrouter_extra_body" one-route-a-session
  "Reasoning is on unless its mode is empty or 'none', and kept out of the answer.  The configured session, else the shared prompt-cache key, keeps an agent's requests on one route (256 characters at most), and an Anthropic model gets an ephemeral cache."
  (Test "tests/unit/omega_port_llm.metta" requests-match-the-openai-clients))

(PortStatus "providers/openrouter.py" "OpenRouterProvider.__init__" (Ported "py.new!"))
(PortStatus "providers/openrouter.py" "OpenRouterProvider.start" (Ported "openrouter.start"))
(PortStatus "providers/openrouter.py" "OpenRouterProvider.stop" (Ported "lib_llm_ext.delegate-stop"))
(PortStatus "providers/openrouter.py" "OpenRouterProvider.chat" (Ported "lib_llm_ext.delegate-chat"))
(PortStatus "providers/openrouter.py" "loadOmegaPlugin" (Ported "openrouter.loadOmegaPlugin"))
(PortStatus "providers/openrouter.py" "OpenRouterProviderImpl._openrouter_extra_body" (Ported "openrouter._openrouter_extra_body"))
(PortStatus "providers/openrouter.py" "OpenRouterProviderImpl.convert_request" (Ported "openrouter.convert_request"))
