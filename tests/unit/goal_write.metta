; goal-write as the agent calls it: fields written with a space after their
; colon are read as written, and the goals view shows them in their compact
; form.
!(import! &self ../native_test_support.metta)

!(let* (($root (nt:required-env "TEST_REPOSITORY")) ($home (nt:required-env "HOME"))
        ($goals (path:join $home "goals.metta"))
        ($source (path:join $home "goal-write.metta"))
        ($_ (fs:write $source (str:join "\n" (
              (str:join "" ("!(import! &self " (repr (path:join $root "src/skills.metta")) ")"))
              "!(println! (WRITE (goal-write (goal wiki Work sti: 0.8 lti: 0.3 vibes: (SenseMaking) blocked-by: none last-verified: never note: distill reports))))"
              "!(println! (VIEW (goals)))"
              "(= (draft-text) \"(goal computed Work sti:0.4 lti:0.1 vibes:() blocked-by:none last-verified:never note:calculated)\")"
              "!(println! (COMPUTED (goal-write (draft-text))))"
              "!(println! (LITERAL (catch (goal-write (goal check Work sti:0.8 lti:0.3 vibes:(a b) blocked-by:none last-verified:never note:\"review (pins for this test) here\")))))"
              "!(println! (KEPT (goal-edit \"check\" \"()\" \"reply\")))"
              "!(println! (STORED (gv:work (gv:path))))"
              ""))))
        ($run (proc:run ((path:join (nt:required-env "NATIVE_TEST_CORE") "cetta") "--lang" "petta" "--import-mode" "ancestor-walk" $source)
                        $root (cons-atom ("METTACLAW_GOALS_PATH" $goals) (nt:environment $home)) 120000 1048576))
        ($out (case $run (((proc:exited 0 $o $e) $o) ($other (repr $other))))))
   (progn
    (nt:require goal-write-tolerates-spaces-after-colons
     (and (nt:contains $out "(WRITE \"goal wiki added\")")
          (nt:contains $out "sti:0.8")))
    (nt:require computed-goal-still-runs
      (nt:contains $out "(COMPUTED \"goal computed added\")"))
    (nt:require a-tool-that-sends-brackets-for-no-note-keeps-the-note
      (nt:contains $out "blocked-by:reply] review (pins for this test) here"))
    (nt:require a-quoted-goal-note-is-data
      (and (nt:contains $out "(LITERAL \"goal check added\")")
           (nt:contains $out "review (pins for this test) here")))))

!(import! &self ../../src/goal_bookkeeping_cetta.metta)
!(import! &self ../../src/context_sources_cetta.metta)
; A change in the last sentence must reach the work view.
!(let* (($path (path:join (nt:required-env "HOME") "review.metta"))
        ($history "Compared the original text to the source, collected the replies and checked the links. The proof and both examples were reviewed independently. All feedback has been recorded in the archive. ")
        ($note (str:join "" ("Check the draft. " $history "Revision withdrawn. 🌱")))
        ($_ (fs:write $path (str:join "" ("(goal review Work sti:0.8 lti:0.3 vibes:() blocked-by:none last-verified:never note:" (repr $note) ")"))))
        ($view (gv:work $path)))
   (nt:require working-note-preserves-both-ends
     (and (nt:contains $view "Check the draft.")
       (and (nt:contains $view "Revision withdrawn. 🌱") (nt:contains (gv:goals $path True) $note)))))

