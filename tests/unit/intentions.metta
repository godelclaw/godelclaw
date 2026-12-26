!(import! &self ../native_test_support.metta)
!(import! &self ../../modes/intent/intent.metta)
!(bind! &stops (new-space))

(= (plan:offer $case $action)
   (if (== $case denied) Refuse
     (if (and (== $case interrupt) (== $action ("Right")))
       Interrupt (Grant (timer:after 1)))))
(= (plan:read $case $action $answer)
   (case $case
     ((broken (Error read unknown))
      (ambiguous (superpose ((Observation ("Holds") a) (Observation ("Breaks") b))))
      (finished (Observation ("Done") $answer))
      (discovery (Observation ("Choice") $answer))
      ($other (Observation (if (is-alpha-member $case (wall interrupt)) ("Breaks") ("Holds")) $answer)))))
(= (plan:stopped $case (Stopped $why $plan $left $history))
   (let* (($actions (map-atom $history $entry (index-atom $entry 2)))
          ($ids (map-atom $history $entry (index-atom $entry 1)))
          ($distinct (== (size-atom (unique-atom $ids)) (size-atom $ids)))
          ($closed (map-atom $history $entry (index-atom (index-atom $entry 5) 2))))
     (add-atom &stops (End $case $why $left $actions $distinct $closed $plan))))
(= (plan:trial $rules $case)
   (intent:run $rules ("While" ("Here") ("Try" ("There" ("Here")) ("Ask") ("Ask")))
     (("Up") ("Right")) 2
     (|-> ($action) (plan:offer $case $action))
     (|-> ($action $result) (plan:read $case $action $result))
     (|-> ($record) (plan:stopped $case $record))))
(= (plan:observed $case)
   (collapse (match &stops (End $case $why $left $actions True $closed $_) ($why $left $actions $closed))))

(= (plan:residual $case)
   (collapse (match &stops (End $case $_ $_ $_ $_ $_ $plan) $plan)))

!(let $rules (intent:compile (nt:join (nt:required-env "TEST_REPOSITORY") "modes/intent/Plan.module") "Intent")
   (map-atom (wall clear interrupt denied discovery broken ambiguous finished) $case (plan:trial $rules $case)))
; IO may finish after the next top-level expression. Check the joint
; result when all eight continuations have returned, on any worker count.
!(await (transform &stops
   (, (read (End wall $_ $_ $_ $_ $_ $_)) (read (End clear $_ $_ $_ $_ $_ $_))
      (read (End interrupt $_ $_ $_ $_ $_ $_)) (read (End denied $_ $_ $_ $_ $_ $_))
      (read (End discovery $_ $_ $_ $_ $_ $_)) (read (End broken $_ $_ $_ $_ $_ $_))
      (read (End ambiguous $_ $_ $_ $_ $_ $_)) (read (End finished $_ $_ $_ $_ $_ $_)))
   (progn
      (nt:require wall-selects-the-other-branch
        (== (plan:observed wall) ((("Choice") 0 (("Up") ("Right")) (("Returned") ("Returned"))))))
      (nt:require each-repeat-spends-one-credit
        (== (plan:observed clear) ((("Budget") 0 (("Up") ("Up")) (("Returned") ("Returned"))))))
      (nt:require the-next-action-can-be-interrupted
        (== (plan:observed interrupt) ((("Interrupted") 1 (("Up")) (("Returned"))))))
      (nt:require refusal-spends-nothing (== (plan:observed denied) ((("Refused") 2 () ()))))
      (nt:require discovery-returns-with-credit (== (plan:observed discovery) ((("Choice") 1 (("Up")) (("Returned"))))))
      (nt:require a-lost-observation-never-repeats
        (== (plan:observed broken) ((("Lost") 1 (("Up")) (("Uncertain"))))))
      (nt:require ambiguous-evidence-does-not-choose
        (== (plan:observed ambiguous) (plan:observed broken)))
      (nt:require a-terminal-result-ends-the-plan
        (== (plan:observed finished) ((("Done") 1 (("Up")) (("Returned"))))))
      (nt:require actions-are-opaque-and-local
        (and (== (intent:lookup ("There" ("There" ("Here"))) (a b (run data))) (Selected (run data)))
        (== (intent:lookup ("There" ("Here")) (a)) missing)))
      (nt:require completed-or-uncertain-work-leaves-no-action-to-reissue
        (== (filter-atom (discovery broken ambiguous finished) $case
              (!= (plan:residual $case) (("Ask")))) ()))
      (nt:require an-interruption-before-issue-keeps-the-next-action
        (== (plan:residual interrupt) (("Try" ("There" ("Here")) ("Ask") ("Ask")))))
      (nt:all-ran 11)
      (println! UNIT_INTENTIONS_OK))))
