; Algorithmic points and port status of proxy/auth_state.py (modes/omega/port/src/auth_state.metta).

(OmegaPoint "proxy/auth_state.py" "telegram_confirms" the-bot-received-it-too
  "The agent asks, but only what Telegram delivered counts: the request's command is looked up in the bot's own queue, from the same sender, in the same chat and, to claim the channel, with the secret. Reading the queue without an offset leaves it to the agent's channel."
  (Test "tests/unit/omega_port_auth_state.metta" answers-match-upstream))
(OmegaPoint "proxy/auth_state.py" "telegram_confirms" an-update-applies-once
  "A group's last applied update is kept. While it still waits in the queue, those before it are past, so a replayed command cannot undo a later one."
  (Test "tests/unit/omega_port_auth_state.metta" answers-match-upstream))
(OmegaPoint "proxy/auth_state.py" "handle" one-request-at-a-time
  "A lock on the folder covers reading, deciding and writing, also between two servers; a file is replaced only by one that is whole on the disk."
  (Test "tests/unit/omega_port_auth_state.metta" answers-match-upstream))
(OmegaPoint "proxy/auth_state.py" "Handler.do_POST" errors-without-a-page
  "Deviation: an error answer has its status and no HTML page. A request that does not arrive within 30 seconds is dropped."
  (Deviation "nginx and the agent read the status only"))

(PortStatus "proxy/auth_state.py" "read_map" (Ported "auth_state.read_map"))
(PortStatus "proxy/auth_state.py" "write_map" (Ported "auth_state.write_map"))
(PortStatus "proxy/auth_state.py" "field" (Ported "auth_state.field"))
(PortStatus "proxy/auth_state.py" "telegram_api" (Ported "auth_state.telegram_api"))
(PortStatus "proxy/auth_state.py" "bot_username" (Ported "auth_state.bot_username"))
(PortStatus "proxy/auth_state.py" "telegram_confirms" (Ported "auth_state.telegram_confirms"))
(PortStatus "proxy/auth_state.py" "handle" (Ported "auth_state.handle"))
(PortStatus "proxy/auth_state.py" "Handler.address_string" (Ported "auth_state.log"))
(PortStatus "proxy/auth_state.py" "Handler.do_POST" (Ported "auth_state.do_POST"))
