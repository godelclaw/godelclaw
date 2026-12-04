; Port status of src/websearch.py (modes/omega/port/src/websearch.metta).  The
; search itself is the host's service, where upstream uses the ddgs package.

(OmegaPoint "src/websearch.py" "search" answer-text
  "'(' then '(TITLE: t SNIPPET: s) ' for each of up to ten results, then ')'; a search that fails is logged and answers the empty text."
  (Test "tests/unit/omega_port_small.metta" search-answers-match-upstream))
(PortStatus "src/websearch.py" "search" (Ported "websearch.search"))
(PortStatus "src/websearch.py" "search_" (Ported "search:searxng"))
