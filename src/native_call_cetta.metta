; The native owner of a prepared provider call: its immutable call facts, the
; seal of its prepared transport, and its owned phase. Decisions and ledger
; metadata are computed here. The host plan remains only as the handle that
; remaining host observers (display, turn health) take; no
; decision reads its fields.
;
; Phase: ready -> claiming -> claimed -> submitted, or -> refused, kept as one
; NativeCallPhaseV1 atom per live call, keyed by its correlation. Delivery
; releases it; a released owner is spent: it never begins again and a replay
; answers duplicate, never a second request. Publication is marked ready at
; most once.
!(import! &self (library json))
!(import! &self (library system))
!(import! &self ./llm_policy_cetta.metta)
!(import! &self (library math))

(: NativeCallOwnerV1 (-> %Undefined% %Undefined% %Undefined% %Undefined%))
(: CallPhaseV1 (-> %Undefined% %Undefined% %Undefined% %Undefined% %Undefined% %Undefined% %Undefined% %Undefined%))

; $facts is the json:parse value of the seed facts plus the bound fingerprint,
; wire model, prepared stream flag and cache layout.
; Constructed values stay inert in this dialect: every field is computed and
; bound before a record is built.
(= (call:owner $host $facts $seal)
   (let* (($id (lp:field $facts "correlation" ""))
          ($forgotten (call:forget $id))
          ($added (add-atom &self (NativeCallPhaseV1 $id (CallPhaseV1 ready () () () () JsonNull none)))))
     (NativeCallOwnerV1 $host $facts $seal)))
; Rebuild each atom from its matched field: an atom taken whole from a
; collapsed match is not found again by remove-atom in this engine.
(= (call:forget $id)
   (let* (($causes (collapse (match &self (NativeCallCauseV1 $id $cause) (remove-atom &self (NativeCallCauseV1 $id $cause)))))
          ($stated (collapse (match &self (NativeCallStatedV1 $id $code $message)
                                (remove-atom &self (NativeCallStatedV1 $id $code $message))))))
     (collapse (match &self (NativeCallPhaseV1 $id $phase) (remove-atom &self (NativeCallPhaseV1 $id $phase))))))
(= (call:release $owner) (call:forget (call:correlation $owner)))
; A live call: its phase exists from its binding until its release.
(= (call:live? $id)
   (not (== (collapse (match &self (NativeCallPhaseV1 $id $phase) True)) ())))

(= (call:native? $owner) (case $owner (((NativeCallOwnerV1 $h $f $s) True) ($other False))))
; The handle host observers take: an owner's, or a refused preparation's own.
(= (call:host $owner) (case $owner (((NativeCallOwnerV1 $host $f $s) $host) ($legacy $legacy))))
(= (call:fact (NativeCallOwnerV1 $host $facts $seal) $key $default) (lp:field $facts $key $default))
(= (call:phase $owner)
   (let* (($id (call:correlation $owner))
          ($found (collapse (match &self (NativeCallPhaseV1 $id $phase) $phase))))
     (if (== $found ()) (CallPhaseV1 spent () () () () JsonNull published) (car-atom $found))))
(= (call:set-phase $owner $value)
   (let* (($id (call:correlation $owner)) ($forgotten (call:forget $id)))
     (add-atom &self (NativeCallPhaseV1 $id $value))))

(= (call:seal-matches? (NativeCallOwnerV1 $host $facts $seal) $candidate) (== $seal $candidate))
(= (call:correlation $owner) (call:fact $owner "correlation" ""))
(= (call:protocol $owner) (call:fact $owner "protocol" ""))
(= (call:compaction? $owner) (== (call:fact $owner "purpose" "turn") "compaction"))
; A command answers with a program; a structured call or a compaction answers
; with its reply. A refused preparation's host handle answers as a command.
(= (call:command? $owner)
   (if (call:native? $owner) (== (call:fact $owner "kind" "command") "command") True))
(= (call:replies? $owner)
   (if (call:native? $owner) (or (not (call:command? $owner)) (call:compaction? $owner)) False))
; The decoder's (stream cap) facts, as response_decode_config gave them.
(= (call:decode-config $owner)
   (let* (($stream (if (== (call:fact $owner "prepared_stream" false) true) "true" "false"))
          ($cap (call:fact $owner "cap" 0)))
     ($stream $cap)))

; Not refused: the host's ready flag before this owner existed.
(= (call:ready? $owner)
   (let (CallPhaseV1 $status $t $s $r $soft $retry $publication) (call:phase $owner)
     (not (== $status refused))))
(= (call:startable? $owner)
   (let (CallPhaseV1 $status $t $s $r $soft $retry $publication) (call:phase $owner) (== $status ready)))
; One claim: the first begin moves ready to claiming; any other begin refuses.
(= (call:begin-claim $owner)
   (let (CallPhaseV1 $status $t $s $r $soft $retry $publication) (call:phase $owner)
     (if (== $status ready)
       (let $_ (call:set-phase $owner (CallPhaseV1 claiming $t $s $r $soft $retry $publication)) True)
       False)))