; A new hold releases a prior choice. Passing a calendar day does not
; require another model turn, and waiting for it is not a failed attempt.
!(bind! &gw-day (new-state "2028-02-28"))
!(match &self (= (gv:today) $old) (remove-atom &self (= (gv:today) $old)))
(= (gv:today) (get-state &gw-day))
!(let* (($path (path:join (nt:required-env "HOME") "review.metta"))
        ($note "Check \"the draft\" (pins for this)\n🌱")
        ($_ (gk:goal-focus "review" $path))
        ($_ (gk:edit $path "review" $note ()))
        ($_ (nt:require editing-the-note-keeps-focus (nt:contains (gv:work $path) "Focus: review")))
        ($_ (gk:edit $path "review" () "until-2028-02-29"))
        ($_ (gk:kernel-status $path "" GkNoWake))
        ($_ (gk:kernel-status $path "" GkNoWake))
        ($_ (gk:kernel-status $path "" GkNoWake))
        ($view (gv:work $path))
        ($_ (nt:require a-dated-hold-clears-focus-without-a-stuck-flag
              (and (nt:contains $view "blocked-by:until-2028-02-29")
                   (not (or (nt:contains $view "Focus:") (nt:contains $view "!stuck"))))))
        ((GkParsed ((GkGoal "review" "Work" $_ $_ $_ $_ $_ $kept $_)) $_ $_ $_) (gk:inventory $path ()))
        ($_ (nt:require status-only-edit-preserves-quoted-multiline-note (== $kept $note)))
        ($_ (nt:require such-a-note-stands-in-a-line-every-version-reads
              (nt:contains (gv:goals $path True) "note:\"json:Check \\u0022the draft\\u0022 (pins for this)\\n🌱\")")))
        ($_ (change-state! &gw-day "2028-02-29"))
        ($_ (nt:require a-hold-releases-on-the-local-day
              (and (nt:contains (gv:work $path) "Active (") (not (gv:dated? "until-2027-02-29")))))
        ($_ (gk:kernel-status $path "" GkNoWake)))
   (nt:require the-next-pass-persists-release (nt:contains (gv:goals $path True) "blocked-by:none")))

; Score changes alone should cost only a new attention paragraph.
(= (gw:render $path)
   (let (GoalViews $notes $scores) (gv:observations $path)
     (ctx:layout ((ctx:observe "work-state" Whole False $notes)
                  (ctx:observe "goal-attention" Whole False $scores)))))
!(let* (($path (path:join (nt:required-env "HOME") "review.metta"))
        ($before (gw:render $path))
        ($_ (gk:kernel-status $path "" GkNoWake))
        ($after (gw:render $path))
        ($change (stands:new $after ($before))))
   (nt:require a-decay-pass-does-not-repeat-the-notes
     (and (nt:contains $change "Goal attention:")
          (and (not (nt:contains $change "Your goals:")) (nt:contains $after "Your goals:")))))

; A failed patch cannot consume the existing note. An explicitly empty
; string clears the note without changing the existing blocker.
!(let* (($path (path:join (nt:required-env "HOME") "review.metta"))
        ($_ (gk:edit $path "review" () "draft"))
        ($before (gv:goals $path True))
        ($bad (gk:edit $path "review" "lost" "invalid blocker"))
        ($_ (nt:require invalid-edit-leaves-the-record-intact
              (and (nt:contains $bad "rejected") (== $before (gv:goals $path True)))))
        ($_ (gk:edit $path "review" "" ()))
        ((GkParsed ((GkGoal "review" "Work" $_ $_ $_ $block $_ $note $_)) $_ $_ $_) (gk:inventory $path ())))
   (nt:require an-empty-note-is-a-value (and (== $note "") (== $block "draft"))))

; What the escapes are made of can itself stand in a note.
(= (gw:again $note)
   (let (GvParsed ((GvGoal $_ $_ $_ $_ $_ $_ $read $_)) $_)
        (gv:parse ((gk:fmt (GkGoal "a" "Work" 0.5 0.5 "" "none" "never" $note True) "0.5" "0.5")))
     (== $read $note)))
!(nt:require every-note-comes-back-as-it-was-written
   (== (unique-atom (map-atom ("plain (in brackets) \\ with a backslash" "\\\" and \\\\\"" "json: as a word" "\"" "" "one\r\ntwo\\n" (str:from-python-codepoints (34 97 34 8232 382 133))) $n (gw:again $n))) (True)))

!(nt:all-ran 15)
!(println! UNIT_GOAL_WRITE_OK)
