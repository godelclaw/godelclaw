; The goal stack (goal-stack spec v0.2) as the agent's native writer
; keeps it: kernel passes flag stuck and weak goals but never delete them, a
; never-verified goal cannot be claimed solved, a drop needs a reason and
; composts the goal, a compost failure keeps it, STI is normalized to the
; budget and decays while LTI consolidates, the mood is a gamma-weighted
; average of the affect traces sent, a human wake applies once per batch,
; and malformed records or values are refused without rewriting anything.
; Each case writes its own stack and runs the writer in a fresh process.
!(import! &self ../native_test_support.metta)

(= (gs:goal) "(goal probmetta Work sti:0.8 lti:0.3 vibes:(SenseMaking) blocked-by:\"add-atom space error\" last-verified:never note:\"3-channel STI groundwork\")")
(= (gs:free) "(goal attune Relationship sti:0.9 lti:0.5 vibes:(CuddleBubbling) blocked-by:none last-verified:2026-07-18T15:00 note:\"track Zar\")")
(= (gs:weak) "(goal probmetta Work sti:0.01 lti:0.01 vibes:(SenseMaking) blocked-by:\"add-atom space error\" last-verified:never note:\"3-channel STI groundwork\")")
(= (gs:and3 $a $b $c) (and $a (and $b $c)))
(= (gs:and4 $a $b $c $d) (and $a (gs:and3 $b $c $d)))
(= (gs:and5 $a $b $c $d $e) (and $a (gs:and4 $b $c $d $e)))
(= (gs:lit $text) (json-stringify (JsonString $text)))
(= (gs:replace $text $old $new) (str:join $new (str:split $old $text)))
(= (gs:zip $xs $ys)
   (if (== $xs ()) () (cons-atom ((car-atom $xs) (car-atom $ys)) (gs:zip (cdr-atom $xs) (cdr-atom $ys)))))
(= (gs:count $text $needle) (- (size-atom (str:split $needle $text)) 1))

; A case directory holding the stack: a comment line, then the lines.
(= (gs:stack $home $name $lines)
   (let* (($dir (path:join $home $name)) ($_ (fs:make-directories $dir 448))
          ($path (path:join $dir "goals.metta"))
          ($_ (fs:write $path (str:join "" ((str:join "\n" (cons-atom ";; test stack" $lines)) "\n")))))
     $path))
(= (gs:file $path $name) (path:join (path:dirname $path) $name))
(= (gs:view $path) (fs:read-text $path))

; The calls, as guest expressions.
(= (gs:pass $path) (str:join "" ("(gk:kernel-status " (gs:lit $path) " \"\" GkNoWake)")))
(= (gs:pass-log $path) (str:join "" ("(gk:kernel-status " (gs:lit $path) " " (gs:lit (gs:file $path "updates.jsonl")) " GkNoWake)")))
(= (gs:write $text $path) (str:join "" ("(gk:goal-write " (gs:lit $text) " " (gs:lit $path) ")")))
(= (gs:drop $name $reason $path) (str:join "" ("(gk:goal-drop " (gs:lit $name) " " (gs:lit $reason) " " (gs:lit $path) ")")))
(= (gs:wake $token $path) (str:join "" ("(gk:human-wake " (gs:lit $token) " " (gs:lit $path) " \"\")")))
(= (gs:affect $path) (str:join "" ("(gv:affect " (gs:lit $path) ")")))
; The stack's digest: one line, where the text would span several.
(= (gs:digest $path) (str:join "" ("(str:sha256 (fs:read-text " (gs:lit $path) "))")))

; Run the calls in one fresh writer process; the printed results, in order.
(= (gs:run $repo $path $calls)
   (let* (($program (gs:file $path "case.metta"))
          ($_ (fs:write $program (str:join "" (cons-atom
                (str:join "" ("!(import! &self " (path:join $repo "src/goal_bookkeeping_cetta.metta") ")\n"))
                (map-atom $calls $call (str:join "" ("!(println! (OUT " $call "))\n"))))))))
     (case (proc:run ((system:executable) "--lang" "petta" "--import-mode" "ancestor-walk" $program) $repo
                     (nt:environment (path:dirname $path)) 60000 1048576)
       (((proc:exited 0 $out $err) (filter-atom (str:split "\n" $out) $line (str:starts-with $line "(OUT ")))
        ($bad (($bad)))))))

; As the loop and skills call it: through src/goal_bookkeeping.metta, with the
; goals and channel log named by the environment, and goals given as atoms.
(= (gs:run-wired $repo $path $calls)
   (let* (($program (gs:file $path "case.metta"))
          ($_ (fs:write $program (str:join "" (cons-atom
                (str:join "" ("!(import! &self " (path:join $repo "src/goal_bookkeeping.metta") ")\n"))
                (map-atom $calls $call (str:join "" ("!(println! (OUT " $call "))\n"))))))))
     (case (proc:run ((system:executable) "--lang" "petta" "--import-mode" "ancestor-walk" $program) $repo
                     (cons-atom ("METTACLAW_GOALS_PATH" $path) (cons-atom ("METTACLAW_TELEGRAM_LOG_PATH" (gs:file $path "updates.jsonl"))
                       (nt:environment (path:dirname $path)))) 60000 1048576)
       (((proc:exited 0 $out $err) (filter-atom (str:split "\n" $out) $line (str:starts-with $line "(OUT ")))
        ($bad (($bad)))))))

; An outbound message carrying an affect trace, as the channel log has it.
(= (gs:outbound $text)
   (str:concat (json-stringify (JsonObject ((JsonPair "kind" (JsonString "outbound")) (JsonPair "text" (JsonString $text))))) "\n"))
; Whether the work view shows TEXT, as a call.
(= (gs:shows $path $text)
   (str:join "" ("(case (str:find (gv:work " (gs:lit $path) ") " (gs:lit $text) ") (((TextNotFound $m) False) ($i True)))")))
(= (gs:goal-line $text $name)
   (car-atom (filter-atom (str:split "\n" $text) $line (str:starts-with $line (str:concat "(goal " (str:concat $name " "))))))
(= (gs:sti $line) (str:string->number (car-atom (str:split " " (car-atom (cdr-atom (str:split "sti:" $line)))))))
(= (gs:sti-sum $text)
   (foldl-atom (filter-atom (str:split "\n" $text) $line (str:starts-with $line "(goal ")) 0 $sum $line (+ $sum (gs:sti $line))))

!(let* (($repo (nt:required-env "TEST_REPOSITORY")) ($home (nt:required-env "HOME"))
        ($stuck (gs:stack $home "stuck" ((gs:goal))))
        (($s1 $s2 $s3) (gs:run $repo $stuck ((gs:pass $stuck) (gs:pass $stuck) (gs:pass $stuck))))
        ($flagged (gs:view $stuck))
        ($unblocked (gs:replace (gs:goal-line $flagged "probmetta") "\"add-atom space error\"" "none"))
        (($_ $s4) (gs:run $repo $stuck ((gs:write $unblocked $stuck) (gs:pass $stuck)))))
   (nt:require a-blocked-goal-is-flagged-stuck-on-the-third-wake-and-cleared-once-unblocked
     (gs:and5 (not (nt:contains $s1 "stuck")) (not (nt:contains $s2 "stuck"))
          (nt:contains $s3 "probmetta:stuck") (nt:contains $flagged "(goal-flag probmetta stuck)")
          (not (nt:contains $s4 "stuck")))))

!(let* (($repo (nt:required-env "TEST_REPOSITORY")) ($home (nt:required-env "HOME"))
        ($path (gs:stack $home "solved" ((gs:goal) (gs:free))))
        (($never $verified) (gs:run $repo $path ((gs:drop "probmetta" "solved" $path) (gs:drop "attune" "solved" $path)))))
   (nt:require a-never-verified-goal-cannot-be-claimed-solved
     (gs:and3 (nt:contains $never "(OUT \"rejected: last-verified is 'never'")
          (nt:contains (gs:view $path) "(goal probmetta ")
          (nt:contains $verified "goal attune composted (solved)"))))

!(let* (($repo (nt:required-env "TEST_REPOSITORY")) ($home (nt:required-env "HOME"))
        ($path (gs:stack $home "budget" ("(goal-budget 1.0)" (gs:goal) (gs:free))))
        (($pass) (gs:run $repo $path ((gs:pass $path)))))
   (nt:require sti-is-normalized-to-the-goal-budget
     (and (nt:contains $pass "goal-kernel: 2 goals") (<= (gs:sti-sum (gs:view $path)) 1.000000001))))

!(let* (($repo (nt:required-env "TEST_REPOSITORY")) ($home (nt:required-env "HOME"))
        ($path (gs:stack $home "cull" ((gs:weak))))
        (($pass) (gs:run $repo $path ((gs:pass $path))))
        ($kept (gs:view $path))
        (($drop) (gs:run $repo $path ((gs:drop "probmetta" "death-review" $path)))))
   (nt:require a-weak-goal-is-flagged-for-review-never-deleted-and-composts-on-review
     (gs:and4 (nt:contains $pass "cull-review") (nt:contains $kept "(goal probmetta ")
          (nt:contains $drop "goal probmetta composted (death-review)")
          (nt:contains (fs:read-text (gs:file $path "goals_compost.log")) "probmetta"))))

