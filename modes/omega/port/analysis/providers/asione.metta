; Algorithmic points and port status of providers/asione.py (modes/omega/port/src/asione.metta).

(OmegaPoint "providers/asione.py" "_reasoning_budget" reasoning-share
  "The reasoning mode, in any case, sets the share of the answer's tokens kept for thinking, truncated to an integer; a mode not listed keeps none."
  (Test "tests/unit/omega_port_llm.metta" reasoning-budgets-match-upstream))

(PortStatus "providers/asione.py" "_reasoning_budget" (Ported "asione._reasoning_budget"))
(PortStatus "providers/asione.py" "ASIOneProvider.__init__" (Ported "py.new!"))
(PortStatus "providers/asione.py" "ASIOneProvider.start" (Ported "asione.start"))
(PortStatus "providers/asione.py" "ASIOneProvider.stop" (Ported "lib_llm_ext.delegate-stop"))
(PortStatus "providers/asione.py" "ASIOneProvider.chat" (Ported "lib_llm_ext.delegate-chat"))
(PortStatus "providers/asione.py" "loadOmegaPlugin" (Ported "asione.loadOmegaPlugin"))
(PortStatus "providers/asione.py" "ASIOneProviderImpl.convert_request" (Ported "asione.convert_request"))
