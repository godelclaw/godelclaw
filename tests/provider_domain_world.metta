; Shared by the provider domain unit and its contract checker: a fresh store
; with one registered call, submitted attempt and active lease, and the
; domain's commands through its probe (tests/support/provider_domain_probe.metta).
!(import! &self ./support/provider_domain_probe.metta)
!(import! &self ./provider_world.metta)

(= (pdu:probe) "tests/support/provider_domain_probe.metta")
; A fresh store with one registered call, submitted attempt and active lease.
(= (pdu:world $name)
   (let* (($world (pkw:world $name)) ($_ (pdu:register $world "call" "attempt" True True none))) $world))







(= (pdu:transport $call $attempt $transport) (if (== $transport none) (Transport $call $attempt) $transport))
(= (pdu:register $world $call $attempt $lease $submitted $transport)
   (let* (($sent (pdu:transport $call $attempt $transport))
          ($attempt-value (if $submitted (ProviderSubmittedAttemptV2 $sent) ProviderUnsubmittedAttemptV2))
          ($base ((PkwFactV1 (ProviderCallKeyV2 $call) (ProviderCallInfoV2 "provider" "model" "coding" (Origin "user")))
                  (PkwFactV1 (ProviderAttemptKeyV2 $call $attempt) $attempt-value)))
          ($facts (if $lease
                    (list:append $base ((PkwFactV1 (ProviderLeaseKeyV2 $call) (ProviderLeaseV2 $attempt ProviderLeaseActiveV2))))
                    $base)))
     (pkw:put $world $facts)))






;; ------------------------------------------------------------ commands

(= (pdu:count $n) (if (== $n none) ProviderCountUnknownV2 (ProviderCountV2 $n)))
(= (pdu:usage $input $output $cached $written)
   (let* (($a (pdu:count $input)) ($b (pdu:count $output)) ($c (pdu:count $cached)) ($d (pdu:count $written)))
     (ProviderUsageV2 $a $b $c $d)))
(= (pdu:usage-key) (ProviderUsageKeyV2 "call" (Transport "call" "attempt")))
(= (pdu:finish $usage $call $attempt) (ProviderFinishV2 $call $attempt (AnswerRef "answer") $usage "provider-observation"))
(= (pdu:record $usage $source) (ProviderRecordUsageV2 "call" "attempt" $usage $source))
(= (pdu:execute $world $command $receipt)
   (let* (($n (pkw:next)) ($chosen (if (== $receipt none) (Observation $n) $receipt)) ($path (pkw:path $world)))
     (provider-domain-probe:run (At $path $chosen $command))))
; The answer of a committed or replayed command.
(= (pdu:answer $world $command $receipt)
   (let $result (pdu:execute $world $command $receipt)
     (if (or (pkw:headed? $result KnowledgeCommittedV1) (pkw:headed? $result KnowledgeReplayedV1))
       (index-atom $result 1)
       (pkw:stop (PduAnswerV1 $command) $result))))
(= (pdu:answer-record $world $usage) (let $command (pdu:record $usage "provider-observation") (pdu:answer $world $command none)))
(= (pdu:first-completion $result) (provider-domain-probe:run (FirstCompletion $result)))
(= (pdu:race $world $receipt $command $first)
   (let $path (pkw:path $world) (provider-domain-probe:run (Race $path $receipt $command $first))))
(= (pdu:lease-change $call $attempt) (pkw:application ((KnowledgePutV1 (ProviderLeaseKeyV2 $call) (ProviderLeaseV2 $attempt ProviderLeaseActiveV2))) ()))
(= (pdu:held-answer) (KnowledgePresentV1 (ProviderAnswerV2 (Transport "call" "attempt") (AnswerRef "answer"))))
