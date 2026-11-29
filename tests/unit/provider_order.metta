; The provider order kernel's table maxima, called in-process through the
; index store, the order kernel and the order probe. An empty table differs
; from a zero or negative maximum, at both ends of the signed range. A
; captured maximum's scope accepts lower changes and rejects a new higher
; key, as direct reasoning over the rows says. A deleted maximum or an empty
; range invalidates the observation. A stale revision and an unknown table are
; explicit. Each primary table has its own ordinal range. A recorded random
; sequence of puts and removals keeps the maximum exact throughout.
!(import! &self ../provider_order_world.metta)

(= (por:scope-key $result) (index-atom (index-atom (index-atom $result 2) 2) 1))
(= (por:extreme-case $w $ordinal)
   (let* (($row (por:request $ordinal "pending"))
          ($_ (pix:apply $w ((put $row))))
          ($result (por:maximum $w ProviderRequestV1))
          ($key (pix:key "requests/" $ordinal)))
     (if (and (== (index-atom $result 1) (ProviderMaximumOrdinalV1 $ordinal $key)) (== (por:scope-key $result) $key)) True
       (pkw:stop (PorExtremeV1 $ordinal) $result))))
(= (por:empty-and-extremes)
   (let* (($w (pix:world "extremes"))
          ($empty (por:maximum $w ProviderRequestV1))
          ($empty-ok (and (== (index-atom $empty 1) ProviderNoRowsV1) (== (por:scope-key $empty) "requests/")))
          ($results (map-atom (-9223372036854775808 -7 0 1 9223372036854775807) $ordinal (por:extreme-case $w $ordinal)))
          ($top (por:request 9223372036854775807 "pending"))
          ($_ (pix:apply $w ((remove $top))))
          ($after (index-atom (por:maximum $w ProviderRequestV1) 1))
          ($key-one (pix:key "requests/" 1)))
     (and (and $empty-ok (== $results (True True True True True))) (== $after (ProviderMaximumOrdinalV1 1 $key-one)))))

(= (por:scope-claim)
   (let* (($w (pix:world "scope"))
          ((PorScopeV1 $below $above $native $reference) (por:scope $w))
          ($key9 (pix:key "requests/" 9)) ($key10 (pix:key "requests/" 10))
          ($maximum (index-atom (por:maximum $w ProviderRequestV1) 1)))
     (and (and (and (== (index-atom $below 1) (ProviderMaximumOrdinalV1 9 $key9)) (pkw:headed? (index-atom $below 2) MaximumAcceptedV1))
               (and (pkw:headed? (index-atom $below 3) MaximumAcceptedV1) (== (index-atom $above 2) (StoreRefused conflict))))
          (and (and (pkw:headed? (index-atom $above 3) MaximumAcceptedV1) (== $maximum (ProviderMaximumOrdinalV1 10 $key10)))
               (== $native $reference)))))

(= (por:deleted-maximum)
   (let* (($w (pix:world "deleted"))
          ($row (por:request -1 "pending"))
          ($empty (por:witness $w ((put $row))))
          ($removed (por:witness $w ((remove $row))))
          ($after (index-atom (por:maximum $w ProviderRequestV1) 1)))
     (and (and (== (index-atom $empty 1) ProviderNoRowsV1) (== (index-atom $empty 2) (StoreRefused conflict)))
          (and (and (pkw:headed? (index-atom $empty 3) MaximumAcceptedV1) (== (index-atom $removed 2) (StoreRefused conflict)))
               (and (== (index-atom $removed 3) (StoreRefused conflict)) (== $after ProviderNoRowsV1))))))

(= (por:stale-and-unknown)
   (let* (($w (pix:world "stale"))
          ($old (pix:revision))
          ($row (por:request 1 "pending"))
          ($_ (pix:apply $w ((put $row))))
          ($stale (por:maximum-at $w ProviderRequestV1 $old))
          ($epoch (pix:epoch $w)) ($now (pix:revision))
          ($unknown (por:maximum $w ProviderSequenceV1)))
     (and (== $stale (ProviderStoreChanged $epoch $now)) (== $unknown (ProviderIndexRefusedV1 unknown-table)))))

