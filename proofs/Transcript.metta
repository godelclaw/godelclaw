; Here rows are most recent first, so take k is the last-k buffer.
; Both the buffer and each incoming chunk use this order.
!(include "Caps.metta")

(: feed (Definition
  (Pi A (Sort 0) (Pi k Nat (Pi buf (History A) (Pi new (History A) (History A)))))
  (fn A (fn k (fn buf (fn new (Ref htake A k (Ref hcat A new buf))))))))

(: feed-bounded (Definition
  (Pi A (Sort 0) (Pi k Nat (Pi buf (History A) (Pi new (History A)
    (AtMost (Ref hlen A (Ref feed A k buf new)) k)))))
  (fn A (fn k (fn buf (fn new (Ref cap-bound A k (Ref hcat A new buf))))))))

(: cat-assoc (Definition
  (Pi A (Sort 0) (Pi xs (History A) (Pi ys (History A) (Pi zs (History A)
    (Id (History A) (Ref hcat A xs (Ref hcat A ys zs)) (Ref hcat A (Ref hcat A xs ys) zs))))))
  (fn A (fn xs (fn ys (fn zs
    (IndG History (Params A)
      (fn t (Id (History A) (Ref hcat A t (Ref hcat A ys zs)) (Ref hcat A (Ref hcat A t ys) zs)))
      (Cases (Case End (Refl (Ref hcat A ys zs)))
        (Case Message (fn x (fn t (fn ih
          (Ref cong (History A) (History A) (fn z (Message A x z))
            (Ref hcat A t (Ref hcat A ys zs)) (Ref hcat A (Ref hcat A t ys) zs) ih)))))
        (Case Result (fn x (fn t (fn ih
          (Ref cong (History A) (History A) (fn z (Result A x z))
            (Ref hcat A t (Ref hcat A ys zs)) (Ref hcat A (Ref hcat A t ys) zs) ih))))))
      (Indices) xs)))))))

; Generalize over both capacities. Consuming a row of the incoming
; chunk decreases the available space, leaving the old cap unchanged.
(: CanDiscard (Definition
  (Pi A (Sort 0) (Pi old (History A) (Pi new (History A) (Sort 0))))
  (fn A (fn old (fn new
    (Pi n Nat (Pi m Nat (Pi w (AtMost n m)
      (Id (History A) (Ref feed A n (Ref htake A m old) new) (Ref feed A n old new))))))))))

(: discard-early (Definition
  (Pi A (Sort 0) (Pi old (History A) (Pi new (History A) (Ref CanDiscard A old new))))
  (fn A (fn old (fn new
    (IndG History (Params A)
      (fn zs (Ref CanDiscard A old zs))
      (Cases
        (Case End (fn n (fn m (fn w (Ref smaller-cut A n m w old)))))
        (Case Message (fn x (fn t (fn ih (fn n (fn m (fn w
          (IndG AtMost (Params)
            (fn i (fn j (fn e (Id (History A)
              (Ref feed A i (Ref htake A j old) (Message A x t))
              (Ref feed A i old (Message A x t))))))
            (Cases (Case Floor (fn j (Refl (End A))))
              (Case LiftBound (fn i (fn j (fn e (fn rec
                (Ref cong (History A) (History A) (fn z (Message A x z))
                  (Ref feed A i (Ref htake A (succ j) old) t) (Ref feed A i old t)
                  (App (App (App ih i) (succ j)) (Ref raise-cap i j e)))))))))
            (Indices n m) w))))))))
        (Case Result (fn x (fn t (fn ih (fn n (fn m (fn w
          (IndG AtMost (Params)
            (fn i (fn j (fn e (Id (History A)
              (Ref feed A i (Ref htake A j old) (Result A x t))
              (Ref feed A i old (Result A x t))))))
            (Cases (Case Floor (fn j (Refl (End A))))
              (Case LiftBound (fn i (fn j (fn e (fn rec
                (Ref cong (History A) (History A) (fn z (Result A x z))
                  (Ref feed A i (Ref htake A (succ j) old) t) (Ref feed A i old t)
                  (App (App (App ih i) (succ j)) (Ref raise-cap i j e)))))))))
            (Indices n m) w)))))))))
      (Indices) new))))))

; Feed a then b, or feed both at once. There is no assumption on
; chunk lengths, the initial buffer or the capacity, even when zero.
(: chunk-invariance (Definition
  (Pi A (Sort 0) (Pi k Nat (Pi buf (History A) (Pi a (History A) (Pi b (History A)
    (Id (History A)
      (Ref feed A k (Ref feed A k buf a) b)
      (Ref feed A k buf (Ref hcat A b a))))))))
  (fn A (fn k (fn buf (fn a (fn b
    (Ref trans (History A)
      (Ref feed A k (Ref feed A k buf a) b) (Ref feed A k (Ref hcat A a buf) b)
      (Ref feed A k buf (Ref hcat A b a))
      (Ref discard-early A (Ref hcat A a buf) b k k (Ref fits k))
      (Ref cong (History A) (History A) (Ref htake A k)
        (Ref hcat A b (Ref hcat A a buf)) (Ref hcat A (Ref hcat A b a) buf)
        (Ref cat-assoc A b a buf))))))))))

!(map-atom (feed-bounded discard-early chunk-invariance) $law (verify $law))
