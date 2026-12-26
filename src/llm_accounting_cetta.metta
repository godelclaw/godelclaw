; The native call owner records its policy and lifecycle in the native LLM
; ledger. Host calls here only publish existing host effects.
!(import! &self ./native_lifetime_cetta.metta)
!(import! &self ./iteration.metta)
!(import! &self ./src/provider_host_cetta.metta)
!(import! &self ./interop_flags_cetta.metta)
!(import! &self ./native_call_cetta.metta)
!(import! &self ./completion_effects_cetta.metta)
!(import! &self ./rejection_gate_cetta.metta)
!(import! &self ./turn_health_cetta.metta)
!(import! &self ./display_cetta.metta)
!(import! &self ./commentary_observer_cetta.metta)
!(import! &self ./progress_receipt_cetta.metta)
!(import! &self ./call_failure_cetta.metta)

(: account:ready (-> %Undefined% %Undefined%))
(= (account:ready $plan) (call:ready? $plan))

(: account:metadata (-> %Undefined% %Undefined%))
(= (account:metadata $plan) (call:policy-metadata $plan))
(: account:reject (-> %Undefined% %Undefined% %Undefined% %Undefined%))
; A refused admission or claim: a provider cooldown or a full call capacity is
; an admission denial with its retry-after; any other refusal is the ledger's
; accounting failure.
(= (account:reject $plan $reason $retry)
   (let* (($native (call:refused $plan))
          ($text (lp:text $reason))
          ($noted (if (or (== $text "provider-cooldown") (== $text "native-call-capacity"))
                    (call:note-cause $plan (CallDenied $text $retry))
                    (call:note-fallback-cause $plan (CallError "RuntimeError")))))
     False))
(: account:cleanup-unsent (-> %Undefined% %Undefined% %Undefined%))
(= (account:cleanup-unsent $plan $metadata)
   (let $ignored1 (nl:fail $metadata "submit-error" JsonNull JsonNull
                       (lp:field $metadata "soft_elapsed" 0) (system:wall-time))
     (account:reject $plan "native-admission-error" -1)))
(: account:claimed (-> %Undefined% %Undefined% %Undefined% %Undefined%))
(= (account:claimed $plan $metadata $answer)
   (case $answer
     (((LedgerChanged True)
       (let* (($shown (account:shown $plan)) ($_ (call:claimed $plan))) True))
      ((LedgerChanged False)
       (case (lp:fail (lp:field $metadata "id" "") False JsonNull JsonNull (system:wall-time))
         (((LedgerError $ignored2) (account:reject $plan "native-claim-error" -1))
          ($settled (account:reject $plan "native-call-capacity" -1)))))
      ($error (account:cleanup-unsent $plan $metadata)))))
; A claimed call opens its display (src/display_cetta.metta), and its
; commentary observer when commentary is on (src/commentary_observer_cetta.metta).
; Neither can refuse the call.
(: account:shown (-> %Undefined% %Undefined%))
(= (account:shown $plan)
   (let* (($opened (display:call-begin (call:correlation $plan) (call:compaction? $plan)
                     (call:fact $plan "provider" "") (call:fact $plan "purpose" "turn")
                     (call:fact $plan "wire_model" "")))
          ($observed (if (== (call:fact $plan "commentary" false) true)
                       (observer:begin (call:correlation $plan) (call:protocol $plan)
                                       (== (call:fact $plan "prepared_stream" false) true) (call:fact $plan "cap" 0))
                       True)))
     True))
(: account:admitted (-> %Undefined% %Undefined% %Undefined% %Undefined%))
(= (account:admitted $plan $metadata $answer)
   (case $answer
     (((LedgerAdmitted $ignored3) (account:claimed $plan $metadata (nl:claim $metadata (system:wall-time))))
      ((LedgerDenied $reason $retry) (account:reject $plan $reason $retry))
      ($error (account:reject $plan "native-admission-error" -1)))))
(: account:claim (-> %Undefined% %Undefined%))
(= (account:claim $plan)
   (if (not (call:begin-claim $plan)) False
     (let $metadata (account:metadata $plan)
       (account:admitted $plan $metadata
         (lp:admit (lp:field $metadata "id" "") (lp:field $metadata "provider" "")
                   (lp:field $metadata "maximum" 0) (lp:field $metadata "fingerprint" "") (system:wall-time))))))
