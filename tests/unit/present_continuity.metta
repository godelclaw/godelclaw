; Present-moment continuity (the PresentMoment model): restoring what was
; persisted gives back the working self, so a recycle or a restart is sleep,
; not a fresh boot. Across real processes the budget, the sleep interval, the
; last heartbeat and the carried results come back, marked as a resumption; a
; snapshot that is not JSON boots the fresh defaults; and the results carried
; across stay within the feedback window. In the loop's source: boot restores
; instead of arming blank state, every process step is persisted at once as
; its turn's boundary, a timed rest carries its continuation as quoted data,
; and a due continuation runs before any wait, with no model call; the weak
; process core is two equations and nothing else.
!(import! &self ../native_test_support.metta)
!(import! &self (library list))

(= (pc:lit $text) (json-stringify (JsonString $text)))
(= (pc:run $repo $dir $forms)
   (let* (($program (path:join $dir "case.metta"))
          ($written (fs:write $program (str:join "" (cons-atom
              (str:join "" ("!(import! &self " (path:join $repo "src/engine_modes.metta") ")\n!(import! &self "
                            (path:join $repo "src/working_state.metta") ")\n"
                            "(= (pc:repeat $t $n) (if (== $n 0) $t (let $h (pc:repeat $t (- $n 1)) (str:concat $h $h))))\n"))
              (map-atom $forms $form (str:join "" ("!(println! (OUT " $form "))\n"))))))))
     (case (proc:run ((system:executable) "--lang" "petta" "--import-mode" "ancestor-walk" $program) $repo
                     (list:append (("METTACLAW_WORKING_SET_PATH" (path:join $dir "working.json")) ("METTACLAW_OBSERVED_STRATEGY" "0")
                                   ("METTACLAW_ENGINE" "cetta") ("METTACLAW_ACTIVE_ENGINE" "cetta") ("TMPDIR" $dir))
                                  (filter-atom (nt:environment $dir) $row
                                    (let ($name $_) $row (and (!= $name "METTACLAW_WORKING_SET_PATH") (!= $name "METTACLAW_OBSERVED_STRATEGY")))))
                     60000 1048576)
       (((proc:exited 0 $out $err) (filter-atom (str:split "\n" $out) $line (str:starts-with $line "(OUT ")))
        ($bad (($bad)))))))
(= (pc:case $home $name) (let $dir (path:join $home $name) (let $made (fs:make-directories $dir 448) $dir)))

!(let* (($repo (nt:required-env "TEST_REPOSITORY")) ($home (nt:required-env "HOME"))
        ($dir (pc:case $home "roundtrip"))
        (($saved) (pc:run $repo $dir ("(working:save 37 5 \"verified L14\" 123.5 0 0 0)")))
        (($boot $loops $sleep $heartbeat $results)
          (pc:run $repo $dir ("(working:boot)" "(working:boot-int \"loops\" 50)" "(working:boot-int \"sleepInterval\" 1)"
                              "(working:boot-num \"last_heartbeat\" 0.0)" "(json-stringify (JsonString (working:boot-str \"lastresults\" \"\")))"))))
   (nt:require the-working-self-comes-back-after-a-restart-marked-as-resumed
     (and (and (== $saved "(OUT 1)") (and (== $loops "(OUT 37)") (== $sleep "(OUT 5)")))
          (and (== $heartbeat "(OUT 123.5)")
               (and (nt:contains $results "You were restarted at ") (nt:contains $results "verified L14"))))))

!(let* (($repo (nt:required-env "TEST_REPOSITORY")) ($home (nt:required-env "HOME"))
        ($dir (pc:case $home "corrupt"))
        ($bad (fs:write (path:join $dir "working.json") "{not json"))
        (($boot $loops $results)
          (pc:run $repo $dir ("(working:boot)" "(working:boot-int \"loops\" 50)" "(working:boot-str \"lastresults\" \"\")"))))
   (nt:require a-snapshot-that-is-not-json-boots-the-fresh-defaults
     (and (== $loops "(OUT 50)") (== $results "(OUT \"\")"))))

!(let* (($repo (nt:required-env "TEST_REPOSITORY")) ($home (nt:required-env "HOME"))
        ($dir (pc:case $home "cap"))
        (($saved) (pc:run $repo $dir ("(working:save 1 1 (pc:repeat \"x\" 18) 0.0 0 0 0)")))
        (($boot $length) (pc:run $repo $dir ("(working:boot)" "(str:char-length (working:boot-str \"lastresults\" \"\"))"))))
   (nt:require the-carried-results-stay-within-the-feedback-window
     (and (== $saved "(OUT 1)") (== $length "(OUT 200000)"))))

(= (pc:read $repo $file) (fs:read-text (path:join $repo $file)))
(= (pc:all $text $needles) (== (filter-atom $needles $needle (not (nt:contains $text $needle))) ()))
(= (pc:none $text $needles) (== (filter-atom $needles $needle (nt:contains $text $needle)) ()))
(= (pc:after $text $from $to)
   (let $tail (index-atom (str:split $from $text) 1) (car-atom (str:split $to $tail))))
(= (pc:before? $text $first $second)
   (< (str:byte-length (car-atom (str:split $first $text))) (str:byte-length (car-atom (str:split $second $text)))))

!(let* (($repo (nt:required-env "TEST_REPOSITORY"))
        ($loop (pc:read $repo "src/loop.metta"))
        ($skills (pc:read $repo "src/skills.metta"))
        ($core (pc:read $repo "src/weak_process_core.metta"))
        ($_ (nt:require boot-restores-instead-of-arming-blank-state
              (and (pc:all $loop ("(working:boot)" "(working:boot-int \"loops\" (policy-burst-budget $selected))"
                                  "(working:boot-str \"lastresults\" \"\"" "(rooted weak-process-core-v1 (initialPeriphery))"))
                   (pc:none $loop ("&loops" "&sleepInterval" "&lastresults" "&last-heartbeat")))))
        ($_ (nt:require every-process-step-is-persisted-as-its-turn-boundary
              (and (pc:all $loop ("($next (process-step $state $outcome))\n          ($checkpoint (persistProcessBoundary $next))"
                                  "(awaitProcessCheckpoint $state (prepareProcessCheckpoint $state) False)"
                                  "(working-state:commit-save $plan)"))
                   True)))
        ($rest (pc:after $skills "(= (rest-command $seconds $continuation)" "(= (rest $seconds $why)"))
        ($_ (nt:require a-timed-rest-carries-its-continuation-as-data
              (and (pc:all $skills ("(= (rest-command $seconds $continuation)" "pending-continuation"))
                   (and (pc:all $rest ("(working:rest-schedule $n (quote $continuation))" "(continuation-value $continuation)"))
                        (pc:none $rest ("(working:intent-save"))))))
        ($_ (nt:require a-due-continuation-runs-before-any-wait-without-a-model-call
              (and (pc:all $loop ("(runRestContinuation" "(addition-effect-turn-begin $turn)" "(dispatch:rest-command $actual"
                                  "(policy-command-batch-limit"))
                   (and (pc:none $loop ("(telegram.begin_effect_turn")) (pc:before? $loop "(runRestContinuation" "(waitCandidate"))))))
   (nt:require the-weak-process-core-is-two-equations-and-nothing-else
     (and (== (size-atom (filter-atom (str:split "\n" $core) $line (str:starts-with $line "(= "))) 2)
          (and (pc:all $core ("(success $next)" "(process-step $state failure) $state"))
               (pc:none $core ("py-call" "bind!" "change-state!" "policy"))))))

!(println! UNIT_PRESENT_CONTINUITY_OK)
