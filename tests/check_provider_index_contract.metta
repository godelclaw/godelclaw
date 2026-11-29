; The provider index query's collision and conflict witness, audited in Lean
; (Mettapedia.Machines.NativeProviderIndex) and compared with actual scoped
; commits. A forged entry in a hash bucket names a row whose replacement into
; that bucket must conflict through its full-row read, while a bucket-only
; read would accept it. This is finite conformance to a checked model, not a
; proof of the implementation, the C runtime or the file system.
!(import! &self ./provider_index_world.metta)
!(import! &self ./provider_contract.metta)

(= (pcx:programs)
   ("src/provider_store_cetta.metta" "src/provider_indexes_cetta.metta" "src/provider_index_store_cetta.metta"
    "src/provider_index_query_cetta.metta" "tests/support/provider_index_probe.metta"
    "tests/provider_world.metta" "tests/provider_index_world.metta" "tests/unit/provider_index_store.metta"
    "tests/provider_contract.metta" "tests/check_provider_index_contract.metta"))

!(let* (($root (pct:root))
        ($lean (pct:required "--lean")) ($model (pct:required "--model"))
        ($programs (pcx:programs))
        ($pins (pct:pins $root $programs))
        ($external (pct:external $lean $model))
        ((PctModelV1 $out $declarations) (pct:audit-model $lean $model "Mettapedia.Machines.NativeProviderIndex" "IndexContract.lean"))
        ($expected (pct:line $out "INDEX_QUERY_TRACE "))
        ($stores (pct:stores))
        ($_ (change-state! &pkw-root $stores))
        ($_ (change-state! &pkw-transient (pct:work)))
        ($w (pix:world "contract"))
        ((PixBucketV1 $witness $revision $rows) (pix:bucket-witness $w))
        ($_ (if (pkw:headed? $witness ProviderIndexWitnessV1) True (pct:fail (PcxWitnessV1 $witness))))
        ($_ (if (pix:holds-requests? $w $rows) True (pct:fail layout-after-the-witness)))
        ($w1 (repr (index-atom $witness 1))) ($w2 (repr (index-atom $witness 2))) ($w3 (repr (index-atom (index-atom $witness 3) 1)))
        ($native (str:join " " ("INDEX_QUERY_TRACE" $w1 $w2 $w3 "accepted")))
        ($_ (if (pkw:headed? (index-atom $witness 4) WeakAcceptedV1) True (pct:fail (PcxWeakV1 $witness))))
        ($_ (if (== $native $expected) True (pct:fail (PcxTraceV1 $expected $native))))
        ($_ (pct:unchanged $root $programs $lean $model $pins $external)))
   (pct:receipt (JsonObject ((JsonPair "trace" $native) (JsonPair "lean_declarations" $declarations)
                             (JsonPair "program_sha256" (JsonObject $pins)) (JsonPair "external_sha256" (JsonObject $external))
                             (JsonPair "scope" "checked model and the actual MeTTa scoped-commit witness; no full implementation proof")))))
