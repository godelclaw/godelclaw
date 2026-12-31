; Resume a saved RunTools port under the receiving rules. The two
; inputs to the tally are the bit already seen and the next name.
; The end-of-batch rule applies the continuation that actually arrived.
!(include "Batches.metta")
!(include "Evidence.metta")
!(include "../../proofs/Iter.metta")

(= (review-step $input)
   (case (alternatives $input)
     ((((Replayed $output)) $output)
      ($_ Unknown))))

(= (tally-cell $state $input)
   (case (review-step (Tally $state $input))
     (((Burst On) On) ((Burst Off) Off) ($_ Unknown))))

(= (ending $k $state $full)
   (case (review-step (AfterTools $k $state $full))
     (((Boundary $speed $fresh $reset) (Boundary $speed $fresh $reset))
      ($_ Unknown))))

; Compare actual Invoke and Save events with the original dependent
; functions. These names are already inside the call cap.
(= (probe $k $seen $full $names)
   (let* (($batch (foldl-atom $names Empty $xs $x
                    (Add $xs (if (== $x Nop) On Off))))
          ((Normal Bit $end) (type:normal (Ref scan $batch $seen)))
          ((Normal Decision $expected) (type:normal (Ref finish $end $full)))
          ($actual (drain (invoke $names $seen $full $k Focus) $names)))
      (case $actual
        (((Boundary $p $b $c)
          (if (== $expected $actual) Same (Diff (cons-atom Suffix $names))))
         ($_ Unresolved)))))

(= (first-difference $k $seen $full)
   (foldl-atom (() (Other) (Nop) (Other Other) (Other Nop) (Nop Other) (Nop Nop))
     Same $prior $names
     (if (== $prior Same) (probe $k $seen $full $names) $prior)))

; No deterministic table can be read from a missing or competing row.
(= (at-clock $cells $k $full)
   (let* (($off (ending $k Off $full)) ($on (ending $k On $full)))
     (if (or (== $off Unknown) (== $on Unknown))
       (Unresolved $full)
       (Clock $full $cells $off $on
         (first-difference $k Off $full) (first-difference $k On $full)))))

; Suspend before the second result in a concrete two-call batch.
(= (pending)
   (advance (advance &collect (Retained (Nop Other) On)) (Result Recorded)))
(= (last-result $pending)
   (case (advance $pending (Result Recorded))
     (((Port (Save $speed $fresh $reset) (Ready $again Focus))
       (if (== $again $fresh) (Save $speed $fresh $reset) Invalid))
      ((Stopped $at (Result Recorded)) (if (== $at $pending) Stopped Invalid))
      ($_ Invalid))))

(= (compare-port (Port RunTools (Collect $k Focus)))
   (let $cells (Tally (tally-cell Off Off) (tally-cell Off On)
                      (tally-cell On Off) (tally-cell On On))
     (if (== (filter-atom $cells $x (== $x Unknown)) ())
       (Review (at-clock $cells $k Off) (at-clock $cells $k On))
       (Review (Unresolved Off) (Unresolved On)))))
