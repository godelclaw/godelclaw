; Caps apply to ordered occurrences. An omitted suffix witnesses what
; would be lost if the cap were applied before a search for a nop.
!(include "Rows.metta")
!(include "Counting.metta")

(: cap-bound (Definition
  (Pi A (Sort 0) (Pi k Nat (Pi xs (History A)
    (AtMost (Ref hlen A (Ref htake A k xs)) k))))
  (fn A (fn k
    (IndG Nat (Params)
      (fn n Nat (Pi xs (History A) (AtMost (Ref hlen A (Ref htake A n xs)) n)))
      (Cases (Case zero (fn xs (Floor zero)))
        (Case succ (fn n (fn ih (fn xs
          (IndG History (Params A)
            (fn ys (AtMost (Ref hlen A (Ref htake A (succ n) ys)) (succ n)))
            (Cases (Case End (Floor (succ n)))
              (Case Message (fn x (fn t (fn rec
                (LiftBound (Ref hlen A (Ref htake A n t)) n (App ih t))))))
              (Case Result (fn x (fn t (fn rec
                (LiftBound (Ref hlen A (Ref htake A n t)) n (App ih t)))))))
            (Indices) xs))))))
      (Indices) k)))))

(: cat-length (Definition
  (Pi A (Sort 0) (Pi xs (History A) (Pi ys (History A)
    (Id Nat (Ref hlen A (Ref hcat A xs ys)) (+ (Ref hlen A xs) (Ref hlen A ys))))))
  (fn A (fn xs (fn ys
    (IndG History (Params A)
      (fn zs (Id Nat (Ref hlen A (Ref hcat A zs ys)) (+ (Ref hlen A zs) (Ref hlen A ys))))
      (Cases (Case End (Refl (Ref hlen A ys)))
        (Case Message (fn x (fn t (fn ih
          (Ref cong Nat Nat (fn n (succ n)) (Ref hlen A (Ref hcat A t ys))
            (+ (Ref hlen A t) (Ref hlen A ys)) ih)))))
        (Case Result (fn x (fn t (fn ih
          (Ref cong Nat Nat (fn n (succ n)) (Ref hlen A (Ref hcat A t ys))
            (+ (Ref hlen A t) (Ref hlen A ys)) ih))))))
      (Indices) xs))))))

(: conserved (Definition
  (Pi A (Sort 0) (Pi k Nat (Pi xs (History A)
    (Id Nat (+ (Ref hlen A (Ref htake A k xs)) (Ref hlen A (Ref hdrop A k xs)))
            (Ref hlen A xs)))))
  (fn A (fn k (fn xs
    (Ref trans Nat
      (+ (Ref hlen A (Ref htake A k xs)) (Ref hlen A (Ref hdrop A k xs)))
      (Ref hlen A (Ref hcat A (Ref htake A k xs) (Ref hdrop A k xs))) (Ref hlen A xs)
      (Ref sym Nat (Ref hlen A (Ref hcat A (Ref htake A k xs) (Ref hdrop A k xs)))
        (+ (Ref hlen A (Ref htake A k xs)) (Ref hlen A (Ref hdrop A k xs)))
        (Ref cat-length A (Ref htake A k xs) (Ref hdrop A k xs)))
      (Ref cong (History A) Nat (Ref hlen A)
        (Ref hcat A (Ref htake A k xs) (Ref hdrop A k xs)) xs
        (Ref partition-rows A k xs))))))))

; A shorter cut cannot regain discarded rows. The stronger lemma
; lets the streaming proof retain more rows than the next read needs.
(: smaller-cut (Definition
  (Pi A (Sort 0) (Pi n Nat (Pi m Nat (Pi w (AtMost n m) (Pi xs (History A)
    (Id (History A) (Ref htake A n (Ref htake A m xs)) (Ref htake A n xs)))))))
  (fn A (fn n (fn m (fn w
    (IndG AtMost (Params)
      (fn i (fn j (fn e (Pi xs (History A)
        (Id (History A) (Ref htake A i (Ref htake A j xs)) (Ref htake A i xs))))))
      (Cases (Case Floor (fn j (fn xs (Refl (End A)))))
        (Case LiftBound (fn i (fn j (fn e (fn ih (fn xs
          (IndG History (Params A)
            (fn ys (Id (History A) (Ref htake A (succ i) (Ref htake A (succ j) ys))
                                   (Ref htake A (succ i) ys)))
            (Cases (Case End (Refl (End A)))
              (Case Message (fn x (fn t (fn rec
                (Ref cong (History A) (History A) (fn z (Message A x z))
                  (Ref htake A i (Ref htake A j t)) (Ref htake A i t) (App ih t))))))
              (Case Result (fn x (fn t (fn rec
                (Ref cong (History A) (History A) (fn z (Result A x z))
                  (Ref htake A i (Ref htake A j t)) (Ref htake A i t) (App ih t)))))))
            (Indices) xs))))))))
      (Indices n m) w)))))))

