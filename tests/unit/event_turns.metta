!(import! &self ../native_test_support.metta)
!(import! &self (library list))
(= (et:run $threads)
   (let* (($root (nt:required-env "TEST_REPOSITORY"))
          ($home (nt:join (nt:required-env "HOME") $threads))
          ($_ (fs:make-directories $home 448))
          ($env (list:append (("METTACLAW_JOBS_DIR" (nt:join $home "jobs"))
                              ("METTACLAW_TELEGRAM_SERVICE_SOCKET" "") ("METTACLAW_MAIL_SOCKET" "")
                              ("METTACLAW_ENGINE" "cetta") ("METTACLAW_ACTIVE_ENGINE" "cetta")
                              ("METTACLAW_INSTANCE" "event-turns") ("METTACLAW_TELEGRAM_CLIENT" "metta")
                              ("METTACLAW_IDLE_HEARTBEAT_SECONDS" "0.05"))
                             (nt:environment $home)))
          ($ran (proc:run ((system:executable) "--lang" "petta" "--profile" "extended"
                           "--import-mode" "ancestor-walk" "--no-results" "--num-threads" $threads
                           "tests/fixtures/wake_jobs.metta") $root $env 30000 65536)))
     (case $ran
       (((proc:exited 0 "PARKED\nTWO_JOBS_OK\n" $_) True)
        ($bad (let $_ (println! (WAKE_RESULT $bad)) False))))))
!(nt:require a-single-worker-can-serve-the-event-it-needs (et:run "1"))
!(nt:require parallel-ready-jobs-retain-their-identities (et:run "4"))
(= (et:claims $threads)
   (let* (($root (nt:required-env "TEST_REPOSITORY"))
          ($env (nt:environment (nt:required-env "HOME")))
          ($ran (proc:run ((system:executable) "--lang" "petta" "--profile" "extended"
                           "--import-mode" "ancestor-walk" "--no-results" "--num-threads" $threads
                           "tests/fixtures/iteration_claims.metta") $root $env 30000 65536)))
     (case $ran
       (((proc:exited 0 "CLAIMS_ONCE\nSTALE_IGNORED\n" $_) True)
        ($bad (let $_ (println! (CLAIMS_RESULT $bad)) False))))))
!(nt:require a-late-callback-leaves-the-current-stream-intact (et:claims "1"))
!(nt:require one-claim-one-delivery-one-publication-across-workers (et:claims "4"))
!(nt:all-ran 4)
!(println! UNIT_EVENT_TURNS_OK)
