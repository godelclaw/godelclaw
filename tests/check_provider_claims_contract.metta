; The provider claim laws, audited in Lean, with their scheduling and recovery
; cases replayed through the actual MeTTa definitions. This checks scheduling
; and recovery decisions. It is not a transport executor or a proof of the
; interpreter or file system; the native settlement unit exercises atomic
; publication and released capacity. --model-output keeps the audited
; compiler output for further trace checks.
!(import! &self ./provider_claims_world.metta)
!(import! &self ./provider_contract.metta)

(= (pcc:programs)
   ("src/knowledge_store_cetta.metta" "src/provider_domain_cetta.metta" "src/usage_evidence_cetta.metta" "src/provider_admission_cetta.metta"
    "src/provider_claims_cetta.metta" "src/provider_settlement_cetta.metta" "tests/support/provider_claims_probe.metta"
    "tests/provider_world.metta" "tests/provider_claims_world.metta" "tests/unit/provider_claims.metta" "tests/unit/provider_settlement.metta"
    "tests/provider_contract.metta" "tests/check_provider_claims_contract.metta"))

; "identity,activity": activity x is exclusive, i:NAME interactive, b:NAME background.
(= (pcc:claim $text)
   (let $fields (str:split "," $text)
     (if (not (== (size-atom $fields) 2)) (pct:fail (PccClaimV1 $text))
       (let* (($identity (index-atom $fields 0)) ($activity (index-atom $fields 1))
              ($size (str:byte-length $activity))
              ($value (if (== $activity "x") ProviderExclusiveActivityV3
                        (let* (($name (str:byte-slice $activity 2 $size))
                               ($lane (if (str:starts-with $activity "i:") ProviderInteractiveV3 ProviderBackgroundV3)))
                          (ProviderNamedActivityV3 $name $lane)))))
         (ProviderActiveClaimV3 $identity "owner" "process" $value)))))
; "capacity,reserve|active;claims|incoming", decided natively.
(= (pcc:schedule $text)
   (let $parts (str:split "|" $text)
     (if (not (== (size-atom $parts) 3)) (pct:fail (PccInputV1 $text))
       (let* (($policy-fields (str:split "," (index-atom $parts 0)))
              ($capacity (parse (index-atom $policy-fields 0))) ($reserve (parse (index-atom $policy-fields 1)))
              ($active-text (index-atom $parts 1))
              ($active (if (== $active-text "") () (map-atom (str:split ";" $active-text) $item (pcc:claim $item))))
              ($incoming (pcc:claim (index-atom $parts 2)))
              ($policy (ProviderSchedulerPolicyV3 $capacity $reserve))
              ($answer (provider-claims-probe:run (Eligible $policy $active $incoming))))
         (if (== $answer ProviderClaimEligibleV3) "eligible"
           (if (== $answer ProviderClaimBusyV3) "busy" (pct:fail (PccDecisionV1 $text $answer))))))))
(= (pcc:stage "reserved") ProviderClaimReservedV3)
(= (pcc:stage "intent") (ProviderClaimDispatchV3 "transport"))
(= (pcc:stage "ended") (ProviderClaimEndedV3 ProviderClaimCompletedV3))
(= (pcc:observation "live") ProviderProcessLiveV3)
(= (pcc:observation "exited") ProviderProcessExitedV3)
(= (pcc:observation "unavailable") ProviderProcessUnavailableV3)
; "stage,observation", decided natively.
(= (pcc:recover $text)
   (let $fields (str:split "," $text)
     (if (not (== (size-atom $fields) 2)) (pct:fail (PccRecoveryInputV1 $text))
       (let* (($stage (pcc:stage (index-atom $fields 0))) ($observation (pcc:observation (index-atom $fields 1)))
              ($answer (provider-claims-probe:run (RecoverDecision $stage $observation))))
         (case $answer
           ((ProviderKeepClaimV3 "keep") (ProviderReleaseUnsentV3 "unsent") (ProviderPreserveUnknownV3 "unknown")
            ($unexpected (pct:fail (PccRecoveryV1 $text $unexpected)))))))))

!(let* (($root (pct:root))
        ($lean (pct:required "--lean")) ($model (pct:required "--model"))
        ($programs (pcc:programs))
        ($pins (pct:pins $root $programs))
        ($external (pct:external $lean $model))
        ((PctModelV1 $out $declarations) (pct:audit-model $lean $model "Mettapedia.Machines.NativeProviderClaims" "ClaimContract.lean"))
        ($kept (pct:option "--model-output"))
        ($_ (if (== $kept none) True (fs:write $kept $out)))
        ($inputs (pct:trace $out "NATIVE_CLAIM_INPUTS "))
        ($recovery-inputs (pct:trace $out "NATIVE_CLAIM_RECOVERY_INPUTS "))
        ($decisions (map-atom $inputs $input (pcc:schedule $input)))
        ($recovery (map-atom $recovery-inputs $input (pcc:recover $input)))
        ($scheduling (pct:trace $out "NATIVE_CLAIM_SCHEDULING "))
        ($recovered (pct:trace $out "NATIVE_CLAIM_RECOVERY "))
        ($_ (if (and (== $decisions $scheduling) (== $recovery $recovered)) True
              (pct:fail (PccTraceV1 $scheduling $decisions $recovered $recovery))))
        ($_ (pct:unchanged $root $programs $lean $model $pins $external)))
   (pct:receipt (JsonObject ((JsonPair "declarations" $declarations) (JsonPair "scheduling" (JsonArray $decisions))
                             (JsonPair "inputs" (JsonArray $inputs)) (JsonPair "recovery" (JsonArray $recovery))
                             (JsonPair "recovery_inputs" (JsonArray $recovery-inputs))
                             (JsonPair "program_sha256" (JsonObject $pins)) (JsonPair "external_sha256" (JsonObject $external))
                             (JsonPair "scope" "claim scheduling and recovery decisions through the actual MeTTa definitions; not a transport executor or an interpreter or file-system proof")))))