(= (call:claimed $owner)
   (let (CallPhaseV1 $status $t $s $r $soft $retry $publication) (call:phase $owner)
     (call:set-phase $owner (CallPhaseV1 claimed $t $s $r $soft $retry $publication))))
(= (call:refused $owner)
   (let (CallPhaseV1 $status $t $s $r $soft $retry $publication) (call:phase $owner)
     (call:set-phase $owner (CallPhaseV1 refused $t $s $r $soft $retry $publication))))
(= (call:submitted $owner $transport)
   (let* (((CallPhaseV1 $status $t $s $r $soft $retry $publication) (call:phase $owner))
          ($now (system:monotonic-ns)))
     (call:set-phase $owner (CallPhaseV1 submitted $transport $now $r $soft $retry $publication))))
; Whether the call was submitted, and the milliseconds since then (0 before).
(= (call:sent? $owner)
   (let (CallPhaseV1 $status $t $s $r $soft $retry $publication) (call:phase $owner) (not (== $s ()))))
(= (call:elapsed-ms $owner)
   (let (CallPhaseV1 $status $t $s $r $soft $retry $publication) (call:phase $owner)
     (if (== $s ()) 0 (max 0 (math:floor (/ (- (system:monotonic-ns) $s) 1000000))))))
; Only a submitted call owns a transport.
(= (call:owns? $owner $epoch $correlation $transport)
   (let (CallPhaseV1 $status $t $s $r $soft $retry $publication) (call:phase $owner)
     (if (== $t ()) False
       (and (== (lp:text $epoch) (call:fact $owner "epoch" ""))
            (and (== (lp:text $correlation) (call:correlation $owner)) (== $transport $t))))))
(= (call:retry-after $owner $seconds)
   (let* (((CallPhaseV1 $status $t $s $r $soft $retry $publication) (call:phase $owner))
          ($value (if (>= $seconds 0) $seconds JsonNull)))
     (call:set-phase $owner (CallPhaseV1 $status $t $s $r $soft $value $publication))))

; Why a call failed, as its observers saw it, kept with the call until its
; release: (CallDenied reason retry) an admission denial,
; (CallTransport kind code) a transport failure the engine classified,
; (CallRefusedResponse reason bound) an answer the engine refused to keep,
; CallConflict a completion without its local receipt, and (CallError type)
; any other failure, by the error class it stands for. A later observation
; replaces an earlier one; a fallback is noted only when there is none.
(= (call:note-cause $owner $cause)
   (let* (($id (call:correlation $owner))
          ($removed (collapse (match &self (NativeCallCauseV1 $id $old) (remove-atom &self (NativeCallCauseV1 $id $old))))))
     (add-atom &self (NativeCallCauseV1 $id $cause))))
(= (call:note-fallback-cause $owner $cause)
   (if (== (call:cause $owner) none) (call:note-cause $owner $cause) True))
(= (call:cause $owner)
   (let $id (call:correlation $owner)
     (case (collapse (match &self (NativeCallCauseV1 $id $cause) $cause)) ((() none) ($causes (car-atom $causes))))))
; The provider's own code and message for a request it rejected, sanitized
; where they were read (native_llm_host.stated_error).
(= (call:note-stated $owner ($code $message))
   (let* (($id (call:correlation $owner))
          ($removed (collapse (match &self (NativeCallStatedV1 $id $c $m) (remove-atom &self (NativeCallStatedV1 $id $c $m))))))
     (add-atom &self (NativeCallStatedV1 $id $code $message))))
(= (call:stated $owner)
   (let $id (call:correlation $owner)
     (case (collapse (match &self (NativeCallStatedV1 $id $code $message) (CallStated $code $message)))
       ((() (CallStated "" "")) ($stated (car-atom $stated))))))

; The call context of a completion's usage line: id, provider, model, purpose.
(= (call:context $owner)
   (let* (($id (call:correlation $owner)) ($provider (call:fact $owner "provider" ""))
          ($model (call:fact $owner "wire_model" "")) ($purpose (call:fact $owner "purpose" "turn")))
     (JsonObject ((JsonPair "call_id" $id) (JsonPair "provider" $provider)
                  (JsonPair "model" $model) (JsonPair "purpose" $purpose)))))
; Whether the soft wait has elapsed since submission, as 0 or 1.
(= (call:soft-elapsed $owner $now)
   (let (CallPhaseV1 $status $t $submitted $r $soft $retry $publication) (call:phase $owner)
     (if (== $submitted ()) 0
       (if (>= (- $now $submitted) (* (call:fact $owner "soft" 0) 1000000)) 1 0))))
; A progress record is due every two seconds, or at once when the soft state
; changes. Answers (due soft) and records the due observation.
(= (call:progress-due $owner)
   (let* (($now (system:monotonic-ns)) ($soft (call:soft-elapsed $owner $now))
          ((CallPhaseV1 $status $t $s $last $last-soft $retry $publication) (call:phase $owner)))
     (if (if (== $last ()) False (and (< (- $now $last) 2000000000) (== $soft $last-soft)))
       (False $soft)
       (let $_ (call:set-phase $owner (CallPhaseV1 $status $t $s $now $soft $retry $publication))
         (True $soft)))))

