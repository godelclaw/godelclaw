; A checked task can pause without releasing focus. This is the host's
; KeepTask rule, applied after Iter chooses a boundary.
!(include "Iter.metta")

(: keep-task (Definition (Pi d Decision Decision)
  (fn d (IndG Decision (Params) (fn x Decision)
    (Cases (Case Boundary (fn pace (fn next (fn reset (Boundary pace Off reset))))))
    (Indices) d))))

; A declaration anywhere in the retained calls still pauses the loop.
(: checked-nop (Definition
  (Pi before Batch (Pi after Batch (Pi full Bit
    (Id Decision (Ref keep-task (Ref decide (Ref append (Add before On) after) full))
                 (Boundary Rest Off On)))))
  (fn before (fn after (fn full
    (Ref cong Decision Decision (Ref keep-task)
      (Ref decide (Ref append (Add before On) after) full) (Boundary Rest On On)
      (Ref nop-anywhere before after full)))))))

; At the limit the observed boundary alone cannot distinguish the two causes.
(: checked-limit (Definition
  (Pi xs Batch (Id Decision (Ref keep-task (Ref decide xs On)) (Boundary Rest Off On)))
  (fn xs (IndG Bit (Params)
    (fn seen (Id Decision (Ref keep-task (Ref finish seen On)) (Boundary Rest Off On)))
    (Cases (Case Off (Refl (Boundary Rest Off On))) (Case On (Refl (Boundary Rest Off On))))
    (Indices) (Ref scan xs Off)))))

!(map-atom (checked-nop checked-limit) $law (verify $law))
