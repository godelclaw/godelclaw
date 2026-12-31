; A cut is an occurrence count, never a search for a matching payload.
!(include "History.metta")
!(include "Iter.metta")

(: hlen (Definition (Pi A (Sort 0) (Pi xs (History A) Nat))
  (fn A (fn xs
    (IndG History (Params A) (fn ys Nat)
      (Cases (Case End zero)
        (Case Message (fn x (fn tail (fn ih (succ ih)))))
        (Case Result (fn x (fn tail (fn ih (succ ih))))))
      (Indices) xs)))))

(: hcat (Definition
  (Pi A (Sort 0) (Pi xs (History A) (Pi ys (History A) (History A))))
  (fn A (fn xs (fn ys
    (IndG History (Params A) (fn zs (History A))
      (Cases (Case End ys)
        (Case Message (fn x (fn tail (fn ih (Message A x ih)))))
        (Case Result (fn x (fn tail (fn ih (Result A x ih))))))
      (Indices) xs))))))

(: htail (Definition (Pi A (Sort 0) (Pi xs (History A) (History A)))
  (fn A (fn xs
    (IndG History (Params A) (fn ys (History A))
      (Cases (Case End (End A))
        (Case Message (fn x (fn tail (fn ih tail))))
        (Case Result (fn x (fn tail (fn ih tail)))))
      (Indices) xs)))))

(: hdrop (Definition
  (Pi A (Sort 0) (Pi k Nat (Pi xs (History A) (History A))))
  (fn A (fn k
    (IndG Nat (Params) (fn i Nat (Pi xs (History A) (History A)))
      (Cases (Case zero (fn xs xs))
        (Case succ (fn n (fn ih (fn xs (App ih (Ref htail A xs)))))))
      (Indices) k)))))

(: htake (Definition
  (Pi A (Sort 0) (Pi k Nat (Pi xs (History A) (History A))))
  (fn A (fn k
    (IndG Nat (Params) (fn i Nat (Pi xs (History A) (History A)))
      (Cases (Case zero (fn xs (End A)))
        (Case succ (fn n (fn prefix (fn xs
          (IndG History (Params A) (fn ys (History A))
            (Cases (Case End (End A))
              (Case Message (fn x (fn tail (fn ih (Message A x (App prefix tail))))))
              (Case Result (fn x (fn tail (fn ih (Result A x (App prefix tail)))))))
            (Indices) xs))))))
      (Indices) k)))))

; Checkpoint cancellation. Later partial work can contain arbitrary
; messages and results, including duplicates of committed ones.
(: recover (Definition
  (Pi A (Sort 0) (Pi saved (History A) (Pi later (History A)
    (Id (History A) (Ref htake A (Ref hlen A saved) (Ref hcat A saved later)) saved))))
  (fn A (fn saved (fn later
    (IndG History (Params A)
      (fn ys (Id (History A) (Ref htake A (Ref hlen A ys) (Ref hcat A ys later)) ys))
      (Cases (Case End (Refl (End A)))
        (Case Message (fn x (fn tail (fn ih
          (Ref cong (History A) (History A) (fn r (Message A x r))
            (Ref htake A (Ref hlen A tail) (Ref hcat A tail later)) tail ih)))))
        (Case Result (fn x (fn tail (fn ih
          (Ref cong (History A) (History A) (fn r (Result A x r))
            (Ref htake A (Ref hlen A tail) (Ref hcat A tail later)) tail ih))))))
      (Indices) saved))))))

(: leave-suffix (Definition
  (Pi A (Sort 0) (Pi first (History A) (Pi last (History A)
    (Id (History A) (Ref hdrop A (Ref hlen A first) (Ref hcat A first last)) last))))
  (fn A (fn first (fn last
    (IndG History (Params A)
      (fn ys (Id (History A) (Ref hdrop A (Ref hlen A ys) (Ref hcat A ys last)) last))
      (Cases (Case End (Refl last))
        (Case Message (fn x (fn tail (fn ih ih))))
        (Case Result (fn x (fn tail (fn ih ih)))))
      (Indices) first))))))

(: strip-twice (Definition
  (Pi A (Sort 0) (Pi xs (History A)
    (Id (History A) (Ref skip-tools A (Ref skip-tools A xs)) (Ref skip-tools A xs))))
  (fn A (fn xs
    (IndG History (Params A)
      (fn ys (Id (History A) (Ref skip-tools A (Ref skip-tools A ys)) (Ref skip-tools A ys)))
      (Cases (Case End (Refl (End A)))
        (Case Message (fn x (fn tail (fn ih (Refl (Message A x tail))))))
        (Case Result (fn x (fn tail (fn ih ih)))))
      (Indices) xs)))))

(: drop-empty (Definition
  (Pi A (Sort 0) (Pi k Nat (Id (History A) (Ref hdrop A k (End A)) (End A))))
  (fn A (fn k
    (IndG Nat (Params) (fn n Nat (Id (History A) (Ref hdrop A n (End A)) (End A)))
      (Cases (Case zero (Refl (End A))) (Case succ (fn n (fn ih ih))))
      (Indices) k)))))

; A cut partitions all the rows in order. Even a cut past the end is total.
(: partition-rows (Definition
  (Pi A (Sort 0) (Pi k Nat (Pi xs (History A)
    (Id (History A) (Ref hcat A (Ref htake A k xs) (Ref hdrop A k xs)) xs))))
  (fn A (fn k
    (IndG Nat (Params)
      (fn n Nat (Pi xs (History A)
        (Id (History A) (Ref hcat A (Ref htake A n xs) (Ref hdrop A n xs)) xs)))
      (Cases (Case zero (fn xs (Refl xs)))
        (Case succ (fn n (fn ih (fn xs
          (IndG History (Params A)
            (fn ys (Id (History A)
              (Ref hcat A (Ref htake A (succ n) ys) (Ref hdrop A (succ n) ys)) ys))
            (Cases
              (Case End (Ref drop-empty A n))
              (Case Message (fn x (fn t (fn rec
                (Ref cong (History A) (History A) (fn r (Message A x r))
                  (Ref hcat A (Ref htake A n t) (Ref hdrop A n t)) t (App ih t))))))
              (Case Result (fn x (fn t (fn rec
                (Ref cong (History A) (History A) (fn r (Result A x r))
                  (Ref hcat A (Ref htake A n t) (Ref hdrop A n t)) t (App ih t)))))))
            (Indices) xs))))))
      (Indices) k)))))

!(map-atom (exact-cut strip-twice recover leave-suffix partition-rows) $law (verify $law))
