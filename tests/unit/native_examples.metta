; Run the examples in an isolated home on the current native engine.
!(import! &self ../native_test_support.metta)
!(import! &self ../../src/state_file_cetta.metta)
!(import! &self (library list))

(= (ne:root) (nt:required-env "TEST_REPOSITORY"))
(= (ne:home) (nt:required-env "HOME"))
(= (ne:engine) (path:join (nt:required-env "NATIVE_TEST_CORE") "cetta"))
(= (ne:run $path $args)
   (let* (($program (path:join (ne:root) $path))
          ($driver ((ne:engine) "--no-results" "--lang" "petta" "--profile" "extended"
                    "--import-mode" "ancestor-walk" $program))
          ($argv (list:append $driver $args))
          ($env (cons-atom ("TMPDIR" (ne:home)) (nt:environment (ne:home)))))
     (nt:exit-ok (proc:run $argv (ne:home) $env 70000 1048576))))
(= (ne:has-temp? $prefix)
   (!= (filter-atom (fs:entries (ne:home)) $name (str:starts-with $name $prefix)) ()))

(= (ne:gateway)
   (let* (($facts (json:parse (ne:run "examples/execution_gateway_demo.metta" ())))
          ($_ (nt:require separate-gateways-serve-a-crash-and-recovery (== (sf:get $facts "tool_crash_contained" False) True)))
          ($_ (nt:require five-second-slow-tool-measured (== (sf:get $facts "slow_tool_seconds" -1) 5)))
          ($median (sf:get $facts "status_median_ms" -1))
          ($maximum (sf:get $facts "status_max_ms" -1))
          ($_ (nt:require measures-start-polls-and-independent-completion
               (and (>= $median 0) (and (>= $maximum $median)
                 (and (>= (sf:get $facts "submission_ms" -1) 0)
                      (>= (sf:get $facts "other_agent_completion_ms" -1) 0))))))
          ($_ (nt:require gateway-example-releases-scratch (not (ne:has-temp? "gateway-demo.")))))
     True))

(= (ne:trace $file)
   (map-atom (filter-atom (str:split "\n" (fs:read-text $file)) $line (!= $line ""))
             $line (json:parse $line)))
(= (ne:trace-values $events $kind)
   (map-atom (filter-atom $events $row (== (sf:get $row "event" "") $kind))
             $row (sf:get $row "value" JsonNull)))
(= (ne:addressed-peers $trace)
   (and (== (ne:trace-values $trace "request-started") ("slow" "short"))
        (== (sort-atom (ne:trace-values $trace "request-finished")) ("short" "slow"))))
(= (ne:replay)
   (let* (($result-dir (path:join (ne:home) "replay"))
          ($stdout (ne:run "examples/responsiveness_replay/run_replay.metta"
                       ("--binary" (ne:engine) "--output" $result-dir
                        "--slow-ms" "1600" "--period-ms" "500" "--input-ms" "100" "--fast-ms" "30")))
          ($result (sf:native-object (path:join $result-dir "qualification.json")))
          ((fs:hashed-v1 $digest $_) (fs:sha256-file (ne:engine)))
          ($_ (nt:require replay-records-observed-rss-and-exact-binary
                 (and (== (sf:get $result "binary_sha256" "") $digest)
                      (> (sf:get $result "max_children_rss_kib" 0) 0))))
          ($runs (sf:get $result "runs" JsonNull))
          ($blocking (sf:get $runs "blocking" JsonNull))
          ($cooperative (sf:get $runs "cooperative" JsonNull))
          ($blocking-wire (ne:trace (path:join $result-dir "blocking.jsonl")))
          ($cooperative-wire (ne:trace (path:join $result-dir "cooperative.jsonl")))
          ($_ (nt:require each-replay-sends-and-finishes-the-two-requests
                 (and (ne:addressed-peers $blocking-wire) (ne:addressed-peers $cooperative-wire))))
          ($_ (nt:require blocking-replay-waits-for-the-slow-response
                 (and (>= (sf:get $blocking "input_delay_ms" -1) 1500)
                      (>= (+ 100 (sf:get $blocking "input_delay_ms" -1))
                          (sf:get $blocking "slow_completed_ms" -1)))))
          ($_ (nt:require cooperative-replay-notices-input-and-completes-fast-while-slow-pends
                 (and (< (sf:get $cooperative "input_delay_ms" 500) 500)
                      (< (+ 100 (sf:get $cooperative "short_reply_delay_ms" 10000))
                         (sf:get $cooperative "slow_completed_ms" 0)))))
          ((JsonArray $late) (sf:get $cooperative "timer_lateness_ms" JsonNull))
          ($_ (nt:require cooperative-timers-continue-during-the-slow-call
                 (and (>= (size-atom $late) 3) (== (filter-atom $late $age (>= $age 500)) ()))))
          ($ids (sf:get $cooperative "transport_ids" JsonNull))
          ($_ (nt:require completions-keep-their-owned-transport-ids
                 (and (== (ne:trace-values $cooperative-wire "short-completed") ((sf:get $ids "short" -1)))
                   (and (== (ne:trace-values $cooperative-wire "slow-completed") ((sf:get $ids "slow" -1)))
                        (!= (sf:get $ids "short" -1) (sf:get $ids "slow" -1))))))
          ($_ (nt:require raw-replay-attachments-preserved
                 (and (nt:contains (fs:read-text (path:join $result-dir "cooperative.stdout")) "abcdefghijklmnopqrstuvwxyz")
                      (== (fs:read-text (path:join $result-dir "cooperative.stderr")) ""))))
          ($_ (nt:require reports-both-modes-to-stdout
                 (and (nt:contains $stdout "\"mode\": \"blocking\"")
                      (nt:contains $stdout "\"mode\": \"cooperative\""))))
          ($_ (nt:require replay-releases-its-private-peers (not (ne:has-temp? "responsiveness.")))))
     True))

