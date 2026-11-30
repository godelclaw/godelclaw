; The native turn-health record (src/turn_health_cetta.metta) holds to the
; answers the retired Python record gave on the same inputs
; (tests/fixtures/turn_health_reference.metta): the same events, at the same
; times and with the same episode identities, leave the same bytes; the
; pacing is the same function over a grid of facts; and so is the retry wait
; wherever no block is possible. In real processes: a possible block is the
; host's to decide (a changed model releases it and its backoff, an unchanged
; context holds the loop at one second, a requested repair answers 0), the
; hold names that decision, and a paced failure is recorded and reported,
; in a private file of canonical bytes.
!(import! &self ../native_test_support.metta)
!(import! &self ../../src/turn_health_cetta.metta)
!(import! &self ../../src/rejection_gate_cetta.metta)
!(import! &self ../fixtures/turn_health_reference.metta)
!(import! &self (library list))

; Every recorded case, its events applied in order to its initial record.
(= (thr:event $record (th-expect $mode $budget $now)) (health:expected $record $mode $budget $now))
(= (thr:event $record (th-started $provider $model $now)) (health:started $record $provider $model $now))
(= (thr:event $record (th-progress $count $quiet $soft $hard $now)) (health:progressed $record $count $quiet $soft $hard $now))
(= (thr:event $record (th-recording $attempt)) (health:recording $record $attempt))
(= (thr:event $record (th-completed $size $now)) (health:completed $record $size $now))
(= (thr:event $record (th-failed $failure $now $retry $identity)) (health:failed $record $failure $now $retry $identity))
(= (thr:event $record (th-settled $now)) (health:settled $record $now))
(= (thr:apply $record $events)
   (if (== $events ()) $record
     (let $next (thr:event $record (car-atom $events)) (thr:apply $next (cdr-atom $events)))))
(= (thr:start $dir $name $initial)
   (let $path (path:join $dir (str:concat "initial-" (str:concat $name ".json")))
     (let $written (fs:write $path (if (== $initial none) "" $initial)) (sf:native-object $path))))
!(let* (($home (nt:required-env "HOME"))
        ($dir (path:join $home "cases")) ($made (fs:make-directories $dir 448))
        ($cases (collapse (match &self (thr-case $name $initial $events $bytes) ($name $initial $events $bytes))))
        ; A case that gives no answer, or more than one, is wrong too.
        ($wrong (filter-atom $cases $case
                  (let ($name $initial $events $bytes) $case
                    (not (== (collapse (sf:python-json (thr:apply (thr:start $dir $name $initial) $events))) ($bytes)))))))
   (nt:require the-same-events-leave-the-same-bytes
     (and (== (size-atom $cases) 11) (== $wrong ()))))

; The grid, in the recorder's order: transient, streak, retry, status,
; blocked, then base and cap, the last varying fastest.
(= (thr:digit $index $radix) (- $index (* $radix (math:floor (/ $index $radix)))))
(= (thr:point $index)
   (let* (($pair (thr:digit $index 3)) ($i1 (math:floor (/ $index 3)))
          ($blocked (thr:digit $i1 2)) ($i2 (math:floor (/ $i1 2)))
          ($status (thr:digit $i2 6)) ($i3 (math:floor (/ $i2 6)))
          ($retry (thr:digit $i3 3)) ($i4 (math:floor (/ $i3 3)))
          ($streak (thr:digit $i4 4)) ($transient (math:floor (/ $i4 4))))
     ((== $transient 1) (index-atom (0 1 5 25) $streak) (index-atom (-1.0 0.0 2.5) $retry)
      (index-atom (0 400 404 408 429 503) $status) (== $blocked 1)
      (index-atom (15.0 0.0 7.0) $pair) (index-atom (300.0 300.0 30.0) $pair))))
(= (thr:close? $a $b) (let $d (- $a $b) (and (<= $d 0.000000001) (>= $d -0.000000001))))
(= (thr:paced-as? $index $expected)
   (let* ((($transient $streak $retry $status $blocked $base $cap) (thr:point $index))
          (($wait $next) (health:failure-wait $transient $streak $base $cap $retry $status $blocked))
          (($want-wait $want-next) $expected))
     (and (thr:close? $wait $want-wait) (== $next $want-next))))