; An empty origin is described as null, as the retired host route did.
(: account:request-origin (-> %Undefined% %Undefined%))
(= (account:request-origin $metadata)
   (let $origin (lp:field $metadata "origin" JsonNull)
     (if (ue:truthy $origin) $origin JsonNull)))
(: account:describe (-> %Undefined% %Undefined%))
(= (account:describe $plan)
   (let $metadata (call:request-metadata $plan)
     (case (lp:describe-origin (lp:field $metadata "id" "") (lp:field $metadata "model" "")
                        (lp:field $metadata "protocol" "") (lp:field $metadata "purpose" "turn")
                        "native" (account:request-origin $metadata) (system:wall-time))
       (((LedgerChanged $ignored4) True)
        ($error (let $ignored5 (host-native:accounting-observation-error (call:host $plan) "metadata") False))))))
(: account:submitted (-> %Undefined% %Undefined% %Undefined%))
; A submitted turn or structured call starts its health record; a compaction
; is maintenance and leaves it alone. The provider's wait is the last progress
; receipt before the answer: it owns the watchdog to the call's deadline.
(= (account:submitted $plan $id)
   (let* (($started (if (call:compaction? $plan) 1
                      (health:start (call:fact $plan "provider" "unknown") (call:fact $plan "wire_model" ""))))
          ($waiting (progress:provider-wait (call:fact $plan "timeout" 0)))
          ($native (call:submitted $plan $id))
          ($metadata (account:metadata $plan)))
     (case (nl:submitted $metadata $id (system:wall-time))
       (
        ((LedgerChanged $changed) 1)
        ($error (host-native:accounting-observation-error (call:host $plan) "submitted"))))))
(: account:progress (-> %Undefined% %Undefined% %Undefined% %Undefined%))
; The owner paces its own records; host observers hear only due records.
(= (account:progress $plan $bytes $quiet)
   (case (call:progress-due $plan)
     (((True $soft)
       (let* (($health (if (call:compaction? $plan) 1
                         (health:progress $bytes $quiet $soft (call:fact $plan "timeout" 0))))
              ($received (progress:provider-data $bytes))
              ($metadata (account:metadata $plan)))
         (case (nl:progress $metadata $bytes $quiet (lp:field $metadata "progress_soft" 0) (system:wall-time))
           (((LedgerChanged $changed) 1)
            ($error (host-native:accounting-observation-error (call:host $plan) "progress"))))))
      ((False $soft) 1))))
(: account:failed (-> %Undefined% %Undefined% %Undefined% %Undefined% %Undefined%))
; A failed call is reported and settled natively, from its own facts and what
; its observers saw (account:report). A deterministic rejection of a command
; turn latches the rejection gate first: the host may hold its block in
; memory only.
(= (account:failed $plan $correlation $kind $status)
   (let* (($latched (if (account:rejection? $plan $kind $status) (gate:latch) False))
          ($ended (display:call-final (call:correlation $plan) none (lp:text $kind))))
     (account:failure $plan $correlation $kind $status)))
(= (account:rejection? $plan $kind $status)
   (if (== $kind http-status)
     (if (call:command? $plan) (if (call:compaction? $plan) False (gate:invalid-request? $status)) False)
     False))
(= (account:failure $plan $correlation $kind $status)
   (if (account:ready $plan)
     (let* (($metadata (account:metadata $plan))
            ($retry (lp:field $metadata "retry_after" JsonNull))
            ($seconds (if (== $retry JsonNull) -1 $retry)))
       (case (nl:fail $metadata (lp:text $kind) (if (ue:equal $status 0) JsonNull $status)
                      $retry (lp:field $metadata "soft_elapsed" 0) (system:wall-time))
         (((LedgerError $ignored10)
           (let $ignored11 (host-native:accounting-observation-error (call:host $plan) "failure")
             (account:report $plan $kind $status $seconds)))
          ($settled (account:report $plan $kind $status $seconds)))))
     (account:report $plan $kind $status -1)))
; A completion with no matching local receipt: the provider is not asked again.
(= (account:conflict $plan)
   (let $noted (call:note-cause $plan CallConflict)
     (account:report $plan local-completion-conflict 0 -1)))
; The report names the failure, the provider, whether the call was sent, how
; long it waited and its deadline, from the call's own phase.
(= (account:report $plan $kind $status $retry)
   (let* (($cause (call:cause $plan)) ($stated (call:stated $plan))
          ($failure (failure:of $cause $kind $status $retry))
          ($line (failure:line $cause (call:fact $plan "provider" "unknown") $kind $status (call:sent? $plan)
                               (call:elapsed-ms $plan) (call:fact $plan "timeout" 0) $stated))
          ($logged (system:write stderr $line)))
     (account:settle (call:fact $plan "kind" "command") (call:fact $plan "purpose" "turn") $failure $stated
                     (call:fact $plan "correction" ""))))
