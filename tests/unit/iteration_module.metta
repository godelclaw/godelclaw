; Run Iter from its two standalone files, then use the installed host separately.
; Verify a real edit so a baked-in trace cannot satisfy this test.
!(import! &self ../native_test_support.metta)
!(import! &self (library list))

(= (demo:run $dir $args)
   (let* (($argv (list:append ((system:executable) "--lang" "petta" "--no-results" "demo.metta") $args))
          ($run (proc:run $argv $dir (nt:environment $dir) 60000 65536)))
     (nt:exit-ok $run)))
(= (demo:expected $end)
   (str:concat
     "(TurnDecisions 15 rules)\nPoll Notice Off Focus -> Prepare Continue Focus Advance\nFold On -> Install\nResponse Calls -> Handle Dispatch\n"
     $end))
!(let* (($source (nt:join (nt:required-env "TEST_REPOSITORY") "modes/iter"))
        ($here (nt:join (nt:required-env "HOME") (str:concat "iter-example-" (repr (system:pid)))))
        ($_ (fs:make-directories $here 448))
        ($file (nt:join $here "Iter.module"))
        ($original (fs:read-text (nt:join $source "Iter.module")))
        ($_ (fs:write $file $original))
        ($_ (fs:write (nt:join $here "demo.metta") (fs:read-text (nt:join $source "demo.metta"))))
        ($pause (demo:expected "Finish Off On -> Boundary Rest Off On\nPoll Quiet Off Focus -> Prepare Continue Focus Advance\n"))
        ($new (demo:expected "Finish On On -> Boundary Rest On On\nPoll Quiet On Focus -> Prepare Select Auto Advance\n"))
        ($_ (nt:require the-pace-limit-keeps-the-current-task (== (demo:run $here ()) $pause)))
        ($_ (nt:require nop-wins-even-at-the-limit (== (demo:run $here ("nop")) $new)))
        ($turn (demo:run $here ("loop")))
        ($_ (nt:require the-loop-excludes-a-failed-nop
              (nt:contains $turn "Tally Off On Fault -> Burst Off")))
        ($_ (nt:require the-loop-continues-a-paced-task
              (and (nt:contains $turn "Off On -> Boundary Rest Off On")
                   (nt:contains $turn "Poll Quiet Off Focus -> Prepare Continue Focus Advance"))))
        ($_ (nt:require the-answer-resumes-its-own-request
              (and (nt:contains $turn "Length -> AskAgain Shorter")
                   (nt:contains $turn "Calls -> Execute"))))
        ($_ (nt:require fourth-reply-reaches-dispatch
              (== (size-atom (str:split "Empty -> AskAgain Retry" $turn)) 3)))
        ($example (nt:join (nt:required-env "TEST_REPOSITORY") "examples/iter_host.metta"))
        ($recovery (nt:exit-ok (proc:run ((system:executable) "--lang" "petta" "--no-results" $example)
                                 $here (nt:environment $here) 60000 65536)))
        ($_ (nt:require host-attaches-the-independent-check
              (nt:contains $recovery "(CheckedTask (\"Check\" (\"Pause\" (\"Off\"))))")))
        ($_ (nt:require a-successful-return-spends-the-actual-reservation
              (and (nt:contains $recovery "(\"Sent\" (\"Tool\") (\"Nil\"))")
                   (nt:contains $recovery "(Returned (\"Result\" (\"Tool\") (\"Returned\") (\"Nil\")))"))))
        ($_ (nt:require a-restart-distinguishes-a-reservation-from-a-later-call
              (and (nt:contains $recovery "(InterruptedAt (\"Skip\" (\"Slot\" (\"End\")))")
                (and (nt:contains $recovery "(NotIssued (\"Skip\" (\"End\")))")
                     (nt:contains $recovery "(Transition (\"Commit\") (\"None\") (\"Result\" (\"Tool\") (\"Uncertain\") (\"Nil\")))")))))
        ($split (str:split "Boundary Rest On On" $original))
        ($_ (nt:require one-nop-rule (== (size-atom $split) 2)))
        ($_ (fs:write $file (str:join "Boundary Rest Off On" $split)))
        ($edited (demo:expected "Finish On On -> Boundary Rest Off On\nPoll Quiet Off Focus -> Prepare Continue Focus Advance\n")))
   (nt:require editing-the-module-changes-the-next-decision (== (demo:run $here ("nop")) $edited)))

; Compile once. The only program the runner receives is native Transform text.
!(import! &self (library tcalc_gslt_transform))
(= (demo:trace $file $rules $observations $profile)
   (let* (($_ (fs:write $file (str:join "\n" ($rules $observations))))
          ($here (path:dirname $file))
          ($run (proc:run ((system:executable) "--lang" "tcalc" "--profile" $profile $file)
                   $here (nt:environment $here) 60000 65536)))
     (nt:exit-ok $run)))
; Each task needs two turns. A failed nop leaves it in focus, then a
; successful one ends it. The runner must not re-read the tail at each step.
(= (demo:rounds $n)
   (let $tape (foldl-atom (list:repeat $n Pair) ("Input" ("Quiet") ("End")) $tail $_
          ("Input" ("User") ("Reply" ("Length") ("Reply" ("Calls")
            ("Result" ("On") ("Fault") ("LimitReached" ("Off")
             ("Input" ("Quiet") ("Reply" ("Calls")
              ("Result" ("On") ("Returned") ("LimitReached" ("Off") $tail))))))))))
     (repr ("Ready" ("On") ("Auto") $tape))))
!(let* (($root (nt:join (nt:required-env "TEST_REPOSITORY") "modes/conformance"))
        ((Compiled $_ $_ $rules) (gslt:compile-transform (nt:join $root "IterTrace.module") "Replay" LNil))
        ($file (nt:join (nt:required-env "HOME") "turn.tcalc"))
        ($tape (fs:read-text (nt:join $root "turn.input")))
        ($fault (demo:trace $file $rules $tape "observe=run"))
        ($success (demo:trace $file $rules (str:join "Returned" (str:split "Fault" $tape)) "observe=run"))
        ($long (demo:trace $file $rules (demo:rounds 256) "observe=final;budget=1000000"))
        ($_ (nt:require tcalc-finishes-512-turns
              (and (nt:contains $long "(\"Prompt\" (\"Select\")")
                   (nt:contains $long "(finished true) (cycle false)"))))
        ($_ (nt:require tcalc-applies-the-reply-and-batch-continuations
              (and (nt:contains $fault "(\"AskAgain\" (\"Shorter\")")
                   (nt:contains $fault "(\"Saved\" (\"Focus\") (\"Boundary\" (\"Rest\") (\"Off\") (\"On\"))"))))
        ($_ (nt:require tcalc-continues-after-a-failed-nop
              (and (nt:contains $fault "(\"Prompt\" (\"Continue\")")
                   (nt:contains $fault "(finished true) (cycle false)")))))
   (nt:require tcalc-selects-after-a-returned-nop
     (and (nt:contains $success "(\"Prompt\" (\"Select\")")
          (nt:contains $success "(finished true) (cycle false)"))))
!(nt:all-ran 15)
!(println! UNIT_ITERATION_MODULE_OK)
