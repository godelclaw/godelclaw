; Once the count threshold is reached, drop the excess from the
; front and remove orphan tool results. The separate byte or character
; budget can require an additional cut.
!(include "Pairing.metta")
!(include "Caps.metta")

(: strip-bound (Definition
  (Pi A (Sort 0) (Pi k Nat (Pi xs (History A)
    (Pi w (AtMost (Ref hlen A xs) k) (AtMost (Ref hlen A (Ref skip-tools A xs)) k)))))
  (fn A (fn k (fn xs
    (IndG History (Params A)
      (fn ys (Pi w (AtMost (Ref hlen A ys) k)
        (AtMost (Ref hlen A (Ref skip-tools A ys)) k)))
      (Cases
        (Case End (fn w w))
        (Case Message (fn x (fn t (fn ih (fn w w)))))
        (Case Result (fn x (fn t (fn ih (fn w
          (App ih (Ref predecessor-bound (succ (Ref hlen A t)) k w))))))))
      (Indices) xs))))))

(: tail-length (Definition
  (Pi A (Sort 0) (Pi xs (History A)
    (Id Nat (Ref hlen A (Ref htail A xs)) (Ref previous (Ref hlen A xs)))))
  (fn A (fn xs
    (IndG History (Params A)
      (fn ys (Id Nat (Ref hlen A (Ref htail A ys)) (Ref previous (Ref hlen A ys))))
      (Cases (Case End (Refl zero))
        (Case Message (fn x (fn t (fn ih (Refl (Ref hlen A t))))))
        (Case Result (fn x (fn t (fn ih (Refl (Ref hlen A t)))))))
      (Indices) xs)))))

(: suffix-length (Definition
  (Pi A (Sort 0) (Pi m Nat (Pi n Nat (Pi xs (History A)
    (Pi split (Id Nat (Ref hlen A xs) (+ m n))
      (Id Nat (Ref hlen A (Ref hdrop A m xs)) n))))))
  (fn A (fn m (fn n
    (IndG Nat (Params)
      (fn i Nat (Pi xs (History A) (Pi split (Id Nat (Ref hlen A xs) (+ i n))
        (Id Nat (Ref hlen A (Ref hdrop A i xs)) n))))
      (Cases (Case zero (fn xs (fn split split)))
        (Case succ (fn i (fn ih (fn xs (fn split
          (App (App ih (Ref htail A xs))
            (Ref trans Nat (Ref hlen A (Ref htail A xs)) (Ref previous (Ref hlen A xs)) (+ i n)
              (Ref tail-length A xs)
              (Ref cong Nat Nat (Ref previous) (Ref hlen A xs) (+ (succ i) n) split)))))))))
      (Indices) m))))))

; Dropping k rows from the head leaves exactly the number of rows
; to discard to keep the last k. No subtraction below zero is needed.
(: excess (Definition
  (Pi A (Sort 0) (Pi k Nat (Pi xs (History A) Nat)))
  (fn A (fn k (fn xs (Ref hlen A (Ref hdrop A k xs)))))))
(: trim (Definition
  (Pi A (Sort 0) (Pi k Nat (Pi xs (History A) (History A))))
  (fn A (fn k (fn xs (Ref skip-tools A (Ref hdrop A (Ref excess A k xs) xs)))))))

(: before-strip (Definition
  (Pi A (Sort 0) (Pi k Nat (Pi xs (History A)
    (Id Nat (Ref hlen A (Ref hdrop A (Ref excess A k xs) xs))
            (Ref hlen A (Ref htake A k xs))))))
  (fn A (fn k (fn xs
    (Ref suffix-length A (Ref excess A k xs) (Ref hlen A (Ref htake A k xs)) xs
      (Ref sym Nat (+ (Ref excess A k xs) (Ref hlen A (Ref htake A k xs))) (Ref hlen A xs)
        (Ref trans Nat (+ (Ref excess A k xs) (Ref hlen A (Ref htake A k xs)))
          (+ (Ref hlen A (Ref htake A k xs)) (Ref excess A k xs)) (Ref hlen A xs)
          (Ref swap-counts (Ref excess A k xs) (Ref hlen A (Ref htake A k xs)))
          (Ref conserved A k xs)))))))))

(: trim-bounded (Definition
  (Pi A (Sort 0) (Pi k Nat (Pi xs (History A)
    (AtMost (Ref hlen A (Ref trim A k xs)) k))))
  (fn A (fn k (fn xs
    (Ref strip-bound A k (Ref hdrop A (Ref excess A k xs) xs)
      (J Nat (Ref hlen A (Ref htake A k xs))
        (fn n Nat (fn eq (Id Nat (Ref hlen A (Ref htake A k xs)) n) (AtMost n k)))
        (Ref cap-bound A k xs) (Ref hlen A (Ref hdrop A (Ref excess A k xs) xs))
        (Ref sym Nat (Ref hlen A (Ref hdrop A (Ref excess A k xs) xs))
          (Ref hlen A (Ref htake A k xs)) (Ref before-strip A k xs)))))))))

(: trim-safe (Definition
  (Pi A (Sort 0) (Pi opens (Pi x A Bit) (Pi k Nat (Pi xs (History A)
    (Pi w (Paired A opens Off xs)
      (Paired A opens Off (Ref trim A k xs)))))))
  (fn A (fn opens (fn k (fn xs
    (Ref trim-paired A opens (Ref excess A k xs) Off xs)))))))

; A mathematical keep-last-zero loses all rows. The Python expression
; experience[-0:] instead returns every row, before other cuts.
(: trim-zero (Definition
  (Pi A (Sort 0) (Pi xs (History A) (Id (History A) (Ref trim A zero xs) (End A))))
  (fn A (fn xs
    (Ref cong (History A) (History A) (Ref skip-tools A)
      (Ref hdrop A (Ref hlen A xs) xs) (End A) (Ref drop-all A xs))))))

!(map-atom (before-strip trim-bounded trim-safe trim-zero) $law (verify $law))
