!(import! &self (library lib_import))
!(import! &self ./lib_mettaclaw)
!(import! &self ./tests/scripted_provider.metta)
(= (assertEqual $a $b) (assert (== $a $b)))

;; A command runs but its batch fails before its result is reported, so its
;; outcome is unknown. The next turn still asks the model; the action stays
;; uncertain, with no receipt and never observed, and it is not run again.
!(scripted:answer 1 "((shell \"printf UNKNOWN_OUTCOME_WITNESS\"))")
!(scripted:answer 2 "((help shell))")

(= (uncertain-probe:report $ticket $payload)
   (if (== (scripted:calls) 1) (Error turn:report forced-before-result) (uncertain-probe:real-report $ticket $payload)))
(= (uncertain-probe:rows $rows)
   (map-atom $rows $row
     (case $row (((action $t $r $serial $tool $cmd $status $obs $rc $pay) ($serial $status $obs $rc)) ($other-row none)))))

!(initMemory)
!(configure commchannel telegram)
!(let* (($saved (collapse (match &self (= (turn:report $t $p) $body) (add-atom &self (= (uncertain-probe:real-report $t $p) $body)))))
        ($removed (collapse (match &self (= (turn:report $t $p) $body) (remove-atom &self (= (turn:report $t $p) $body)))))
        ($added (add-atom &self (= (turn:report $t $p) (uncertain-probe:report $t $p))))
        ($mode (loop-mode:set "godelclaw"))
        ($initial (initLoop))
        ($first (process-step $initial (turnProcess (process-periphery $initial))))
        ($actions1 (uncertain-probe:rows (state:ledger "actions" ("all"))))
        ($second (process-step $first (turnProcess (process-periphery $first))))
        ($actions2 (uncertain-probe:rows (state:ledger "actions" ("all"))))
        ($c1 (assertEqual $actions1 ((0 "uncertain" 0 none))))
        ($c2 (assertEqual (scripted:calls) 2))
        ($c3 (assertEqual (car-atom $actions2) (0 "uncertain" 0 none)))
        ($c4 (assertEqual (size-atom $actions2) 2))
        ($c5 (assertEqual (index-atom (index-atom $actions2 1) 1) "returned")))
   (println! UNCERTAIN_ACTION_RETAINED_OK))
