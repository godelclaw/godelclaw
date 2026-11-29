; Local provider admission and transport cooldowns over typed native facts.
; Explicit integer wall-clock nanoseconds; no provider, clock or retry effect.
; The trusted caller supplies request metadata and authenticated authority.
!(import! &self ./provider_domain_cetta.metta)

(= (pa:integer? $value)
  (if (== (get-metatype $value) Expression) False
    (case (math:integer-divmod $value 1)
      (((IntegerDivmodV1 $integer 0) True) ($other False)))))
(= (pa:positive-integer? $value)
  (if (pa:integer? $value) (> $value 0) False))
(= (pa:profile? $profile)
  (case $profile ((ProviderManagedV2 True) (ProviderUpstreamV2 True) ($other False))))
(= (pa:terms? $terms)
  (case $terms
    (((ProviderAdmissionTermsV2 $profile $mode $now $maximum $request $process)
      (if (pa:profile? $profile)
        (if (provider-domain:id? $mode)
          (if (pa:integer? $now) (pa:positive-integer? $maximum) False) False) False))
     ($other False))))
(= (pa:info? $info)
  (case $info
    (((ProviderCallInfoV2 $provider $model $purpose $origin)
      (if (provider-domain:id? $provider)
        (if (== (get-type $model) String) (== (get-type $purpose) String) False) False))
     ($other False))))
(= (pa:admit? $call $token $info $terms)
  (if (provider-domain:id? $call)
    (if (provider-domain:id? $token)
      (if (pa:info? $info) (pa:terms? $terms) False) False) False))

; A missing deadline is an explicit variant, not an invented zero timestamp.
(= (pa:deadline $profile $now $cooldown $maximum)
  (if (pa:positive-integer? $maximum)
    (if (pa:integer? $now)
      (case $profile
        ((ProviderUpstreamV2 ProviderAdmissionEligibleV2)
         (ProviderManagedV2
          (case $cooldown
            ((ProviderNoCooldownV2 ProviderAdmissionEligibleV2)
             ((ProviderCooldownV2 $until $source)
              (if (pa:integer? $until)
                (if (< $now $until) (ProviderAdmissionDeferredV2 (- $until $now)) ProviderAdmissionEligibleV2)
                (ProviderAdmissionRefusedV2 stored-cooldown-format)))
             ($other (ProviderAdmissionRefusedV2 stored-cooldown-format)))))
         ($other (ProviderAdmissionRefusedV2 profile))))
      (ProviderAdmissionRefusedV2 clock-format))
    (ProviderAdmissionRefusedV2 invalid-maximum)))

(= (pa:keys $command)
  (case $command
    (((ProviderAdmitV2 $call $token $info $terms)
      (if (pa:admit? $call $token $info $terms)
        (let* (((ProviderCallInfoV2 $provider $model $purpose $origin) $info)
               ((ProviderAdmissionTermsV2 $profile $mode $now $maximum $request $process) $terms)
               ($common ((ProviderCallKeyV2 $call) (ProviderLeaseKeyV2 $call)
                         (ProviderAdmissionKeyV2 $call) (ProviderAnswerKeyV2 $call))))
          (ProviderAdmissionKeysV2
            (if (== $profile ProviderManagedV2)
              (cons-atom (ProviderCooldownKeyV2 $provider) $common) $common)))
        (ProviderAdmissionRefusedV2 admission-format)))
     ((ProviderDeferV2 $provider $until $source)
      (if (provider-domain:id? $provider)
        (if (pa:integer? $until)
          (ProviderAdmissionKeysV2 ((ProviderCooldownKeyV2 $provider)))
          (ProviderAdmissionRefusedV2 deadline-format))
        (ProviderAdmissionRefusedV2 provider-identity)))
     ($other (ProviderAdmissionRefusedV2 command-format)))))
(= (pa:observe $view $command $budget)
  (case (pa:keys $command)
    (((ProviderAdmissionKeysV2 $identities) (kb:observe $view $identities $budget))
     ($error $error))))