(: no-omission (Definition
  (Pi A (Sort 0) (Pi n Nat (Pi m Nat (Pi w (AtMost n m) (Pi xs (History A)
    (Pi e (Id (History A) (Ref hdrop A n xs) (End A))
      (Id (History A) (Ref hdrop A m xs) (End A))))))))
  (fn A (fn n (fn m (fn w
    (IndG AtMost (Params)
      (fn i (fn j (fn e (Pi xs (History A)
        (Pi empty (Id (History A) (Ref hdrop A i xs) (End A))
          (Id (History A) (Ref hdrop A j xs) (End A)))))))
      (Cases
        (Case Floor (fn j (fn xs (fn empty
          (Ref trans (History A) (Ref hdrop A j xs) (Ref hdrop A j (End A)) (End A)
            (Ref cong (History A) (History A) (Ref hdrop A j) xs (End A) empty)
            (Ref drop-empty A j))))))
        (Case LiftBound (fn i (fn j (fn e (fn ih (fn xs (App ih (Ref htail A xs)))))))))
      (Indices n m) w)))))))

(: drop-all (Definition
  (Pi A (Sort 0) (Pi xs (History A)
     (Id (History A) (Ref hdrop A (Ref hlen A xs) xs) (End A))))
  (fn A (fn xs
    (IndG History (Params A)
      (fn ys (Id (History A) (Ref hdrop A (Ref hlen A ys) ys) (End A)))
      (Cases (Case End (Refl (End A))) (Case Message (fn x (fn t (fn ih ih))))
             (Case Result (fn x (fn t (fn ih ih)))))
      (Indices) xs)))))

(: fits-no-omission (Definition
  (Pi A (Sort 0) (Pi k Nat (Pi xs (History A) (Pi w (AtMost (Ref hlen A xs) k)
    (Id (History A) (Ref hdrop A k xs) (End A))))))
  (fn A (fn k (fn xs (fn w
    (Ref no-omission A (Ref hlen A xs) k w xs (Ref drop-all A xs))))))))

(: cat-empty (Definition
  (Pi A (Sort 0) (Pi xs (History A)
    (Id (History A) (Ref hcat A xs (End A)) xs)))
  (fn A (fn xs
    (IndG History (Params A)
      (fn ys (Id (History A) (Ref hcat A ys (End A)) ys))
      (Cases (Case End (Refl (End A)))
        (Case Message (fn x (fn t (fn ih
          (Ref cong (History A) (History A) (fn z (Message A x z))
             (Ref hcat A t (End A)) t ih)))))
        (Case Result (fn x (fn t (fn ih
          (Ref cong (History A) (History A) (fn z (Result A x z))
             (Ref hcat A t (End A)) t ih))))))
      (Indices) xs)))))

(: no-omission-fits (Definition
  (Pi A (Sort 0) (Pi k Nat (Pi xs (History A)
    (Pi e (Id (History A) (Ref hdrop A k xs) (End A))
      (AtMost (Ref hlen A xs) k)))))
  (fn A (fn k (fn xs (fn e
    (J (History A) (Ref htake A k xs)
      (fn ys (History A) (fn p (Id (History A) (Ref htake A k xs) ys)
        (AtMost (Ref hlen A ys) k)))
      (Ref cap-bound A k xs) xs
      (Ref trans (History A)
        (Ref htake A k xs) (Ref hcat A (Ref htake A k xs) (Ref hdrop A k xs)) xs
        (Ref sym (History A)
          (Ref hcat A (Ref htake A k xs) (Ref hdrop A k xs)) (Ref htake A k xs)
          (Ref trans (History A)
            (Ref hcat A (Ref htake A k xs) (Ref hdrop A k xs))
            (Ref hcat A (Ref htake A k xs) (End A)) (Ref htake A k xs)
            (Ref cong (History A) (History A) (Ref hcat A (Ref htake A k xs))
              (Ref hdrop A k xs) (End A) e)
            (Ref cat-empty A (Ref htake A k xs))))
        (Ref partition-rows A k xs)))))))))

!(map-atom (cap-bound conserved smaller-cut fits-no-omission no-omission-fits) $law (verify $law))
