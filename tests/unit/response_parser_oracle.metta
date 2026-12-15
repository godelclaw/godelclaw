; Independent CPython 3.12 answers from helper.balance_parentheses,
; helper.undelivered_prose and helper.normalize_command_batches. The fixture
; retains the retired suites' handwritten and seeded inputs, their large
; cases, and both settings of the live normalization stage. The reference
; vocabulary includes the three shipped web commands. The 20,000-deep case
; uses the old test's iterative oracle when Python raises RecursionError.
; Where the outer runs of parentheses hold the reader's whitespace between
; parentheses, the answer is the historical answer for the same text without
; that whitespace, which carries nothing between parentheses.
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
                "2737fb9e8a4558a5d60bf904ba118bd507bfbdbff8681c9c72a65e99b83ee13b")))
        ($_ (nt:require unbounded-response-nesting
              (rpo:verify "large" "0" 20
                "afae9c807557447f38431fa08a20288fd03f938d7b9048098bf8de0982ede153")))
        ($_ (nt:require undelivered-prose-oracle
              (rpo:verify "prose" "0" 2527
                "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855")))
        ($_ (nt:require exact-recovery-stderr
              (rpo:verify "diagnostics" "0" 1346
                "106eee43b2583820fa12ee320be9cdd29748c42e62e93fc307aee692fac158d3")))
        ($_ (nt:require plain-live-turn-stages
              (rpo:verify "turn" "0" 801
                "f10a2a9ffa8d6adb011a1aa57da2ef4f30a5dc95005d09946ef28e78b6c420c6")))
        ($_ (nt:require observed-live-turn-stages
              (rpo:verify "turn" "1" 801
                "a3035eb605b829fa612e66e3a1555a164eb070a946bc3b3101bd2977418abba2")))
        ($_ (nt:require observed-envelope-normalization
              (rpo:verify "envelopes" "1" 427
                "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855")))
        ($_ (nt:require disabled-envelope-normalization-keeps-the-wire
              (rpo:verify "envelopes" "0" 427
                "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855")))
        ($_ (nt:all-ran 8)))
   (println! UNIT_RESPONSE_PARSER_ORACLE_OK))