; A preparation the seed or the codec refused never had an owner: its facts
; are the seed's, and it was not sent.
(= (account:refused $kind $purpose $provider $cause)
   (let* (($failure (failure:of $cause admission-error 0 -1))
          ($line (failure:line $cause $provider admission-error 0 False 0 0 (CallStated "" "")))
          ($logged (system:write stderr $line)))
     (account:settle $kind $purpose $failure (CallStated "" "") "")))
; Settling a failure:
; - a compaction is maintenance and paces nothing. The context's compaction
;   command gets whether a later try can pass and the retry-after
;   (CompactionFailedV1 retryable retry); a coding session's compaction, a
;   structured call, ends like that session's other calls;
; - a command turn's deterministic rejection is retained (provider_rejection)
;   with the corrective state its plan captured; its facts are paced and
;   recorded natively, and the turn answers the empty command list;
; - a request refused with a new picture in it goes out again at once, without
;   that picture: each such refusal takes pictures out, so they come to an end;
; - a structured call is paced the same way, and its caller's evaluation ends
;   with the error its class names (host-native:structured-failed): there
;   is no native raise that its catch could catch.
(= (account:settle $kind $purpose (CallFailureV1 $code $type $status $transient $retry) $stated $correction)
   (if (== $purpose "compaction")
     (if (== $kind "command") (failure:compaction (CallFailureV1 $code $type $status $transient $retry))
       (host-native:structured-failed $status $type))
     (let* (($rejected (and (== $kind "command") (gate:invalid-request? $status)))
            ((CallStated $stated-code $stated-message) $stated)
            ($pictures (if $rejected (if (== (rejection:reason $status $stated-code $stated-message) "invalid-request") (pictures:refused $stated-message) False) False))
            ($retained (if (and $rejected (not $pictures)) (host-native:rejected $status $stated-code $stated-message $correction) False))
            ($paced (if $pictures (health:paced ("failed" $code 0 False 0 False False))
                      (health:paced ("failed" $code $status $transient $retry (failure:blocked) False)))))
       (if (== $kind "command") $paced (host-native:structured-failed $status $type)))))

; A retained rejection blocks retries; only a possible block asks the host.
(= (failure:blocked)
   (if (gate:possible?) (not (host:flag (host-native:request-allowed))) False))

; A command whose output the contract rejected: the ledger records the code
; the native classification gave, after the completion it belongs to.
(: account:note-rejection (-> %Undefined% %Undefined% %Undefined%))
(= (account:note-rejection $plan $decision)
   (case $decision
     (((CommentaryRejectedV1 $code)
       (let $logged (system:write stderr (account:rejection-line $plan (lp:text $code)))
         (case (nl:command-output-rejected (account:metadata $plan) (lp:text $code) (system:wall-time))
           (((LedgerError $ignored12) (host-native:accounting-observation-error (call:host $plan) "rejection"))
            ($recorded 1)))))
      ($other 1))))
; The log line for an answer that could not be read as commands.
(: account:rejection-line (-> %Undefined% %Undefined% %Undefined%))
(= (account:rejection-line $plan $code)
   (let* (($known (or (== $code "incomplete-output") (or (== $code "invalid-native-tool")
                                                         (== $code "refused-or-structured-output"))))
          ($name (if $known $code "invalid-envelope")))
     (str:join "" ("[command_contract] rejected; code=" $name "\n"))))
; The completion's effects, recorded once: its observation, the calibration
; of the model the call captured, and an Anthropic call's usage tally. A
; compaction is maintenance: it leaves the turn's observation and calibration
; alone. No effect can fail delivery.
; The journal names the completed visit. A projection cannot grant a
; second publication. A charge here is measured usage, never the estimate
; used when admitting the call.
(= (account:effects $plan $legacy $usage $report $tally)
   (let* (($measured (effects:object-or-empty $usage))
          ($context (call:context $plan))
          ($_ (if (== $report ("On"))
                (catch (effects:completion (json:parse $legacy) (call:fact $plan "prompt_layout" JsonNull)
                                           $context (ue:evidence $measured)))
                (catch (effects:tell-usage (system:wall-time) $measured $context))))
          ($bytes (call:fact $plan "prompt_bytes" 0))
          ($_ (if (and (== $report ("On")) (> $bytes 0))
                (catch (effects:calibrate $bytes $measured (call:fact $plan "selected_model" ""))) True))
          ($_ (if (== $tally ("On")) (catch (effects:tally $measured)) True)))
     True))