(= (pa:observed? $points $identities)
  (if (== $identities ()) True
    (case (kb:lookup $points (car-atom $identities))
      ((KnowledgeAbsentV1 (pa:observed? $points (cdr-atom $identities)))
       ((KnowledgePresentV1 $value) (pa:observed? $points (cdr-atom $identities)))
       ($other False)))))

(= (pa:refuse $why) (ProviderAdmissionPlanV2 (ProviderAdmissionRefusedV2 $why) ()))
(= (pa:lease? $value)
  (case $value
    (((KnowledgePresentV1 (ProviderLeaseV2 $owner $phase))
      (if (provider-domain:id? $owner)
        (case $phase
          ((ProviderLeaseActiveV2 True) (ProviderLeaseCompletedV2 True)
           (ProviderLeaseFailedV2 True) (ProviderLeaseUnknownV2 True) ($other False))) False))
     ($other False))))

(= (pa:plan $command $points)
  (case (pa:keys $command)
    (((ProviderAdmissionKeysV2 $identities)
      (if (pa:observed? $points $identities) (pa:plan-ready $command $points)
        (pa:refuse incomplete-observation)))
     ($error $error))))
(= (pa:plan-ready (ProviderAdmitV2 $call $token $info $terms) $points)
  (case (kb:lookup $points (ProviderAdmissionKeyV2 $call))
    ((KnowledgeAbsentV1
      (case ((kb:lookup $points (ProviderCallKeyV2 $call))
             (kb:lookup $points (ProviderLeaseKeyV2 $call))
             (kb:lookup $points (ProviderAnswerKeyV2 $call)))
        (((KnowledgeAbsentV1 KnowledgeAbsentV1 KnowledgeAbsentV1)
          (pa:plan-fresh $call $token $info $terms $points))
         ($other (pa:refuse inconsistent-call)))))
     ((KnowledgePresentV1 $record)
      (pa:plan-existing $call $info $terms $record $points))
     ($other (pa:refuse admission-observation-format)))))

; A fresh observation time/process (or claimant) is not a different request.
; Preserve the original admission and return its terms/current lease as
; evidence. A new owner must still follow the separate claim protocol.
(= (pa:logical-request $info
      (ProviderAdmissionTermsV2 $profile $mode $now $maximum $request $process))
  (case (math:integer-divmod $maximum 1)
    (((IntegerDivmodV1 $normalized 0) (ProviderLogicalRequestV2 $info $profile $mode $normalized $request))
     ($error $error))))
(= (pa:plan-existing $call $info $terms $record $points)
  (case $record
    (((ProviderAdmissionV2 $original-owner $original-info $original-terms)
      (if (pa:admit? $call $original-owner $original-info $original-terms)
        (case (kb:same (pa:logical-request $info $terms)
                      (pa:logical-request $original-info $original-terms))
          (((KnowledgeEqualV1 True)
            (case (kb:lookup $points (ProviderCallKeyV2 $call))
              (((KnowledgePresentV1 $current)
                (case (kb:same $original-info $current)
                  (((KnowledgeEqualV1 True)
                    (let $lease (kb:lookup $points (ProviderLeaseKeyV2 $call))
                      (if (pa:lease? $lease)
                        (case $lease
                          (((KnowledgePresentV1 $value)
                            (ProviderAdmissionPlanV2
                              (ProviderAlreadyAdmittedV2 $call $original-owner $original-terms $value) ()))
                           ($other (pa:refuse inconsistent-call))))
                        (pa:refuse inconsistent-call))))
                   ((KnowledgeEqualV1 False) (pa:refuse inconsistent-call))
                   ($error $error))))
               ($other (pa:refuse inconsistent-call)))))
           ((KnowledgeEqualV1 False) (pa:refuse call-identity-conflict))
           ($error $error)))
        (pa:refuse stored-admission-format)))
     ($other (pa:refuse stored-admission-format)))))