!(let* (($repo (nt:required-env "TEST_REPOSITORY")) ($home (nt:required-env "HOME"))
        ($path (gs:stack $home "retire" ((gs:free))))
        (($empty $reason) (gs:run $repo $path ((gs:drop "attune" "" $path)
                                               (gs:drop "attune" "superseded by native mailboxes" $path))))
        (($shown) (gs:run $repo $path ((gs:shows $path "attune (superseded by native mailboxes)"))))
        ($_ (nt:require a-finished-goal-is-shown-by-name-with-its-whole-reason (nt:contains $shown "true"))))
   (nt:require a-goal-retires-with-any-reason-but-not-without-one
     (gs:and4 (nt:contains $empty "(OUT \"rejected: give a reason")
          (nt:contains $reason "composted (superseded by native mailboxes)")
          (not (nt:contains (gs:view $path) "(goal attune "))
          (nt:contains (fs:read-text (gs:file $path "goals_compost.log")) " superseded by native mailboxes "))))

!(let* (($repo (nt:required-env "TEST_REPOSITORY")) ($home (nt:required-env "HOME"))
        ($path (gs:stack $home "recover" ((gs:weak))))
        ($_ (gs:run $repo $path ((gs:pass $path))))
        ($flagged (gs:view $path))
        (($write $_) (gs:run $repo $path ((gs:write (gs:goal) $path) (gs:pass $path)))))
   (nt:require the-cull-flag-clears-once-the-goal-recovers
     (gs:and3 (nt:contains $flagged "(goal-flag probmetta cull-review)") (nt:contains $write "goal probmetta updated")
          (not (nt:contains (gs:view $path) "cull-review")))))

; The compost log cannot be appended to: a directory stands in its place.
!(let* (($repo (nt:required-env "TEST_REPOSITORY")) ($home (nt:required-env "HOME"))
        ($path (gs:stack $home "compost-failure" ((gs:free))))
        ($_ (fs:make-directories (gs:file $path "goals_compost.log") 448))
        (($drop) (gs:run $repo $path ((gs:drop "attune" "solved" $path)))))
   (nt:require a-compost-failure-keeps-the-goal
     (and (nt:contains $drop "goal-drop failed: compost log was not written")
          (nt:contains (gs:view $path) "(goal attune "))))

!(let* (($repo (nt:required-env "TEST_REPOSITORY")) ($home (nt:required-env "HOME"))
        ($path (gs:stack $home "mood" ((gs:free))))
        ($first (gs:outbound "hi\n⋄⟨Cn:.5 C:.5 Ct:.5 I:.5 J:.5 A:.5 S:.5 Co:.5⟩"))
        ($_ (fs:write (gs:file $path "updates.jsonl") $first))
        ($_ (gs:run $repo $path ((gs:pass-log $path))))
        ($_ (fs:write (gs:file $path "updates.jsonl")
                      (str:concat $first (gs:outbound "yo\n⋄⟨Cn:.8 C:.8 Ct:.8 I:.8 J:.8 A:.8 S:.8 Co:.8⟩"))))
        (($_ $affect) (gs:run $repo $path ((gs:pass-log $path) (gs:affect $path)))))
   (nt:require the-mood-is-a-gamma-average-of-the-traces-sent
     (and (nt:contains (gs:view $path) "(mood Cn:0.593 ")
          (nt:contains $affect "Cn:0.593 "))))

!(let* (($repo (nt:required-env "TEST_REPOSITORY")) ($home (nt:required-env "HOME"))
        ($path (gs:stack $home "decay" ((gs:free))))
        (($pass) (gs:run $repo $path ((gs:pass $path)))))
   (nt:require sti-decays-and-lti-consolidates-toward-it
     (and (nt:contains $pass "goal-kernel: 1 goals, sti 0.855/3")
          (nt:contains (gs:view $path) "(goal attune Relationship sti:0.855 lti:0.5178 "))))

!(let* (($repo (nt:required-env "TEST_REPOSITORY")) ($home (nt:required-env "HOME"))
        ($path (gs:stack $home "wake" ((gs:free))))
        (($first $after $repeat $unchanged $different $changed)
          (gs:run $repo $path ((gs:wake "batch-17" $path) (gs:digest $path) (gs:wake "batch-17" $path) (gs:digest $path)
                               (gs:wake "batch-18" $path) (gs:digest $path)))))
   (nt:require a-human-wake-decays-and-consolidates-once-per-batch
     (gs:and5 (nt:contains $first "(GoalWake 1 1 ") (nt:contains $repeat "(GoalWake 0 0 ")
          (== $after $unchanged) (nt:contains $different "(GoalWake 1 1 ") (not (== $changed $after)))))

!(let* (($repo (nt:required-env "TEST_REPOSITORY")) ($home (nt:required-env "HOME"))
        ($path (gs:stack $home "wake-malformed" ((gs:free) "(goal broken)")))
        (($first $repeat) (gs:run $repo $path ((gs:wake "malformed-batch" $path) (gs:wake "malformed-batch" $path)))))
   (nt:require a-goal-kernel-failure-cannot-block-fresh-input
     (and (nt:contains $first "(GoalWake 1 0 \"goal-kernel error") (nt:contains $repeat "(GoalWake 0 "))))

!(let* (($repo (nt:required-env "TEST_REPOSITORY")) ($home (nt:required-env "HOME"))
        ($path (gs:stack $home "unknown-lines" (";; precious comment" (gs:free))))
        (($_ $broken $added $updated)
          (gs:run $repo $path ((gs:pass $path) (gs:write "(goal broken)" $path) (gs:write (gs:goal) $path) (gs:write (gs:goal) $path)))))
   (nt:require unknown-lines-survive-and-writes-are-validated
     (gs:and4 (nt:contains (gs:view $path) ";; precious comment") (nt:contains $broken "(OUT \"rejected: expected (goal ")
          (nt:contains $added "goal probmetta added") (nt:contains $updated "goal probmetta updated"))))

!(let* (($repo (nt:required-env "TEST_REPOSITORY")) ($home (nt:required-env "HOME"))
        ($path (gs:stack $home "legacy" ("(goal legacy Work sti:0.2 lti:0.4 vibes:(care) blocked-by:none)"
                                         "(goal attune Old sti:0.8 lti:0.1 vibes:(old) blocked-by:none)" (gs:free))))
        (($pass) (gs:run $repo $path ((gs:pass $path))))
        ($view (gs:view $path)))
   (nt:require legacy-records-migrate-and-the-canonical-duplicate-wins
     (gs:and5 (nt:contains $pass "goal-kernel: 2 goals") (== (gs:count $view "(goal attune ") 1)
          (nt:contains $view "(goal attune Relationship ") (nt:contains $view "(goal legacy Work ")
          (nt:contains $view "last-verified:never note:\"\""))))

!(let* (($repo (nt:required-env "TEST_REPOSITORY")) ($home (nt:required-env "HOME"))
        ($path (gs:stack $home "malformed" ((gs:free) "(goal broken)")))
        ($before (gs:view $path))
        (($pass $write) (gs:run $repo $path ((gs:pass $path) (gs:write (gs:goal) $path)))))
   (nt:require a-malformed-record-fails-without-rewriting-the-stack
     (gs:and3 (nt:contains $pass "malformed goal record") (nt:contains $write "malformed goal record")
          (== (gs:view $path) $before))))

!(let* (($repo (nt:required-env "TEST_REPOSITORY")) ($home (nt:required-env "HOME"))
        ($path (gs:stack $home "invalid-number" ()))
        (($write) (gs:run $repo $path ((gs:write (gs:replace (gs:free) "sti:0.9" "sti:1.2.3") $path)))))
   (nt:require an-invalid-number-is-rejected
     (and (nt:contains $write "(OUT \"rejected: expected (goal ") (not (fs:exists (gs:file $path "goals_kernel.json"))))))

!(let* (($repo (nt:required-env "TEST_REPOSITORY")) ($home (nt:required-env "HOME"))
        ($path (gs:stack $home "unquoted" ()))
        (($write) (gs:run $repo $path ((gs:write "(goal sti3 Work sti:0.7 lti:0.2 vibes:(SenseMaking) blocked-by:add-atom-space-error last-verified:never note:3-channel STI for Godel)" $path))))
        ($view (gs:view $path)))
   (nt:require a-command-channel-goal-needs-no-quotes
     (gs:and3 (nt:contains $write "goal sti3 added") (nt:contains $view "note:\"3-channel STI for Godel\"")
          (nt:contains $view "blocked-by:add-atom-space-error"))))

!(let* (($repo (nt:required-env "TEST_REPOSITORY")) ($home (nt:required-env "HOME"))
        ($path (gs:stack $home "nine-dimensions" ((gs:free))))
        ($old (gs:outbound "a\n⋄⟨Cn:.5 C:.5 Ct:.5 I:.5 J:.5 A:.5 S:.5 Co:.5⟩"))
        ($_ (fs:write (gs:file $path "updates.jsonl") $old))
        ($_ (gs:run $repo $path ((gs:pass-log $path))))
        ($eight (gs:view $path))
        ($_ (fs:write (gs:file $path "updates.jsonl")
                      (str:concat $old (gs:outbound "b\n⋄⟨Cn:.8 C:.8 Ct:.8 I:.8 J:.8 A:.8 S:.8 Co:.8 Sp:.8⟩"))))
        ($_ (gs:run $repo $path ((gs:pass-log $path))))
        ($nine (gs:view $path)))
   (nt:require nine-dimension-traces-and-eight-dimension-history-coexist
     (gs:and3 (nt:contains $eight " Sp:0") (nt:contains $nine "(mood Cn:0.593 ") (nt:contains $nine " Sp:0.248"))))

