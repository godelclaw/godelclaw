; Algorithmic points and port status of channels/wschat.py (modes/omega/port/src/wschat.metta).

(OmegaPoint "channels/wschat.py" "_listen_once" resume
  "Every connection starts by naming the last message seen, so the server can send the later ones again; a message is known by its number and heard once. What was written while disconnected goes out next, in order, and stays first if that fails."
  (Test "tests/unit/omega_port_wschat.metta" websocket-channel-matches-upstream))
(OmegaPoint "channels/wschat.py" "_listener_loop" back-off
  "A lost connection is tried again after 1, 2, 4 and so on to 30 seconds, each up to a fifth longer at random.")

(PortStatus "channels/wschat.py" "_ensure_websockets_available" (Bound "(library io)"))
(PortStatus "channels/wschat.py" "_connect_client" (Ported "wschat._connect_client"))
(PortStatus "channels/wschat.py" "_resolve_connection_inputs" (Ported "wschat._resolve_connection_inputs"))
(PortStatus "channels/wschat.py" "_build_resume_frame" (Ported "wschat._build_resume_frame"))
(PortStatus "channels/wschat.py" "_set_connection" (Ported "wschat._set_connection"))
(PortStatus "channels/wschat.py" "_clear_connection" (Ported "wschat._clear_connection"))
(PortStatus "channels/wschat.py" "_send_json" (Ported "wschat._send_json"))
(PortStatus "channels/wschat.py" "_enqueue_user_message" (Ported "wschat._enqueue_user_message"))
(PortStatus "channels/wschat.py" "_handle_frame" (Ported "wschat._handle_frame"))
(PortStatus "channels/wschat.py" "_drain_outbox" (Ported "wschat._drain_outbox"))
(PortStatus "channels/wschat.py" "_listen_once" (Ported "wschat._listen_once"))
(PortStatus "channels/wschat.py" "_listener_loop" (Ported "wschat._listener_loop"))
(PortStatus "channels/wschat.py" "start_websocket" (Ported "wschat.start_websocket"))
(PortStatus "channels/wschat.py" "stop_websocket" (Ported "wschat.stop_websocket"))
(PortStatus "channels/wschat.py" "getLastMessage" (Ported "wschat.getLastMessage"))
(PortStatus "channels/wschat.py" "send_message" (Ported "wschat.send_message"))
(PortStatus "channels/wschat.py" "WSChannel.__init__" (Ported "background.channel"))
(PortStatus "channels/wschat.py" "WSChannel.start" (Ported "wschat.WSChannel.start"))
(PortStatus "channels/wschat.py" "WSChannel.stop" (Ported "wschat.WSChannel.stop"))
(PortStatus "channels/wschat.py" "WSChannel.receive" (Ported "wschat.WSChannel.receive"))
(PortStatus "channels/wschat.py" "WSChannel.send" (Ported "wschat.WSChannel.send"))
(PortStatus "channels/wschat.py" "loadOmegaPlugin" (Ported "wschat.loadOmegaPlugin"))
