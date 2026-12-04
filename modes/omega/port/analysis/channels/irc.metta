; Algorithmic points and port status of channels/irc.py (modes/omega/port/src/irc.metta).

(OmegaPoint "channels/irc.py" "_deliver_outbound" lines-fit-with-their-prefix
  "A server cuts a line at 512 bytes with the sender's nick!user@host before it. Each part is cut for the prefix known when it goes out, which the server may change meanwhile; until it has shown one, a long one is assumed. What a failure left unsent stays first in the queue."
  (Test "tests/unit/omega_port_irc.metta" irc-matches-upstream))
(OmegaPoint "channels/irc.py" "_irc_session" ready-after-the-names
  "Registration asks for one capability and ends that only when answered; the channel is joined after the welcome, and replies go out once the list of names has ended."
  (Test "tests/unit/omega_port_irc.metta" irc-matches-upstream))
(OmegaPoint "channels/irc.py" "_irc_loop" back-off
  "A session that fails is tried again after 1, 2, 4 and so on to 30 seconds, and after 1 once one has ended by itself.")
(OmegaPoint "channels/irc.py" "_irc_session" a-cut-character
  "Deviation: Python decodes each read by itself and drops a character whose bytes come in two; here it is whole."
  (Deviation "a lost character is not kept lost"))

(PortStatus "channels/irc.py" "_send" (Ported "irc._send"))
(PortStatus "channels/irc.py" "_set_last" (Ported "irc._set_last"))
(PortStatus "channels/irc.py" "getLastMessage" (Ported "irc.getLastMessage"))
(PortStatus "channels/irc.py" "_normalize_nick" (Ported "irc._normalize_nick"))
(PortStatus "channels/irc.py" "_parse_auth_candidate" (Ported "irc._parse_auth_candidate"))
(PortStatus "channels/irc.py" "_is_auth_command" (Ported "irc._is_auth_command"))
(PortStatus "channels/irc.py" "_is_allowed_message" (Ported "irc._is_allowed_message"))
(PortStatus "channels/irc.py" "_ready_to_send" (Ported "irc._ready_to_send"))
(PortStatus "channels/irc.py" "_sender_prefix_bytes" (Ported "irc._sender_prefix_bytes"))
(PortStatus "channels/irc.py" "_update_sender_identity" (Ported "irc._update_sender_identity"))
(PortStatus "channels/irc.py" "_take_utf8_chunk" (Ported "irc._take_utf8_chunk"))
(PortStatus "channels/irc.py" "_deliver_outbound" (Ported "irc._deliver_outbound"))
(PortStatus "channels/irc.py" "_flush_outbox" (Ported "irc._flush_outbox"))
(PortStatus "channels/irc.py" "_irc_session" (Ported "irc._irc_session"))
(PortStatus "channels/irc.py" "_irc_loop" (Ported "irc._irc_loop"))
(PortStatus "channels/irc.py" "start_irc" (Ported "irc.start_irc"))
(PortStatus "channels/irc.py" "stop_irc" (Ported "irc.stop_irc"))
(PortStatus "channels/irc.py" "send_message" (Ported "irc.send_message"))
(PortStatus "channels/irc.py" "IRCChannel.__init__" (Ported "background.channel"))
(PortStatus "channels/irc.py" "IRCChannel.start" (Ported "irc.IRCChannel.start"))
(PortStatus "channels/irc.py" "IRCChannel.stop" (Ported "irc.IRCChannel.stop"))
(PortStatus "channels/irc.py" "IRCChannel.receive" (Ported "irc.IRCChannel.receive"))
(PortStatus "channels/irc.py" "IRCChannel.send" (Ported "irc.IRCChannel.send"))
(PortStatus "channels/irc.py" "loadOmegaPlugin" (Ported "irc.loadOmegaPlugin"))