!(let* (($repo (nt:required-env "TEST_REPOSITORY")) ($home (nt:required-env "HOME"))
        ($path (gs:stack $home "wired" ((gs:free))))
        ($_ (fs:write (gs:file $path "updates.jsonl") (gs:outbound "hi\n⋄⟨Cn:.5 C:.5 Ct:.5 I:.5 J:.5 A:.5 S:.5 Co:.5 Sp:.5⟩")))
        (($boot $fresh $message $write $drop)
          (gs:run-wired $repo $path ("(gk:kernel-pass)" "(goal-bookkeeping:fresh (gk:human-wake \"batch-1\"))"
                                     "(goal-bookkeeping:message (gk:human-wake \"batch-2\"))"
                                     "(gk:goal-write (goal novel Work sti:0.5 lti:0.5 vibes:(日本 care) blocked-by:none last-verified:never note:généré 🙂))"
                                     "(gk:goal-drop attune superseded)")))
        ($view (gs:view $path)))
   (nt:require the-loop-and-skill-entry-points-reach-the-writer
     (gs:and5 (nt:contains $boot "goal-kernel: 1 goals, sti 0.855/3") (== $fresh "(OUT 1)")
              (gs:and3 (nt:contains $message "goal-kernel: 1 goals") (nt:contains $write "goal novel added")
                       (nt:contains $drop "goal attune composted (superseded)"))
              (nt:contains $view "(goal novel Work sti:") (gs:and3 (nt:contains $view "vibes:(日本 care)")
                (nt:contains $view "note:\"généré 🙂\"") (nt:contains $view "(mood Cn:0.5 ")))))

; Kernel state only Python's JSON accepted (a bare NaN, a lone surrogate) is
; refused as a whole, never half read: no affect at all, or a refusal that
; leaves the source unavailable.
!(let* (($repo (nt:required-env "TEST_REPOSITORY")) ($home (nt:required-env "HOME"))
        ($nan (gs:stack $home "kernel-nan" ((gs:free))))
        ($_ (fs:write (gs:file $nan "goals_kernel.json") "{\"mood\":{\"Cn\":0.5,\"C\":NaN,\"Ct\":-0.25}}"))
        ($surrogate (gs:stack $home "kernel-surrogate" ((gs:free))))
        ($_ (fs:write (gs:file $surrogate "goals_kernel.json") "{\"mood\":{\"unused\":\"\\ud800\"}}"))
        (($a) (gs:run $repo $nan ((gs:affect $nan))))
        (($b) (gs:run $repo $surrogate ((str:join "" ("(catch " (gs:affect $surrogate) ")"))))))
   (nt:require kernel-state-only-python-read-is-refused-whole
     (and (== $a "(OUT \"\")") (nt:contains $b "(OUT (Error "))))

!(let* (($repo (nt:required-env "TEST_REPOSITORY")) ($home (nt:required-env "HOME"))
        ($path (gs:stack $home "invalid-mood" ((gs:free))))
        ($_ (fs:write (gs:file $path "goals_kernel.json") "{\"mood\":{\"Cn\":0.5,\"C\":\"bad\",\"J\":0.4}}"))
        ($answers (gs:run $repo $path ((str:join "" ("(catch " (gs:affect $path) ")"))))))
   (nt:require invalid-mood-refuses-the-whole-view
     (== $answers ("(OUT (Error gv:float invalid-number))"))))

; Faults, injected as a directory where the writer needs a file.
!(let* (($repo (nt:required-env "TEST_REPOSITORY")) ($home (nt:required-env "HOME"))
        ($path (gs:stack $home "first-write" ((gs:free))))
        ($before (gs:view $path))
        ($_ (fs:make-directories (gs:file $path "goals.metta.tmp") 448))
        (($pass $write) (gs:run $repo $path ((gs:pass $path) (gs:write (gs:goal) $path)))))
   (nt:require a-failed-first-write-changes-nothing
     (gs:and4 (nt:contains $pass "goal-kernel error: ") (nt:contains $write "(Error ")
              (== (gs:view $path) $before) (not (fs:exists (gs:file $path "goals_kernel.json"))))))

; The goals are committed, the kernel state is not: the same batch again in
; the same process neither decays the goals again nor writes anything.
!(let* (($repo (nt:required-env "TEST_REPOSITORY")) ($home (nt:required-env "HOME"))
        ($path (gs:stack $home "partial-write" ((gs:free))))
        ($before (gs:view $path))
        ($_ (fs:make-directories (gs:file $path "goals_kernel.json.tmp") 448))
        (($first $after $repeat $unchanged)
          (gs:run $repo $path ((gs:wake "durable-failure" $path) (gs:digest $path) (gs:wake "durable-failure" $path) (gs:digest $path)))))
   (nt:require a-partly-committed-wake-is-not-retried
     (gs:and5 (nt:contains $first "(GoalWake 1 0 \"goal-kernel error: ") (nt:contains $repeat "(GoalWake 0 0 ")
              (== $after $unchanged) (not (== (gs:view $path) $before))
              (not (fs:exists (gs:file $path "goals_kernel.json"))))))

; The compost record is written, then the stack cannot be: the goal stays,
; with its record composted, and nothing retries.
!(let* (($repo (nt:required-env "TEST_REPOSITORY")) ($home (nt:required-env "HOME"))
        ($path (gs:stack $home "uncertain-drop" ((gs:free))))
        ($before (gs:view $path))
        ($_ (fs:make-directories (gs:file $path "goals.metta.tmp") 448))
        (($drop) (gs:run $repo $path ((gs:drop "attune" "retire" $path)))))
   (nt:require an-uncertain-drop-keeps-the-goal-and-its-compost-record
     (gs:and3 (nt:contains $drop "(Error ") (== (gs:view $path) $before)
              (nt:contains (fs:read-text (gs:file $path "goals_compost.log")) " retire (goal attune Relationship "))))

!(let* (($repo (nt:required-env "TEST_REPOSITORY")) ($home (nt:required-env "HOME"))
        ($path (gs:stack $home "wrong-shape" ((gs:free))))
        ($before (gs:view $path))
        ($_ (fs:write (gs:file $path "updates.jsonl") "[]\n"))
        (($pass) (gs:run $repo $path ((gs:pass-log $path)))))
   (nt:require a-log-line-of-the-wrong-shape-is-an-error-that-changes-nothing
     (gs:and3 (nt:contains $pass "goal-kernel error: 'list' object has no attribute 'get'")
              (== (gs:view $path) $before) (not (fs:exists (gs:file $path "goals_kernel.json"))))))

; The focus (MeTTapedia, CognitiveArchitecture/GoalAttention.lean). Without it the
; kernel cannot see the work: the goal worked on decays like any other and stays
; below one that is ignored. Choosing a focus raises it once; a pass raises it
; again only after work, inside the budget.
(= (gs:focus $name $path) (str:join "" ("(gk:goal-focus " (gs:lit $name) " " (gs:lit $path) ")")))
(= (gs:note $text $path) (str:join "" ("(gk:note-work " (gs:lit $text) " " (gs:lit $path) ")")))
(= (gs:ran $command) (str:join "" ("(COMMAND_RETURN: (" $command " \"\"))")))
(= (gs:held $command) (str:join "" ("(COMMAND_NOT_RUN: (" $command " \"you had been stopped (/stop)\"))")))
(= (gs:records $items) (str:join "" ("(" (str:join " " $items) ")")))
(= (gs:work $path) (gs:note (gs:records ((gs:ran "(shell \"ls\")") (gs:ran "(rest)"))) $path))
(= (gs:is-work $text) (str:join "" ("(gk:work-text? " (gs:lit $text) ")")))
(= (gs:worked) "(goal worked Work sti:0.3 lti:0.0 vibes:() blocked-by:none last-verified:never note:the-task)")
(= (gs:idle) "(goal idle Work sti:0.6 lti:0.5 vibes:() blocked-by:none last-verified:never note:another)")
(= (gs:full $name) (str:join "" ("(goal " $name " Work sti:1.0 lti:0.5 vibes:() blocked-by:none last-verified:never note:full)")))
(= (gs:sti-of $path $name) (gs:sti (gs:goal-line (gs:view $path) $name)))

!(let* (($repo (nt:required-env "TEST_REPOSITORY")) ($home (nt:required-env "HOME"))
        ($path (gs:stack $home "work-text" ((gs:idle))))
        (($a $b $c $d $e $f $g $h $i $j)
          (gs:run $repo $path ((gs:is-work (gs:records ((gs:ran "(pin \"x\")") (gs:ran "(rest)"))))
                               (gs:is-work (gs:records ((gs:ran "(rest)"))))
                               (gs:is-work (gs:records ((gs:ran "(nop)") (gs:ran "(rest 60)"))))
                               (gs:is-work (gs:records ((gs:ran "(rest 60 (quote (shell \"ls\")))"))))
                               (gs:is-work (gs:records ((gs:held "(shell \"ls\")"))))
                               (gs:is-work (gs:records ((gs:ran "(rest 60 \"(COMMAND_RETURN: ((shell y\")"))))
                               (gs:is-work "((COMMAND_BATCH_WITHHELD: \"withheld\"))")
                               (gs:is-work (gs:records ((gs:ran "(restart-later)"))))
                               (gs:is-work "((COMMAND_RETURN: ((shell \"x\") (Error command_failed \"exit 1\"))))")
                               (gs:is-work (gs:records ((gs:ran "(goal-intent \"care 1\")") (gs:ran "(goal-focus \"x\")") (gs:ran "(goals)"))))))))
   (nt:require only-commands-that-ran-beyond-rest-nop-and-choosing-or-showing-goals-are-work
     (gs:and4 (and (nt:contains $a "true") (and (nt:contains $h "true") (nt:contains $i "true")))
              (and (nt:contains $b "false") (nt:contains $c "false"))
              (and (nt:contains $d "false") (nt:contains $e "false"))
              (and (nt:contains $f "false") (and (nt:contains $g "false") (nt:contains $j "false"))))))
