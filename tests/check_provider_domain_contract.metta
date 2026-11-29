; The provider domain's laws, audited in Lean and replayed through the actual
; MeTTa store boundary. A finite trace of completions, usage records,
; conflicts, a replay and an ownership transfer is compared, outcome by
; outcome and state by state, with the trace the model prints. This is finite
; conformance evidence. It does not cover the interpreter, the C runtime or the
; file system; native fault tests cover publication.
!(import! &self ./provider_domain_world.metta)
!(import! &self ./provider_contract.metta)

(= (pcd:programs)
   ("src/knowledge_store_cetta.metta" "src/provider_domain_cetta.metta" "src/usage_evidence_cetta.metta"
    "tests/support/knowledge_store_probe.metta" "tests/support/provider_domain_probe.metta" "tests/support/knowledge_store_fault.c"
    "tests/provider_world.metta" "tests/provider_domain_world.metta" "tests/unit/knowledge_store.metta" "tests/unit/provider_domain.metta"
    "tests/fixtures/provider_domain_reference.json" "tests/provider_contract.metta" "tests/check_provider_domain_contract.metta"))

(= (pcd:outcome $head)
   (case $head
     ((ProviderCompletedV2 "completed") (ProviderAlreadyCompletedV2 "already-completed") (ProviderUsageRecordedV2 "recorded")
      (ProviderNotOwnedV2 "not-owned") (ProviderAnswerConflictV2 "answer-conflict") ($unexpected (pct:fail (PcdOutcomeV1 $unexpected))))))
(= (pcd:status $head)
   (case $head ((ProviderUsageAcceptedV2 "accepted") (ProviderUsageConflictV2 "conflict") ($unexpected (pct:fail (PcdStatusV1 $unexpected))))))
; A committed or replayed result as the model labels it.
(= (pcd:label $result)
   (let* (($head (car-atom $result))
          ($_ (if (or (== $head KnowledgeReplayedV1) (== $head KnowledgeCommittedV1)) True (pct:fail (PcdResultV1 $result))))
          ($outcome (index-atom $result 1))
          ($name (pcd:outcome (car-atom $outcome)))
          ($status (pcd:status (index-atom $outcome 1)))
          ($prefix (if (== $head KnowledgeReplayedV1) "replayed:" "")))
     (str:join "" ($prefix $name ":" $status))))
(= (pcd:phase $phase)
   (case $phase
     ((ProviderLeaseActiveV2 "active") (ProviderLeaseCompletedV2 "completed") (ProviderLeaseUnknownV2 "unknown")
      (ProviderLeaseFailedV2 "failed") ($unexpected (pct:fail (PcdPhaseV1 $unexpected))))))
(= (pcd:present $value)
   (case $value ((KnowledgeAbsentV1 none) ((KnowledgePresentV1 $held) $held) ($unexpected (pct:fail (PcdPointV1 $unexpected))))))
!(bind! &pcd-integer (new-state (re:compile "[0-9]+")))
(= (pcd:counter $count)
   (case $count
     ((ProviderCountUnknownV2 "?")
      ((ProviderCountV2 $n)
       (let $text (repr $n) (if (== (re:full-match (get-state &pcd-integer) $text) re:no-match) (pct:fail (PcdCountV1 $count)) $text)))
      ($unexpected (pct:fail (PcdCountV1 $unexpected))))))
; The model's projection of the call's lease, usage tally and answer.
(= (pcd:state $w $attempt)
   (let* (($submitted (pkw:value $w (ProviderAttemptKeyV2 "call" $attempt)))
          ($transport (case $submitted
                        (((KnowledgePresentV1 (ProviderSubmittedAttemptV2 $sent)) $sent)
                         ($missing (pct:fail (PcdSubmittedV1 $missing))))))
          ($usage-key (ProviderUsageKeyV2 "call" $transport))
          ($points (pkw:values $w ((ProviderLeaseKeyV2 "call") $usage-key (ProviderAnswerKeyV2 "call"))))
          ($lease (pcd:present (index-atom $points 0)))
          ($usage (pcd:present (index-atom $points 1)))
          ($answer (pcd:present (index-atom $points 2)))
          ($lease-label (if (== $lease none) "absent"
                          (let* (($owner (index-atom $lease 1)) ($phase (pcd:phase (index-atom $lease 2)))) (str:join "" ($owner ":" $phase)))))
          ($usage-label (if (== $usage none) "absent"
                          (let $counts (map-atom (cdr-atom $usage) $count (pcd:counter $count)) (str:join "," $counts))))
          ($answer-label (if (== $answer none) "absent"
                           (if (== $answer (ProviderAnswerV2 (Transport "call" "attempt") (AnswerRef "answer"))) "transport:answer"
                             (pct:fail (PcdAnswerV1 $answer))))))
     (str:join "|" ($lease-label $usage-label $answer-label))))

