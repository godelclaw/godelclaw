; Run Iter from its two standalone files, then use the installed host separately.
; Verify a real edit so a baked-in trace cannot satisfy this test.
!(import! &self ../native_test_support.metta)
!(import! &self (library list))

(= (demo:run $dir $args)
   (let* (($argv (list:append ((system:executable) "--lang" "petta" "--no-results" "demo.metta") $args))
          ($run (proc:run $argv $dir (nt:environment $dir) 60000 65536)))
     (nt:exit-ok $run)))
; Check the same source independently. A missing transition must also fail.
(= (demo:law $dir $law $subject)
   (demo:check $dir "TurnDecisions" $law $subject))
(= (demo:check $dir $theory $law $subject)
   (let* (($target (str:concat "Iter.module#" $theory))
          ($argv ((system:executable) "--oslf" $target $law $subject "1"))
          ($run (proc:run $argv $dir (nt:environment $dir) 60000 65536)))
     (json:get (json:parse (nt:exit-ok $run)) "answer")))
(= (demo:expected $end)
   (str:concat
     "(TurnDecisions 17 rules)\nPoll Notice Off Focus -> Prepare Continue Focus Advance\nFold On -> Install\nResponse Calls -> Handle Dispatch\n"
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
        ($_ (nt:require the-loop-counts-a-retained-nop
              (nt:contains $turn "Tally Off On -> Burst On")))
        ($_ (nt:require the-loop-selects-after-nop
              (and (nt:contains $turn "On On -> Boundary Rest On On")
                   (nt:contains $turn "Poll Quiet On Focus -> Prepare Select Auto Advance"))))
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
        ($_ (nt:require a-user-turn-resets-the-clock (== "established" (demo:law $here
          "(everyOf Instruction (or (not (built Poll (is User) top top)) (and (dia top) (box (is (Prepare Direct Focus Reset))))))" "(Poll User Off Focus)"))))
        ($_ (nt:require a-notice-cannot-become-a-user-task (== "established" (demo:law $here
          "(everyOf Instruction (or (not (built Poll (is Notice) top top)) (and (dia top) (box (not (built Prepare (is Direct) top top))))))" "(Poll Notice On Auto)"))))
        ($_ (nt:require every-response-has-a-step (== "established" (demo:law $here
          "(everyOf Instruction (or (not (built Response top)) (dia top)))" "(Response Length)"))))
        ($nop "(everyOf Instruction (or (not (built Finish (is On) top)) (and (dia top) (box (is (Boundary Rest On On))))))")
        ($split (str:split "Boundary Rest On On" $original))
        ($_ (nt:require one-nop-rule (== (size-atom $split) 2)))
        ($_ (nt:require nop-rests-at-either-pace (== (demo:law $here $nop "(Finish On On)") "established")))
        ($overflow (str:join "" (
          "(and (dia top) (box (built Recipe "
          "(is (Add Project (Add PromptFile (Add Channels (Add Descriptions (Add Names (Add Skills EndSections))))))) "
          "(is (Splice Base (AsUser Hint (AsUser ToolErrors (AsUser ToolLimit (AsUser TransformLimit (AsUser MemoryLimit (AsUser SkillLimit EndRows)))))))) "
          "top top)))")))
        ($_ (nt:require overflow-indexes-and-warns
              (== "established" (demo:check $here "Context" $overflow "(Compose On)"))))
        ($_ (nt:require failed-edit-still-visits-next
              (== "established" (demo:check $here "Context"
                "(and (dia top) (box (is (Applied Keep (RunEdit NoEdits)))))" "(AfterEdit Off (Plugin NoEdits))"))))
        ($_ (fs:write $file (str:join "memory(On, rest, Contents," (str:split "memory(On, rest, Names," $original))))
        ($_ (nt:require exposing-the-contents-breaks-the-law
              (== "refuted" (demo:check $here "Context" $overflow "(Compose On)"))))
        ($_ (fs:write $file (str:join "Boundary Rest Off On" $split)))
        ($_ (nt:require changed-nop-refutes-the-law (== (demo:law $here $nop "(Finish On On)") "refuted")))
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
; Each pair names an ordinary tool, then nop. The runner must not
; re-read the tail at each step.
(= (demo:rounds $n)
   (let $tape (foldl-atom (list:repeat $n Pair) ("Input" ("Quiet") ("End")) $tail $_
          ("Input" ("User") ("Reply" ("Length") ("Reply" ("Calls")
            ("Retained" ("Off") ("LimitReached" ("Off")
             ("Input" ("Quiet") ("Reply" ("Calls")
              ("Retained" ("On") ("LimitReached" ("Off") $tail))))))))))
     (repr (turn ("Ready" ("On") ("Auto") $tape)))))
!(let* (($root (nt:join (nt:required-env "TEST_REPOSITORY") "modes/conformance"))
        ((Compiled $_ $_ $program) (gslt:compile-transform (nt:join $root "IterTrace.module") "Replay" LNil))
        ($rules (str:join "\n" ($program (fs:read-text (nt:join $root "drive.tcalc")))))
        ($file (nt:join (nt:required-env "HOME") "turn.tcalc"))
        ($tape (fs:read-text (nt:join $root "turn.input")))
        ($ordinary (demo:trace $file $rules $tape "observe=run"))
        ($nop (demo:trace $file $rules (str:join "On" (str:split "Off" $tape)) "observe=run"))
        ($long (demo:trace $file $rules (demo:rounds 256) "observe=final;budget=1000000"))
        ($_ (nt:require tcalc-finishes-512-turns
              (and (nt:contains $long "(\"Prompt\" (\"Select\")")
                   (nt:contains $long "(finished true) (cycle false)"))))
        ($_ (nt:require tcalc-applies-the-reply-and-batch-continuations
              (and (nt:contains $ordinary "(turn (\"Active\" (\"Focus\") (\"AskAgain\" (\"Shorter\")")
                   (nt:contains $ordinary "(turn (\"Saved\" (\"Focus\") (\"Boundary\" (\"Rest\") (\"Off\") (\"On\"))"))))
        ($_ (nt:require tcalc-continues-after-the-pace-limit
              (and (nt:contains $ordinary "(\"Prompt\" (\"Continue\")")
                   (nt:contains $ordinary "(finished true) (cycle false)")))))
   (nt:require tcalc-selects-after-nop
     (and (nt:contains $nop "(\"Prompt\" (\"Select\")")
          (nt:contains $nop "(finished true) (cycle false)"))))
; Run the shipped loop with a scripted host. An incorrect expectation
; leaves the request suspended with the rest of the script.
!(import! &self ../../src/iteration_rules.metta)
!(import! &self ../../modes/iter/context_rules.metta)
!(let* (($repo (nt:required-env "TEST_REPOSITORY"))
        ($iter (nt:join $repo "modes/iter"))
        ((Compiled $_ $_ $context) (gslt:compile-transform (nt:join $iter "Iter.module") "Context" LNil))
        ((JsonObject $pairs) (json:parse (fs:read-text (nt:join $iter "phrases.json"))))
        ($_ (nt:require prompt-program-is-current (== (context:program) $context)))
        ($_ (nt:require prompt-phrases-are-current
              (== (filter-atom $pairs $pair (let (JsonPair $key $value) $pair (!= (context:phrase $key) $value))) ())))
        ($file (nt:join (nt:required-env "HOME") "live.tcalc"))
        ((Compiled $_ $_ $rules) (gslt:compile-transform (nt:join $repo "src/AgentRuntime.module") "Live" LNil))
        ($driver (fs:read-text (nt:join $repo "src/iter_driver.tcalc")))
        ($_ (nt:require the-loaded-loop-is-the-compiled-source
              (== (iteration:program) (str:concat $rules $driver))))
        ($script (fs:read-text (nt:join $repo "modes/conformance/live.tcalc")))
        ($done (demo:trace $file (iteration:program) $script "observe=final"))
        ($wrong (str:join "\"Select\"" (str:split "\"Continue\"" $script)))
        ($waiting (demo:trace $file (iteration:program) $wrong "observe=final"))
        ($_ (nt:require the-second-check-ends-the-live-loop
              (and (nt:contains $done "(state (script (clauses)) (turn (\"Yield\" (\"StopVerified\"))))")
                   (nt:contains $done "(finished true) (cycle false)")))))
   (nt:require a-failed-check-keeps-focus-despite-nop
     (nt:contains $waiting "(turn (\"Yield\" (\"AskProvider\" (\"Continue\") (\"Focus\")")))
!(nt:all-ran 28)
!(println! UNIT_ITERATION_MODULE_OK)