; The committed completion is published once; a repeated commit is refused.
(= (call:publication-ready $owner)
   (let (CallPhaseV1 $status $t $s $r $soft $retry $publication) (call:phase $owner)
     (if (== $publication none)
       (let $_ (call:set-phase $owner (CallPhaseV1 $status $t $s $r $soft $retry ready)) True)
       False)))

; The ledger's call metadata: the call facts and its owned phase.
(= (call:policy-metadata $owner)
   (let* (((CallPhaseV1 $status $t $s $r $last-soft $retry $publication) (call:phase $owner))
          ($sent (if (== $t ()) false true)) ($progress-soft (if (== $last-soft ()) 0 $last-soft))
          ($id (call:correlation $owner)) ($epoch (call:fact $owner "epoch" ""))
          ($provider (call:fact $owner "provider" "")) ($maximum (call:fact $owner "maximum" 0))
          ($fingerprint (call:fact $owner "fingerprint" "")) ($model (call:fact $owner "wire_model" ""))
          ($protocol (call:protocol $owner)) ($purpose (call:fact $owner "purpose" "turn"))
          ($activity (call:fact $owner "activity" "")) ($lane (call:fact $owner "lane" ""))
          ($guard (call:fact $owner "guard" JsonNull)) ($cap (call:fact $owner "cap" 0))
          ($soft-elapsed (call:soft-elapsed $owner (system:monotonic-ns)))
          ($origin (call:fact $owner "origin" (JsonObject ()))))
     (JsonObject
       ((JsonPair "id" $id) (JsonPair "epoch" $epoch) (JsonPair "provider" $provider)
        (JsonPair "maximum" $maximum) (JsonPair "fingerprint" $fingerprint) (JsonPair "model" $model)
        (JsonPair "protocol" $protocol) (JsonPair "purpose" $purpose) (JsonPair "activity" $activity)
        (JsonPair "lane" $lane) (JsonPair "guard" $guard) (JsonPair "cap" $cap) (JsonPair "sent" $sent)
        (JsonPair "soft_elapsed" $soft-elapsed) (JsonPair "progress_soft" $progress-soft)
        (JsonPair "retry_after" $retry) (JsonPair "origin" $origin)))))
; The request observation adds the Anthropic cache layout to the origin.
(= (call:request-metadata $owner)
   (let* (((JsonObject $pairs) (call:policy-metadata $owner))
          ($origin (call:request-origin $owner))
          ($with (call:with-origin $pairs $origin)))
     (JsonObject $with)))
(= (call:request-origin $owner)
   (let* (($layout (call:fact $owner "cache_layout" JsonNull))
          ((JsonObject $origin) (call:fact $owner "origin" (JsonObject ()))))
     (if (== $layout JsonNull) (JsonObject $origin)
       (let $extended (call:append $origin ((JsonPair "cache_layout" $layout))) (JsonObject $extended)))))
(= (call:with-origin $pairs $origin)
   (if (== $pairs ()) ()
     (let* (((JsonPair $key $value) (car-atom $pairs))
            ($pair (if (== $key "origin") (JsonPair "origin" $origin) (JsonPair $key $value)))
            ($rest (call:with-origin (cdr-atom $pairs) $origin)))
       (cons-atom $pair $rest))))
(= (call:append $front $back)
   (if (== $front ()) $back
     (let $rest (call:append (cdr-atom $front) $back) (cons-atom (car-atom $front) $rest))))

; The reply of a structured call or a compaction, built from the decoded
; result: the first choice's message, its finish reason, usage and the call id.
; Model text stays a native value; it never crosses the host as a symbol.
(= (call:member $object $key)
   (case $object (((JsonObject $pairs) (call:pair-value $pairs $key)) ($other JsonNull))))
(= (call:pair-value $pairs $key)
   (if (== $pairs ()) JsonNull
     (let (JsonPair $name $value) (car-atom $pairs)
       (if (== $name $key) $value (call:pair-value (cdr-atom $pairs) $key)))))
(= (call:reply $owner $legacy)
   (let* (($result (json-parse $legacy))
          ($choice (case (call:member $result "choices")
                     (((JsonArray $items) (if (== $items ()) JsonNull (car-atom $items))) ($other JsonNull))))
          ($message (call:member $choice "message")) ($finish (call:member $choice "finish_reason"))
          ($usage (case (call:member $result "usage") (((JsonObject $pairs) (JsonObject $pairs)) ($other-2 (JsonObject ())))))
          ($id (call:correlation $owner)))
     (ProviderReplyV1 (JsonObject ((JsonPair "message" $message) (JsonPair "finish" $finish)
                                   (JsonPair "usage" $usage) (JsonPair "call_id" (JsonString $id)))))))
; Written as structured_json_result wrote it (UTF-8, not ASCII-escaped), and
; replaced atomically, so a reader never sees a partial reply.
(= (call:write-reply $reply $path)
   (let* (($temporary (str:concat $path ".tmp"))
          ($_ (fs:write $temporary (json:stringify-python-with $reply ((ensure-ascii False)))))
          ($_ (fs:rename $temporary $path))) $reply))
