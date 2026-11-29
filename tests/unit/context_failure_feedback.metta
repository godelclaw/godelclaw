; Local preparation errors keep their stage and code, and the pending input.
; A withheld preparation is paced as a failed turn whose checkpoint commits
; nothing; a reason is a context code only when it is one, and any other text,
; however it is shaped, is replaced, never reflected; a preparation that
; answers nothing or an Error is one failure; a conversation read that is not
; the ledger's conversation rows fails closed; a JSON update of a value that
; is not an object answers that value, once.
!(import! &self ../native_test_support.metta)
!(import! &self (library list))
!(import! &self ../../src/state_io.metta)
!(import! &self ../../src/working_state.metta)
!(import! &self ../../src/provider_rejection_cetta.metta)

; Switchable stand-ins: context:prepare answers nothing for 111 tokens and an
; Error otherwise while &cff-prepare is True; state:ledger answers as a ledger
; whose conversation read fails while &cff-ledger is True.
!(bind! &cff-prepare (new-state False))
!(bind! &cff-ledger (new-state False))
!(bind! &cff-prepared (new-state 0))
!(match &self (= (context:prepare $a $b $c $d $e $f $g) $body) (add-atom &self (= (cff:real-prepare $a $b $c $d $e $f $g) $body)))
!(match &self (= (context:prepare $a $b $c $d $e $f $g) $body) (remove-atom &self (= (context:prepare $a $b $c $d $e $f $g) $body)))
(= (context:prepare $base $focus $trigger $capacity $model $tokens $effort)
   (if (get-state &cff-prepare)
     (let $_ (change-state! &cff-prepared (+ 1 (get-state &cff-prepared)))
       (if (== $tokens 111) (empty) (Error stub-prepare "boom")))
     (cff:real-prepare $base $focus $trigger $capacity $model $tokens $effort)))
!(match &self (= (state:ledger $verb $arguments) $body) (add-atom &self (= (cff:real-ledger $verb $arguments) $body)))
!(match &self (= (state:ledger $verb $arguments) $body) (remove-atom &self (= (state:ledger $verb $arguments) $body)))
(= (state:ledger $verb $arguments)
   (if (get-state &cff-ledger) (cff:stub-ledger $verb $arguments) (cff:real-ledger $verb $arguments)))
(= (cff:stub-ledger "meta-get" ("owner")) "\"test-owner\"")
(= (cff:stub-ledger "task-family" ($request)) (family $request ($request)))
; Both conversation reads, the warm delta and the whole rows of the legacy path,
; answer a failure or an atom that is neither.
(= (cff:stub-read $request)
   (if (== $request "err-req")
     (Error ledger-client:call (unanswered (StoreRemoteUncertain "socket" "bad reply")))
     (unexpected-ledger-atom 42)))
(= (cff:stub-ledger "conversation-rows" ($request $offset $limit)) (cff:stub-read $request))
(= (cff:stub-ledger "conversation-delta" ($request $offset $limit $generation $requests $notes $entries $total $focus))
   (cff:stub-read $request))

(= (cff:secret? $value) (cff:has-text (repr $value) "fixture-secret"))
(= (cff:has-text $text $needle) (case (str:find $text $needle) (((TextNotFound $missing) False) ($found True))))

!(let* (($facts (turn:preparation-failed "context-compaction-required"))
        ($staged (working:turn-commit-stage 0 1 1))
        ($ready (working:turn-commit-ready)))
   (nt:require a-failed-preparation-is-paced-as-a-failed-turn
     (and (== $facts ("failed" "context-compaction-required" 0 False -1.0 False True)) (== $ready 0))))

!(let* (($reasons ("context-budget fixture-secret" "context-budget https://fixture-secret.test"
                   (str:concat "context-" (str:join "" (map-atom (list:range 0 100) $n "x")))
                   "context-private\nAuthorization: fixture-secret" "RuntimeError: fixture-secret"))
        ($codes (map-atom $reasons $reason (index-atom (turn:preparation-failed $reason) 1))))
   (nt:require text-that-is-not-a-context-code-is-replaced-without-reflecting-it
     (and (== $codes ("context-preparation-failed" "context-preparation-failed" "context-preparation-failed"
                      "context-preparation-failed" "context-preparation-failed"))
          (not (preq:member? True (map-atom $reasons $reason (cff:secret? (turn:preparation-failed $reason))))))))

!(let* (($_ (change-state! &cff-prepare True))
        ($empty (collapse (state:prepare-context "p" 111)))
        ($error (collapse (state:prepare-context "p" 222)))
        ($_ (change-state! &cff-prepare False)))
   ; both preparations reached the stand-in, once each
   (nt:require a-preparation-that-answers-nothing-or-an-error-is-one-failure
     (and (== $empty ((ContextPreparationFailed "context-preparation-failed")))
          (and (== $error ((ContextPreparationFailed "context-preparation-failed"))) (== (get-state &cff-prepared) 2)))))

!(let* (($_ (change-state! &cff-ledger True))
        ($answers (map-atom (("err-req" 4000) ("atom-req" 4000) ("err-req" 0) ("atom-req" 0)) $case
                    (let ($request $limit) $case (collapse (task:native-conversation-projection $request "operator-event" 0 $limit)))))
        ($_ (change-state! &cff-ledger False)))
   (nt:require a-conversation-read-that-is-not-the-ledgers-answer-fails-closed
     (== $answers (map-atom (1 2 3 4) $n ((ContextPreparationFailed "context-conversation-read-failed"))))))

!(let $answers (collapse (state:json-set (Error ledger-client:call (unanswered "bad")) "transcript" (JsonArray ())))
   (nt:require a-json-update-of-a-non-object-answers-it-once
     (== $answers ((Error ledger-client:call (unanswered "bad"))))))

!(let $_ (nt:all-ran 5) (println! UNIT_CONTEXT_FAILURE_FEEDBACK_OK))
