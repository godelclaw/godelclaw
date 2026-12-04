; Algorithmic points and port status of channels/mattermost.py (modes/omega/port/src/mattermost.metta).

(OmegaPoint "channels/mattermost.py" "_ws_session" events-and-calls
  "Posts arrive by websocket and everything else goes by REST: the bot's own posts and other channels' are passed over, and what waits to be sent goes out whenever a second has passed or an event was handled."
  (Test "tests/unit/omega_port_mattermost.metta" mattermost-matches-upstream))

(PortStatus "channels/mattermost.py" "_get_bot_user_id" (Ported "mattermost._get_bot_user_id"))
(PortStatus "channels/mattermost.py" "_set_last" (Ported "mattermost._set_last"))
(PortStatus "channels/mattermost.py" "getLastMessage" (Ported "mattermost.getLastMessage"))
(PortStatus "channels/mattermost.py" "_parse_auth_candidate" (Ported "mattermost._parse_auth_candidate"))
(PortStatus "channels/mattermost.py" "_is_auth_command" (Ported "mattermost._is_auth_command"))
(PortStatus "channels/mattermost.py" "_is_allowed_message" (Ported "mattermost._is_allowed_message"))
(PortStatus "channels/mattermost.py" "_get_display_name" (Ported "mattermost._get_display_name"))
(PortStatus "channels/mattermost.py" "_ready_to_send" (Ported "mattermost._ready_to_send"))
(PortStatus "channels/mattermost.py" "_deliver_outbound" (Ported "mattermost._deliver_outbound"))
(PortStatus "channels/mattermost.py" "_flush_outbox" (Ported "mattermost._flush_outbox"))
(PortStatus "channels/mattermost.py" "_ws_session" (Ported "mattermost._ws_session"))
(PortStatus "channels/mattermost.py" "_ws_loop" (Ported "mattermost._ws_loop"))
(PortStatus "channels/mattermost.py" "start_mattermost" (Ported "mattermost.start_mattermost"))
(PortStatus "channels/mattermost.py" "stop_mattermost" (Ported "mattermost.stop_mattermost"))
(PortStatus "channels/mattermost.py" "send_message" (Ported "mattermost.send_message"))
(PortStatus "channels/mattermost.py" "MattermostChannel.__init__" (Ported "background.channel"))
(PortStatus "channels/mattermost.py" "MattermostChannel.start" (Ported "mattermost.MattermostChannel.start"))
(PortStatus "channels/mattermost.py" "MattermostChannel.stop" (Ported "mattermost.MattermostChannel.stop"))
(PortStatus "channels/mattermost.py" "MattermostChannel.receive" (Ported "mattermost.MattermostChannel.receive"))
(PortStatus "channels/mattermost.py" "MattermostChannel.send" (Ported "mattermost.MattermostChannel.send"))
(PortStatus "channels/mattermost.py" "loadOmegaPlugin" (Ported "mattermost.loadOmegaPlugin"))