(= (pcd:other-lease) ((PkwFactV1 (ProviderLeaseKeyV2 "call") (ProviderLeaseV2 "other" ProviderLeaseActiveV2))))
; The model's trace, natively: (PcdReplayV1 trace-line states-line).
(= (pcd:replay)
   (let* (($w (pdu:world "contract"))
          ($usage (pdu:usage 100 7 none none))
          ($command (pdu:finish $usage "call" "attempt"))
          ($first (pdu:execute $w $command 1)) ($first-state (pcd:state $w "attempt"))
          ($record (pdu:record $usage "provider-observation"))
          ($second (pdu:execute $w $record 2)) ($second-state (pcd:state $w "attempt"))
          ($higher (pdu:usage 101 7 none none))
          ($conflicting (pdu:record $higher "provider-observation"))
          ($third (pdu:execute $w $conflicting 3)) ($third-state (pcd:state $w "attempt"))
          ($already (pdu:execute $w $command 8)) ($already-state (pcd:state $w "attempt"))
          ($different (ProviderFinishV2 "call" "attempt" (AnswerRef "different") $usage "provider-observation"))
          ($other-answer (pdu:execute $w $different 4)) ($other-state (pcd:state $w "attempt"))
          ($_ (pkw:put $w (pcd:other-lease)))
          ($before-replay (pkw:audit $w))
          ($replay (pdu:execute $w $command 1)) ($replay-state (pcd:state $w "attempt"))
          ($_ (if (== (pkw:audit $w) $before-replay) True (pct:fail receipt-replay-changed-later-state)))
          ($_ (pdu:register $w "call" "second-owner" True True (Transport "call" "attempt")))
          ($transfer-command (pdu:finish $usage "call" "second-owner"))
          ($transfer (pdu:execute $w $transfer-command 9)) ($transfer-state (pcd:state $w "second-owner"))
          ($stale-world (pdu:world "contract-stale"))
          ($_ (pkw:put $stale-world (pcd:other-lease)))
          ($stale (pdu:execute $stale-world $command 1)) ($stale-state (pcd:state $stale-world "attempt"))
          ($_ (if (== (pkw:value $stale-world (ProviderAnswerKeyV2 "call")) KnowledgeAbsentV1) True (pct:fail stale-completion-published)))
          ($conflict-world (pdu:world "contract-conflict"))
          ($_ (pdu:execute $conflict-world $conflicting 2))
          ($conflict (pdu:execute $conflict-world $command 1)) ($conflict-state (pcd:state $conflict-world "attempt"))
          ($key (pdu:usage-key))
          ($_ (if (== (pkw:value $conflict-world $key) (KnowledgePresentV1 $higher)) True (pct:fail conflicting-usage-replaced)))
          ($results ($first $second $third $stale $conflict $other-answer $replay $already $transfer))
          ($labels (map-atom $results $result (pcd:label $result)))
          ($states ($first-state $second-state $third-state $stale-state $conflict-state $other-state $replay-state $already-state $transfer-state))
          ($trace-words (str:join " " $labels))
          ($state-words (str:join " " $states))
          ($trace (str:concat "NATIVE_PROVIDER_TRACE " $trace-words))
          ($states-line (str:concat "NATIVE_PROVIDER_STATES " $state-words)))
     (PcdReplayV1 $trace $states-line)))

!(let* (($root (pct:root))
        ($lean (pct:required "--lean")) ($model (pct:required "--model"))
        ($programs (pcd:programs))
        ($pins (pct:pins $root $programs))
        ($external (pct:external $lean $model))
        ($version (pct:lean-version $lean))
        ((PctModelV1 $out $declarations) (pct:audit-model $lean $model "Mettapedia.Machines.NativeProviderDomain" "ProviderContract.lean"))
        ($expected-trace (pct:line $out "NATIVE_PROVIDER_TRACE "))
        ($expected-states (pct:line $out "NATIVE_PROVIDER_STATES "))
        ($stores (pct:stores))
        ($_ (change-state! &pkw-root $stores))
        ($_ (change-state! &pkw-transient (pct:work)))
        ((PcdReplayV1 $trace $states) (pcd:replay))
        ($_ (if (== $trace $expected-trace) True (pct:fail (PcdTraceV1 $expected-trace $trace))))
        ($_ (if (== $states $expected-states) True (pct:fail (PcdStatesV1 $expected-states $states))))
        ($_ (pct:unchanged $root $programs $lean $model $pins $external)))
   (pct:receipt (JsonObject ((JsonPair "trace" $trace) (JsonPair "states" $states) (JsonPair "lean_declarations" $declarations)
                             (JsonPair "program_sha256" (JsonObject $pins)) (JsonPair "external_sha256" (JsonObject $external))
                             (JsonPair "lean_version" $version)
                             (JsonPair "scope" "typed focused application laws and the actual native fact and commit trace; full MeTTa, C and I/O refinement and live integration remain open")))))
