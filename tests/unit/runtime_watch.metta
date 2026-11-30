; Drive the operator entrypoints with a disposable git tree and service state.
!(import! &self ../native_test_support.metta)
!(import! &self ../../src/state_file_cetta.metta)
!(import! &self (library list))

(= (rwt:write $path $text)
   (let* (($_ (fs:make-directories (path:dirname $path) 448))
          ($_ (fs:write $path $text)))
     $path))

(= (rwt:git $cwd $args)
   (let* (($argv (list:append ("git" "-c" "core.hooksPath=/dev/null" "-c" "user.name=Fixture"
                               "-c" "user.email=fixture@example.com") $args))
          ($env (nt:environment (nt:required-env "HOME"))))
     (str:trim (nt:exit-ok (proc:run $argv $cwd $env 4000 65536)))))

(= (rwt:root) (path:join (nt:required-env "HOME") "repo"))
(= (rwt:file $name) (path:join (nt:required-env "HOME") $name))
(= (rwt:source $path) (path:join (nt:required-env "TEST_REPOSITORY") $path))
(= (rwt:write-state $name $value)
   (rwt:write (rwt:file $name) (json:stringify-python $value)))

(= (rwt:git-fixture $root)
   (let* (($_ (fs:make-directories $root 448))
          ($_ (rwt:git $root ("init" "-q")))
          ($commands (path:join $root "channels/telegram_control.metta"))
          ($responder "(= (tc:answer $name $args)\n   (case $name ((\"/start\" (lifecycle:start)) (\"/stop\" (lifecycle:stop)))))\n")
          ($_ (rwt:write $commands $responder))
          ($_ (rwt:write (path:join $root "src/loop.metta")
                 "(= (turnCandidate $p) (lifecycle:enabled))\n(= (waitCandidate $p) (lifecycle:enabled))\n"))
          ($_ (rwt:write (path:join $root "src/lifecycle_cetta.metta")
                 "(= (lifecycle-native:enabled) 1)\n(= (lifecycle-native:start) \"started\")\n(= (lifecycle-native:stop) \"stopped\")\n"))
          ($_ (rwt:write (path:join $root "src/mode_state.metta")
                 "(= (lifecycle:enabled) (lifecycle-native:enabled))\n(= (lifecycle:start) (lifecycle-native:start))\n(= (lifecycle:stop) (lifecycle-native:stop))\n"))
          ; Resolve the real health program from the fixture checkout.
          ($_ (rwt:write (path:join $root "scripts/runtime_health_cetta.metta")
                 (str:join "" ("!(import! &self " (repr (rwt:source "scripts/runtime_health_cetta.metta")) ")\n"))))
          ($_ (rwt:git $root ("add" "--" "channels/telegram_control.metta" "src/loop.metta"
                              "src/lifecycle_cetta.metta" "src/mode_state.metta" "scripts/runtime_health_cetta.metta")))
          ($_ (rwt:git $root ("commit" "-qm" "Known good")))
          ($good (rwt:git $root ("rev-parse" "HEAD")))
          ($_ (rwt:write $commands "(= (tc:answer $name $args) (lifecycle:start))\n"))
          ($_ (rwt:git $root ("commit" "-qam" "Missing stop")))
          ($incomplete (rwt:git $root ("rev-parse" "HEAD")))
          ($_ (rwt:write $commands $responder))
          ($_ (rwt:git $root ("commit" "-qam" "Candidate")))
          ($candidate (rwt:git $root ("rev-parse" "HEAD"))))
     ($good $incomplete $candidate)))

(= (rwt:run $entry $args)
   (let* (($root (rwt:root))
          ($home (nt:required-env "HOME"))
          ($engine (path:join (nt:required-env "NATIVE_TEST_CORE") "cetta"))
          ($path (str:concat (rwt:file "bin") ":/usr/bin:/bin"))
          ($env (("PATH" $path) ("HOME" $home) ("LANG" "C.UTF-8") ("CETTA_BIN" $engine)
                 ("WATCH_ROOT" $root) ("WATCH_CALLS" (rwt:file "calls"))
                 ("WATCH_HEADS" (rwt:file "heads")) ("WATCH_PROPERTIES" (rwt:file "properties"))
                 ("METTACLAW_LIFECYCLE_PATH" (rwt:file "lifecycle.json"))
                 ("METTACLAW_LOOP_MODE_PATH" (rwt:file "mode.json"))
                 ("METTACLAW_MEMORY_BACKEND_CONFIG" (rwt:file "backend.json"))))
          ($argv (list:append ($engine "--no-results" "--lang" "petta" "--profile" "extended"
                               "--import-mode" "ancestor-walk" (rwt:source $entry)) $args)))
     (proc:run $argv $root $env 15000 65536)))

