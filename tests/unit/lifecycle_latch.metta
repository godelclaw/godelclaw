!(import! &self ../native_test_support.metta)
!(import! &self ../../src/mode_state.metta)

(= (llt:allowed? $wanted)
   (and (== (lifecycle:enabled) $wanted)
        (== (lifecycle:view) (if (== $wanted 1) "running (operator latch)" "stopped (operator latch)"))))
(= (llt:write $path $text)
   (let $written (fs:write $path $text) (llt:allowed? 0)))

; Only the latch grants cognition. Watcher receipts stay advisory even if
; the watch process is missing, or the recorded observation has expired.
(= (llt:check)
   (let* (($latch (nt:required-env "METTACLAW_LIFECYCLE_PATH"))
        ($watch (nt:required-env "METTACLAW_DEPLOYMENT_STATE_PATH"))
        ($_ (nt:require no-latch-means-stopped (llt:allowed? 0)))
        ($bad (map-atom ("not-json" "{\"schema\":1,\"state\":\"surprise\"}" "{\"schema\":2,\"state\":\"running\"}")
                $text (llt:write $latch $text)))
        ($_ (nt:require malformed-or-unknown-latch-cannot-admit (== $bad (True True True))))
        ($start (lifecycle:start))
        ($_ (nt:require grant-does-not-require-watcher
              (and (nt:contains $start "cognition enabled") (llt:allowed? 1))))
        ($_ (fs:write $watch "{\"candidate\":\"other\",\"last_observation\":{\"observed_at\":1,\"head\":\"old\",\"active\":false,\"problems\":[\"unreachable\"]}}"))
        ($_ (nt:require stale-observation-cannot-revoke-the-latch (llt:allowed? 1)))
        ($stop (lifecycle:stop))
        ($_ (nt:require stop-revokes-cognition
              (and (nt:contains $stop "cognition revoked") (llt:allowed? 0))))
        ($_ (fs:write $watch (json:stringify (JsonObject
               ((JsonPair "candidate" "right")
                (JsonPair "last_observation" (JsonObject
                  ((JsonPair "observed_at" (system:wall-time)) (JsonPair "head" "right")
                   (JsonPair "active" True) (JsonPair "problems" (JsonArray ()))))))))))
        ($_ (nt:require healthy-observation-cannot-grant-cognition (llt:allowed? 0)))
        ($_ (nt:require latch-changes-never-run-systemctl
              (not (fs:exists (nt:required-env "LIFECYCLE_TEST_CALL_TRACE")))))
        ($_ (nt:all-ran 7)))
     (println! LIFECYCLE_LATCH_CHECKED)))

(= (llt:run)
   (let* (($home (nt:required-env "HOME"))
          ($bin (path:join $home "bin")) ($tool (path:join $bin "systemctl"))
          ($_ (fs:make-directories $bin 448))
          ($_ (fs:write $tool "#!/bin/sh\nprintf invoked > \"$LIFECYCLE_TEST_CALL_TRACE\"\nexit 77\n"))
          ($_ (nt:exit-ok (proc:run ("chmod" "700" $tool) $home (nt:environment $home) 5000 1024)))
          ($repo (nt:required-env "TEST_REPOSITORY"))
          ($unit (fs:read-text (path:join $repo "systemd/pettaclaw-godel.service")))
          ($_ (nt:require service-declares-the-shared-latch-and-observation-paths
                (and (nt:contains $unit "Environment=METTACLAW_LIFECYCLE_PATH=")
                     (nt:contains $unit "Environment=METTACLAW_DEPLOYMENT_STATE_PATH="))))
          ($program (path:join $repo "tests/unit/lifecycle_latch.metta"))
          ($output (nt:exit-ok (proc:run ((system:executable) "--no-results" "--lang" "petta" "--profile" "extended"
                                "--import-mode" "ancestor-walk" $program)
                     $repo (("PATH" $bin) ("HOME" $home) ("LANG" "C.UTF-8")
                            ("LIFECYCLE_TEST_GUEST" "1")
                            ("LIFECYCLE_TEST_CALL_TRACE" (path:join $home "calls"))
                            ("METTACLAW_LIFECYCLE_PATH" (path:join $home "latch.json"))
                            ("METTACLAW_DEPLOYMENT_STATE_PATH" (path:join $home "watch.json"))) 15000 65536)))
          ($_ (nt:require guest-exercised-the-latch
                (nt:contains $output "LIFECYCLE_LATCH_CHECKED")))
          ($_ (system:write stdout $output)))
     (println! UNIT_LIFECYCLE_LATCH_OK)))

!(if (== (system:getenv-or-default "LIFECYCLE_TEST_GUEST" "0") "1") (llt:check) (llt:run))
