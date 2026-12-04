; The authentication server of upstream's credential proxy (auth_state.metta), which
; proxy/nginx.sh starts beside nginx.
!(import! &self auth_state.metta)
!(auth_state.main)
