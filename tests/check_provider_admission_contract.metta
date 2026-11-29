; The provider admission kernel's pure deadline laws, audited in Lean and
; compared with the native program. Every deadline decision the model lists is
; asked of the native kernel, and every cooldown extension is applied to an
; actual native store, whose recorded boundary must match. The complete
; application, concurrency and fault claims are the native unit's; this does
; not cover the interpreter, the C runtime or the file system.
!(import! &self ./provider_admission_world.metta)
!(import! &self ./provider_contract.metta)

(= (pca:programs)
   ("src/knowledge_store_cetta.metta" "src/provider_domain_cetta.metta" "src/usage_evidence_cetta.metta" "src/provider_admission_cetta.metta"
    "tests/support/knowledge_store_probe.metta" "tests/support/provider_domain_probe.metta" "tests/support/provider_admission_probe.metta"
    "tests/support/knowledge_store_fault.c" "tests/provider_world.metta" "tests/provider_admission_world.metta"
    "tests/unit/provider_admission.metta" "tests/fixtures/provider_admission_reference.json"
    "tests/provider_contract.metta" "tests/check_provider_admission_contract.metta"))

; One model input "profile,now,deadline,maximum", decided natively.
(= (pca:decide $text)
   (let $fields (str:split "," $text)
     (if (not (== (size-atom $fields) 4)) (pct:fail (PcaInputV1 $text))
       (let* (($profile-name (index-atom $fields 0)) ($now-text (index-atom $fields 1))
              ($deadline-text (index-atom $fields 2)) ($maximum-text (index-atom $fields 3))
              ($profile (if (== $profile-name "managed") ProviderManagedV2 ProviderUpstreamV2))
              ($now (parse $now-text)) ($maximum (parse $maximum-text))
              ($cooldown (if (== $deadline-text "none") ProviderNoCooldownV2 (let $deadline (parse $deadline-text) (ProviderCooldownV2 $deadline Source))))
              ($result (provider-admission-probe:run (Deadline $profile $now $cooldown $maximum))))
         (pca:label $result)))))
(= (pca:label $result)
   (if (== $result ProviderAdmissionEligibleV2) "eligible"
     (if (pkw:headed? $result ProviderAdmissionDeferredV2) (let $wait (repr (index-atom $result 1)) (str:concat "deferred:" $wait))
       (if (== $result (ProviderAdmissionRefusedV2 invalid-maximum)) "invalid-maximum" (pct:fail (PcaDecisionV1 $result))))))
; One model extension "proposed:boundary", applied to the store in order.
(= (pca:extend $w $text $index)
   (let $fields (str:split ":" $text)
     (if (not (== (size-atom $fields) 2)) (pct:fail (PcaExtensionInputV1 $text))
       (let* (($proposed-text (index-atom $fields 0)) ($boundary-text (index-atom $fields 1))
              ($proposed (parse $proposed-text)) ($boundary (parse $boundary-text))
              ($defer (pau:defer $proposed "provider" "retry-after"))
              ($receipt (str:concat "deadline-" (repr $index)))
              ($answer (pau:answer $w $defer $receipt))
              ($stored (pkw:value $w (ProviderCooldownKeyV2 "provider"))))
         (if (and (== $answer (ProviderCooldownRecordedV2 $boundary))
                  (case $stored (((KnowledgePresentV1 (ProviderCooldownV2 $until $source)) (== $until $boundary)) ($other-value False))))
           $text
           (pct:fail (PcaExtensionV1 $text $answer $stored)))))))
(= (pca:extend-all $w $texts $index)
   (if (== $texts ()) ()
     (let* (($first (pca:extend $w (car-atom $texts) $index)) ($rest (pca:extend-all $w (cdr-atom $texts) (+ $index 1))))
       (cons-atom $first $rest))))

!(let* (($root (pct:root))
        ($lean (pct:required "--lean")) ($model (pct:required "--model"))
        ($programs (pca:programs))
        ($pins (pct:pins $root $programs))
        ($external (pct:external $lean $model))
        ($version (pct:lean-version $lean))
        ((PctModelV1 $out $declarations) (pct:audit-model $lean $model "Mettapedia.Machines.NativeProviderAdmission" "AdmissionContract.lean"))
        ($expected (pct:trace $out "NATIVE_ADMISSION_DEADLINES "))
        ($inputs (pct:trace $out "NATIVE_ADMISSION_INPUTS "))
        ($extensions (pct:trace $out "NATIVE_ADMISSION_EXTENSIONS "))
        ($_ (if (== (size-atom $inputs) (size-atom $expected)) True (pct:fail input-result-count-mismatch)))
        ($stores (pct:stores))
        ($_ (change-state! &pkw-root $stores))
        ($_ (change-state! &pkw-transient (pct:work)))
        ($decisions (map-atom $inputs $input (pca:decide $input)))
        ($_ (if (== $decisions $expected) True (pct:fail (PcaDecisionsV1 $expected $decisions))))
        ($w (pkw:world "contract"))
        ($rows (pca:extend-all $w $extensions 0))
        ($_ (pct:unchanged $root $programs $lean $model $pins $external)))
   (pct:receipt (JsonObject ((JsonPair "decisions" (JsonArray $decisions)) (JsonPair "inputs" (JsonArray $inputs))
                             (JsonPair "extension_states" (JsonArray $rows)) (JsonPair "lean_declarations" $declarations)
                             (JsonPair "program_sha256" (JsonObject $pins)) (JsonPair "external_sha256" (JsonObject $external))
                             (JsonPair "lean_version" $version)
                             (JsonPair "scope" "pure admission deadlines and actual native cooldown states; complete application, concurrency and fault claims are separate; no interpreter, C or file-system proof")))))
