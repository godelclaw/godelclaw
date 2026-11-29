; The provider constraint laws, audited in Lean
; (Mettapedia.Machines.NativeProviderConstraints), with their captured-view
; witnesses replayed natively and against SQLite's recorded verdicts. Three
; races are compared with the model's trace: disjoint identities both commit,
; a duplicate identity conflicts and is then refused, and null identities
; never conflict. Each native outcome, and each SQLite outcome on the frozen
; schema, must equal the model's. Input affinity, a full interpreter, C,
; index or I/O refinement, and application integration remain open.
!(import! &self ./provider_constraint_world.metta)
!(import! &self ./provider_contract.metta)

(= (pcy:programs)
   ("src/provider_constraint_store_cetta.metta" "src/provider_index_query_cetta.metta" "src/provider_index_store_cetta.metta"
    "src/provider_indexes_cetta.metta" "src/provider_store_cetta.metta" "tests/support/provider_constraint_probe.metta"
    "tests/support/provider_index_probe.metta" "tests/provider_world.metta" "tests/provider_index_world.metta"
    "tests/provider_constraint_world.metta" "tests/fixtures/provider_constraint_reference.json"
    "tests/unit/provider_constraint_store.metta" "tests/provider_contract.metta" "tests/check_provider_constraint_contract.metta"))
(= (pcy:declarations)
   ("null_identity_has_no_conflict" "remove_preserves_unique" "write_preserves_unique" "accepted_plan_preserves_constraints"
    "latest_overlay_write_shadows_history" "tombstone_is_not_an_absent_observation" "invalid_intermediate_is_not_final_validation"
    "retained_negative_witness"))
(= (pcy:state $answer)
   (if (or (pkw:headed? $answer ConstraintAcceptedV1) (pkw:headed? $answer ProviderConstraintCommittedV1)) "accepted"
     (if (== $answer (StoreRefused conflict)) "conflict"
       (if (pkw:headed? $answer ProviderConstraintViolationV1) "duplicate" (pct:fail (PcyOutcomeV1 $answer))))))
; One scenario: a race of FIRST's and SECOND's inserts, and with a duplicate
; identity, a later insert of SECOND alone; the native outcomes, with the
; layout checked against SQLite's rows.
(= (pcy:scenario $name $first-identity $second-identity)
   (let* (($w (pix:world (str:concat "contract-" $name)))
          ($first (pcs:request 1 $first-identity "pending")) ($second (pcs:request 2 $second-identity "pending"))
          ($race (pcs:race $w Race ((add $first)) ((add $second))))
          ($left (pcy:state (index-atom $race 1))) ($right (pcy:state (index-atom $race 2)))
          ($outcomes (if (== $name "b") ($left $right)
                       (if (== $name "a")
                         (let* (($again (pcs:apply-native $w ((add $second)) 1)) ($duplicate (pcy:state $again))) ($right $duplicate))
                         ($right))))
          ($reference (pkw:field (pkw:field (pkw:json-file "tests/fixtures/provider_constraint_reference.json") "contract") $name))
          ($rows (parse (pkw:field $reference "rows")))
          ($_ (if (pcs:holds? $w $rows) True (pct:fail (PcyLayoutV1 $name))))
          ($sql (pkw:items (pkw:field $reference "sql"))))
     (PcyScenarioV1 $outcomes $sql)))

!(let* (($root (pct:root))
        ($lean (pct:required "--lean")) ($model (pct:required "--model"))
        ($programs (pcy:programs))
        ($pins (pct:pins $root $programs))
        ($external (pct:external $lean $model))
        ($names (pcy:declarations))
        ((PctModelV1 $out $declarations)
         (pct:audit-declarations $lean $model "Mettapedia.Machines.NativeProviderConstraints" "ConstraintContract.lean" $names ("-DwarningAsError=true")))
        ($trace (pct:trace $out "PROVIDER_CONSTRAINT_TRACE "))
        ($stores (pct:stores))
        ($_ (change-state! &pkw-root $stores))
        ($_ (change-state! &pkw-transient (pct:work)))
        ((PcyScenarioV1 $b-native $b-sql) (pcy:scenario "b" "a" "b"))
        ((PcyScenarioV1 $a-native $a-sql) (pcy:scenario "a" "a" "a"))
        ((PcyScenarioV1 $null-native $null-sql) (pcy:scenario "null" JsonNull JsonNull))
        ($native (list:append (list:append $b-native $a-native) $null-native))
        ($sql (list:append (list:append $b-sql $a-sql) $null-sql))
        ($_ (if (and (== $native $trace) (== $sql $trace)) True (pct:fail (PcyTraceV1 $trace $native $sql))))
        ($_ (pct:unchanged $root $programs $lean $model $pins $external)))
   (pct:receipt (JsonObject ((JsonPair "trace" (JsonArray $trace)) (JsonPair "lean_declarations" $declarations)
                             (JsonPair "program_sha256" (JsonObject $pins)) (JsonPair "external_sha256" (JsonObject $external))
                             (JsonPair "scope" "canonical-row constraints and captured-view witnesses; input affinity, full interpreter, C, index and I/O refinement and application integration remain open")))))
