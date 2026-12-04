; Algorithmic points and port status of plugins/openclaw/openclaw.py
; (modes/omega/port/src/openclaw.metta).

(OmegaPoint "plugins/openclaw/openclaw.py" "send" delegation-states
  "A delegation is accepted at once, refused when the message is empty or five are under way.  Upstream gives it a thread that posts the request and waits; here it is a request under way, moved on whenever completed delegations are collected."
  (Test "tests/unit/omega_port_openclaw.metta" a-starting-gateway-is-asked-again))
(OmegaPoint "plugins/openclaw/openclaw.py" "_send_with_startup_retry" startup-retry
  "A Gateway that answers 503 is asked again, up to three times in all, after the seconds it names, at most five."
  (Test "tests/unit/omega_port_openclaw.metta" delegations-match-upstream))
(OmegaPoint "plugins/openclaw/openclaw.py" "_http_error" error-bodies
  "A failure's message and kind come from the body's error object, or from the HTTP reason when the body is not JSON; a body that is JSON but not an object raises as Python does."
  (Test "tests/unit/omega_port_openclaw.metta" http-errors-match-upstream))
(OmegaPoint "plugins/openclaw/openclaw.py" "_record" history-line
  "One line of key=value text, quotes as apostrophes, white space as Python splits it; the reply is cut at 8000 characters and the task at 80."
  (Test "tests/unit/omega_port_openclaw.metta" records-match-upstream))

(PortStatus "plugins/openclaw/openclaw.py" "OpenClawError.__init__" (Ported "openclaw.OpenClawError"))
(PortStatus "plugins/openclaw/openclaw.py" "OpenClawStartupError.__init__" (Ported "openclaw._http_error"))
(PortStatus "plugins/openclaw/openclaw.py" "_get_token" (Ported "openclaw._request_target"))
(PortStatus "plugins/openclaw/openclaw.py" "send" (Ported "openclaw.send"))
(PortStatus "plugins/openclaw/openclaw.py" "_worker" (Ported "openclaw.advance"))
(PortStatus "plugins/openclaw/openclaw.py" "take_completed" (Ported "openclaw.take_completed"))
(PortStatus "plugins/openclaw/openclaw.py" "_record" (Ported "openclaw._record"))
(PortStatus "plugins/openclaw/openclaw.py" "_flatten" (Ported "openclaw._flatten"))
(PortStatus "plugins/openclaw/openclaw.py" "_run" (Ported "openclaw.settled"))
(PortStatus "plugins/openclaw/openclaw.py" "_send_with_startup_retry" (Ported "openclaw.settled"))
(PortStatus "plugins/openclaw/openclaw.py" "_send" (Ported "openclaw.attempt"))
(PortStatus "plugins/openclaw/openclaw.py" "_request_target" (Ported "openclaw._request_target"))
(PortStatus "plugins/openclaw/openclaw.py" "_endpoint" (Ported "openclaw._endpoint"))
(PortStatus "plugins/openclaw/openclaw.py" "_http_error" (Ported "openclaw._http_error"))
(PortStatus "plugins/openclaw/openclaw.py" "_extract_reply" (Ported "openclaw._extract_reply"))
