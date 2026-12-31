; The countdown is the number of unpaused autonomous turns still
; available. A limit of 50 starts at 49. Zero means pause on this turn.
!(include "Iter.metta")

(: due (Definition (Pi input Bit (Pi left Nat Bit))
  (fn input (fn left
    (IndG Bit (Params) (fn b Bit)
      (Cases
        (Case Off (IndG Nat (Params) (fn k Nat Bit)
          (Cases (Case zero On) (Case succ (fn n (fn ih Off)))) (Indices) left))
        (Case On Off))
      (Indices) input)))))

; Input prevents the old clock from firing. It cannot suppress the
; declaration that arrives later in the retained calls of this turn.
(: pace (Definition (Pi input Bit (Pi left Nat (Pi seen Bit Decision)))
  (fn input (fn left (fn seen (Ref finish seen (Ref due input left)))))))
(: direct-turn (Definition
  (Pi left Nat (Pi seen Bit (Id Decision (Ref pace On left seen) (Ref finish seen Off))))
  (fn left (fn seen (Refl (Ref finish seen Off))))))
(: nop-on-any-turn (Definition
  (Pi input Bit (Pi left Nat
    (Id Decision (Ref pace input left On) (Boundary Rest On On))))
  (fn input (fn left (Refl (Boundary Rest On On))))))
(: same-turn (Definition
  (Pi left Nat (Pi before Batch (Pi after Batch
    (Id Decision (Ref decide (Ref append (Add before On) after) (Ref due On left))
                 (Boundary Rest On On)))))
  (fn left (fn before (fn after (Ref nop-anywhere before after (Ref due On left)))))))

; Pointwise interpretation of the sets in IterSets.metta. Membership
; in the wait set is the union of the nop bit and the clock still due.
; Only the nop bit determines membership in the fresh-burst set.
(: waited (Definition (Pi d Decision Bit)
  (fn d (IndG Decision (Params) (fn z Bit)
    (Cases (Case Boundary (fn speed (fn next (fn reset
      (IndG Speed (Params) (fn s Bit) (Cases (Case Fast Off) (Case Rest On))
        (Indices) speed))))))
    (Indices) d))))
(: Marks (Definition (Pi d Decision (Pi seen Bit (Pi clock Bit (Sort 0))))
  (fn d (fn seen (fn clock
    (Sigma pause (Id Bit (Ref waited d) (Ref tally clock seen))
      (Id Bit (Ref fresh d) seen)))))))
(: finish-marks (Definition
  (Pi seen Bit (Pi clock Bit (Ref Marks (Ref finish seen clock) seen clock)))
  (fn seen (fn clock
    (IndG Bit (Params) (fn b (Ref Marks (Ref finish b clock) b clock))
      (Cases
        (Case Off (IndG Bit (Params) (fn c (Ref Marks (Ref finish Off c) Off c))
          (Cases (Case Off (Pair (Refl Off) (Refl Off)))
                 (Case On (Pair (Refl On) (Refl Off)))) (Indices) clock))
        (Case On (Pair (Refl On) (Refl On))))
      (Indices) seen)))))
(: turn-marks (Definition
  (Pi input Bit (Pi left Nat (Pi seen Bit
    (Ref Marks (Ref pace input left seen) seen (Ref due input left)))))
  (fn input (fn left (fn seen (Ref finish-marks seen (Ref due input left)))))))

; A user turn or a nop resets the counter. Otherwise consume one
; available unpaused turn, resetting when the countdown expires.
(: tick (Definition (Pi full Nat (Pi left Nat (Pi reset Bit Nat)))
  (fn full (fn left (fn reset
    (IndG Bit (Params) (fn b Nat)
      (Cases
        (Case Off (IndG Nat (Params) (fn k Nat Nat)
          (Cases (Case zero full) (Case succ (fn n (fn ih n)))) (Indices) left))
        (Case On full))
      (Indices) reset))))))
(: remaining (Definition
  (Pi full Nat (Pi left Nat (Pi input Bit (Pi seen Bit Nat))))
  (fn full (fn left (fn input (fn seen
    (Ref tick full left (Ref tally input seen))))))))
(: input-resets (Definition
  (Pi full Nat (Pi left Nat (Pi seen Bit
    (Id Nat (Ref remaining full left On seen) full))))
  (fn full (fn left (fn seen
    (Ref cong Bit Nat (Ref tick full left) (Ref tally On seen) On
      (Ref stays-on (Add Empty seen))))))))

; A countdown starts at full and can only move down to zero.
(: Within (Inductive 1 (Pi full Nat (Pi left Nat (Sort 0)))
  (Constructors
    (AtTop (Pi full Nat (Within full full)))
    (OneLess (Pi full Nat (Pi n Nat (Pi w (Within full (succ n)) (Within full n))))))))
(: bounded-tick (Definition
  (Pi full Nat (Pi left Nat (Pi reset Bit
    (Pi prior (Within full left) (Within full (Ref tick full left reset))))))
  (fn full (fn left (fn reset
    (IndG Bit (Params)
      (fn b (Pi prior (Within full left) (Within full (Ref tick full left b))))
      (Cases
        (Case Off
          (IndG Nat (Params)
            (fn n Nat (Pi w (Within full n) (Within full (Ref tick full n Off))))
            (Cases (Case zero (fn w (AtTop full)))
                   (Case succ (fn n (fn ih (fn w (OneLess full n w))))))
            (Indices) left))
        (Case On (fn prior (AtTop full))))
      (Indices) reset))))))
(: bounded-clock (Definition
  (Pi full Nat (Pi left Nat (Pi input Bit (Pi seen Bit
    (Pi w (Within full left) (Within full (Ref remaining full left input seen)))))))
  (fn full (fn left (fn input (fn seen
    (Ref bounded-tick full left (Ref tally input seen))))))))

; The index counts the exact number of fast turns before the wait.
; Each constructor checks both the decision and the next counter.
(: UntilRest (Inductive 1 (Pi full Nat (Pi left Nat (Sort 0)))
  (Constructors
    (WaitNow (Pi full Nat
      (Pi pause (Id Decision (Ref pace Off zero Off) (Boundary Rest Off On))
        (Pi reset (Id Nat (Ref remaining full zero Off Off) full)
          (UntilRest full zero)))))
    (KeepGoing (Pi full Nat (Pi n Nat
      (Pi fast (Id Decision (Ref pace Off (succ n) Off) (Boundary Fast Off Off))
        (Pi next (Id Nat (Ref remaining full (succ n) Off Off) n)
          (Pi tail (UntilRest full n) (UntilRest full (succ n)))))))))))
(: bounded-fast-run (Definition
  (Pi full Nat (Pi left Nat (UntilRest full left)))
  (fn full (fn left
    (IndG Nat (Params) (fn n Nat (UntilRest full n))
      (Cases
        (Case zero (WaitNow full (Refl (Boundary Rest Off On)) (Refl full)))
        (Case succ (fn n (fn ih
          (KeepGoing full n (Refl (Boundary Fast Off Off)) (Refl n) ih)))))
      (Indices) left)))))

!(map-atom (direct-turn nop-on-any-turn same-turn turn-marks input-resets bounded-clock bounded-fast-run)
    $law (verify $law))
!(type:normal (Ref pace On 0 On))
!(type:normal (Ref pace Off 0 Off))
!(type:normal (Ref pace On 0 Off))
