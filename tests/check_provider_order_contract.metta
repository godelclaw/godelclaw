; The captured-maximum scope, audited in Lean (Mettapedia.Machines.NativeStoreMaximum)
; and compared with actual native commits. A change below a table's maximum
; keeps the observation, a new higher key invalidates it, and the point read
; of the maximum row alone stays valid. The native outcome must equal both
; the model's trace and the outcome direct reasoning over the rows gives.
; This is not a C or file-system proof.
!(import! &self ./provider_order_world.metta)
!(import! &self ./provider_contract.metta)

(= (pco:programs)
   ("src/provider_store_cetta.metta" "src/provider_indexes_cetta.metta" "src/provider_index_store_cetta.metta"
    "src/provider_order_cetta.metta" "tests/support/provider_order_probe.metta" "tests/support/provider_index_probe.metta"
    "tests/provider_world.metta" "tests/provider_index_world.metta" "tests/provider_order_world.metta"
    "tests/unit/provider_order.metta" "tests/provider_contract.metta" "tests/check_provider_order_contract.metta"))

!(let* (($root (pct:root))
        ($lean (pct:required "--lean")) ($model (pct:required "--model"))
        ($programs (pco:programs))
        ($pins (pct:pins $root $programs))
        ($external (pct:external $lean $model))
        ((PctModelV1 $out $declarations) (pct:audit-model $lean $model "Mettapedia.Machines.NativeStoreMaximum" "MaximumContract.lean"))
        ($expected (pct:line $out "MAXIMUM_SCOPE_TRACE "))
        ($stores (pct:stores))
        ($_ (change-state! &pkw-root $stores))
        ($_ (change-state! &pkw-transient (pct:work)))
        ($w (pix:world "contract"))
        ((PorScopeV1 $below $above $native $reference) (por:scope $w))
        ($_ (if (and (== $native $expected) (== $reference $expected)) True (pct:fail (PcoTraceV1 $expected $native $reference))))
        ($_ (pct:unchanged $root $programs $lean $model $pins $external)))
   (pct:receipt (JsonObject ((JsonPair "trace" $native) (JsonPair "reference_trace" $reference) (JsonPair "lean_declarations" $declarations)
                             (JsonPair "program_sha256" (JsonObject $pins)) (JsonPair "external_sha256" (JsonObject $external))
                             (JsonPair "scope" "checked maximum and read-scope model and actual MeTTa commits; not a C or file-system proof")))))
