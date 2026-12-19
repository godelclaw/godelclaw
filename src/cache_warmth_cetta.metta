; A long rest and the provider's memory. Anthropic keeps what it has read of a
; conversation for an hour after its last reading; an agent that wakes later
; pays for all of it anew, at forty times the price of reading it from there.
; So shortly before the hour is over the last request is read once more, with
; no answer asked for. That goes on until the readings have cost what reading
; it anew costs: stopping there never costs more than twice the best that
; could have been done (patient_le_two_mul_best, KeptDerivations.lean).
!(import! &self (library io))
!(import! &self (library str))
!(import! &self (library system))
!(import! &self ./src/completion_effects_cetta.metta)
!(import! &self ./src/state_file_cetta.metta)
!(import! &self ./src/provider_request_cetta.metta)
!(import! &self ./src/request_context.metta)

; The request of the turn being asked, and the last one that was answered, as
; (WarmV1 MODEL URL HEADERS BODY READ-AT TIMES); none where the provider keeps
; nothing for an hour. Only what was answered has been read there.
!(bind! &warm-asked (new-state none))
!(bind! &warm (new-state unread))
; What a rest begins with is also written beside the health record: the process
; that is started meanwhile goes on from there. Of the key only its name stands
; in it. WARM-WRITTEN is what the file holds, so far as that has succeeded: what
; could not be written, or taken back, is tried again with the next rest.
!(bind! &warm-written (new-state none))
(= (warm:file)
   (let $health (system:getenv-or-default "METTACLAW_COGNITIVE_HEALTH_PATH" "")
     (if (== $health "") "" (path:join (path:dirname $health) "conversation-warmth.json"))))
(= (warm:now)
   (let $known (get-state &warm)
     (if (!= $known unread) $known
       (let* (($kept (warm:kept (warm:file))) ($_ (change-state! &warm $kept)) ($_ (change-state! &warm-written $kept))) $kept))))
(= (warm:kept $file)
   (if (== $file "") none
     (let $record (sf:object $file)
       (case ((sf:get $record "model" "") (sf:get $record "url" "") (sf:get $record "headers" "") (sf:get $record "body" "") (sf:get $record "read_at" "") (sf:get $record "times" ""))
         ((((JsonString $model) (JsonString $url) (JsonString $headers) (JsonString $body) (JsonNumber $at) (JsonNumber $times))
            (let* (($list (sread $headers)) ($read (str:string->number $at)) ($count (str:string->number $times))) (WarmV1 $model $url $list $body $read $count)))
          ($none none))))))
(= (warm:write)
   (let* (($entry (get-state &warm)) ($file (warm:file)))
     (if (or (== $file "") (== $entry (get-state &warm-written))) ()
       (let $_ (catch (warm:put $file $entry)) (if (== (warm:kept $file) $entry) (change-state! &warm-written $entry) ())))))
(= (warm:put $file $entry)
   (case $entry
     (((WarmV1 $model $url $headers $body $at $times)
        (let* (($list (repr $headers)) ($read (repr $at)) ($count (repr $times)))
          (sf:replace $file (sf:python-json (JsonObject ((JsonPair "model" (JsonString $model)) (JsonPair "url" (JsonString $url)) (JsonPair "headers" (JsonString $list))
                              (JsonPair "body" (JsonString $body)) (JsonPair "read_at" (JsonNumber $read)) (JsonPair "times" (JsonNumber $count))))) 384 False)))
      ($none (fs:remove $file)))))
(= (warm:again-after) 3300)
(= (warm:gone-after) 3600)
(= (warm:times) 40)
(= (warm:sent $model $protocol $purpose $ttl $url $headers $body)
   (if (!= $purpose "turn") ()
     (change-state! &warm-asked
       (if (and (== $protocol "anthropic") (== $ttl "1h")) (let $now (system:wall-time) (WarmV1 (request:text $model) $url $headers $body $now 0)) none))))
(= (warm:answered) (change-state! &warm (get-state &warm-asked)))

; SECONDS of waiting, cut short where the next reading is due. A wait of a
; minute or more is a rest.
(= (warm:cap $seconds)
   (let* (($entry (warm:now)) ($_ (if (< $seconds 60) () (warm:write))))
     (case $entry
       (((WarmV1 $model $url $headers $body $at $times)
          (let $due (max 1 (- (+ $at (warm:again-after)) (system:wall-time))) (if (< $due $seconds) $due $seconds)))
        ($none $seconds)))))
; Read it once more if that is due and SELECTED is still the model in use; one
; that failed, is too late or no longer pays is let go.
(= (warm:keep $selected)
   (case (warm:now)
     (((WarmV1 $model $url $headers $body $at $times)
        (let* (($now (system:wall-time)) ($age (- $now $at)))
          (if (< $age (warm:again-after)) ()
            (let $kept (if (or (!= (request:text $selected) $model) (or (>= $times (warm:times)) (>= $age (warm:gone-after)))) False
                         (let $again (warm:body $body) (warm:recorded $now (warm:read $url $headers $again))))
              (change-state! &warm (if $kept (WarmV1 $model $url $headers $body $now (+ $times 1)) none))))))
      ($none ()))))
; The same request, whole, that asks for no answer.
(= (warm:body $body)
   (let* (($request (preq:parse $body)) ($still (preq:drop $request "stream")) ($asking (preq:put $still "max_tokens" (preq:number "0"))))
     (preq:render $asking)))
(= (warm:read $url $headers $body)
   (case (io:try-submit (http:request "POST" $url $headers $body 60000 1048576 False))
     (((io:pending $id) (warm:await $id)) ($refused $refused))))
(= (warm:await $id)
   (case (io:try-wait $id 250) (((io:idle) (warm:await $id)) ((io:event $received $result) $result) ($other $other))))
; Whether it was read; its cost stands in the usage record like any other call's.
(= (warm:recorded $now $answer)
   (case $answer
     (((http:response-with-metadata $status $text $metadata) (warm:recorded $now (http:response $status $text)))
      ((http:response 200 $text)
         (let* (($reply (catch (json:parse $text))) ($usage (effects:get $reply "usage" JsonNull)) ($model (effects:get $reply "model" JsonNull)))
           (effects:tell-usage $now $usage (JsonObject ((JsonPair "provider" "anthropic") (JsonPair "model" $model) (JsonPair "purpose" "keep-warm"))))))
      ($other (let $_ (println! (CONVERSATION_NOT_KEPT_WARM $other)) False)))))
