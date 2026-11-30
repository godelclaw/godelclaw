; Exercise the independent model checker without generating a proof in the unit.
!(import! &self ../native_test_support.metta)
!(import! &self ../../src/state_file_cetta.metta)
!(import! &self (library list))

(= (crcu:copy $source $sandbox $file)
   (let* (($destination (path:join $sandbox $file))
          ($_ (fs:make-directories (path:dirname $destination) 448)))
     (fs:write $destination (fs:read-text (path:join $source $file)))))
(= (crcu:line $row)
   (str:join " " ("RECOVERY_CASE" (sf:get $row "request" "") (sf:get $row "call" "")
     (if (sf:get $row "same_owner" False) "true" "false")
     (if (sf:get $row "same_answer" False) "true" "false") (sf:get $row "expected" ""))))
(= (crcu:run $sandbox $model $lean $flags)
   (let* (($entry (path:join $sandbox "scripts/check_completion_recovery_model.metta"))
          ($argv (list:append
                    ((system:executable) "--no-results" "--lang" "petta" "--profile" "extended"
                     "--import-mode" "ancestor-walk" $entry "--model" $model "--lean" $lean "--toolchain" "fixture")
                    $flags))
          ($env (nt:environment $sandbox)))
     (proc:run $argv $sandbox $env 10000 65536)))
(= (crcu:refuses? $run $text)
   (case $run (((proc:exited 1 "" $err) (nt:contains $err $text)) ($bad False))))

!(let* (($source (nt:required-env "TEST_REPOSITORY"))
        ($sandbox (nt:required-env "HOME"))
        ($paths ("scripts/check_completion_recovery_model.metta" "src/cli_values_cetta.metta"
                 "src/state_file_cetta.metta" "tests/fixtures/completion_recovery_cases.json"))
        ($_ (map-atom $paths $file (crcu:copy $source $sandbox $file)))
        ($fixture (path:join $sandbox "tests/fixtures/completion_recovery_cases.json"))
        ($original (fs:read-text $fixture))
        ((JsonArray $rows) (json:parse $original))
        ($lines (map-atom $rows $row (crcu:line $row)))
        ($out (str:concat (str:join "\n" $lines) "\n"))
        ($model (path:join $sandbox "model.txt"))
        ($lean (path:join $sandbox "lean-fixture"))
        ($_ (fs:write $lean "#!/bin/sh\n[ \"$1\" = +fixture ] && [ \"$#\" = 2 ] || exit 2\ncat -- \"$2\"\n"))
        ($_ (fs:set-mode $lean 448))
        ($_ (fs:write $model $out))
        ($_ (nt:require every-compiled-recovery-case-matches
               (nt:contains (nt:exit-ok (crcu:run $sandbox $model $lean ())) "RECOVERY_MODEL_OK")))
        ($_ (fs:write $fixture "[]\n"))
        ($_ (nt:require mismatched-recovery-fixture-is-refused
               (crcu:refuses? (crcu:run $sandbox $model $lean ()) "fixture differs")))
        ($_ (nt:exit-ok (crcu:run $sandbox $model $lean ("--update"))))
        ($_ (nt:require explicit-update-regenerates-exact-fixture (== (fs:read-text $fixture) $original)))
        ($_ (fs:write $model (str:join "\n" (cons-atom (car-atom $lines) (list:take 35 $lines)))))
        ($_ (nt:require duplicate-case-is-not-coverage
               (crcu:refuses? (crcu:run $sandbox $model $lean ()) "exactly once")))
        ($_ (fs:write $model (str:join "\n" (cons-atom (car-atom $lines) $lines))))
        ($_ (nt:require extra-case-is-not-coverage
               (crcu:refuses? (crcu:run $sandbox $model $lean ()) "exactly once")))
        ($_ (fs:write $model (str:join "\n" (cdr-atom $lines))))
        ($_ (nt:require missing-case-is-not-coverage
               (crcu:refuses? (crcu:run $sandbox $model $lean ()) "exactly once")))
        ($_ (fs:write $lean "#!/bin/sh\nexit 7\n"))
        ($_ (nt:require checker-preserves-model-failure
               (case (crcu:run $sandbox $model $lean ()) (((proc:exited 7 "" $_) True) ($bad False)))))
        ($_ (nt:all-ran 7)))
   (println! UNIT_COMPLETION_RECOVERY_CHECKER_OK))