; The points whose answer differs from the recorded one, or is missing.
(= (thr:pace-wrong $index $answers)
   (if (== $answers ()) ()
     (let $rest (thr:pace-wrong (+ $index 1) (cdr-atom $answers))
       (if (== (collapse (thr:paced-as? $index (car-atom $answers))) (True)) $rest (cons-atom $index $rest)))))
!(let* ((($answers) (collapse (match &self (thr-paces $all) $all)))
        ($wrong (thr:pace-wrong 0 $answers)))
   (nt:require the-pacing-is-the-same-function
     (and (== (size-atom $answers) 864) (== $wrong ()))))

!(let* (($home (nt:required-env "HOME"))
        ($dir (path:join $home "retry")) ($made (fs:make-directories $dir 448))
        ($rows (collapse (match &self (thr-retry $name $record $now $answer) ($name $record $now $answer))))
        ($wrong (filter-atom $rows $row
                  (let* ((($name $record $now $answer) $row)
                         ($path (path:join $dir (str:concat $name ".json")))
                         ($placed (if (== $record none) True (fs:write $path $record))))
                    (not (== (collapse (repr (gate:retry-wait-at $path $now))) ($answer)))))))
   (nt:require the-retry-wait-is-the-same-function-where-no-block-is-possible
     (and (== (size-atom $rows) 30) (== $wrong ()))))

; Real processes, each with its own record.
(= (thr:guest $repo $dir $lines $extra)
   (let* (($program (path:join $dir "guest.metta"))
          ($written (fs:write $program (str:join "\n" $lines))))
     (proc:run ((system:executable) "--lang" "petta" "--import-mode" "ancestor-walk" $program) $repo
               (list:append (("METTACLAW_COGNITIVE_HEALTH_PATH" (path:join $dir "cognitive-health.json"))) (list:append $extra (nt:environment $dir)))
               120000 1048576)))
(= (thr:import $repo $file) (str:join "" ("!(import! &self " (path:join $repo $file) ")")))
(= (thr:hold $repo $home $name $context $repair)
   (let* (($dir (path:join $home (str:concat "hold-" $name))) ($made (fs:make-directories $dir 448))
          ($block (JsonObject (list:append ((JsonPair "id" $name) (JsonPair "status" 400) (JsonPair "code" "") (JsonPair "message" "x")
                                            (JsonPair "context" $context) (JsonPair "reason" "invalid-request"))
                                           (if $repair ((JsonPair "repair" "requested")) ()))))
          ($record (JsonObject ((JsonPair "schema" 2) (JsonPair "retry_at" 1000000000000.0) (JsonPair "provider_rejection" $block))))
          ($placed (fs:write (path:join $dir "cognitive-health.json") (sf:python-json $record)))
          ($ran (thr:guest $repo $dir ((thr:import $repo "src/rejection_gate_cetta.metta") (thr:import $repo "src/provider_host_cetta.metta")
                                       "!(println! (HOLD (gate:retry-wait)))") ()))
          ($after (sf:native-object (path:join $dir "cognitive-health.json"))))
     (case $ran
       (((proc:exited 0 $out $err)
         ((if (nt:contains $out "(HOLD 0)") 0 (if (nt:contains $out "(HOLD 1)") 1 none))
          (!= (sf:get $after "provider_rejection" JsonNull) JsonNull) (sf:get $after "retry_at" none)))
        ($bad ($bad))))))
!(let* (($repo (nt:required-env "TEST_REPOSITORY")) ($home (nt:required-env "HOME"))
        ($other (JsonObject ((JsonPair "model" "no-such-model"))))
        ($released (thr:hold $repo $home "released" $other False))
        ($blocked (thr:hold $repo $home "blocked" (JsonObject ()) False))
        ($repair (thr:hold $repo $home "repair" (JsonObject ()) True))
        ($released-repair (thr:hold $repo $home "released-repair" $other True)))
   (nt:require a-possible-block-is-the-hosts-to-decide-and-the-hold-names-it
     (and (and (== $released (0 False 0)) (== $blocked (1 True 1000000000000.0)))
          (and (== $repair (0 True 1000000000000.0)) (== $released-repair (0 False 0))))))

