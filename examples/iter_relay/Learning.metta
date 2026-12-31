; Each Test asks this very machine for one step. A witness has to replay
; for the answer AND fail for the same answer with the fresh bit flipped.
(= (flip On) Off)
(= (flip Off) On)
(= (sample $name $full)
   (let $q (resumption $name $full)
     (case (candidates next $q)
       ((((Step (Boundary $pace $fresh $reset) $w))
         (let* (($id (index-atom &machine 1))
                ($yes (replay &machine $q (Boundary $pace $fresh $reset) $w))
                ($no (replay &machine $q (Boundary $pace (flip $fresh) $reset) $w)))
           (if (and (== (batch ((name $name)) $full) (Boundary $pace $fresh $reset))
                    (and (== $yes (Checked $id)) (== $no (Rejected article))))
               (Row $name $full $pace $fresh) (Inconclusive $yes $no))))
        ($bad (Inconclusive $bad))))))

; Project before prediction. The last field is reserved for scoring.
(= (see NopSeen (Row $n $_ $_f $_p)) $n)
(= (see AtLimit (Row $_ $f $_s $_p)) $f)
(= (see Rested (Row $_ $_f $pace $_p)) (if (== $pace Rest) On Off))
(= (answer (Row $_ $_f $_s $truth)) $truth)
!(include "Views.metta")

; The scoring function sees the target. Each predictor receives only one bit.
(= (predict Keep $bit) $bit)
(= (predict Invert $bit) (flip $bit))
(= (hits $rule $lens $rows)
   (size-atom (filter-atom $rows $r
      (== (predict $rule (see $lens $r)) (answer $r)))))
(= (survivors $rows)
   (filter-atom (NopSeen AtLimit Rested) $field
     (== (hits Keep $field $rows) (size-atom $rows))))

; All four interventions, independent of how the evaluator orders them.
(= (trials) (amb (Test Off Off) (Test On On) (Test Off On) (Test On Off)))
(= (did (Test $n $f) $rows)
   (not (== () (filter-atom $rows $r (and (== (see NopSeen $r) $n) (== (see AtLimit $r) $f))))))
(= (remaining $rows)
   (filter-atom (answers:values (collapse (trials))) $q (not (did $q $rows))))

; Vary one input at a time after the two easy cases. The last query is
; reserved for a prediction. A tie stays a tie. Search order is immaterial.
(= (policy $rows)
   (case (remaining $rows)
     ((() (if (== 4 (size-atom $rows)) ((CheckLaw) (Report (survivors $rows))) ()))
      (((Test $n $f))
       (case (survivors $rows)
         ((($one) ((Predict $one $n $f)))
          ($many ((Test $n $f))))))
      ($open (if (== $rows ())
                (filter-atom $open $q (let (Test $n $f) $q (== $n $f)))
                (filter-atom $open $q (== $q (Test Off On))))))))

; Environment and observer have separate jobs. A checked Test measures a
; transition of the current controller without acting it out in the world.
(= (measured $n $f $rows $prediction)
   (case (sample $n $f)
     (((Row $a $b $p $y)
       (let* (($r (Row $a $b $p $y))
              ($test (case $prediction
                       ((None Measured)
                        ($lens (Prediction $lens (predict Keep (see $lens $r)) Actual $y))))))
         (Answer (Result $r) (Lab (cons-atom $r $rows) $test))))
      ($bad (Halt $bad)))))
(= (effect Poll (Lab $rows $how)) (Answer (Input (if (== $rows ()) User Quiet)) (Lab $rows $how)))
(= (effect (AskFor $d $hint) (Lab $rows $how))
   (let $calls (policy $rows)
      (if (== $calls ()) (Halt Incomplete)
          (Answer Calls (Plan $calls $rows $how)))))
(= (effect RunTools (Plan $calls $rows $how))
   (Answer (Retained $calls Off) (Lab $rows $how)))
(= (effect (Invoke (Test $n $f)) (Lab $rows $_))
   (measured $n $f $rows None))
(= (effect (Invoke (Predict $lens $n $f)) (Lab $rows $_))
   (measured $n $f $rows $lens))
(= (effect (Invoke (CheckLaw)) (Lab $rows $how))
   (let $result (check-batch)
     (Answer (Result $result) (Reviewed $rows $how $result))))
(= (effect (Invoke (Report $rules)) (Reviewed $rows $how $result))
   (Answer (Result Recorded) (Record $rules $rows $how $result)))
(= (effect (Save $speed $fresh $reset) $memory) (Answer Saved $memory))
(= (effect Poll (Record $rules $rows $how $result))
   (Conclusion $rules $how $result (Verified $rows)
     (Initial (survivors (filter-atom $rows $r (== (see NopSeen $r) (see AtLimit $r)))))
     (Sufficient (NopSeen (enough (NopSeen) $rows)) (AtLimit (enough (AtLimit) $rows))
                 (Rested (enough (Rested) $rows)) (Empty (enough () $rows)))
     (Hits (NopSeen (hits Keep NopSeen $rows)) (AtLimit (hits Keep AtLimit $rows))
           (Rested (hits Keep Rested $rows)) (InvertedNop (hits Invert NopSeen $rows)))))

; Every reply to a port is fed back to the same loop. Fuel exhaustion
; returns the continuation without fabricating a conclusion.
(= (run $port $facts $fuel)
   (if (== $fuel 0) (Suspended $port $facts)
     (case $port
       (((Port $op $state)
         (case (effect $op $facts)
           (((Answer $event $updated) (run (advance $port $event) $updated (- $fuel 1)))
            ($terminal $terminal))))
        ($bad (Halt $bad))))))
