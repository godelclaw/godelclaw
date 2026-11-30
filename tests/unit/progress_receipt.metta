; Unit tests of src/progress_receipt_cetta.metta. A private datagram peer
; observes the notifications from the child after the receipt checks.
!(import! &self ../native_test_support.metta)
!(import! &self ../../src/progress_receipt_cetta.metta)
!(import! &self (library list))

(= (pr:receipt) (json:parse-python (fs:read-text (progress:path))))
(= (pr:field $key) (json:get (pr:receipt) $key))

; The renewal names the service's interval, extended by the wait still owned
; in whole microseconds, rounded up; no watchdog, no renewal.
!(nt:require watchdog-messages
   (nt:equal (map-atom ((0 0 5) (1000000 0 5) (1000000 20000000005 5) (1000000 1505 5) (1000000 4 5)) $case
               (let ($base $deadline $now) $case (progress:watchdog-message $base $deadline $now)))
             (() "WATCHDOG_USEC=1000000\nWATCHDOG=1" "WATCHDOG_USEC=21000000\nWATCHDOG=1"
              "WATCHDOG_USEC=1000002\nWATCHDOG=1" "WATCHDOG_USEC=1000000\nWATCHDOG=1")))
!(nt:require no-manager-no-renewal (nt:equal (progress:notify 0) 0))

!(let* (($_ (nt:require provider-wait-written (nt:equal (progress:provider-wait 20000) 1)))
        ($first (pr:receipt))
        ($until (json:get $first "wait_until")) ($clock (json:get $first "progress_clock"))
        ($_ (nt:require provider-wait-receipt
              (nt:equal ((json:get $first "phase") (json:get $first "sequence") (json:get $first "pid") (json:get $first "memory_bytes"))
                        ("provider-wait" 1 (system:pid) JsonNull))))
        ($_ (nt:require owned-wait-twenty-seconds (and (> $until (+ $clock 19.9)) (<= $until (+ $clock 20.0)))))
        ($_ (nt:require owner-is-this-process (str:starts-with (json:get $first "owner") (str:concat (repr (system:pid)) ":"))))
        ($_ (nt:require owner-has-start-time (not (str:ends-with (json:get $first "owner") ":portable"))))
        ; More data keeps the call's deadline; a poll with nothing new writes nothing.
        ($_ (progress:provider-data 10))
        ($_ (nt:require data-keeps-deadline
              (nt:equal ((pr:field "phase") (pr:field "sequence") (pr:field "wait_until")) ("provider-data" 2 $until))))
        ($_ (progress:provider-data 10))
        ($_ (nt:require repeated-data-no-receipt (nt:equal (pr:field "sequence") 2)))
        ($_ (progress:provider-data 20))
        ($_ (nt:require new-data-receipt (nt:equal (pr:field "sequence") 3)))
        ; Back to computation: no owned wait.
        ($_ (progress:phase "command-receipt"))
        ($_ (nt:require phase-has-no-wait (nt:equal ((pr:field "phase") (pr:field "wait_until") (pr:field "sequence")) ("command-receipt" 0 4))))
        ($_ (progress:provider-data 25))
        ($_ (nt:require data-without-a-wait (nt:equal ((pr:field "phase") (pr:field "wait_until")) ("provider-data" 0))))
        ; A new submission counts the answer's bytes from none.
        ($_ (progress:provider-wait 1000))
        ($_ (progress:provider-data 5))
        ($_ (nt:require bytes-count-again (nt:equal ((pr:field "phase") (pr:field "sequence")) ("provider-data" 7)))))
   (println! PROGRESS_RECEIPT_STATE_CHECKED))

(= (pr:wait-socket $peer $socket $attempts)
   (if (fs:exists $socket) True
     (if (<= $attempts 0) False
       (progn (proc:wait $peer 10) (pr:wait-socket $peer $socket (- $attempts 1))))))

(= (pr:sink-completed? $result)
   (case $result
     (((proc:exited 0 $_ $_) True)
      ((proc:result (proc:exited 0) proc:normal $_ $_ $_) True)
      ($other False))))

(= (pr:wire-correct? $lines)
   (case $lines
     ((($extended "WATCHDOG=1" "WATCHDOG_USEC=1000000" "WATCHDOG=1" "WATCHDOG_USEC=1000000" "WATCHDOG=1" "")
       (let $prefix "WATCHDOG_USEC="
         (if (str:starts-with $extended $prefix)
           (let $value (str:string->number (str:byte-slice $extended (str:byte-length $prefix) (str:byte-length $extended)))
             (and (> $value 20000000) (<= $value 21000000)))
           False)))
      ($other False))))

!(let* (($root (nt:required-env "TEST_REPOSITORY"))
        ($home (nt:required-env "HOME"))
        ($sink (path:join $home "sink"))
        ($socket (path:join $home "notify.sock"))
        ($messages (path:join $home "notifications"))
        ($state (path:join $home "child-state"))
        ($saved (path:join $home "saved"))
        ($source (path:join $home "notify-child.metta"))
        ($receipt (path:join $state "progress.json"))
        ($_ (nt:exit-ok (proc:run ("cc" "-std=c11" "-O2" "-Wall" "-Wextra" "-Werror"
                                   (path:join $root "tests/fixtures/notify_sink.c") "-o" $sink)
                         $root (nt:environment $home) 15000 65536)))
        ($_ (fs:write $source (str:join "\n"
             ((str:join "" ("!(import! &self " (repr (path:join $root "tests/native_test_support.metta")) ")"))
              (str:join "" ("!(import! &self " (repr (path:join $root "src/progress_receipt_cetta.metta")) ")"))
              "!(nt:require submitted-wait (== (progress:provider-wait 20000) 1))"
              "!(nt:require back-to-computation (== (progress:phase \"command-receipt\") 1))"
              (str:join "" ("!(fs:rename " (repr $state) " " (repr $saved) ")"))
              (str:join "" ("!(fs:write " (repr $state) " \"write blocker\")"))
              "!(nt:require progress-survives-write-refusal (== (progress:phase \"turn-checkpoint\") 1))"
              "!(nt:all-ran 3)" "!(println! WATCHDOG_TRANSITIONS_OK)" ""))))
        ($peer (proc:spawn ($sink $socket $messages "3" "5000")
                 ((env (nt:environment $home)) (max-bytes 4096) (lifetime owner))))
        ($_ (nt:require private-watchdog-socket-listens (pr:wait-socket $peer $socket 200)))
        ($environment (list:append (("METTACLAW_PROGRESS_PATH" $receipt) ("NOTIFY_SOCKET" $socket)
                                    ("WATCHDOG_USEC" "1000000")) (nt:environment $home)))
        ($out (nt:exit-ok (proc:run ((system:executable) "--lang" "petta" "--profile" "extended"
                                      "--import-mode" "ancestor-walk" "--quiet" $source)
                           $root $environment 12000 65536)))
        ($observed (proc:await $peer))
        ($_ (proc:close $peer))
        ($last (json:parse (fs:read-text (path:join $saved "progress.json"))))
        ($_ (nt:require watchdog-renews-after-a-refused-receipt-write
              (and (and (pr:sink-completed? $observed) (nt:contains $out "WATCHDOG_TRANSITIONS_OK"))
                   (and (== (json:get $last "phase") "command-receipt")
                        (and (== (fs:read-text $state) "write blocker")
                             (pr:wire-correct? (str:split "\n" (fs:read-text $messages)))))))))
   (println! UNIT_PROGRESS_RECEIPT_OK))