(= (gs:state $path) (fs:read-text (gs:file $path "goals_kernel.json")))

!(let* (($repo (nt:required-env "TEST_REPOSITORY")) ($home (nt:required-env "HOME"))
        ($path (gs:stack $home "no-focus" ((gs:worked) (gs:idle))))
        (($w1 $p1 $w2 $p2) (gs:run $repo $path ((gs:work $path) (gs:pass $path) (gs:work $path) (gs:pass $path)))))
   (nt:require without-a-focus-the-worked-goal-decays-and-stays-below-an-idle-one
     (gs:and3 (< (gs:sti-of $path "worked") 0.28) (< (gs:sti-of $path "idle") 0.55)
              (< (gs:sti-of $path "worked") (gs:sti-of $path "idle")))))

!(let* (($repo (nt:required-env "TEST_REPOSITORY")) ($home (nt:required-env "HOME"))
        ($path (gs:stack $home "focus-work" ((gs:worked) (gs:idle))))
        (($set $w1 $p1 $w2 $p2 $view)
          (gs:run $repo $path ((gs:focus "worked" $path) (gs:work $path) (gs:pass $path) (gs:work $path) (gs:pass $path)
                               (gs:shows $path "Focus: worked")))))
   (nt:require work-on-the-focused-goal-raises-it-and-it-overtakes-an-idle-one
     (gs:and5 (nt:contains $set "goal-focus: worked")
              (> (gs:sti-of $path "worked") 0.8) (< (gs:sti-of $path "idle") 0.55)
              (nt:contains $view "true") (nt:contains (gs:state $path) "\"focus\": \"worked\""))))

!(let* (($repo (nt:required-env "TEST_REPOSITORY")) ($home (nt:required-env "HOME"))
        ($path (gs:stack $home "focus-rest" ((gs:worked) (gs:idle))))
        (($set $r1 $p1 $r2 $p2)
          (gs:run $repo $path ((gs:focus "worked" $path) (gs:note (gs:records ((gs:ran "(rest)"))) $path) (gs:pass $path)
                               (gs:note (gs:records ((gs:ran "(nop)") (gs:held "(shell \"ls\")"))) $path) (gs:pass $path)))))
   (nt:require turns-that-only-rest-do-not-raise-the-focus
     (gs:and3 (< (gs:sti-of $path "worked") 0.5) (> (gs:sti-of $path "worked") 0.4)
              (not (nt:contains (gs:state $path) "focus_worked")))))

!(let* (($repo (nt:required-env "TEST_REPOSITORY")) ($home (nt:required-env "HOME"))
        ($path (gs:stack $home "focus-idle" ((gs:worked) (gs:idle))))
        (($set $p1 $p2) (gs:run $repo $path ((gs:focus "worked" $path) (gs:pass $path) (gs:pass $path)))))
   (nt:require a-focus-without-work-is-raised-only-when-chosen
     (gs:and3 (< (gs:sti-of $path "worked") 0.5) (> (gs:sti-of $path "worked") 0.4)
              (not (nt:contains (gs:view $path) "cull-review")))))

!(let* (($repo (nt:required-env "TEST_REPOSITORY")) ($home (nt:required-env "HOME"))
        ($path (gs:stack $home "focus-budget" ("(goal-budget 1)" (gs:full "a") (gs:full "b"))))
        (($set) (gs:run $repo $path ((gs:focus "a" $path))))
        ($chosen (gs:sti-sum (gs:view $path)))
        (($w $p) (gs:run $repo $path ((gs:work $path) (gs:pass $path)))))
   (nt:require the-focus-stimulus-stays-inside-the-budget
     (gs:and4 (<= $chosen 1.0001) (<= (gs:sti-sum (gs:view $path)) 1.0001)
              (> (gs:sti-of $path "a") (gs:sti-of $path "b")) (nt:contains $set "goal-focus: a"))))

!(let* (($repo (nt:required-env "TEST_REPOSITORY")) ($home (nt:required-env "HOME"))
        ($plain (gs:stack $home "weak-plain" ((gs:weak))))
        ($kept (gs:stack $home "weak-focus" ((gs:weak))))
        (($p) (gs:run $repo $plain ((gs:pass $plain))))
        (($set $k) (gs:run $repo $kept ((gs:focus "probmetta" $kept) (gs:pass $kept)))))
   (nt:require the-focus-is-never-flagged-for-culling
     (gs:and3 (nt:contains (gs:view $plain) "(goal-flag probmetta cull-review)")
              (not (nt:contains (gs:view $kept) "cull-review"))
              (> (gs:sti-of $kept "probmetta") 0.15))))

!(let* (($repo (nt:required-env "TEST_REPOSITORY")) ($home (nt:required-env "HOME"))
        ($path (gs:stack $home "focus-lapse" ((gs:worked) (gs:idle))))
        (($unknown $set $drop $again $w $pass $clear)
          (gs:run $repo $path ((gs:focus "nope" $path) (gs:focus "worked" $path) (gs:drop "worked" "retire" $path)
                               (gs:write (gs:worked) $path) (gs:work $path) (gs:pass $path) (gs:focus "" $path)))))
   (nt:require a-focus-names-a-goal-and-dropping-the-goal-clears-it
     (gs:and5 (nt:contains $unknown "goal-focus rejected: no goal named nope")
              (nt:contains $set "goal-focus: worked") (nt:contains $drop "; focus cleared")
              (< (gs:sti-of $path "worked") 0.3)
              (and (nt:contains $clear "goal-focus cleared") (not (nt:contains (gs:state $path) "focus"))))))

; The attention the work sends a goal through the memory graph
; (src/goal_attention_cetta.metta) arrives as a stimulus: it lifts that goal
; after decay, leaves the others exactly as decay made them, and stays inside
; the budget. A worked focus takes its own raise instead; a focus not yet worked
; is fed like any goal.
(= (gs:fed-pass $path $stimulus)
   (str:join "" ("(gk:kernel-status " (gs:lit $path) " \"\" GkNoWake " $stimulus ")")))
(= (gs:even $name) (str:join "" ("(goal " $name " Work sti:0.3 lti:0.0 vibes:() blocked-by:none last-verified:never note:even)")))
(= (gs:near $a $b) (< (abs-math (- $a $b)) 0.0001))

!(let* (($repo (nt:required-env "TEST_REPOSITORY")) ($home (nt:required-env "HOME"))
        ($path (gs:stack $home "fed" ((gs:even "fed") (gs:even "plain"))))
        (($p) (gs:run $repo $path ((gs:fed-pass $path "((\"fed\" 0.05) (\"gone\" 0.5))")))))
   (nt:require the-attention-the-work-sends-lifts-that-goal-alone
     (gs:and3 (gs:near (gs:sti-of $path "fed") 0.335) (gs:near (gs:sti-of $path "plain") 0.285)
              (nt:contains $p "goal-kernel: 2 goals"))))

!(let* (($repo (nt:required-env "TEST_REPOSITORY")) ($home (nt:required-env "HOME"))
        ($path (gs:stack $home "fed-focus" ((gs:even "fed") (gs:even "plain"))))
        (($set $w $p) (gs:run $repo $path ((gs:focus "fed" $path) (gs:work $path) (gs:fed-pass $path "((\"fed\" 0.05))")))))
   (nt:require a-worked-focus-takes-its-own-raise-not-the-spread
     (gs:and3 (nt:contains $set "goal-focus: fed") (gs:near (gs:sti-of $path "fed") 0.675)
              (gs:near (gs:sti-of $path "plain") 0.285))))

!(let* (($repo (nt:required-env "TEST_REPOSITORY")) ($home (nt:required-env "HOME"))
        ($path (gs:stack $home "fed-chosen" ((gs:even "fed") (gs:even "plain"))))
        (($set $p) (gs:run $repo $path ((gs:focus "fed" $path) (gs:fed-pass $path "((\"fed\" 0.05))")))))
   (nt:require a-focus-not-yet-worked-is-fed-like-any-goal
     (gs:and3 (nt:contains $set "goal-focus: fed") (gs:near (gs:sti-of $path "fed") 0.525)
              (gs:near (gs:sti-of $path "plain") 0.285))))

!(let* (($repo (nt:required-env "TEST_REPOSITORY")) ($home (nt:required-env "HOME"))
        ($path (gs:stack $home "fed-budget" ("(goal-budget 1)" (gs:full "a") (gs:full "b"))))
        (($p) (gs:run $repo $path ((gs:fed-pass $path "((\"b\" 0.5))")))))
   (nt:require the-spread-stimulus-stays-inside-the-budget
     (gs:and3 (<= (gs:sti-sum (gs:view $path)) 1.0001) (> (gs:sti-of $path "b") (gs:sti-of $path "a"))
              (gs:near (+ (gs:sti-of $path "a") (gs:sti-of $path "b")) 1.0))))

