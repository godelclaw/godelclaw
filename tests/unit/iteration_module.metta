; Each demo needs its one module and a CeTTa bundle.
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
        ($_ (nt:require the-loop-checks-and-continues-a-checked-task
              (and (nt:contains $turn "Saved Rest Off (Task On) -> Check (Pause Off)")
                   (nt:contains $turn "Poll Quiet Off Focus -> Prepare Continue Focus Advance"))))
        ($_ (nt:require the-answer-resumes-its-own-request
              (and (nt:contains $turn "Length -> AskAgain Shorter")
                   (nt:contains $turn "Calls -> Execute"))))
        ($recovery (demo:run $here ("protocol")))
        ($_ (nt:require a-successful-return-spends-the-actual-reservation
              (and (nt:contains $recovery "(Sent Tool Nil)")
                   (nt:contains $recovery "None) (Result Tool Returned Nil)"))))
        ($_ (nt:require a-restart-distinguishes-a-reservation-from-a-later-call
              (and (nt:contains $recovery "(InterruptedAt (Skip (Slot End)))")
                (and (nt:contains $recovery "(NotIssued (Skip End))")
                     (nt:contains $recovery "(Permit Commit Refuse) None) (Result Tool Uncertain Nil)")))))
        ($split (str:split "boundary rest yes yes" $original))
        ($_ (nt:require one-nop-rule (== (size-atom $split) 2)))
        ($_ (fs:write $file (str:join "boundary rest no yes" $split)))
        ($edited (demo:expected "Finish On On -> Boundary Rest Off On\nPoll Quiet Off Focus -> Prepare Continue Focus Advance\n")))
   (nt:require editing-the-module-changes-the-next-decision (== (demo:run $here ("nop")) $edited)))
!(nt:all-ran 8)
!(println! UNIT_ITERATION_MODULE_OK)