(= (rwt:watch)
   (rwt:run "scripts/runtime_watch_cetta.metta"
     ("--root" (rwt:root) "--service" "fixture-agent.service" "--health" (rwt:file "channel.json")
      "--working-set" (rwt:file "working.json") "--cognitive-health" (rwt:file "cognitive.json")
      "--canonical-memory" (rwt:file "canonical.jsonl") "--deployment" (rwt:file "deployment.json")
      "--log" (rwt:file "watch.jsonl") "--failures" "3" "--now" "1000")))

(= (rwt:watch-exited? $result $code)
   (case $result (((proc:exited $code $_ "") True) ($different False))))

(= (rwt:probation $candidate $previous)
   (rwt:write-state "deployment.json"
     (JsonObject ((JsonPair "status" "probation") (JsonPair "candidate" $candidate)
                  (JsonPair "previous" $previous) (JsonPair "baseline_canonical_bytes" 9)
                  (JsonPair "probation_until" 2000) (JsonPair "consecutive_failures" 2)))))

(= (rwt:wait-socket $sock $remaining)
   (if (fs:exists $sock) True
     (if (<= $remaining 0) False
       (progn (host:wait () 20) (rwt:wait-socket $sock (- $remaining 1))))))

(= (rwt:watch-cases $good $incomplete $candidate)
   (let* (($_ (rwt:write (rwt:file "working.json") "{\"saved_at\":1,\"loops\":0}"))
          ($_ (rwt:write (rwt:file "lifecycle.json") "{\"schema\":1,\"state\":\"running\"}"))
          ($_ (rwt:write (rwt:file "mode.json") "{\"mode\":\"godelclaw\"}"))
          ($_ (rwt:write (rwt:file "cognitive.json") "{\"last_completed_at\":1}"))
          ($_ (rwt:write (rwt:file "canonical.jsonl") "preserved"))
          ($_ (rwt:write (rwt:file "channel.json")
                 "{\"last_poll_ok_at\":999,\"loop_status\":\"waiting\",\"waiting_until\":1200}"))
          ($deployment (rwt:probation $candidate $good))
          ($healthy (rwt:watch))
          ($_ (nt:require legitimate-rest-exits-successfully (rwt:watch-exited? $healthy 0)))
          ($rest (sf:native-object $deployment))
          ($seen (sf:get $rest "last_observation" JsonNull))
          ($_ (nt:require legitimate-rest-has-no-problems (== (sf:get $seen "problems" JsonNull) (JsonArray ()))))
          ($_ (nt:require legitimate-rest-resets-failures (== (sf:get $rest "consecutive_failures" -1) 0)))
          ($_ (nt:require legitimate-rest-only-checks-service
                 (== (fs:read-text (rwt:file "calls")) "--user is-active --quiet fixture-agent.service\n")))
          ; The same legitimate wait does not mask a stale Telegram poll.
          ($_ (rwt:write (rwt:file "channel.json")
                 "{\"last_poll_ok_at\":1,\"loop_status\":\"waiting\",\"waiting_until\":1200}"))
          ($_ (rwt:write (rwt:file "calls") ""))
          ($_ (rwt:probation $candidate $incomplete))
          ($refused (rwt:watch))
          ($_ (nt:require refused-rollback-exit (rwt:watch-exited? $refused 1)))
          ($denial (sf:native-object $deployment))
          ($_ (nt:require refuses-target-without-lifecycle
                 (== (sf:get $denial "last_action" "") "rollback-refused-lifecycle-regression")))
          ($_ (nt:require refusal-keeps-probation (== (sf:get $denial "status" "") "probation")))
          ($_ (nt:require refusal-does-not-switch-or-restart
                 (and (== (rwt:git (rwt:root) ("rev-parse" "HEAD")) $candidate)
                      (== (fs:read-text (rwt:file "calls")) "--user is-active --quiet fixture-agent.service\n"))))
          ($_ (rwt:write (rwt:file "calls") ""))
          ($_ (rwt:probation $candidate $good))
          ($rolled (rwt:watch))
          ($_ (nt:require third-failure-keeps-problem-exit (rwt:watch-exited? $rolled 1)))
          ($settled (sf:native-object $deployment))
          ($_ (nt:require third-failure-records-rollback (== (sf:get $settled "status" "") "rolled_back")))
          ($_ (nt:require rollback-keeps-trigger-and-resets-count
                 (and (== (sf:get $settled "rollback_problems" JsonNull) (JsonArray ("telegram-poll-stale")))
                      (== (sf:get $settled "consecutive_failures" -1) 0))))
          ($_ (nt:require rollback-switches-between-stop-and-start
                 (and (== (rwt:git (rwt:root) ("rev-parse" "HEAD")) $good)
                      (== (fs:read-text (rwt:file "heads")) (str:join "" ($candidate "\n" $good "\n"))))))
          ($_ (nt:require rollback-calls-stop-and-start-once
                 (== (fs:read-text (rwt:file "calls"))
                     "--user is-active --quiet fixture-agent.service\n--user stop fixture-agent.service\n--user start fixture-agent.service\n")))
          ($_ (nt:require rollback-preserves-canonical-memory
                 (== (fs:read-text (rwt:file "canonical.jsonl")) "preserved")))
          ($_ (nt:require rollback-is-in-watch-log
                 (nt:contains (fs:read-text (rwt:file "watch.jsonl")) "\"action\": \"rolled-back-to-known-good\""))))
     True))

