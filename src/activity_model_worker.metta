; One captured model activity, run by the native LLM client in a process of
; its own. The coordinator receives inert text and provenance: no model
; command is parsed or dispatched here. The controller starts this process
; under its own lifetime, so it ends when the controller does, and a call it
; interrupts leaves explicit uncertainty.
!(import! &self (library llm))
!(import! &self ./native_llm.metta)
!(import! &self ./state_file_cetta.metta)
(= (activity:field $request $key)
   (case (llm:v1:get $request $key) (((JsonString $text) $text) ((JsonNumber $text) (parse $text)) ($other $other))))
; The request's fingerprint is the native owner's fact; a refused preparation has none.
(= (activity:fingerprint $owner)
   (if (call:native? $owner) (call:fact $owner "fingerprint" "") ""))
(= (activity:call-id $owner) (if (call:native? $owner) (call:correlation $owner) ""))
; The call's state in the native ledger, or NoCallStateV1 before any claim.
(= (activity:call-state $owner)
   (if (call:native? $owner)
     (let* (($id (call:correlation $owner)) ($epoch (call:fact $owner "epoch" "")))
       (case (lp:native "llm-call-state" ($id $epoch))
         ((($state $reason) (if (== (get-type $state) String) (CallStateV1 $state $reason) NoCallStateV1))
          ($none NoCallStateV1))))
     NoCallStateV1))
; Without a call state, a refused preparation says why: an invalid request,
; or a configuration the host could not use; a prepared call was not started.
(= (activity:unstarted-reason $plan)
   (case $plan
     (((RefusedProviderCallV1 $host (CallRefusalV1 $facts (CallError "ValueError"))) "provider-request-invalid")
      ((RefusedProviderCallV1 $host (CallRefusalV1 $facts (CallPreparation $code))) "provider-request-invalid")
      ((RefusedProviderCallV1 $host (CallRefusalV1 $facts $cause)) "provider-configuration-error")
      ($prepared "provider-not-started"))))
(= (activity:reason-json $reason) (if (== (get-type $reason) String) (JsonString $reason) JsonNull))
(= (activity:text $content) (if (== (get-type $content) String) $content (repr $content)))
; The result envelope: completed carries the reply text, uncertain is unknown,
; anything else failed. An envelope over the channel bound is a failure of its own.
(= (activity:result $plan $content)
   (let* (($owner (llm:owner $plan)) ($found (activity:call-state $owner))
          ($state (case $found (((CallStateV1 $s1 $r1) $s1) ($missing "not-started"))))
          ($reason (case $found (((CallStateV1 $s2 $r2) $r2) ($absent (activity:unstarted-reason $plan)))))
          ($status (if (== $state "completed") "completed" (if (== $state "uncertain") "unknown" "failed")))
          ($value (if (== $state "completed") (activity:text $content) ""))
          ($id (activity:call-id $owner)) ($fingerprint (activity:fingerprint $owner))
          ($kind-pair (JsonPair "kind" (JsonString "model"))) ($status-pair (JsonPair "status" (JsonString $status)))
          ($id-pair (JsonPair "call_id" (JsonString $id))) ($value-pair (JsonPair "value" (JsonString $value)))
          ($reason-json (activity:reason-json $reason)) ($reason-pair (JsonPair "reason" $reason-json))
          ($base ($kind-pair $status-pair $id-pair $value-pair $reason-pair))
          ($fp-pair (JsonPair "request_fingerprint" (JsonString $fingerprint)))
          ($pairs (if (== $fingerprint "") $base (list:append $base ($fp-pair))))
          ($envelope (JsonObject $pairs))
          ($encoded (json:stringify-python-with $envelope ((ensure-ascii False) (separators "," ":")))))
     (if (<= (str:byte-length $encoded) 65536) $encoded
       (let* (($failed (JsonPair "status" (JsonString "failed"))) ($bound (JsonPair "reason" (JsonString "result-exceeds-channel-bound")))
              ($short (JsonObject ($kind-pair $failed $id-pair $bound))))
         (json:stringify-python $short)))))
; The result is written durably before this process ends: the controller reads it
; only from the file, and a missing file means the call's outcome is unknown.
!(once (let* (($request (json-parse (fs:read-text (system:getenv-or-default "METTACLAW_ACTIVITY_INPUT" ""))))
              ($selected (model:current (activity:field $request "model")))
              ($plan (pcall:command-plan $selected (activity:field $request "tokens")
                                         (activity:field $request "effort") (activity:field $request "prompt")))
              ($content (llm:run $plan))
              ($encoded (activity:result $plan $content)))
          (sf:replace (system:getenv-or-default "METTACLAW_ACTIVITY_RESULT" "") $encoded 384 True)))
