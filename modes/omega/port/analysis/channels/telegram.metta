; Algorithmic points and port status of channels/telegram.py (modes/omega/port/src/telegram.metta).

(OmegaPoint "channels/telegram.py" "_poll_loop" read-once-processed
  "An update counts as read only after it was processed: the next request's offset moves past it then, so one that fails is asked for again."
  (Test "tests/unit/omega_port_telegram.metta" telegram-matches-upstream))
(OmegaPoint "channels/telegram.py" "_poll_loop" a-thread-beside-the-loop
  "The thread polls and delivers while the agent's loop thinks. It is a process of its own here, which answers the loop's calls wherever it waits (background.metta)."
  (Test "tests/unit/omega_port_background.metta" received-while-polling))
(OmegaPoint "channels/telegram.py" "send_message" the-reply-names-its-chat
  "A received text starts with its chat and message in brackets, and a reply that starts with the same goes there as a reply; without them it goes to the owner, and waits until there is one. Only the owner, the groups the owner opened or the configured chats can be named."
  (Test "tests/unit/omega_port_telegram.metta" telegram-matches-upstream))
(OmegaPoint "channels/telegram.py" "_is_allowed_message" who-is-heard
  "With authentication the first private chat that gives the secret makes its user the owner, who alone is heard in private and alone opens and closes groups, where everyone is heard. Without it the configured chats are heard, or the first that writes."
  (Test "tests/unit/omega_port_telegram.metta" telegram-matches-upstream))

(PortStatus "channels/telegram.py" "_enqueue_message" (Ported "telegram._enqueue_message"))
(PortStatus "channels/telegram.py" "getLastMessage" (Ported "telegram.getLastMessage"))
(PortStatus "channels/telegram.py" "_ready_to_send" (Ported "telegram._ready_to_send"))
(PortStatus "channels/telegram.py" "_deliver_outbound" (Ported "telegram._deliver_outbound"))
(PortStatus "channels/telegram.py" "_flush_outbox" (Ported "telegram._flush_outbox"))
(PortStatus "channels/telegram.py" "_ready_to_route_deferred_default" (Ported "telegram._ready_to_route_deferred_default"))
(PortStatus "channels/telegram.py" "_route_deferred_default" (Ported "telegram._route_deferred_default"))
(PortStatus "channels/telegram.py" "_flush_deferred_default_outbox" (Ported "telegram._flush_deferred_default_outbox"))
(PortStatus "channels/telegram.py" "_parse_outbound_message" (Ported "telegram._parse_outbound_message"))
(PortStatus "channels/telegram.py" "_is_allowed_outbound_target" (Ported "telegram._is_allowed_outbound_target"))
(PortStatus "channels/telegram.py" "send_message" (Ported "telegram.send_message"))
(PortStatus "channels/telegram.py" "_parse_auth_candidate" (Ported "telegram._parse_auth_candidate"))
(PortStatus "channels/telegram.py" "_is_auth_command" (Ported "telegram._is_auth_command"))
(PortStatus "channels/telegram.py" "_first_token" (Ported "telegram._first_token"))
(PortStatus "channels/telegram.py" "_is_targeted_command" (Ported "telegram._is_targeted_command"))
(PortStatus "channels/telegram.py" "_is_bind_command" (Ported "telegram._is_bind_command"))
(PortStatus "channels/telegram.py" "_is_unbind_command" (Ported "telegram._is_unbind_command"))
(PortStatus "channels/telegram.py" "_command_argument" (Ported "telegram._command_argument"))
(PortStatus "channels/telegram.py" "_is_allowed_message" (Ported "telegram._is_allowed_message"))
(PortStatus "channels/telegram.py" "_display_name" (Ported "telegram._display_name"))
(PortStatus "channels/telegram.py" "_api_call" (Ported "telegram._api_call"))
(PortStatus "channels/telegram.py" "_initialize_bot_identity" (Ported "telegram._initialize_bot_identity"))
(PortStatus "channels/telegram.py" "_process_update" (Ported "telegram._process_update"))
(PortStatus "channels/telegram.py" "_poll_loop" (Ported "telegram._poll_loop"))
(PortStatus "channels/telegram.py" "_parse_admin_allowed_chats" (Ported "telegram._parse_admin_allowed_chats"))
(PortStatus "channels/telegram.py" "start_telegram" (Ported "telegram.start_telegram"))
(PortStatus "channels/telegram.py" "stop_telegram" (Ported "telegram.stop_telegram"))
(PortStatus "channels/telegram.py" "TelegramChannel.__init__" (Ported "background.channel"))
(PortStatus "channels/telegram.py" "TelegramChannel.start" (Ported "telegram.TelegramChannel.start"))
(PortStatus "channels/telegram.py" "TelegramChannel.stop" (Ported "telegram.TelegramChannel.stop"))
(PortStatus "channels/telegram.py" "TelegramChannel.receive" (Ported "telegram.TelegramChannel.receive"))
(PortStatus "channels/telegram.py" "TelegramChannel.send" (Ported "telegram.TelegramChannel.send"))
(PortStatus "channels/telegram.py" "loadOmegaPlugin" (Ported "telegram.loadOmegaPlugin"))