; Root goals and the intent (MeTTapedia, CognitiveArchitecture/IntentionalGoalTanks.lean):
; the intent is normalized; only turns that do other work credit it; a pass
; moves each root's tank to 0.98 of its level plus 0.02 of its average share;
; the tanks are kept beside the results, which the view shows; the output-format
; line asks for the intent only once there are roots.
(= (gs:root $name) (str:join "" ("(goal " $name " Root sti:0.5 lti:0.9 vibes:() blocked-by:none last-verified:never note:root)")))
(= (gs:intent $text $path) (str:join "" ("(gk:goal-intent " (gs:lit $text) " " (gs:lit $path) ")")))
(= (gs:did $path) (gs:note (gs:records ((gs:ran "(shell \"ls\")"))) $path))
(= (gs:only-intent $path) (gs:note (gs:records ((gs:ran "(goal-intent \"care 1\")") (gs:ran "(rest)"))) $path))
(= (gs:roots? $path) (str:join "" ("(gk:has-roots? " (gs:lit $path) ")")))
; Whether the kept tanks read TEXT, in the stack's order.
(= (gs:tanks $path $text)
   (str:join "" ("(== " (gs:lit $text) " (let (JsonObject $tanks) (sv:field (gk:state " (gs:lit $path) ") \"tanks\" (JsonObject ())) (str:join \", \" (map-atom $tanks $tank (let (JsonPair $root $level) $tank (str:join \" \" ($root (gv:r-number $level))))))))")))
(= (gs:shares $text) (str:concat "Roots (share of recent work reported helpful): " $text))
(= (gs:said? $out $lower $upper) (or (nt:contains $out (str:join "" ("(OUT " $lower ")"))) (nt:contains $out (str:join "" ("(OUT " $upper ")")))))

!(let* (($repo (nt:required-env "TEST_REPOSITORY")) ($home (nt:required-env "HOME"))
        ($path (gs:stack $home "intent-work" ((gs:root "care") (gs:root "envoy") (gs:worked))))
        (($set $w $p $tanks $view) (gs:run $repo $path ((gs:intent "care 3, envoy 1" $path) (gs:did $path) (gs:pass $path)
                              (gs:tanks $path "care 0.015, envoy 0.005")
                              (gs:shows $path (gs:shares "care, envoy: no results yet; intent: care 0.75, envoy 0.25"))))))
   (nt:require work-under-a-stated-intent-fills-the-roots-tanks
     (gs:and4 (nt:contains $set "goal-intent: care 0.75, envoy 0.25") (nt:contains $tanks "true") (nt:contains $view "true")
              (not (nt:contains (gs:state $path) "intent_credit")))))

!(let* (($repo (nt:required-env "TEST_REPOSITORY")) ($home (nt:required-env "HOME"))
        ($path (gs:stack $home "intent-only" ((gs:root "care") (gs:root "envoy"))))
        (($set $n $p $view) (gs:run $repo $path ((gs:intent "care 1" $path) (gs:only-intent $path) (gs:pass $path)
                              (gs:shows $path "; intent: care 1")))))
   (nt:require a-batch-that-only-states-an-intent-credits-nothing
     (gs:and3 (nt:contains $set "goal-intent: care 1") (nt:contains $view "true")
              (not (nt:contains (gs:state $path) "intent_turns")))))

!(let* (($repo (nt:required-env "TEST_REPOSITORY")) ($home (nt:required-env "HOME"))
        ($path (gs:stack $home "intent-mixed" ((gs:root "care") (gs:root "envoy"))))
        (($a $w1 $b $w2 $p1 $one $p2 $two)
          (gs:run $repo $path ((gs:intent "care 1" $path) (gs:did $path) (gs:intent "envoy 1" $path) (gs:did $path) (gs:pass $path)
                               (gs:tanks $path "care 0.01, envoy 0.01") (gs:pass $path)
                               (gs:tanks $path "care 0.0098, envoy 0.0098")))))
   (nt:require a-pass-averages-the-intents-of-its-worked-turns-and-an-idle-pass-drains
     (and (nt:contains $one "true") (nt:contains $two "true"))))

!(let* (($repo (nt:required-env "TEST_REPOSITORY")) ($home (nt:required-env "HOME"))
        ($none (gs:stack $home "intent-no-roots" ((gs:worked))))
        ($path (gs:stack $home "intent-refused" ((gs:root "care") (gs:root "envoy"))))
        (($bare $without) (gs:run $repo $none ((gs:intent "care 1" $none) (gs:roots? $none))))
        (($unknown $zero $garbage $set $clear $with)
          (gs:run $repo $path ((gs:intent "nope 1" $path) (gs:intent "care 0" $path) (gs:intent "hello" $path)
                               (gs:intent "care 1" $path) (gs:intent "" $path) (gs:roots? $path)))))
   (nt:require an-intent-names-roots-with-a-positive-weight-and-roots-are-known
     (gs:and5 (and (nt:contains $bare "no root goals yet") (gs:said? $without "false" "False"))
              (nt:contains $unknown "nope is not a root goal; roots: care, envoy")
              (and (nt:contains $zero "positive weight") (nt:contains $garbage "expected"))
              (and (nt:contains $clear "goal-intent cleared") (not (nt:contains (gs:state $path) "\"intent\"")))
              (gs:said? $with "true" "True"))))

; A sparse report belongs to one batch. Only a named observation enters
; that root's average. A missing observation and an explicit zero differ.
!(let* (($repo (nt:required-env "TEST_REPOSITORY")) ($home (nt:required-env "HOME"))
        ($path (gs:stack $home "intent-sparse" ((gs:root "a") (gs:root "b") (gs:root "c"))))
        (($set $work $next $second $pass $view $last)
          (gs:run $repo $path ((gs:intent "a~0.6 b~.9" $path) (gs:did $path)
            (gs:intent "b~.5, c~1.0" $path) (gs:did $path) (gs:pass $path)
            (gs:tanks $path "a 0.012, b 0.014, c 0.02")
            (gs:shows $path "last relevance: b~0.5 c~1"))))
        ($_ (nt:require independent-degrees-reach-only-the-reported-roots
              (gs:and3 (nt:contains $set "a~0.6 b~0.9") (nt:contains $view "true") (nt:contains $last "true"))))
        (($w $no $idle $held $zero $worked $p $changed)
          (gs:run $repo $path ((gs:did $path) (gs:pass $path) (gs:pass $path)
            (gs:tanks $path "a 0.012, b 0.014, c 0.02")
            (gs:intent "a~0" $path) (gs:did $path) (gs:pass $path)
            (gs:tanks $path "a 0.0118, b 0.014, c 0.02")))))
   (nt:require restart-and-omission-keep-evidence-while-zero-is-observed
     (and (nt:contains $held "true") (nt:contains $changed "true"))))

!(let* (($repo (nt:required-env "TEST_REPOSITORY")) ($home (nt:required-env "HOME"))
        ($path (gs:stack $home "intent-batch" ((gs:root "a") (gs:root "b"))))
        (($decl $only $work $again $w $w2 $pass $read)
          (gs:run $repo $path ((gs:intent "b~1" $path) (gs:only-intent $path) (gs:did $path)
            (gs:intent "a~.6" $path) (gs:did $path) (gs:did $path) (gs:pass $path)
            (gs:tanks $path "a 0.012, b 0"))))
        ($_ (nt:require no-credit-for-report-alone-or-later-batches (nt:contains $read "true")))
        (($old $credited $new $w3 $p $r $clear)
          (gs:run $repo $path ((gs:intent "b 1" $path) (gs:did $path) (gs:intent "a~.6" $path)
            (gs:did $path) (gs:pass $path) (gs:tanks $path "a 0.0178, b 0.02")
            (gs:intent "" $path)))))
   (nt:require switching-formats-keeps-already-earned-credit-and-clears-both-forms
     (gs:and3 (nt:contains $r "true") (nt:contains $clear "cleared")
              (not (nt:contains (gs:state $path) "\"relevance\"")))))

!(let* (($repo (nt:required-env "TEST_REPOSITORY")) ($home (nt:required-env "HOME"))
        ($path (gs:stack $home "intent-invalid" ((gs:root "a") (gs:root "b"))))
        ($_ (gs:run $repo $path ((gs:intent "a~.3" $path))))
        ($saved (gs:state $path))
        ($inputs ("a~1.1" "a~-.5" "a~1 a~.3" "x~.3" "a~1 b 2" "a~.7 junk" "a~.5," "a~" "a~.5e2"))
        ($replies (gs:run $repo $path (map-atom $inputs $x (gs:intent $x $path))))
        ($rejected (filter-atom $replies $line (nt:contains $line "goal-intent rejected"))))
   (nt:require malformed-mixed-duplicate-and-unknown-scores-preserve-the-last-declaration
     (gs:and3 (nt:contains $saved "\"relevance\"") (== $saved (gs:state $path))
              (== (size-atom $rejected) (size-atom $inputs)))))

; A later batch cannot spend an aborted or failed report. Counting the first
; successful report twice would change the mean from .5 to .4 here.
!(let* (($repo (nt:required-env "TEST_REPOSITORY")) ($home (nt:required-env "HOME"))
        ($path (gs:stack $home "intent-stale" ((gs:root "a") (gs:root "b"))))
        (($d1 $w1 $w2 $d2 $w3 $abort $restart $w4 $bad $w5 $pass $view)
          (gs:run $repo $path ((gs:intent "a~.2" $path) (gs:did $path) (gs:did $path)
            (gs:intent "a~.8" $path) (gs:did $path)
            (gs:intent "b~1" $path) "(gk:begin-batch)" (gs:did $path)
            (gs:intent "b~2" $path) (gs:did $path) (gs:pass $path)
            (gs:tanks $path "a 0.01, b 0")))))
   (nt:require sparse-credit-is-local-to-the-successful-batch
     (and (nt:contains $bad "rejected") (nt:contains $view "true"))))