(= (por:table-case $w (PorTableV1 $kind $prefix $ordinal $row))
   (let* (($key (pix:key $prefix $ordinal)) ($result (por:maximum $w $kind)))
     (if (== (index-atom $result 1) (ProviderMaximumOrdinalV1 $ordinal $key)) True (pkw:stop (PorTableV1 $kind) $result))))
(= (por:table-put (PorTableV1 $kind $prefix $ordinal $row)) (put $row))
(= (por:own-ranges)
   (let* (($w (pix:world "tables"))
          ($tables ((PorTableV1 ProviderCooldownV1 "cooldowns/" -3 (ProviderCooldownV1 "fixture" -3 5.0))
                    (PorTableV1 ProviderCallV1 "native_calls/" 4
                      (ProviderCallV1 "call" 4 "epoch" 1 "born" 1.0 2.0 "submitted" JsonNull 7 0 0 10 JsonNull JsonNull "activity" "lane" "turn" 0))
                    (PorTableV1 ProviderEventV1 "llm_call_history/" -1 (ProviderEventV1 "call" "usage" -1 1.25 "{}"))
                    (PorTableV1 ProviderAdmissionRecoveryV1 "admission_recovery/" -4 (ProviderAdmissionRecoveryV1 "request" -4 5.0 "reason" 6.0))))
          ($puts (map-atom $tables $table (por:table-put $table)))
          ($_ (pix:apply $w $puts))
          ($results (map-atom $tables $table (por:table-case $w $table)))
          ($requests (index-atom (por:maximum $w ProviderRequestV1) 1)))
     (and (== $results (True True True True)) (== $requests ProviderNoRowsV1))))

; The recorded sequence (tests/fixtures/provider_order_cases.json), replayed
; with the maximum checked after every operation.
(= (por:generated-case $w $operation)
   (let* (($verb (pkw:field $operation "verb")) ($ordinal (pkw:field $operation "ordinal")) ($state (pkw:field $operation "state"))
          ($row (por:request $ordinal $state))
          ($mutation (if (== $verb "remove") (remove $row) (put $row)))
          ($_ (pix:apply $w ($mutation)))
          ($expected (pkw:field $operation "maximum"))
          ($actual (index-atom (por:maximum $w ProviderRequestV1) 1))
          ($wanted (if (== $expected JsonNull) ProviderNoRowsV1
                     (let $key (pix:key "requests/" $expected) (ProviderMaximumOrdinalV1 $expected $key)))))
     (if (== $actual $wanted) True (pkw:stop (PorGeneratedV1 $operation) $actual))))
(= (por:generated)
   (let* (($recorded (pkw:json-file "tests/fixtures/provider_order_cases.json"))
          ($cases (pkw:items (pkw:field $recorded "operations")))
          ($w (pix:world "generated"))
          ($results (map-atom $cases $case (por:generated-case $w $case))))
     (and (== (size-atom $results) 100) (== (unique-atom $results) (True)))))

!(nt:require an-empty-table-differs-from-a-zero-or-negative-maximum (por:empty-and-extremes))
!(nt:require a-maximum-scope-accepts-lower-changes-and-rejects-a-new-higher-key (por:scope-claim))
!(nt:require a-deleted-maximum-or-empty-range-invalidates-the-observation (por:deleted-maximum))
!(nt:require a-stale-revision-and-a-non-table-kind-are-explicit (por:stale-and-unknown))
!(nt:require each-primary-table-uses-its-own-ordinal-range (por:own-ranges))
!(nt:require generated-maxima-stay-exact-through-updates-and-deletions (por:generated))

!(let $_ (nt:all-ran 6) (println! UNIT_PROVIDER_ORDER_OK))