!(let* (($repo (nt:required-env "TEST_REPOSITORY")) ($home (nt:required-env "HOME"))
        ($dir (path:join $home "paced")) ($made (fs:make-directories $dir 448))
        ($ran (thr:guest $repo $dir
                ((thr:import $repo "src/turn_health_cetta.metta") "!(health:begin-turn)"
                 "!(println! (FIRST (health:paced (\"failed\" \"TimeoutError\" 0 True -1.0 False False))))"
                 "!(println! (SECOND (health:paced (\"failed\" \"TimeoutError\" 0 True -1.0 False False))))"
                 "!(println! (STREAK (health:streak) (health:turn-succeeded)))"
                 "!(println! (THIRD (health:paced (\"failed\" \"provider-rejected-401\" 401 False -1.0 False False))))"
                 "!(println! (FOURTH (health:paced (\"failed\" \"context-x\" 0 False -1.0 True True))))"
                 "!(println! (OTHER (health:paced \"((nop))\")))")
                (("SYNTHETIC_EMPTY_BACKOFF" "7") ("SYNTHETIC_EMPTY_BACKOFF_CAP" "20"))))
        ($path (path:join $dir "cognitive-health.json"))
        ($record (sf:native-object $path))
        ($mode (case (fs:metadata $path follow-observed)
                 (((fs:info-v2 $kind $size $identity $modified $changed (fs:permissions $bits) $blocks) $bits) ($other none)))))
   (case $ran
     (((proc:exited 0 $out $err)
       (nt:require a-paced-failure-is-recorded-and-reported-in-a-private-canonical-file
         (and (and (nt:contains $out "(FIRST \"()\")") (and (nt:contains $out "(STREAK 2 0)") (nt:contains $out "(OTHER \"((nop))\")")))
              (and (== (str:split "\n" (str:strip-python $err))
                       ("[synthetic_llm] failed provider turn: TimeoutError; retry in 7s"
                        "[synthetic_llm] failed provider turn: TimeoutError; retry in 14s"
                        "[synthetic_llm] failed provider turn: provider-rejected-401; retry in 20s"
                        "[context] preparation withheld: context-x; awaiting corrective input or configuration"))
                   (and (and (== (sf:get $record "local_failure_count" 0) 4) (== (sf:get $record "last_failure_type" "") "context-x"))
                        (and (== (sf:get $record "retry_at" 0) (sf:get $record "last_failed_at" 1))
                             (and (== (fs:read-text $path) (sf:python-json $record)) (== $mode 384))))))))
      ($bad (nt:require a-paced-failure-is-recorded-and-reported-in-a-private-canonical-file False)))))

; A real publication failure at the final rename. The original directory
; remains and an in-memory turn can still complete.
!(let* (($repo (nt:required-env "TEST_REPOSITORY"))
        ($dir (path:join (nt:required-env "HOME") "health-write-refused"))
        ($obstruction (path:join $dir "cognitive-health.json"))
        ($_ (fs:make-directories $obstruction 448))
        ($ran (thr:guest $repo $dir
                ((thr:import $repo "src/turn_health_cetta.metta")
                 "!(health:begin-turn)"
                 "!(println! (REFUSED (health:expect generic 50) (health:start \"synthetic\" \"fixture\") (health:complete 37) (health:fail \"readtimeout\" 3)))"
                 "!(health:turn-completed)"
                 "!(println! (TURN_SUCCEEDED (health:turn-succeeded)))") ())))
   (nt:require observation-write-refusal-does-not-end-cognition
     (case $ran
       (((proc:exited 0 $out $_)
         (and (and (fs:exists $obstruction) (not (fs:is-file $obstruction)))
           (and (nt:contains $out "(REFUSED 0 0 0 0)")
                (nt:contains $out "(TURN_SUCCEEDED 1)"))))
        ($bad False)))))

!(println! UNIT_TURN_HEALTH_REPLAY_OK)