; A standing report must be chosen explicitly. It survives a restart and
; reselection of the same focus, but cannot come back after switching away.
!(let* (($repo (nt:required-env "TEST_REPOSITORY")) ($home (nt:required-env "HOME"))
        ($path (gs:stack $home "intent-bound" ((gs:root "a") (gs:root "b") (gs:worked))))
        (($none $pick $set $w1 $pass $one)
          (gs:run $repo $path ((gs:intent "@ a~.6" $path) (gs:focus "worked" $path)
            (gs:intent "@ a~.6" $path) (gs:did $path) (gs:pass $path)
            (gs:shows $path "focus relevance: a~0.6; unrated wakes: b=1"))))
        ($_ (nt:require standing-report-needs-a-focus-and-displays-missing-evidence
              (gs:and3 (nt:contains $none "rejected") (nt:contains $set "@ a~0.6") (nt:contains $one "true"))))
        (($same $w2 $p2 $two $two-kept $away $back $w3 $p3 $still $still-kept)
          (gs:run $repo $path ((gs:focus "worked" $path) (gs:did $path) (gs:pass $path)
            (gs:shows $path "; focus relevance: a~0.6; unrated wakes: b=2") (gs:tanks $path "a 0.0238, b 0")
            (gs:focus "a" $path) (gs:focus "worked" $path) (gs:did $path) (gs:pass $path)
            (gs:shows $path "; last relevance: a~0.6; unrated wakes: a=1 b=3") (gs:tanks $path "a 0.0238, b 0"))))
        ($_ (nt:require restart-retains-a-bound-report-but-a-focus-switch-ends-it
              (gs:and4 (nt:contains $two "true") (nt:contains $two-kept "true") (nt:contains $still "true") (nt:contains $still-kept "true"))))
        (($start $cleared $w4 $p4 $ends $ends-kept)
          (gs:run $repo $path ((gs:intent "@ b~1" $path) (gs:focus "" $path)
            (gs:did $path) (gs:pass $path)
            (gs:shows $path "; last relevance: b~1") (gs:tanks $path "a 0.0238, b 0")))))
   (nt:require clearing-a-focus-before-work-ends-its-declaration (and (nt:contains $ends "true") (nt:contains $ends-kept "true"))))

!(let* (($repo (nt:required-env "TEST_REPOSITORY")) ($home (nt:required-env "HOME"))
        ($path (gs:stack $home "intent-fallback" ((gs:root "a"))))
        ($_ (fs:write (gs:file $path "goals_kernel.json") "{\"intent\":\"unknown\",\"tanks\":{\"a\":0.4}}"))
        (($seen $kept) (gs:run $repo $path ((gs:shows $path (gs:shares "a: no results yet; intent: none")) (gs:tanks $path "a 0.4")))))
   (nt:require an-unrecognized-intent-preserves-the-goal-view (and (nt:contains $seen "true") (nt:contains $kept "true"))))

; What came of the work (MeTTapedia, CognitiveArchitecture/OutcomeStrength.lean).
; A rest as the skill makes it: it takes effect, may say which goals the work
; since the last rest was for and whether it helped, and its batch is noted.
; The rest usually stands alone in its batch, after the batches that worked.
(= (gs:rest-in $records $said $path)
   (str:join "" ("(let* (($_ (gk:rested)) ($answer (gk:rest-report " (gs:lit $said) " " (gs:lit $path) ")) ($_ "
                 (gs:note (gs:records $records) $path) ")) $answer)")))
(= (gs:rest $said $path) (gs:rest-in ((gs:ran "(rest 600 \"later\")")) $said $path))
; Several rests in one batch, each with what it says.
(= (gs:rests $texts $path)
   (str:join "" ("(let* (($answers (map-atom (" (str:join " " (map-atom $texts $said (gs:lit $said))) ") $said (let $_ (gk:rested) (gk:rest-report $said " (gs:lit $path)
                 ")))) ($_ " (gs:note (gs:records ((gs:ran "(rest 5)") (gs:ran "(shell \"ls\")"))) $path) ")) $answers)")))
(= (gs:showing $path $text) (gs:shows $path (gs:shares $text)))
(= (gs:abc $home $name) (gs:stack $home $name ((gs:root "a") (gs:root "b") (gs:root "c") (gs:worked) (gs:idle))))

; The first report helps a. The second is for b, helped it partly, and leaves a
; open; c was never named: 1, 25/99 and 0, as the example in the Lean file.
!(let* (($repo (nt:required-env "TEST_REPOSITORY")) ($home (nt:required-env "HOME")) ($path (gs:abc $home "results"))
        (($none $w1 $r1 $one $w2 $w3 $r2 $two $pass $kept)
          (gs:run $repo $path ((gs:showing $path "a, b, c: no results yet") (gs:did $path) (gs:rest "a: yes" $path)
                               (gs:showing $path "a 100%, b 0%, c 0% over 1 stretch") (gs:did $path) (gs:did $path)
                               (gs:rest "b: partly, a: not yet" $path)
                               (gs:showing $path "a 100% over 1 stretch, b 25% over 2 stretches, c 0% over 2 stretches")
                               (gs:pass $path) (gs:showing $path "a 100% over 1 stretch, b 25% over 2 stretches, c 0% over 2 stretches")))))
   (nt:require the-roots-show-the-average-result-of-the-stretches-counted-for-them
     (gs:and5 (nt:contains $none "true") (nt:contains $one "true") (nt:contains $two "true") (nt:contains $kept "true")
              (and (nt:contains $r1 "(helped \"a: yes\")") (nt:contains $r2 "(helped \"b: partly, a: not yet\")")))))

; The record follows what the rest says, not how a command ended; and saying it
; leaves the same record whether the rest stands alone or beside the work.
(= (gs:tried $result) (str:join "" ("(COMMAND_RETURN: ((shell \"make test\") " $result "))")))
(= (gs:after $repo $home $name $result $said)
   (let* (($path (gs:abc $home $name)) (($w $r) (gs:run $repo $path ((gs:note (gs:records ((gs:tried $result))) $path) (gs:rest $said $path)))))
     (gs:state $path)))
!(let* (($repo (nt:required-env "TEST_REPOSITORY")) ($home (nt:required-env "HOME"))
        ($passed (gs:after $repo $home "said-passed" "\"ok\"" "a: yes"))
        ($failed (gs:after $repo $home "said-failed" "(Error command_failed \"exit 1\")" "a: yes"))
        ($useless (gs:after $repo $home "said-no" "\"ok\"" "a: no"))
        ($path (gs:abc $home "said-beside"))
        (($r) (gs:run $repo $path ((gs:rest-in ((gs:tried "\"ok\"") (gs:ran "(rest 600 \"later\")")) "a: yes" $path)))))
   (nt:require the-answer-decides-the-record-not-the-commands-status-nor-the-batch
     (gs:and4 (== $passed $failed) (!= $passed $useless) (== $passed (gs:state $path)) (nt:contains $passed "\"helped\""))))

!(let* (($repo (nt:required-env "TEST_REPOSITORY")) ($home (nt:required-env "HOME")) ($path (gs:abc $home "results-once"))
        (($w1 $r1) (gs:run $repo $path ((gs:did $path) (gs:rest "a: yes" $path)))) ($counted (gs:state $path))
        (($again $only $bare) (gs:run $repo $path ((gs:rest "a: yes" $path) (gs:only-intent $path) (gs:rest "a: no" $path)))) ($same (gs:state $path))
        (($w2 $silent $late $w3 $turn $lost) (gs:run $repo $path ((gs:did $path) (gs:rest "" $path) (gs:rest "a: no" $path)
           (gs:did $path) (str:join "" ("(let* (($_ (gk:rested)) ($said (gk:rest-report \"a: no\" " (gs:lit $path) "))) (gk:begin-batch))"))
           (gs:note (gs:records ((gs:ran "(nop)"))) $path)))) ($open (gs:state $path))
        (($held) (gs:run $repo $path ((gs:showing $path "a 100%, b 0%, c 0% over 1 stretch")))))
   (nt:require a-stretch-counts-once-and-only-when-its-rest-reports-it
     (gs:and5 (== $counted $same) (nt:contains $silent "(OUT ())") (nt:contains $held "true")
              (not (nt:contains $counted "stretch_worked")) (nt:contains $open "stretch_worked"))))

!(let* (($repo (nt:required-env "TEST_REPOSITORY")) ($home (nt:required-env "HOME")) ($path (gs:abc $home "results-unknown"))
        (($w1 $r1 $w2 $r2 $view) (gs:run $repo $path ((gs:did $path) (gs:rest "a: not yet" $path) (gs:did $path) (gs:rest "worked: yes, a: not yet" $path)
           (gs:showing $path "a, b, c: no results yet")))))
   (nt:require an-open-result-or-a-goal-that-is-no-root-counts-nothing
     (gs:and3 (nt:contains $r2 "(helped \"worked: yes, a: not yet\")") (nt:contains $view "true")
              (not (nt:contains (gs:state $path) "\"counted\"")))))

; What cannot be read counts nothing and leaves the stretch for the next rest.
!(let* (($repo (nt:required-env "TEST_REPOSITORY")) ($home (nt:required-env "HOME")) ($path (gs:abc $home "results-unread"))
        ($_ (gs:run $repo $path ((gs:did $path))))
        ($texts ("d: yes" "yes" "a" "a yess" "a: yes, a: no" "a: yes b: partly" "a: yes, d" "a: 0.5" "(a: yes)" "a: no way" ","
                "a (no), b: yes" "a(n/a), b: yes" "b (not yet), a: yes" "a: yes (b: partly)" "a: yes (b: yes, nearly)" "a: yes (actually no)" "a: yes (no, b)"))
        ($answers (gs:run $repo $path (map-atom $texts $text (gs:rest $text $path)))) ($open (gs:state $path))
        ($refused (filter-atom $answers $line (nt:contains $line "(OUT (helped-not-counted \"")))
        (($then $view) (gs:run $repo $path ((gs:rest "a: yes" $path) (gs:showing $path "a 100%, b 0%, c 0% over 1 stretch")))))
   (nt:require an-unreadable-answer-says-why-and-the-next-rest-can-still-report
     (gs:and5 (== (size-atom $refused) (size-atom $texts)) (nt:contains (car-atom $answers) "no goal named d; (goals) lists them")
              (nt:contains $open "stretch_worked") (not (nt:contains $open "\"counted\"")) (nt:contains $view "true"))))

