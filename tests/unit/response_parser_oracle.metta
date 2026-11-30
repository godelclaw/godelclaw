; Independent CPython 3.12 answers from helper.balance_parentheses,
; helper.undelivered_prose and helper.normalize_command_batches. The fixture
; retains the retired suites' handwritten and seeded inputs, their large
; cases, and both settings of the live normalization stage. The reference
; vocabulary includes the three shipped web commands. The 20,000-deep case
; uses the old test's iterative oracle when Python raises RecursionError.
!(import! &self ../native_test_support.metta)

(= (rpo:verify $group $observed $count $stderr-digest)
   (let* (($root (nt:required-env "TEST_REPOSITORY"))
          ($engine (nt:required-env "CETTA_BIN"))
          ($probe (path:join $root "tests/fixtures/response_parser_probe.metta"))
          ($environment (("RESPONSE_ORACLE_GROUP" $group) ("METTACLAW_OBSERVED_STRATEGY" $observed)
                         ("PATH" "/usr/bin:/bin") ("HOME" (nt:required-env "HOME"))
                         ("LANG" "C.UTF-8") ("LC_ALL" "C.UTF-8")))
          ($run (proc:run ($engine "--lang" "petta" "--profile" "extended" "--import-mode" "ancestor-walk"
                           "--quiet" $probe) $root $environment 30000 1048576))
          ($marker (repr (RESPONSE_CASES $group $count))))
     (case $run
       (((proc:exited 0 $out $err) (rpo:result $out $err $marker $stderr-digest))
        ((proc:result (proc:exited 0) proc:normal $out $err $_)
          (rpo:result $out $err $marker $stderr-digest))
        ($other (progn (println! (RESPONSE_REPLAY_FAILED $group $other)) False))))))

(= (rpo:result $out $err $marker $expected)
   (and (nt:contains $out (str:concat $marker "\n"))
        (and (not (nt:contains $out "[helper] recovered")) (== (str:sha256 $err) $expected))))

!(let* (($_ (nt:require balancing-oracle
              (rpo:verify "balance" "0" 5026
                "99fde7f8a0f1cee217040c9dae8d036de430d737843faf10fca0b63af0256b14")))
        ($_ (nt:require unbounded-response-nesting
              (rpo:verify "large" "0" 20
                "afae9c807557447f38431fa08a20288fd03f938d7b9048098bf8de0982ede153")))
        ($_ (nt:require undelivered-prose-oracle
              (rpo:verify "prose" "0" 2527
                "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855")))
        ($_ (nt:require exact-recovery-stderr
              (rpo:verify "diagnostics" "0" 1346
                "d8a380754680d8749f9f5f61f9f435a228667b0a09dc355a63d4034d40961eb5")))
        ($_ (nt:require plain-live-turn-stages
              (rpo:verify "turn" "0" 801
                "cacb61c711d40f2e902344a4f62b2c31d05d8ee1ba9e3dfa3d5900426c3185e1")))
        ($_ (nt:require observed-live-turn-stages
              (rpo:verify "turn" "1" 801
                "f2c84fdaac299b9f455e64181cd9b075c0f9ce6f2e710fade6fa5b7188e7a34d")))
        ($_ (nt:require observed-envelope-normalization
              (rpo:verify "envelopes" "1" 427
                "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855")))
        ($_ (nt:require disabled-envelope-normalization-keeps-the-wire
              (rpo:verify "envelopes" "0" 427
                "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855")))
        ($_ (nt:all-ran 8)))
   (println! UNIT_RESPONSE_PARSER_ORACLE_OK))
