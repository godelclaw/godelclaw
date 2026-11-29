; The ledger's own completion-state classifier (src/llm_ledger.metta), over
; records built from each case of the compiled recovery model
; (tests/fixtures/completion_recovery_cases.json): every submitted case also
; as claimed, then every failed request also as unknown.
!(import! &self ../native_test_support.metta)
!(import! &self ../../src/input_ledger.metta)
!(import! &self ../../src/provider_request_cetta.metta)

(= (crc:text $item $key) (case (preq:get $item $key JsonNull) (((JsonString $text) $text) ($not-text ""))))
(= (crc:flag $item $key) (case (preq:get $item $key JsonNull) (((JsonBool true) True) ($not-true False))))
(= (crc:read $item)
   (RecoveryCase (crc:text $item "request") (crc:text $item "call") (crc:flag $item "same_owner")
                 (crc:flag $item "same_answer") (crc:text $item "expected")))
(= (crc:request (RecoveryCase $request $call $owner $answer $expected)) $request)
(= (crc:call (RecoveryCase $request $call $owner $answer $expected)) $call)
(= (crc:with-call (RecoveryCase $request $call $owner $answer $expected) $state) (RecoveryCase $request $state $owner $answer $expected))
(= (crc:with-request (RecoveryCase $request $call $owner $answer $expected) $state) (RecoveryCase $state $call $owner $answer $expected))

!(bind! &crc-records (new-space))
(= (crc:add $cases $i)
   (if (== $cases ()) $i
     ; add-atom stores its atom as written: each value is bound first.
     (let* (((RecoveryCase $request $call $owner $answer $expected) (car-atom $cases)) ($id (repr $i))
            ($epoch (if $owner "owned" "foreign")) ($result (if $answer "answer" "different"))
            ($_ (add-atom &crc-records (llm:request $id 0 0 $request none "p" "m" none none none)))
            ($_ (add-atom &crc-records (llm:call $id $epoch 0 0 0 0 $call none none 0 0 0 none none none "turn" 0)))
            ($_ (add-atom &crc-records (llm:result $id $result))))
       (crc:add (cdr-atom $cases) (+ $i 1)))))
; Each case's observation as text: the classifier's answers, all of them.
(= (crc:observed $cases $i)
   (if (== $cases ()) ()
     (let* (((RecoveryCase $request $call $owner $answer $expected) (car-atom $cases))
            ($seen (repr (collapse (llm-ledger:completion-state-of &crc-records (repr $i) "owned" "answer"))))
            ($wanted (format-args "((LedgerCompletion {}))" ($expected))))
       (cons-atom (if (== $seen $wanted) ok ($i $request $call $owner $answer $wanted $seen))
                  (crc:observed (cdr-atom $cases) (+ $i 1))))))

!(let* (($repo (nt:required-env "TEST_REPOSITORY"))
        ((JsonArray $items) (preq:parse (fs:read-text (nt:join $repo "tests/fixtures/completion_recovery_cases.json"))))
        ($base (map-atom $items $item (crc:read $item)))
        ($claimed (preq:append $base (map-atom (filter-atom $base $b (== (crc:call $b) "submitted")) $s (crc:with-call $s "claimed"))))
        ($cases (preq:append $claimed (map-atom (filter-atom $claimed $c (== (crc:request $c) "failed")) $f (crc:with-request $f "unknown"))))
        ($added (crc:add $cases 0))
        ($wrong (filter-atom (crc:observed $cases 0) $row (not (== $row ok)))))
   (nt:require the-completion-classifier-matches-every-compiled-recovery-case
     (and (== (size-atom $base) 36) (and (== $added 64) (nt:equal $wrong ())))))

!(println! UNIT_COMPLETION_RECOVERY_CASES_OK)