(= (rwt:memory-cases)
   (let* (($state (rwt:file "observations.json"))
          ($sample (JsonObject ((JsonPair "at" (- (system:wall-time) 185))
                    (JsonPair "invocation" "first") (JsonPair "total_bytes" 31457280))))
          ($_ (rwt:write-state "observations.json"
                 (JsonObject ((JsonPair "services" (JsonObject
                   ((JsonPair "fixture-agent.service" (JsonObject ((JsonPair "history" (JsonArray ($sample)))))))))))))
          ($_ (rwt:write (rwt:file "calls") ""))
          ($_ (rwt:write (rwt:file "properties")
                 "InvocationID=first\nMainPID=42\nActiveState=active\nLoadState=loaded\nMemoryCurrent=104857600\nMemorySwapCurrent=209715200\n"))
          ($args ("memory" "--units" "fixture-agent.service" "--state" $state))
          ($out (nt:exit-ok (rwt:run "scripts/runtime_watch_cetta.metta" $args)))
          ($show "--user show fixture-agent.service --property=InvocationID --property=MainPID --property=LoadState --property=ActiveState --property=MemoryCurrent --property=MemorySwapCurrent\n")
          ($_ (nt:require memory-only-reads-unit-properties-once (== (fs:read-text (rwt:file "calls")) $show)))
          ($_ (nt:require memory-warning-recorded
                 (== (sf:get (sf:native-object $state) "alarms" JsonNull) (JsonArray ("fixture-agent.service")))))
          ($_ (nt:require memory-warning-printed (nt:contains $out "WARNING memory-growth fixture-agent.service")))
          ($_ (rwt:write (rwt:file "calls") ""))
          ($_ (rwt:write (rwt:file "properties") "MainPID=42\nActiveState=active\nLoadState=not-found\n"))
          ($warning (nt:exit-ok (rwt:run "scripts/runtime_watch_cetta.metta" $args)))
          ($saved (sf:native-object $state))
          ($_ (nt:require missing-load-still-observation-only (== (fs:read-text (rwt:file "calls")) $show)))
          ($_ (nt:require missing-counters-preserve-unit-warning
                 (and (nt:contains $warning "WARNING restart-unavailable: fixture-agent.service load=not-found")
                      (== (sf:get $saved "restart_unavailable" JsonNull) (JsonArray ("fixture-agent.service"))))))
          ($_ (nt:require absent-counters-are-not-growth (== (sf:get $saved "alarms" JsonNull) (JsonArray ())))))
     True))

(= (rwt:help-cases)
   (let* (($before (fs:read-text (rwt:file "calls")))
          ($watch (nt:exit-ok (rwt:run "scripts/runtime_watch_cetta.metta" ("--help"))))
          ($memory (nt:exit-ok (rwt:run "scripts/runtime_watch_cetta.metta" ("memory" "-h"))))
          ($_ (nt:require watcher-help-describes-probation-inputs
                 (and (nt:contains $watch "--canonical-memory FILE") (nt:contains $watch "--failures N"))))
          ($_ (nt:require memory-help-describes-observation-options
                 (and (nt:contains $memory "--growth-mib-per-minute RATE")
                      (nt:contains $memory "A zero rate disables growth warnings."))))
          ($_ (nt:require help-does-not-invoke-systemctl
                 (== (fs:read-text (rwt:file "calls")) $before))))
     True))

!(let* (($stub (rwt:write (rwt:file "bin/systemctl")
                  (fs:read-text (rwt:source "tests/fixtures/runtime_watch_systemctl.sh"))))
        ($_ (fs:set-mode $stub 448))
        (($good $incomplete $candidate) (rwt:git-fixture (rwt:root)))
        ($service (path:join (nt:required-env "NATIVE_TEST_CORE") "cetta-space-service"))
        ($socket (rwt:file "m.sock"))
        ($server (proc:spawn ($service "--socket" $socket "--data" (rwt:file "memory"))
                             ((env (nt:environment (nt:required-env "HOME"))) (lifetime owner) (max-bytes 65536))))
        ($_ (nt:require memory-service-ready (rwt:wait-socket $socket 150)))
        ($_ (rwt:write-state "backend.json"
               (JsonObject ((JsonPair "mode" "native") (JsonPair "name" "fixture")
                            (JsonPair "socket" $socket)))))
        ($_ (rwt:watch-cases $good $incomplete $candidate))
        ($_ (proc:cancel $server))
        ($_ (proc:await $server))
        ($_ (proc:close $server))
        ($_ (rwt:memory-cases))
        ($_ (rwt:help-cases))
        ($_ (nt:all-ran 25)))
   (println! UNIT_RUNTIME_WATCH_OK))
