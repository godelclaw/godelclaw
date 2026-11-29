; Shared by the provider constraint unit and its contract checker: the
; primary schema's tables, the layout a set of rows must have, SQLite's
; recorded verdicts and rows (tests/fixtures/provider_constraint_reference.json)
; replayed natively, and the constraint probe's races
; (tests/support/provider_constraint_probe.metta).
!(import! &self ./support/provider_constraint_probe.metta)
!(import! &self ./provider_index_world.metta)

;; ------------------------------------------------------------ the schema

; (PcsTableV1 table fields indexed-columns), as the primary schema has them.
(= (pcs:table ProviderRequestV1)
   (PcsTableV1 "requests" ("id" "started" "reserved" "status" "output" "provider" "mode" "finish" "owner" "fingerprint")
               ("id" "status" "provider" "mode" "owner")))
(= (pcs:table ProviderCooldownV1) (PcsTableV1 "cooldowns" ("provider" "until") ("provider")))
(= (pcs:table ProviderCallV1)
   (PcsTableV1 "native_calls" ("id" "epoch" "pid" "process_start" "created" "updated" "state" "guard" "transport" "soft_elapsed"
                               "bytes" "quiet_ms" "result" "reason" "activity" "lane" "purpose" "notified")
               ("id" "epoch" "state" "activity" "lane" "purpose" "notified")))
(= (pcs:table ProviderEventV1) (PcsTableV1 "llm_call_history" ("call_id" "event" "observed" "detail") ("call_id" "event" "identity")))
(= (pcs:table ProviderAdmissionRecoveryV1) (PcsTableV1 "admission_recovery" ("id" "recovered_at" "reason" "cutoff") ("id")))
(= (pcs:event? $row) (== (car-atom $row) ProviderEventV1))
; An event's ordinal is its sequence, after its call and event; every other
; row's ordinal follows its first field.
(= (pcs:ordinal $row) (if (pcs:event? $row) (index-atom $row 3) (index-atom $row 2)))
(= (pcs:position $fields $name $index)
   (if (== $fields ()) (pkw:stop unknown-field $name)
     (if (== (car-atom $fields) $name) $index (pcs:position (cdr-atom $fields) $name (+ $index 1)))))
(= (pcs:row-index $row $field)
   (if (pcs:event? $row) (index-atom (1 2 4 5) $field) (if (== $field 0) 1 (+ $field 2))))
(= (pcs:column $row $fields $name)
   (if (== $name "identity")
     (let* (($call (index-atom $row 1)) ($event (index-atom $row 2))) (ProviderEventIdentityV1 $call $event))
     (let* (($field (pcs:position $fields $name 0)) ($at (pcs:row-index $row $field))) (index-atom $row $at))))
(= (pcs:entries $row)
   (case (pcs:table (car-atom $row))
     (((PcsTableV1 $table $fields $columns)
       (let* (($suffix (pix:suffix (pcs:ordinal $row)))
              ($primary (str:join "" ($table "/" $suffix)))
              ($encoded (pix:encoded $row))
              ($index (ProviderIndexV1 $primary)) ($entry (pix:encoded $index))
              ($indexed (map-atom $columns $name
                          (let* (($value (pcs:column $row $fields $name)) ($digest (pix:digest $value))
                                 ($key (str:join "" ("index/v1/" $table "/" $name "/" $digest "/" $suffix))))
                            ($key $entry)))))
         (cons-atom ($primary $encoded) $indexed)))
      ($unknown (pkw:stop unknown-kind $row)))))
(= (pcs:layout $rows)
   (let* (($layout (ProviderIndexLayoutV1 1)) ($marker (pix:encoded $layout))
          ($entries (map-atom $rows $row (pcs:entries $row))))
     (cons-atom ("layout/provider-index/v1" $marker) (pix:flatten $entries))))
(= (pcs:holds? $w $rows) (let* (($actual (pix:audit $w)) ($expected (pcs:layout $rows))) (pix:holds? $actual $expected)))

;; ------------------------------------------------------------ the recorded steps

!(bind! &pcs-reference (new-state none))
(= (pcs:steps $test)
   (let* (($cached (get-state &pcs-reference))
          ($reference (if (== $cached none)
                        (let* (($parsed (pkw:json-file "tests/fixtures/provider_constraint_reference.json"))
                               ($_ (change-state! &pcs-reference $parsed))) $parsed)
                        $cached))
          ($tests (pkw:field $reference "tests")))
     (pkw:items (pkw:field $tests $test))))
