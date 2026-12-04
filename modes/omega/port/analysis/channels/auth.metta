; Algorithmic points and port status of channels/auth.py (modes/omega/port/src/auth.metta).

(OmegaPoint "channels/auth.py" "authenticate_channel_user" the-saved-owner-wins
  "A channel with a saved owner allows that user and ignores every other, whatever secret they offer; without one, the secret makes its first user the owner, once in a run."
  (Test "tests/unit/omega_port_auth.metta" authentication-matches-upstream))
(OmegaPoint "channels/auth.py" "is_auth_enabled" unknown-means-required
  "A gateway that cannot say whether authentication is on counts as requiring it, and is asked again next time; without a gateway it is on when the secret is set."
  (Test "tests/unit/omega_port_auth.metta" authentication-matches-upstream))
(OmegaPoint "channels/auth.py" "load_channel_auth_state" groups-of-the-owner
  "A group is open when the last record about it that the saved owner wrote opens it; records of anyone else, and lines that are not JSON objects, are passed over with a warning."
  (Test "tests/unit/omega_port_auth.metta" authentication-matches-upstream))
(OmegaPoint "channels/auth.py" "_gateway_request" no-retry-of-a-malformed-change
  "A change the gateway refuses as malformed is ignored rather than raised, since the Telegram update that asked for it would otherwise be tried again forever; a lookup raises."
  (Test "tests/unit/omega_port_auth.metta" authentication-matches-upstream))

(PortStatus "channels/auth.py" "get_proxy_url" (Ported "auth.get_proxy_url"))
(PortStatus "channels/auth.py" "_gateway_request" (Ported "auth._gateway_request"))
(PortStatus "channels/auth.py" "_local_auth_secret" (Ported "crypto:env-trimmed-compare-digest"))
(PortStatus "channels/auth.py" "is_auth_enabled" (Ported "auth.is_auth_enabled"))
(PortStatus "channels/auth.py" "verify_token" (Ported "auth.verify_token"))
(PortStatus "channels/auth.py" "_channel_auth_user_path" (Ported "auth._channel_auth_user_path"))
(PortStatus "channels/auth.py" "store_channel_authenticated_user_id" (Ported "auth.store_channel_authenticated_user_id"))
(PortStatus "channels/auth.py" "get_channel_saved_user_id" (Ported "auth.get_channel_saved_user_id"))
(PortStatus "channels/auth.py" "authenticate_channel_user" (Ported "auth.authenticate_channel_user"))
(PortStatus "channels/auth.py" "get_channel_authenticated_user_id" (Ported "auth.get_channel_authenticated_user_id"))
(PortStatus "channels/auth.py" "_channel_auth_group_path" (Ported "auth._channel_auth_group_path"))
(PortStatus "channels/auth.py" "_append_json_line" (Ported "auth._append_json_line"))
(PortStatus "channels/auth.py" "load_channel_auth_state" (Ported "auth.load_channel_auth_state"))
(PortStatus "channels/auth.py" "load_channel_auth_state.<locals>.read_records" (Ported "auth.read-records"))
(PortStatus "channels/auth.py" "store_channel_authenticated_group_id" (Ported "auth.store_channel_authenticated_group_id"))
(PortStatus "channels/auth.py" "get_channel_saved_group_id" (Ported "auth.get_channel_saved_group_id"))
(PortStatus "channels/auth.py" "authorize_channel_group" (Ported "auth.authorize_channel_group"))
(PortStatus "channels/auth.py" "revoke_channel_group" (Ported "auth.revoke_channel_group"))
