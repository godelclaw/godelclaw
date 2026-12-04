; Port status of providers/lib_llm_ext.py (modes/omega/port/src/lib_llm_ext.metta).

(OmegaPoint "providers/lib_llm_ext.py" "_reply_or_limit_notice" one-notice-per-question
  "A user message makes a notice due; sending the user anything settles it, and an answer cut at the output limit while it is due carries the marker once."
  (Test "tests/unit/omega_port_channels.metta" limit-notice-matches-upstream))

(PortStatus "providers/lib_llm_ext.py" "_sends_to_user" (Ported "lib_llm_ext._sends_to_user"))
(PortStatus "providers/lib_llm_ext.py" "_reply_or_limit_notice" (Ported "lib_llm_ext._reply_or_limit_notice"))
(PortStatus "providers/lib_llm_ext.py" "llmLimitNotice" (Ported "lib_llm_ext.llmLimitNotice"))
(PortStatus "providers/lib_llm_ext.py" "initLocalEmbedding" (Ported "lib_llm_ext.initLocalEmbedding"))
(PortStatus "providers/lib_llm_ext.py" "useLocalEmbedding" (Ported "lib_llm_ext.useLocalEmbedding"))
