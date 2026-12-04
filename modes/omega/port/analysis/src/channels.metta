; Algorithmic points and port status of src/channels.py
; (modes/omega/port/src/channels.metta).

(OmegaPoint "src/channels.py" "commChannelStart" selection-before-start
  "The channel is selected before it starts, so a failed start leaves it selected; an unregistered name is logged, raised, and leaves none selected."
  (Test "tests/unit/omega_port_channels.metta" channels-match-upstream))
(OmegaPoint "src/channels.py" "commChannelReceive" control-messages
  "What the channel received is split at ' | '; each part that is a /memory-export command is answered on the channel and taken out, and the rest is joined again."
  (Test "tests/unit/omega_port_channels.metta" channels-match-upstream))

(PortStatus "src/channels.py" "_authenticated_export_principal" (Ported "channels._authenticated_export_principal"))
(PortStatus "src/channels.py" "handle_control_message" (Ported "channels.handle_control_message"))
(PortStatus "src/channels.py" "registerCommChannel" (Ported "channels.registerCommChannel"))
(PortStatus "src/channels.py" "commChannelStart" (Ported "channels.commChannelStart"))
(PortStatus "src/channels.py" "commChannelReceive" (Ported "channels.commChannelReceive"))
(PortStatus "src/channels.py" "commChannelSend" (Ported "channels.commChannelSend"))