!(let* (($repo (nt:required-env "TEST_REPOSITORY")) ($home (nt:required-env "HOME")) ($path (gs:abc $home "results-forms"))
        ($pairs (("a: yes" "a: yes") ("A: yes" "") ("a: Yes." "a: yes") ("a yes" "a: yes") ("a = no" "a: no") ("a: not-yet; b: Partly" "a: not yet, b: partly")
                 ("a, b: partly" "a: partly, b: partly") ("a and b: no" "a: no, b: no") ("a: yes (built, tested and pushed)\nb:no" "a: yes, b: no")
                 ("a: partly (no reply yet), b: not yet. (w1, twice)" "a: partly, b: not yet")))
        ($answers (gs:run $repo $path (map-atom $pairs $pair (str:join "" ("(gk:rest-report " (gs:lit (car-atom $pair)) " " (gs:lit $path) ")")))))
        ($wanted (map-atom $pairs $pair (let $read (car-atom (cdr-atom $pair)) (if (== $read "") "helped-not-counted" (str:join "" ("(OUT (helped \"" $read "\"))")))))))
   (nt:require an-answer-may-be-written-as-people-write-it
     (gs:and3 (== (size-atom $answers) (size-atom $pairs)) (nt:contains (car-atom (cdr-atom $answers)) "helped-not-counted")
              (== (filter-atom (gs:zip $answers $wanted) $both (let ($line $text) $both (not (nt:contains $line $text)))) ()))))

; A goal's own name may end like an answer.
!(let* (($repo (nt:required-env "TEST_REPOSITORY")) ($home (nt:required-env "HOME"))
        ($path (gs:stack $home "results-name" ((gs:root "say-no") (gs:root "a") (gs:worked) (gs:idle))))
        (($w $vague $read $view) (gs:run $repo $path ((gs:did $path) (gs:rest "say-no (skipped), a: yes" $path)
           (gs:rest "say-no: yes (it held), a: no" $path) (gs:showing $path "say-no 100%, a 0% over 1 stretch")))))
   (nt:require a-goal-named-like-an-answer-gives-none
     (gs:and3 (nt:contains $vague "helped-not-counted") (nt:contains $read "(helped \"say-no: yes, a: no\")") (nt:contains $view "true"))))

; A batch with several rests ends one stretch: what they report counts together,
; and the later answer for a goal that has two.
!(let* (($repo (nt:required-env "TEST_REPOSITORY")) ($home (nt:required-env "HOME")) ($path (gs:abc $home "results-batch"))
        (($w $batch $view) (gs:run $repo $path ((gs:did $path)
          (gs:rests ("a: yes, c: yes" "b: yes, a: no" "d: yes" "") $path)
          (gs:showing $path "a 0%, b 100%, c 100% over 1 stretch")))))
   (nt:require the-reports-of-one-batch-count-together
     (gs:and3 (nt:contains $batch "helped-not-counted") (nt:contains $view "true") (not (nt:contains (gs:state $path) "stretch_worked")))))
; A report that cannot be read leaves the stretch open, whether the rest without
; one stands before it or after it in the batch.
!(let* (($repo (nt:required-env "TEST_REPOSITORY")) ($home (nt:required-env "HOME")) ($path (gs:abc $home "results-batch-slip"))
        (($w $before $still $after $view) (gs:run $repo $path ((gs:did $path) (gs:rests ("" "a: maybe") $path) (gs:rests ("a: maybe" "") $path)
          (gs:rest "a: yes" $path) (gs:showing $path "a 100%, b 0%, c 0% over 1 stretch")))))
   (nt:require an-unread-report-leaves-the-stretch-open-in-either-order
     (gs:and3 (nt:contains $before "helped-not-counted") (nt:contains $still "helped-not-counted") (nt:contains $view "true"))))
; Work that an earlier version marked for its focus only is a stretch as well.
!(let* (($repo (nt:required-env "TEST_REPOSITORY")) ($home (nt:required-env "HOME"))
        ($path (gs:stack $home "results-earlier" ((gs:even "a") (gs:even "b"))))
        ($_ (fs:write (gs:file $path "goals_kernel.json") "{\"focus\":\"a\",\"focus_worked\":true}"))
        (($r $p) (gs:run $repo $path ((gs:rest "b: yes" $path) (gs:pass $path)))))
   (nt:require work-marked-for-the-focus-only-goes-to-the-goals-the-rest-names
     (and (gs:near (gs:sti-of $path "a") 0.285) (gs:near (gs:sti-of $path "b") 0.485))))

; A root added later is unknown until a stretch counts; one dropped is
; forgotten at once, so the same name written again starts afresh, whatever its
; name; one whose line is removed by hand goes with the next pass.
!(let* (($repo (nt:required-env "TEST_REPOSITORY")) ($home (nt:required-env "HOME")) ($path (gs:stack $home "results-roots" ((gs:root "helped") (gs:root "b"))))
        (($w1 $r1 $add $new $w2 $r2 $both $drop) (gs:run $repo $path ((gs:did $path) (gs:rest "helped: yes" $path) (gs:write (gs:root "c") $path)
           (gs:showing $path "helped 100% over 1 stretch, b 0% over 1 stretch, c no results yet") (gs:did $path) (gs:rest "c: yes" $path)
           (gs:showing $path "helped 49% over 2 stretches, b 0% over 2 stretches, c 100% over 1 stretch") (gs:drop "helped" "retired" $path))))
        ($dropped (gs:state $path))
        (($back $fresh) (gs:run $repo $path ((gs:write (gs:root "helped") $path)
           (gs:showing $path "b 0% over 2 stretches, c 100% over 1 stretch, helped no results yet"))))
        ($_ (fs:write $path (gs:replace (gs:view $path) (str:concat (gs:goal-line (gs:view $path) "c") "\n") "")))
        (($pass $left) (gs:run $repo $path ((gs:pass $path) (gs:showing $path "b 0% over 2 stretches, helped no results yet")))))
   (nt:require a-root-starts-unknown-and-is-forgotten-when-it-goes
     (gs:and5 (nt:contains $new "true") (nt:contains $both "true") (nt:contains $drop "goal helped composted (retired)")
              (nt:contains $fresh "true") (and (nt:contains $left "true") (not (nt:contains (gs:state $path) "\"c\""))))))

; A goal the work was for is not flagged for culling by the pass that raises it.
!(let* (($repo (nt:required-env "TEST_REPOSITORY")) ($home (nt:required-env "HOME"))
        ($faint (str:join "" ("(goal faint Work sti:0.04 lti:0.0 vibes:() blocked-by:none last-verified:never note:low)")))
        ($plain (gs:stack $home "cull-unnamed" ($faint))) ($named (gs:stack $home "cull-named" ($faint)))
        ($_ (gs:run $repo $plain ((gs:did $plain) (gs:rest "" $plain) (gs:pass $plain))))
        ($_ (gs:run $repo $named ((gs:did $named) (gs:rest "faint: no" $named) (gs:pass $named)))))
   (nt:require a-goal-the-work-was-for-is-not-flagged-for-culling
     (and (nt:contains (gs:view $plain) "(goal-flag faint cull-review)") (not (nt:contains (gs:view $named) "cull-review")))))

; The goals a rest names take the raise the worked focus would get, shared, and
; whether the work helped or not; without names the focus takes it, as before.
(= (gs:raised $repo $home $name $said)
   (let* (($path (gs:stack $home $name ((gs:even "a") (gs:even "b") (gs:even "f"))))
          ($_ (gs:run $repo $path ((gs:focus "f" $path)))) ($_ (fs:write $path (gs:replace (gs:view $path) "sti:0.5" "sti:0.3")))
          ($_ (gs:run $repo $path ((gs:did $path) (gs:rest $said $path) (gs:pass $path)))))
     ((gs:sti-of $path "a") (gs:sti-of $path "b") (gs:sti-of $path "f") (gs:state $path))))
!(let* (($repo (nt:required-env "TEST_REPOSITORY")) ($home (nt:required-env "HOME"))
        (($a1 $b1 $f1 $s1) (gs:raised $repo $home "raise-none" ""))
        (($a2 $b2 $f2 $s2) (gs:raised $repo $home "raise-one" "a: no"))
        (($a3 $b3 $f3 $s3) (gs:raised $repo $home "raise-two" "a: yes, b: not yet")))
   (nt:require the-goals-a-rest-names-share-the-raise-of-the-worked-focus
     (gs:and4 (gs:and3 (gs:near $a1 0.285) (gs:near $b1 0.285) (gs:near $f1 0.485))
              (gs:and3 (gs:near $a2 0.485) (gs:near $b2 0.285) (gs:near $f2 0.285))
              (gs:and3 (gs:near $a3 0.385) (gs:near $b3 0.385) (gs:near $f3 0.285))
              (not (or (nt:contains $s2 "worked_on") (nt:contains $s2 "focus_worked"))))))

