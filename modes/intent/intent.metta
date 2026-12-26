; A plan is data. The owner offers a native request for one action.
; An observation can select a continuation, never supply new code.
!(import! &self (library tcalc_gslt_transform))
!(import! &self ../../src/reactor.metta)
!(import! &self (library list))
!(import! &self ../../src/iteration.metta)

(= (intent:compile $path $theory)
   (case (gslt:compile-transform $path $theory LNil)
     (((Compiled $_ $_ $rules) $rules)
      ($bad (Error intent:compile $bad)))))
(= (intent:step $rules $instruction)
   (case (tcalc:step $rules "step=one" ($instruction))
     ((($_ (successor $answer) (stepped (successors 1) (finished true))) $answer)
      ($bad (Error intent:step no-unique-successor)))))

; Ask again before every issue, including repeats. The allowance belongs to
; this invocation. Its owner still decides which operations it can grant.
(= (intent:run $rules $plan $actions $budget $offer $read $finish)
   (par (intent:next (Owner $rules $actions $offer $read $finish) $plan $budget ())))

(= (intent:lookup $key $actions)
   (if (== $actions ()) missing
     (case $key
       ((("Here") (Selected (car-atom $actions)))
        (("There" $next) (intent:lookup $next (cdr-atom $actions)))
        ($bad missing)))))
(= (intent:next $owner $plan $budget $log)
   (let (Owner $rules $actions $offer $_ $_) $owner
     (case (intent:step $rules ("Next" $plan))
       ((("Need" $key)
         (case (intent:lookup $key $actions)
           (((Selected $action)
             (if (<= $budget 0) (intent:end $owner ("Budget") $plan $budget $log)
               (case (collapse (catch ($offer $action)))
                 ((((Grant $request)) (intent:issue $owner $plan $budget $log $action $request))
                  ((Interrupt) (intent:end $owner ("Interrupted") $plan $budget $log))
                  ($other (intent:end $owner ("Refused") $plan $budget $log))))))
            (missing (intent:end $owner ("Invalid") $plan $budget $log)))))
        (("Return" $why) (intent:end $owner $why $plan $budget $log))
        ($bad (intent:end $owner ("Invalid") $plan $budget $log))))))

(= (intent:issue $owner $plan $budget $log $action $request)
   (case (iteration:reserve ("Tool") True $budget)
     (((Reserved $left $pending)
       (reactor:submit $request (|-> ($reply)
         (case $reply
           (((io:event $id $answer)
             (intent:report $owner $plan $left $log $action $pending $id $answer))
            ($refused (intent:end $owner ("Refused") $plan $budget $log)))))))
      ($empty (intent:end $owner ("Budget") $plan $budget $log)))))

; A missing or unreadable result is an uncertainty. It never means repeat.
(= (intent:report $owner $plan $left $log $action $pending $id $answer)
   (let* (((Owner $rules $_ $_ $read $_) $owner)
          ($observed (collapse (catch ($read $action $answer))))
          ((Observation $event $detail)
            (case $observed
              ((((Observation $signal $value))
                (if (is-alpha-member $signal (("Holds") ("Breaks") ("Choice") ("Done") ("Interrupted")))
                  (Observation $signal $value) (Observation ("Lost") $value)))
               ($unreadable (Observation ("Lost") $unreadable)))))
          ($verdict (if (== $event ("Lost")) ("Uncertain") ("Returned")))
          ((Transition ("Closed" ("Tool") $verdict) ("None") $record)
             (iteration:resolve ("Tool") $verdict $pending))
          ($history (cons-atom (Receipt $id $action $event $detail $record) $log)))
     ; Once an action has settled, the old plan is never a residual.
     ; A handoff carries its reason but has nothing left to issue.
     (case (intent:step $rules ("Observe" $plan $event))
       ((("Resume" $next) (par (intent:next $owner $next $left $history)))
        (("Return" $why) (intent:end $owner $why ("Ask") $left $history))
        ($invalid (intent:end $owner ("Invalid") ("Ask") $left $history))))))

(= (intent:end (Owner $_ $_ $_ $_ $finish) $why $plan $left $log)
   ($finish (Stopped $why $plan $left (list:reverse $log))))
