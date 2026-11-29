; Ledger faults inside a guest, at each connection a ledger call opens, as a
; faulty socket in front of the ledger injects them: a lost connection is
; retried by the client, three times in all. Its forms run in the guest's own
; file, after the provider module. (cf:arm FAULT) arms one of:
;   (CfRefuseFor VERB SECONDS)   from the first call of VERB, for SECONDS, its
;                                calls are lost before they reach the ledger;
;   (CfRefuseUntilWait VERB N)   calls of VERB are lost until the host's Nth
;                                local completion wait, and no wait sleeps;
;   (CfLoseReplyOnce VERB)       the first call of VERB reaches the ledger and
;                                commits; its reply is lost;
;   CfCompletedElsewhere         before the first completion is written,
;                                another writer completes the call with a
;                                different answer;
;   (CfOutageFrom PATH SECONDS)  from when PATH exists (the provider received
;                                its first request), every call is lost for
;                                SECONDS.
; (cf:faults) lists the faults injected, latest first: request or reply.
!(import! &self (library fs))
!(import! &self (library system))
!(bind! &cf-fault (new-state CfNone))
!(bind! &cf-faults (new-state ()))
!(match &self (= (ledger-client:attempt $socket $route $request) $body) (add-atom &self (= (cf:real-attempt $socket $route $request) $body)))
!(match &self (= (ledger-client:attempt $socket $route $request) $body) (remove-atom &self (= (ledger-client:attempt $socket $route $request) $body)))
!(match &self (= (host-native:completion-wait $plan $attempt) $body) (add-atom &self (= (cf:real-completion-wait $plan $attempt) $body)))
!(match &self (= (host-native:completion-wait $plan $attempt) $body) (remove-atom &self (= (host-native:completion-wait $plan $attempt) $body)))
(= (ledger-client:attempt $socket $route $request) (cf:attempt (get-state &cf-fault) $socket $route $request))
(= (host-native:completion-wait $plan $attempt)
   (case (get-state &cf-fault)
     (((CfRefuseUntilWait $verb $waits) (let $_ (if (>= $attempt $waits) (cf:arm CfNone) True) 1))
      ($not-paced (cf:real-completion-wait $plan $attempt)))))

(= (cf:arm $fault) (change-state! &cf-fault $fault))
(= (cf:faults) (get-state &cf-faults))
(= (cf:verb $request) (case $request (((LedgerCallV1 $call-verb $call-arguments) $call-verb) ($other-request ""))))
(= (cf:lost $kind)
   (let $_ (change-state! &cf-faults (cons-atom $kind (get-state &cf-faults)))
     (Error ledger-client:call (unanswered (CfConnectionClosed)))))

(= (cf:attempt CfNone $socket $route $request) (cf:real-attempt $socket $route $request))
(= (cf:attempt (CfRefuseFor $verb $seconds) $socket $route $request)
   (if (== (cf:verb $request) $verb)
     (let $until (+ (system:wall-time) $seconds)
       (let $_ (cf:arm (CfRefuseUntil $verb $until)) (cf:lost request)))
     (cf:real-attempt $socket $route $request)))
(= (cf:attempt (CfRefuseUntil $verb $until) $socket $route $request)
   (if (== (cf:verb $request) $verb)
     (if (< (system:wall-time) $until) (cf:lost request)
       (let $_ (cf:arm CfNone) (cf:real-attempt $socket $route $request)))
     (cf:real-attempt $socket $route $request)))
(= (cf:attempt (CfRefuseUntilWait $verb $waits) $socket $route $request)
   (if (== (cf:verb $request) $verb) (cf:lost request) (cf:real-attempt $socket $route $request)))
(= (cf:attempt (CfLoseReplyOnce $verb) $socket $route $request)
   (if (== (cf:verb $request) $verb)
     (let* (($landed (cf:real-attempt $socket $route $request)) ($_ (cf:arm CfNone))) (cf:lost reply))
     (cf:real-attempt $socket $route $request)))
(= (cf:attempt CfCompletedElsewhere $socket $route $request)
   (if (== (cf:verb $request) "llm-complete")
     (let* (($_ (cf:arm CfNone)) ($elsewhere (cf:real-attempt $socket $route (cf:elsewhere $request))))
       (cf:real-attempt $socket $route $request))
     (cf:real-attempt $socket $route $request)))
(= (cf:attempt (CfOutageFrom $path $seconds) $socket $route $request)
   (if (fs:exists $path)
     (let $until (+ (system:wall-time) $seconds)
       (let $_ (cf:arm (CfOutageUntil $until)) (cf:lost request)))
     (cf:real-attempt $socket $route $request)))
(= (cf:attempt (CfOutageUntil $until) $socket $route $request)
   (if (< (system:wall-time) $until) (cf:lost request)
     (let $_ (cf:arm CfNone) (cf:real-attempt $socket $route $request))))

; Another writer's completion of the same call and epoch: one token each way,
; a stop, a different answer.
(= (cf:elsewhere (LedgerCallV1 $verb ($id $epoch $usage $stored $finish $completed $claimed $canonical $soft $purpose $now $request-id)))
   (let* (($written (system:wall-time)) ($fresh (lp:request-id)))
     (LedgerCallV1 $verb ($id $epoch "{\"counts\":{\"input_tokens\":1,\"output_tokens\":1}}" 1 "stop" "{\"finish\":\"stop\"}"
                          $claimed "different" 0 $purpose $written $fresh))))

; The answer the ledger holds for a call, or none.
(= (cf:result-of $identity) (cf:result-in (lp:native "llm-records" ("results")) $identity))
(= (cf:result-in $rows $identity)
   (if (== $rows ()) none
     (case (car-atom $rows)
       (((llm:result $id $canonical) (if (== $id $identity) $canonical (cf:result-in (cdr-atom $rows) $identity)))
        ($other-row (cf:result-in (cdr-atom $rows) $identity))))))
