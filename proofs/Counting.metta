; Shared by the evidence counts, the prefix cap and the history window.
!(include "Iter.metta")

(: plus-next (Definition
  (Pi y Nat (Pi n Nat (Id Nat (+ y (succ n)) (succ (+ y n)))))
  (fn y (fn n
    (IndG Nat (Params) (fn i Nat (Id Nat (+ i (succ n)) (succ (+ i n))))
      (Cases (Case zero (Refl (succ n)))
        (Case succ (fn i (fn ih
          (Ref cong Nat Nat (fn z (succ z)) (+ i (succ n)) (succ (+ i n)) ih)))))
      (Indices) y)))))

(: plus-none (Definition
  (Pi n Nat (Id Nat (+ n zero) n))
  (fn n (IndG Nat (Params) (fn i Nat (Id Nat (+ i zero) i))
    (Cases (Case zero (Refl zero))
      (Case succ (fn i (fn ih (Ref cong Nat Nat (fn z (succ z)) (+ i zero) i ih)))))
    (Indices) n))))
(: swap-counts (Definition
  (Pi m Nat (Pi n Nat (Id Nat (+ m n) (+ n m))))
  (fn m (fn n
    (IndG Nat (Params)
      (fn i Nat (Id Nat (+ i n) (+ n i)))
      (Cases (Case zero (Ref sym Nat (+ n zero) n (Ref plus-none n)))
        (Case succ (fn i (fn ih
          (Ref trans Nat (succ (+ i n)) (succ (+ n i)) (+ n (succ i))
            (Ref cong Nat Nat (fn z (succ z)) (+ i n) (+ n i) ih)
            (Ref sym Nat (+ n (succ i)) (succ (+ n i)) (Ref plus-next n i)))))))
      (Indices) m)))))

(: AtMost (Inductive 0 (Pi n Nat (Pi m Nat (Sort 0)))
  (Constructors
    (Floor (Pi m Nat (AtMost zero m)))
    (LiftBound (Pi n Nat (Pi m Nat (Pi e (AtMost n m) (AtMost (succ n) (succ m)))))))))

(: fits (Definition (Pi k Nat (AtMost k k))
  (fn k
    (IndG Nat (Params) (fn n Nat (AtMost n n))
      (Cases (Case zero (Floor zero))
        (Case succ (fn n (fn ih (LiftBound n n ih)))))
      (Indices) k))))

(: raise-cap (Definition
  (Pi n Nat (Pi m Nat (Pi e (AtMost n m) (AtMost n (succ m)))))
  (fn n (fn m (fn e
    (IndG AtMost (Params)
      (fn i (fn j (fn w (AtMost i (succ j)))))
      (Cases (Case Floor (fn j (Floor (succ j))))
        (Case LiftBound (fn i (fn j (fn w (fn ih (LiftBound i (succ j) ih)))))))
      (Indices n m) e))))))

(: previous (Definition (Pi n Nat Nat)
  (fn n (IndG Nat (Params) (fn i Nat Nat)
    (Cases (Case zero zero) (Case succ (fn i (fn ih i)))) (Indices) n))))
(: predecessor-bound (Definition
  (Pi n Nat (Pi k Nat (Pi w (AtMost n k) (AtMost (Ref previous n) k))))
  (fn n (fn k (fn w
    (IndG AtMost (Params)
      (fn i (fn j (fn e (AtMost (Ref previous i) j))))
      (Cases (Case Floor (fn j (Floor j)))
        (Case LiftBound (fn i (fn j (fn e (fn rec (Ref raise-cap i j e)))))))
      (Indices n k) w))))))

!(map-atom (plus-next swap-counts fits raise-cap predecessor-bound) $law (verify $law))