; A goal dropped in a stretch can be named by the rest that ends it, also after a
; restart and a pass, and takes the raise from the focus though it is gone; after
; that rest its name is unknown.
!(let* (($repo (nt:required-env "TEST_REPOSITORY")) ($home (nt:required-env "HOME"))
        ($path (gs:stack $home "results-of-the-dropped" ((gs:root "a") (gs:root "b") (gs:even "done") (gs:even "f"))))
        ($_ (gs:run $repo $path ((gs:focus "f" $path)))) ($_ (fs:write $path (gs:replace (gs:view $path) "sti:0.5 lti:0.0" "sti:0.3 lti:0.0")))
        ($_ (gs:run $repo $path ((gs:did $path) (gs:drop "done" "retired" $path)
              (gs:note (gs:records ((gs:ran "(goal-drop \"done\" \"retired\")"))) $path) (gs:pass $path))))
        (($r1 $view $w2 $r2 $p) (gs:run $repo $path ((gs:rest "done: yes, a: yes" $path)
           (gs:showing $path "a 100%, b 0% over 1 stretch") (gs:did $path) (gs:rest "done: yes" $path) (gs:pass $path))))
        ($open (gs:state $path)))
   (nt:require a-goal-dropped-in-a-stretch-can-be-named-by-the-rest-that-ends-it
     (gs:and5 (nt:contains $r1 "(helped \"done: yes, a: yes\")") (nt:contains $view "true")
              (nt:contains $r2 "(helped-not-counted \"no goal named done; (goals) lists them\")") (nt:contains $open "stretch_worked")
              (not (nt:contains (gs:view $path) "(goal done ")))))
!(let* (($repo (nt:required-env "TEST_REPOSITORY")) ($home (nt:required-env "HOME"))
        ($path (gs:stack $home "raise-of-the-dropped" ((gs:even "done") (gs:even "f"))))
        ($_ (gs:run $repo $path ((gs:focus "f" $path)))) ($_ (fs:write $path (gs:replace (gs:view $path) "sti:0.5" "sti:0.3")))
        ($_ (gs:run $repo $path ((gs:did $path) (gs:drop "done" "retired" $path) (gs:rest "done: yes" $path) (gs:pass $path)))))
   (nt:require work-for-a-dropped-goal-raises-nobody-else (gs:near (gs:sti-of $path "f") 0.285)))
; Written again before the pass it is a new goal, whether it was dropped before
; the rest that named it or after.
(= (gs:rewritten $repo $home $name $steps)
   (let* (($path (gs:stack $home $name ((gs:even "done") (gs:even "f")))) ($drop (gs:drop "done" "retired" $path)) ($rest (gs:rest "done: yes" $path))
          ($_ (gs:run $repo $path (append (cons-atom (gs:did $path) (map-atom $steps $step (if (== $step drop) $drop $rest)))
                ((gs:write (gs:even "done") $path) (gs:pass $path))))))
     (gs:sti-of $path "done")))
!(let* (($repo (nt:required-env "TEST_REPOSITORY")) ($home (nt:required-env "HOME")))
   (nt:require a-goal-written-again-takes-no-raise-from-before
     (and (gs:near (gs:rewritten $repo $home "raise-dropped-first" (drop rest)) 0.285)
          (gs:near (gs:rewritten $repo $home "raise-dropped-after" (rest drop)) 0.285))))

; Several stretches may end between two passes: each settles its own goals when
; it ends, in either order. A pass in the middle of one raises the worked focus,
; beside the goals already settled.
(= (gs:raised-by $repo $home $name $steps)
   (let* (($path (gs:stack $home $name ((gs:even "a") (gs:even "b") (gs:even "f"))))
          ($_ (gs:run $repo $path ((gs:focus "f" $path)))) ($_ (fs:write $path (gs:replace (gs:view $path) "sti:0.5" "sti:0.3")))
          ($_ (gs:run $repo $path (map-atom $steps $step (if (== $step work) (gs:did $path) (if (== $step pass) (gs:pass $path) (gs:rest $step $path)))))))
     ((gs:sti-of $path "a") (gs:sti-of $path "b") (gs:sti-of $path "f"))))
!(let* (($repo (nt:required-env "TEST_REPOSITORY")) ($home (nt:required-env "HOME"))
        (($a1 $b1 $f1) (gs:raised-by $repo $home "raise-named-first" (work "a: yes" work "" pass)))
        (($a2 $b2 $f2) (gs:raised-by $repo $home "raise-named-last" (work "" work "a: yes" pass)))
        (($a3 $b3 $f3) (gs:raised-by $repo $home "raise-in-the-middle" (work pass "a: yes" pass)))
        (($a4 $b4 $f4) (gs:raised-by $repo $home "raise-before-the-end" (work "a: yes" work pass))))
   (nt:require every-stretch-between-two-passes-raises-its-own-goals
     (gs:and4 (gs:and3 (gs:near $a1 0.385) (gs:near $b1 0.285) (gs:near $f1 0.385))
              (gs:and3 (gs:near $a2 0.385) (gs:near $b2 0.285) (gs:near $f2 0.385))
              (gs:and3 (gs:near $a3 0.47075) (gs:near $b3 0.27075) (gs:near $f3 0.46075))
              (gs:and3 (gs:near $a4 0.385) (gs:near $b4 0.285) (gs:near $f4 0.385)))))

; So does an end at which the goals cannot be read; the work is noted all the same.
!(let* (($repo (nt:required-env "TEST_REPOSITORY")) ($home (nt:required-env "HOME")) ($path (gs:abc $home "results-unreadable-goals"))
        ($goals (gs:view $path))
        (($failed) (gs:run $repo $path ((str:join "" ("(let* (($_ (gk:rested)) ($_ (gk:rest-report \"a: yes\" " (gs:lit $path) ")) ($_ (fs:write " (gs:lit $path) " \"(goal broken\"))) "
                      (gs:note (gs:records ((gs:ran "(shell \"ls\")") (gs:ran "(rest)"))) $path) ")"))))) ($open (gs:state $path))
        ($_ (fs:write $path $goals))
        (($r $view) (gs:run $repo $path ((gs:rest "a: yes" $path) (gs:showing $path "a 100%, b 0%, c 0% over 1 stretch")))))
   (nt:require goals-that-cannot-be-read-at-the-end-leave-the-stretch-open
     (gs:and4 (nt:contains $failed "(Error gk:note-work \"the goals cannot be read") (nt:contains $open "stretch_worked")
              (not (nt:contains $open "counted")) (nt:contains $view "true"))))

; A record that holds something else is left alone, and that is said too.
!(let* (($repo (nt:required-env "TEST_REPOSITORY")) ($home (nt:required-env "HOME")) ($path (gs:abc $home "results-other-record"))
        ($_ (fs:write (gs:file $path "goals_kernel.json") "[1]")) (($worked) (gs:run $repo $path ((gs:did $path)))))
   (nt:require a-goal-record-that-is-none-is-reported-and-kept
     (and (nt:contains $worked "(Error gk:note-work \"the goal record cannot be read") (== (gs:state $path) "[1]"))))

; An end that cannot be written is said, and leaves the stretch for the next rest.
!(let* (($repo (nt:required-env "TEST_REPOSITORY")) ($home (nt:required-env "HOME")) ($path (gs:abc $home "results-unwritten"))
        (($w) (gs:run $repo $path ((gs:did $path)))) ($before (gs:state $path)) ($blocked (gs:file $path "goals_kernel.json.tmp"))
        ($_ (fs:make-directories $blocked 448))
        (($failed) (gs:run $repo $path ((str:join "" ("(let* (($_ (gk:rested)) ($_ (gk:rest-report \"a: yes\" " (gs:lit $path) "))) "
                      (gs:note (gs:records ((gs:ran "(rest)"))) $path) ")"))))) ($after (gs:state $path))
        ($_ (fs:remove-directory $blocked))
        (($r $view) (gs:run $repo $path ((gs:rest "a: yes" $path) (gs:showing $path "a 100%, b 0%, c 0% over 1 stretch")))))
   (nt:require an-end-that-cannot-be-written-leaves-the-stretch-open
     (gs:and4 (nt:contains $failed "(Error gk:note-work ") (== $before $after) (nt:contains $before "stretch_worked") (nt:contains $view "true"))))

!(let* (($repo (nt:required-env "TEST_REPOSITORY")) ($home (nt:required-env "HOME"))
        ($path (gs:stack $home "raise-budget" ("(goal-budget 1)" (gs:full "a") (gs:full "b") (gs:full "c") (gs:even "d"))))
        (($w $r $p) (gs:run $repo $path ((gs:did $path) (gs:rest "a: yes, b: yes, c: yes" $path) (gs:pass $path)))))
   (nt:require the-raise-of-several-goals-stays-inside-the-budget
     (gs:and3 (<= (gs:sti-sum (gs:view $path)) 1.0001) (gs:near (gs:sti-of $path "a") (gs:sti-of $path "c"))
              (> (gs:sti-of $path "a") (gs:sti-of $path "d")))))

; Stating an intent is no work: it raises nothing and ends no stretch.
!(let* (($repo (nt:required-env "TEST_REPOSITORY")) ($home (nt:required-env "HOME")) ($path (gs:abc $home "raise-stated"))
        ($_ (gs:run $repo $path ((gs:focus "worked" $path)))) ($chosen (gs:sti-of $path "worked"))
        (($set $n $p) (gs:run $repo $path ((gs:intent "@ a~.9" $path) (gs:only-intent $path) (gs:pass $path)))))
   (nt:require stating-an-intent-raises-nothing
     (gs:and3 (nt:contains $set "@ a~0.9") (< (gs:sti-of $path "worked") $chosen) (not (nt:contains (gs:state $path) "stretch_worked")))))

!(println! UNIT_GOAL_STACK_OK)
