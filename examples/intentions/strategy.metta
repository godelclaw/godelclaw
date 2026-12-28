; Ask CeTTa for plans, then play observations through them. Strategy.module
; supplies the moves, the stopping conditions and the rules of proof search.
!(import! &self (library tcalc_gslt_transform))
!(import! &self (library system))
!(import! &self (library path))
!(import! &self (library str))

(= (search:fail $why) (let $_ (println! (SearchFailed $why)) (system:exit 1)))
(= (search:load $theory)
   (case (gslt:compile-transform (path:join (system:entry-directory) "Strategy.module") $theory LNil)
     (((Compiled $_ $_ $rules) $rules) ($bad (search:fail $bad)))))
; A completed search with no plans differs from incomplete exploration.
(= (search:answers $rules $query)
   (let* (($reply (tcalc:step $rules "step=one" ($query)))
          ($values (collapse (let (successor $v) (superpose $reply) $v))))
     (case (index-atom $reply (- (size-atom $reply) 1))
       (((stepped (successors $n) (finished true))
         (if (== $n (size-atom $values)) $values (search:fail missing-results)))
        ($other (search:fail incomplete))))))
(= (search:one $rules $query)
   (case (search:answers $rules $query)
     ((($v) $v) (() NoMove) ($many (search:fail ambiguous-step)))))
(= (search:solve $rules $goal $steps $state)
   (let $answers (search:answers $rules ("Solve" $goal $steps $state))
     (map-atom $answers $a
       (case $a ((("Found" $p) $p) ($bad (search:fail $bad)))))))

; Follow a plan up to the end of the observation list. The last item
; is the next requested action, a terminal observation or Unexpected.
(= (search:run $rules $plan $observations)
   (case (search:one $rules ("Next" $plan))
     ((("Done" $out) (if (== $observations ()) ($out) (("Unexpected"))))
      (("Need" $a)
       (if (== $observations ()) ($a)
         (case (search:one $rules ("Observe" $plan (car-atom $observations)))
           ((("Found" $q) (cons-atom $a (search:run $rules $q (cdr-atom $observations))))
            (NoMove (("Unexpected")))
            ($bad (search:fail $bad))))))
      ($bad (search:fail $bad)))))

(= (search:show $label $rules $plans $observations)
   (let* (($traces (map-atom $plans $p (search:run $rules $p $observations)))
          ($paths (map-atom (unique-atom $traces) $trace
                    (str:join " -> " (map-atom $trace $step (car-atom $step))))))
     (system:write stdout (str:join "" ($label (if (== $paths ()) "no plan"
       (str:join " or " (sort-atom $paths))) "\n")))))

; An identical failed test calls for different actions under the two goals.
!(let* (($r (search:load "Dojo"))
        ($one ("Succ" ("Zero"))) ($two ("Succ" $one))
        ($grade (search:solve $r ("Score") $one ("Start")))
        ($short (search:solve $r ("Diagnose") $one ("Start")))
        ($plans (search:solve $r ("Diagnose") $two ("Start"))))
   (progn
     (search:show "Score, failed test       " $r $grade (("Failed")))
     (println! (DiagnosesWithinOneMove (size-atom $short)))
     (println! (DiagnosticPlans $plans))
     (search:show "Diagnose, passed test    " $r $plans (("Delivered")))
     (search:show "Diagnose, failed test    " $r $plans (("Failed")))
     (search:show "Working draft            " $r $plans (("Failed") ("WorkingDraft")))
     (search:show "No passing draft         " $r $plans (("Failed") ("NoPassingDraft")))))

; Preserve both plans even when they request the same next action.
!(let* (($r (search:load "Delivery"))
        ($two ("Succ" ("Succ" ("Zero")))) ($three ("Succ" $two))
        ($resolve (search:solve $r ("Resolve") $three ("Pending")))
        ($return (search:solve $r ("Return") $three ("Pending")))
        ($short (search:solve $r ("Return") $two ("Pending"))))
   (progn
     (println! (GuaranteedResolution (size-atom $resolve)))
     (println! (ReturnWithinTwoMoves (size-atom $short)))
     (println! (ReturnWithinThreeMoves (size-atom $return)))
     (search:show "First action             " $r $return ())
     (search:show "Already settled          " $r $return (("Settled")))
     (search:show "Fresh grant              " $r $return (("Ready") ("Settled")))
     (search:show "Unclear after sending    " $r $return (("Ready") ("Unclear") ("Review")))
     (search:show "Unclear after inspection " $r $return (("Unclear")))))
