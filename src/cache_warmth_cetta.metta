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
!(import! &self ./src/provider_request_cetta.metta)

; The last request of a turn: (WarmV1 URL HEADERS BODY READ-AT TIMES).
!(bind! &warm (new-state none))
(= (warm:again-after) 3300)
(= (warm:gone-after) 3600)
(= (warm:times) 40)
(= (warm:sent $protocol $purpose $url $headers $body)
   (if (and (== $protocol "anthropic") (and (== $purpose "turn") (> (size-atom (str:split "\"ttl\": \"1h\"" $body)) 1)))
     (change-state! &warm (WarmV1 $url $headers $body (system:wall-time) 0)) ()))

; SECONDS of waiting, cut short where the next reading is due.
(= (warm:cap $seconds)
   (case (get-state &warm)
     (((WarmV1 $url $headers $body $at $times)
        (let $due (max 1 (- (+ $at (warm:again-after)) (system:wall-time))) (if (< $due $seconds) $due $seconds)))
      ($none $seconds))))
; Read it once more if that is due; one that failed, is too late or no longer
; pays is let go.
(= (warm:keep)
   (case (get-state &warm)
     (((WarmV1 $url $headers $body $at $times)
        (let* (($now (system:wall-time)) ($age (- $now $at)))
          (if (< $age (warm:again-after)) ()
            (let $kept (if (or (>= $times (warm:times)) (>= $age (warm:gone-after))) False
                         (let $again (warm:body $body) (warm:recorded $now (warm:read $url $headers $again))))
              (change-state! &warm (if $kept (WarmV1 $url $headers $body $now (+ $times 1)) none))))))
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
      ((http:response 200 $text) (let $reply (catch (json:parse $text)) (warm:line $now $reply (effects:usage-path))))
      ($other (let $_ (println! (CONVERSATION_NOT_KEPT_WARM $other)) False)))))
(= (warm:line $now $reply $path)
   (if (== $path "") True
     (let* (($usage (effects:get $reply "usage" JsonNull)) ((JsonObject $counts) (effects:cache-observation $usage)) ($model (effects:get $reply "model" JsonNull))
            ($line (JsonObject (append ((JsonPair "observed_at" $now) (JsonPair "transport" "native") (JsonPair "output_tokens" 0))
                     (append $counts ((JsonPair "provider" "anthropic") (JsonPair "model" $model) (JsonPair "purpose" "keep-warm")))))))
       (effects:append-line $path (json:stringify-python $line)))))