(= (pa:plan-fresh $call $token (ProviderCallInfoV2 $provider $model $purpose $origin)
      (ProviderAdmissionTermsV2 $profile $mode $now $maximum $request $process) $points)
  (let $cooldown
    (if (== $profile ProviderManagedV2)
      (case (kb:lookup $points (ProviderCooldownKeyV2 $provider))
        ((KnowledgeAbsentV1 ProviderNoCooldownV2)
         ((KnowledgePresentV1 $value) $value)
         ($other ProviderInvalidCooldownV2)))
      ProviderNoCooldownV2)
    (case (pa:deadline $profile $now $cooldown $maximum)
      ((ProviderAdmissionEligibleV2
        (let* (($info (ProviderCallInfoV2 $provider $model $purpose $origin))
               ($terms (ProviderAdmissionTermsV2 $profile $mode $now $maximum $request $process)))
          (ProviderAdmissionPlanV2 (ProviderAdmittedV2 $call $token)
            ((KnowledgePutV1 (ProviderCallKeyV2 $call) $info)
             (KnowledgePutV1 (ProviderLeaseKeyV2 $call) (ProviderLeaseV2 $token ProviderLeaseActiveV2))
             (KnowledgePutV1 (ProviderAdmissionKeyV2 $call) (ProviderAdmissionV2 $token $info $terms))))))
       ((ProviderAdmissionDeferredV2 $remaining)
        (case $cooldown
          (((ProviderCooldownV2 $until $source)
            (ProviderAdmissionPlanV2 (ProviderAdmissionWaitingV2 $call $until $remaining $source) ()))
           ($other-3 (pa:refuse stored-cooldown-format)))))
       ((ProviderAdmissionRefusedV2 $why) (pa:refuse $why))
       ($other-2 (pa:refuse deadline-decision))))))

(= (pa:plan-ready (ProviderDeferV2 $provider $until $source) $points)
  (case (kb:lookup $points (ProviderCooldownKeyV2 $provider))
    ((KnowledgeAbsentV1 (pa:cooldown-plan $provider $until $source))
     ((KnowledgePresentV1 (ProviderCooldownV2 $before $original))
      (if (pa:integer? $before)
        (if (> $until $before) (pa:cooldown-plan $provider $until $source)
          (ProviderAdmissionPlanV2 (ProviderCooldownRecordedV2 $before) ()))
        (pa:refuse stored-cooldown-format)))
     ($other (pa:refuse stored-cooldown-format)))))
(= (pa:cooldown-plan $provider $until $source)
  (ProviderAdmissionPlanV2 (ProviderCooldownRecordedV2 $until)
    ((KnowledgePutV1 (ProviderCooldownKeyV2 $provider) (ProviderCooldownV2 $until $source)))))

; A broker supplies an intact bound observation from this captured view.
; Bare keys or another view's observation are refused before any publication.
; This low-level function does not authenticate the broker or decide its rights.
(= (pa:execute $owner $view $receipt $command $budget)
  (case (kb:observe-bound $view () $budget)
    (((KnowledgeObservedOnV2 $captured $points $reads)
      (pa:execute-scoped $owner $view (KnowledgeObservedOnV2 $captured $points $reads) $receipt $command $budget))
     ($error $error))))
(= (pa:execute-scoped $owner $view $observation $receipt $command $budget)
  (case (kb:scopes-on $view $observation)
    (((KnowledgeReadScopesV2 $extra-reads)
      (pa:execute-ready $owner $view $extra-reads $receipt $command $budget))
     ($error $error))))
(= (pa:execute-ready $owner $view $extra-reads $receipt $command $budget)
  (case (kb:receipt $view $receipt $command $budget)
    ((KnowledgeReceiptAbsentV1
      (case (pa:observe $view $command $budget)
        (((KnowledgeObservedV1 $points $reads)
          (case (pa:plan $command $points)
            (((ProviderAdmissionPlanV2 $answer $changes)
              (kb:publish $owner $view
                (cons-atom reads (kb:append (cdr-atom $reads) (cdr-atom $extra-reads)))
                $receipt $command $answer $changes $budget))
             ($error $error))))
         ($error $error))))
     ($replay-or-error $replay-or-error))))

; Admission is local evidence. Even a first admission still needs a separate
; trusted transport claim/submission, never a replay of an uncertain effect.
(= (pa:first-admission? $answer)
  (case $answer
    (((KnowledgeCommittedV1 (ProviderAdmittedV2 $call $token) $epoch $revision) True)
     ($other False))))
