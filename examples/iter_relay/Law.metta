; The same decision after ANY interruption of a retained batch.
; Earlier calls contribute just one bit. Finishing on the clock
; affects pace, but never changes which bit starts the next burst.
!(include "../../proofs/Iter.metta")

(: readback (Definition
  (Pi seen Bit (Pi full Bit (Id Bit (Ref fresh (Ref finish seen full)) seen)))
  (fn seen (fn full
    (IndG Bit (Params) (fn s (Id Bit (Ref fresh (Ref finish s full)) s))
      (Cases (Case Off
               (IndG Bit (Params) (fn f (Id Bit (Ref fresh (Ref finish Off f)) Off))
                 (Cases (Case Off (Refl Off)) (Case On (Refl Off))) (Indices) full))
             (Case On (Refl On)))
      (Indices) seen)))))

(: after-cut (Definition
  (Pi before Batch (Pi after Batch (Pi full Bit
    (Id Bit (Ref fresh (Ref decide (Ref append before after) full))
            (Ref scan after (Ref scan before Off))))))
  (fn before (fn after (fn full
    (Ref trans Bit (Ref fresh (Ref decide (Ref append before after) full))
       (Ref scan (Ref append before after) Off) (Ref scan after (Ref scan before Off))
       (Ref readback (Ref scan (Ref append before after) Off) full)
       (Ref resume before after Off)))))))

; A proof about the functions survives even if the executable changes.
; Compare each primitive and separately exercise the handoff through Save.
(= (primitives $a $b)
   (let* (((Normal Bit $mark) (type:normal (Ref tally $a $b)))
          ((Normal Decision $out) (type:normal (Ref finish $a $b))))
     (and (== (read-step (Tally $a $b)) (Burst $mark))
          (== (read-step (Finish $a $b)) $out))))
(= (handoff $named $full)
   (let* (((Normal Decision $out) (type:normal (Ref finish $named $full)))
          ($head (name $named)))
     (and (== (batch ($head) $full) $out)
          (== (batch ($head Other) $full) $out))))
(= (both $p) (and ($p Off) ($p On)))
(= (four $p) (both (fn a (both (fn b ($p a b))))))
(= (check-batch)
   (case (verify after-cut)
     (((Checked after-cut)
       (if (not (four primitives)) (Disagrees after-cut Primitives)
         (if (four handoff) (Supported after-cut) (Disagrees after-cut Handoff))))
      ($e (Unverified after-cut $e)))))