(= (ne:timings $values)
   (case (sf:get $values "samples" JsonNull)
     (((JsonArray $samples)
       (and (== (size-atom $samples) 3) (and (== (filter-atom $samples $t (<= $t 0)) ())
            (== (sf:get $values "median" -1) (index-atom (list:sort-numbers $samples) 1)))))
      ($bad False))))
(= (ne:attention)
   (let* (($report (path:join (ne:home) "attention.json"))
          ($stdout (ne:run "experiments/attention/run.metta"
                    ("--output" $report "--baseline-root" (ne:root) "--repetitions" "2")))
          ($text (fs:read-text $report))
          ($observed (json:parse $text))
          ($reference (sf:native-object (path:join (ne:root) "tests/fixtures/attention_example_reference.json")))
          ($_ (nt:require seven-scenarios-preserve-the-four-arms-and-scores
                 (== (sf:get $observed "cases" JsonNull) (sf:get $reference "cases" (JsonArray ())))))
          ($samples (sf:get $observed "warm_selector_ms" JsonNull))
          ($_ (nt:require attention-measures-both-source-trees
                 (and (ne:timings (sf:get $samples "new" JsonNull)) (ne:timings (sf:get $samples "baseline" JsonNull)))))
          ($_ (nt:require attention-output-matches-the-requested-artifact (== $stdout $text)))
          ($_ (nt:require attention-release-leaves-no-store (not (ne:has-temp? "attention-study.")))))
     True))

(= (ne:strategy)
   (let* (($text (ne:run "examples/intentions/strategy.metta" ()))
          ($_ (nt:require diagnosis-needs-another-move
                (and (nt:contains $text "(DiagnosesWithinOneMove 0)")
                     (nt:contains $text "Verify -> Failed"))))
          ($_ (nt:require replay-distinguishes-drafts
                (and (nt:contains $text "Verify -> Replay -> WorkingDraft")
                     (nt:contains $text "Verify -> Replay -> NoPassingDraft"))))
          ($_ (nt:require return-can-be-guaranteed-before-resolution
                (and (nt:contains $text "(GuaranteedResolution 0)")
                  (and (nt:contains $text "(ReturnWithinTwoMoves 0)")
                       (nt:contains $text "(ReturnWithinThreeMoves 2)")))))
          ($_ (nt:require both-continuations-survive
                (nt:contains $text "Inspect -> Inspect or Inspect -> Refer"))))
     True))

!(let* (($_ (ne:strategy)) ($_ (ne:gateway)) ($_ (ne:replay)) ($_ (ne:attention)) ($_ (nt:all-ran 21)))
   (println! UNIT_NATIVE_EXAMPLES_OK))
