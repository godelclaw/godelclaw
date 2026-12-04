; Algorithmic points and port status of channels/slack.py (modes/omega/port/src/slack.metta).

(OmegaPoint "channels/slack.py" "_poll_loop" which-channel
  "The configured channel is polled, or else the joined ones in turn, whose list is renewed after five minutes, until one's user is heard; that one is kept. A channel's first look only finds where its history ends, so old messages are not answered."
  (Test "tests/unit/omega_port_slack.metta" slack-matches-upstream))
(OmegaPoint "channels/slack.py" "_api_call" rate-limits
  "A rate limit, as a status or as an error in the answer, holds every later call back for the time the server names, or a minute when it names none."
  (Test "tests/unit/omega_port_slack.metta" slack-matches-upstream))
(OmegaPoint "channels/slack.py" "_poll_channel" attachments
  "An allowed message's files are downloaded up to a size and saved for the agent, whose message lists each with its place or why it failed; only Slack's own file hosts are asked, and a login page is no file."
  (Test "tests/unit/omega_port_slack.metta" attachments-are-saved))

(PortStatus "channels/slack.py" "_SlackRateLimitError.__init__" (Ported "slack.rate-limited"))
(PortStatus "channels/slack.py" "_slack_unwrap" (Ported "slack._slack_unwrap"))
(PortStatus "channels/slack.py" "_download_file" (Ported "slack._download_file"))
(PortStatus "channels/slack.py" "_set_last" (Ported "slack._set_last"))
(PortStatus "channels/slack.py" "getLastMessage" (Ported "slack.getLastMessage"))
(PortStatus "channels/slack.py" "_parse_auth_candidate" (Ported "slack._parse_auth_candidate"))
(PortStatus "channels/slack.py" "_is_auth_command" (Ported "slack._is_auth_command"))
(PortStatus "channels/slack.py" "_channel_label" (Ported "slack._channel_label"))
(PortStatus "channels/slack.py" "_is_allowed_message" (Ported "slack._is_allowed_message"))
(PortStatus "channels/slack.py" "_parse_retry_after" (Ported "slack._parse_retry_after"))
(PortStatus "channels/slack.py" "_set_rate_limit_backoff" (Ported "slack._set_rate_limit_backoff"))
(PortStatus "channels/slack.py" "_wait_for_rate_limit_window" (Ported "slack._wait_for_rate_limit_window"))
(PortStatus "channels/slack.py" "_api_call" (Ported "slack._api_call"))
(PortStatus "channels/slack.py" "_get_display_name" (Ported "slack._get_display_name"))
(PortStatus "channels/slack.py" "_cache_channel" (Ported "slack._cache_channel"))
(PortStatus "channels/slack.py" "_initialize_identity" (Ported "slack._initialize_identity"))
(PortStatus "channels/slack.py" "_validate_channel" (Ported "slack._validate_channel"))
(PortStatus "channels/slack.py" "_list_joined_channels" (Ported "slack._list_joined_channels"))
(PortStatus "channels/slack.py" "_initialize_cursor_for_channel" (Ported "slack._initialize_cursor_for_channel"))
(PortStatus "channels/slack.py" "_initialize_auto_bind_cursors" (Ported "slack._initialize_auto_bind_cursors"))
(PortStatus "channels/slack.py" "_refresh_auto_bind_channels" (Ported "slack._refresh_auto_bind_channels"))
(PortStatus "channels/slack.py" "_next_auto_bind_channel" (Ported "slack._next_auto_bind_channel"))
(PortStatus "channels/slack.py" "_poll_channel" (Ported "slack._poll_channel"))
(PortStatus "channels/slack.py" "_ready_to_send" (Ported "slack._ready_to_send"))
(PortStatus "channels/slack.py" "_deliver_outbound" (Ported "slack._deliver_outbound"))
(PortStatus "channels/slack.py" "_flush_outbox" (Ported "slack._flush_outbox"))
(PortStatus "channels/slack.py" "_poll_loop" (Ported "slack._poll_loop"))
(PortStatus "channels/slack.py" "start_slack" (Ported "slack.start_slack"))
(PortStatus "channels/slack.py" "stop_slack" (Ported "slack.stop_slack"))
(PortStatus "channels/slack.py" "send_message" (Ported "slack.send_message"))
(PortStatus "channels/slack.py" "SlackChannel.__init__" (Ported "background.channel"))
(PortStatus "channels/slack.py" "SlackChannel.start" (Ported "slack.SlackChannel.start"))
(PortStatus "channels/slack.py" "SlackChannel.stop" (Ported "slack.SlackChannel.stop"))
(PortStatus "channels/slack.py" "SlackChannel.receive" (Ported "slack.SlackChannel.receive"))
(PortStatus "channels/slack.py" "SlackChannel.send" (Ported "slack.SlackChannel.send"))
(PortStatus "channels/slack.py" "loadOmegaPlugin" (Ported "slack.loadOmegaPlugin"))