; The committed completion is published once: its effects, its commentary,
; the host's program release, the display's end, the turn's health, then the
; answer. A replayed completion publishes nothing. The host's decision ends
; the turn's phase: a released program completes it; a rejected or empty
; output comes back as failure facts, paced and recorded natively.
(: account:publish (-> %Undefined% %Undefined% %Undefined% %Undefined% %Undefined% %Undefined% %Undefined% %Undefined%))
(= (account:publish $plan $epoch $correlation $legacy $canonical $usage $decision)
   (let $publication (iteration:publication (call:compaction? $plan)
                        (== (call:fact $plan "provider" "") "anthropic") (call:publication-ready $plan))
     (case $publication
       (((Transition ("Publish" $report $tally) ("None") ("Booked" $_ $_ ("Nil")))
         (let* (($_ (account:effects $plan $legacy $usage $report $tally))
                ($_ (observer:decision (call:correlation $plan) $decision))
                ($released (account:release $plan $legacy $decision))
                ($_ (account:answered $released))
                ($_ (account:displayed $plan $legacy $decision $released))
                ($answer (account:health $released))
                ($_ (account:note-rejection $plan $decision)))
           (if (call:replies? $plan) (call:reply $plan $legacy) $answer)))
        ((Transition ("Replay") ("None") ("Nil")) (host-native:completion-duplicate (call:host $plan)))
        ($bad (Error account:publish (Incomplete publication-rule-failed)))))))
; The host's release of a completion: a command's program, from the
; contract's decision; a structured call's answer. A compaction is
; maintenance: the host has nothing to release.
(= (account:release $plan $legacy $decision)
   (if (call:compaction? $plan) 1
     (case $decision
       (((CommentaryAcceptedV1 $program $publication)
         (host-native:finish (call:host $plan) $legacy "accepted" $program ""))
        ((CommentaryRejectedV1 $code)
         (host-native:finish (call:host $plan) $legacy "rejected" "" $code))
        ($not-applied (host-native:finish (call:host $plan) $legacy))))))
; A released answer ends the provider wait for the watchdog.
(= (account:answered $released)
   (case $released
     ((("completed" $program $bytes) (progress:phase "provider-result"))
      (("completed" $bytes) (progress:phase "provider-result"))
      ($other 1))))
; The display's end of a published completion: a compaction's, a structured
; call's, a released command's or a rejected command output's. A command
; whose output was empty leaves its attempt as the host's finish did.
(= (account:displayed $plan $legacy $decision $released)
   (let $attempt (call:correlation $plan)
     (if (call:compaction? $plan) (display:call-final $attempt none (display:result-reason $legacy))
       (case $decision
         (((CommentaryRejectedV1 $code) (display:call-final $attempt (display:result-message $legacy) "rejected"))
          ($accepted
           (case $released
             ((("completed" $program $bytes)
               (display:call-final $attempt (display:result-message $legacy) (display:result-reason $legacy)))
              (("completed" $bytes)
               (display:call-final $attempt (display:result-message $legacy) (display:result-reason $legacy)))
              ($failure (display:call-drop $attempt))))))))))
(= (account:health $decision)
   (case $decision
     ((("completed" $program $bytes)
       (let* (($recorded (health:complete $bytes)) ($answered (health:answered)) ($phase (health:turn-completed)))
         $program))
      (("completed" $bytes) (let $recorded (health:complete $bytes) 1))
      ($other (health:paced $other)))))
(: account:finished (-> %Undefined% %Undefined% %Undefined% %Undefined% %Undefined% %Undefined% %Undefined% %Undefined% %Undefined% %Undefined%))
(= (account:finished $plan $metadata $epoch $correlation $legacy $canonical $usage $decision $answer)
   (account:finished-step $plan $metadata $epoch $correlation $legacy $canonical $usage $decision 0 $answer))