(= (pcs:accepted? $step) (== (pkw:field $step "accepted") True))
(= (pcs:mutations $step) (parse (pkw:field $step "mutations")))
; The rows SQLite holds after STEP: recorded when the step changed them.
(= (pcs:rows-after $step $previous) (if (pcs:accepted? $step) (parse (pkw:field $step "rows")) $previous))
(= (pcs:apply-native $w $mutations $page)
   (let $path (pix:path $w) (provider-constraint-probe:call (Apply $path $mutations $page (reads)))))
; A recorded apply step, natively: SQLite's verdict, no change on rejection,
; and the layout of SQLite's rows; the rows afterwards.
(= (pcs:replay-step $w $step $previous)
   (let* (($mutations (pcs:mutations $step))
          ($page (if (pcs:paged? $step) (pkw:field $step "page") 2))
          ($before (pix:audit $w))
          ($answer (pcs:apply-native $w $mutations $page))
          ($committed (pkw:headed? $answer ProviderConstraintCommittedV1))
          ($accepted (pcs:accepted? $step))
          ($_ (if (== $committed $accepted) True (pkw:stop (PcsVerdictV1 $mutations $accepted) $answer)))
          ($_ (if (or $accepted (== (pix:audit $w) $before)) True (pkw:stop (PcsRejectedChangedV1 $mutations) $answer)))
          ($rows (pcs:rows-after $step $previous))
          ($_ (if (pcs:holds? $w $rows) True (pkw:stop (PcsLayoutV1 $mutations) $rows))))
     $rows))
(= (pcs:paged? $step) (case $step (((JsonObject $pairs) (pcs:has-key? $pairs "page")) ($odd False))))
(= (pcs:has-key? $pairs $key)
   (if (== $pairs ()) False (case (car-atom $pairs) (((JsonPair $name $value) (if (== $name $key) True (pcs:has-key? (cdr-atom $pairs) $key)))))))
(= (pcs:replay-all $w $steps $rows)
   (if (== $steps ()) $rows
     (let $next (pcs:replay-step $w (car-atom $steps) $rows) (pcs:replay-all $w (cdr-atom $steps) $next))))
(= (pcs:replayed $test $count)
   (let* (($steps (pcs:steps $test)) ($w (pix:world $test)) ($rows (pcs:replay-all $w $steps ())))
     (== (size-atom $steps) $count)))

;; ------------------------------------------------------------ helpers

(= (pcs:request $ordinal $identity $state)
   (ProviderRequestV1 $identity $ordinal 1.0 20 $state JsonNull "provider" "mode" JsonNull "owner" "fingerprint"))
; A forged id candidate: IDENTITY's bucket entry naming row ORDINAL.
(= (pcs:inject $w $identity $ordinal)
   (let* (($suffix (pix:suffix $ordinal)) ($digest (pix:digest $identity))
          ($key (str:join "" ("index/v1/requests/id/" $digest "/" $suffix)))
          ($primary (str:concat "requests/" $suffix))
          ($entry (ProviderIndexV1 $primary)) ($bytes (pix:encoded $entry))
          ($path (pix:path $w))
          ($put (provider-constraint-probe:call (RawPut $path $key $bytes))))
     (if (pkw:headed? $put ConstraintAcceptedV1) True (pkw:stop inject $put))))
(= (pcs:race $w $operation $first $second)
   (let $path (pix:path $w)
     (case $operation
       ((Race (provider-constraint-probe:call (Race $path $first $second)))
        (WeakRace (provider-constraint-probe:call (WeakRace $path $first $second)))
        (BucketRace (provider-constraint-probe:call (BucketRace $path $first $second)))))))
; The identities of the request rows the store holds.
(= (pcs:request-identities $w)
   (let* (($rows (pix:audit $w))
          ($primaries (filter-atom $rows $row (str:starts-with (index-atom $row 0) "requests/"))))
     (map-atom $primaries $row (case (store:decode (index-atom $row 1)) (((StoreDecoded $value) (index-atom $value 1)) ($bad (pkw:stop decode $bad)))))))
(= (pcs:step $test $index) (index-atom (pcs:steps $test) $index))