(: account:finished-step (-> %Undefined% %Undefined% %Undefined% %Undefined% %Undefined% %Undefined% %Undefined% %Undefined% %Undefined% %Undefined% %Undefined%))
(= (account:finished-step $plan $metadata $epoch $correlation $legacy $canonical $usage $decision $attempt $answer)
   (case $answer
     (((LedgerChanged True) (account:publish $plan $epoch $correlation $legacy $canonical $usage $decision))
      ((LedgerChanged False) (account:reconcile $plan $metadata $epoch $correlation $legacy $canonical $usage $decision $attempt))
      ((LedgerInvalid $invalid) (account:failed $plan $correlation invalid-native-evidence 0))
      ((LedgerError $storage) (account:reconcile $plan $metadata $epoch $correlation $legacy $canonical $usage $decision $attempt))
      ($invalid (account:conflict $plan)))))

; Keep the received answer in this owned continuation. Local write/read errors
; never escape into a caller's provider-retry loop, and never release the lease.
(: account:reconcile (-> %Undefined% %Undefined% %Undefined% %Undefined% %Undefined% %Undefined% %Undefined% %Undefined% %Undefined% %Undefined%))
(= (account:reconcile $plan $metadata $epoch $correlation $legacy $canonical $usage $decision $attempt)
   (case (nl:completion-state $metadata (lp:text $canonical))
     (((LedgerCompletion committed) (account:publish $plan $epoch $correlation $legacy $canonical $usage $decision))
      ((LedgerCompletion pending)
       (let* (($wait (account:recording-wait $plan $attempt))
              ($reason (lp:field (account:first-choice (json:parse $legacy)) "finish_reason" "unknown")))
         (account:finished-step $plan $metadata $epoch $correlation $legacy $canonical $usage $decision (+ $attempt 1)
           (nl:complete $metadata $usage $reason (lp:text $canonical)
                        (lp:field $metadata "soft_elapsed" 0) (system:wall-time)))))
      ((LedgerError $unreadable)
       (let $wait (account:recording-wait $plan $attempt)
         (account:reconcile $plan $metadata $epoch $correlation $legacy $canonical $usage $decision (+ $attempt 1))))
      ($conflict (account:conflict $plan)))))
; A received answer waits for local storage: the health record says so, and
; the host paces the retry.
(= (account:recording-wait $plan $attempt)
   (let $recorded (if (call:compaction? $plan) 1 (health:record-wait $attempt))
     (host-native:completion-wait (call:host $plan) $attempt)))
; $decision is the command contract's classification of this output, or
; CommentaryNotAppliedV1 when the contract does not apply to the call.
(: account:complete (-> %Undefined% %Undefined% %Undefined% %Undefined% %Undefined% %Undefined%))
(= (account:complete $plan $epoch $correlation $legacy $canonical)
   (account:complete-classified $plan $epoch $correlation $legacy $canonical CommentaryNotAppliedV1))
(: account:complete-classified (-> %Undefined% %Undefined% %Undefined% %Undefined% %Undefined% %Undefined% %Undefined%))
(= (account:complete-classified $plan $epoch $correlation $legacy $canonical $decision)
   (let* (($metadata (account:metadata $plan)) ($result (json:parse $legacy))
          ($choice (account:first-choice $result))
          ($reason (lp:field $choice "finish_reason" "unknown"))
          ($usage (lp:field $result "usage" (JsonObject ())))
          ($message (lp:field $choice "message" (JsonObject ()))))
     (if (or (not (ue:equal (lp:text $epoch) (lp:field $metadata "epoch" "")))
             (not (ue:equal (lp:text $correlation) (lp:field $metadata "id" ""))))
       (account:failed $plan $correlation correlation-error 0)
       (if (not (or (ue:equal $reason "stop") (or (ue:equal $reason "tool_calls")
                     (or (ue:equal $reason "length") (or (ue:equal $reason "refusal") (ue:equal $reason "content_filter"))))))
         (account:failed $plan $correlation unfinished-provider-response 0)
         (if (and (or (ue:equal $reason "refusal") (ue:equal $reason "content_filter"))
                  (ue:truthy (lp:field $message "tool_calls" JsonNull)))
           (account:failed $plan $correlation refused-tool-call 0)
           (account:finished $plan $metadata $epoch $correlation $legacy $canonical $usage $decision
             (nl:complete $metadata $usage $reason (lp:text $canonical)
                          (lp:field $metadata "soft_elapsed" 0) (system:wall-time))))))))
(: account:first-choice (-> %Undefined% %Undefined%))
(= (account:first-choice $result)
   (case (lp:field $result "choices" (JsonArray ()))
     (((JsonArray $items) (if (ue:equal $items ()) (JsonObject ()) (car-atom $items)))
      ($other (JsonObject ())))))
