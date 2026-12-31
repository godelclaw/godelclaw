; The policy chooses how many rows to clean from the length after
; dropping orphan results. The recent suffix is outside this visit.
!(include "Cleanup.metta")

(: visit (Definition
  (Pi A (Sort 0) (Pi f (Pi x A A) (Pi g (Pi x A A)
    (Pi k Nat (Pi xs (History A) (History A))))))
  (fn A (fn f (fn g (fn k
    (IndG Nat (Params) (fn n Nat (Pi xs (History A) (History A)))
      (Cases (Case zero (fn xs xs))
        (Case succ (fn n (fn ih (fn xs
          (IndG History (Params A) (fn ys (History A))
            (Cases (Case End (End A))
              (Case Message (fn x (fn t (fn rec (Message A (App f x) (App ih t))))))
              (Case Result (fn x (fn t (fn rec (Result A (App g x) (App ih t)))))))
            (Indices) xs))))))
      (Indices) k)))))))

(: visit-split (Definition
  (Pi A (Sort 0) (Pi f (Pi x A A) (Pi g (Pi x A A)
    (Pi old (History A) (Pi recent (History A)
      (Id (History A)
        (Ref visit A f g (Ref hlen A old) (Ref hcat A old recent))
        (Ref cleanup A f g old recent)))))))
  (fn A (fn f (fn g (fn old (fn recent
    (IndG History (Params A)
      (fn ys (Id (History A)
        (Ref visit A f g (Ref hlen A ys) (Ref hcat A ys recent)) (Ref cleanup A f g ys recent)))
      (Cases (Case End (Refl recent))
        (Case Message (fn x (fn t (fn ih
          (Ref cong (History A) (History A) (fn z (Message A (App f x) z))
            (Ref visit A f g (Ref hlen A t) (Ref hcat A t recent))
            (Ref cleanup A f g t recent) ih)))))
        (Case Result (fn x (fn t (fn ih
          (Ref cong (History A) (History A) (fn z (Result A (App g x) z))
            (Ref visit A f g (Ref hlen A t) (Ref hcat A t recent))
            (Ref cleanup A f g t recent) ih))))))
      (Indices) old))))))))

(: visit-length (Definition
  (Pi A (Sort 0) (Pi f (Pi x A A) (Pi g (Pi x A A)
    (Pi k Nat (Pi xs (History A)
      (Id Nat (Ref hlen A (Ref visit A f g k xs)) (Ref hlen A xs)))))))
  (fn A (fn f (fn g (fn k
    (IndG Nat (Params)
      (fn n Nat (Pi xs (History A) (Id Nat (Ref hlen A (Ref visit A f g n xs)) (Ref hlen A xs))))
      (Cases (Case zero (fn xs (Refl (Ref hlen A xs))))
        (Case succ (fn n (fn ih (fn xs
          (IndG History (Params A)
            (fn ys (Id Nat (Ref hlen A (Ref visit A f g (succ n) ys)) (Ref hlen A ys)))
            (Cases (Case End (Refl zero))
              (Case Message (fn x (fn t (fn rec
                (Ref cong Nat Nat (fn i (succ i)) (Ref hlen A (Ref visit A f g n t))
                  (Ref hlen A t) (App ih t))))))
              (Case Result (fn x (fn t (fn rec
                (Ref cong Nat Nat (fn i (succ i)) (Ref hlen A (Ref visit A f g n t))
                  (Ref hlen A t) (App ih t)))))))
            (Indices) xs))))))
      (Indices) k)))))))

(: visit-twice (Definition
  (Pi A (Sort 0) (Pi f (Pi x A A) (Pi g (Pi x A A)
    (Pi pf (Pi x A (Id A (App f (App f x)) (App f x)))
      (Pi pg (Pi x A (Id A (App g (App g x)) (App g x)))
        (Pi k Nat (Pi xs (History A)
          (Id (History A) (Ref visit A f g k (Ref visit A f g k xs))
                          (Ref visit A f g k xs)))))))))
  (fn A (fn f (fn g (fn pf (fn pg (fn k
    (IndG Nat (Params)
      (fn n Nat (Pi xs (History A)
        (Id (History A) (Ref visit A f g n (Ref visit A f g n xs)) (Ref visit A f g n xs))))
      (Cases (Case zero (fn xs (Refl xs)))
        (Case succ (fn n (fn ih (fn xs
          (IndG History (Params A)
            (fn ys (Id (History A) (Ref visit A f g (succ n) (Ref visit A f g (succ n) ys))
                                   (Ref visit A f g (succ n) ys)))
            (Cases (Case End (Refl (End A)))
              (Case Message (fn x (fn t (fn rec
                (Ref congruent-row A (fn y (fn zs (Message A y zs)))
                  (App f (App f x)) (App f x)
                  (Ref visit A f g n (Ref visit A f g n t)) (Ref visit A f g n t)
                  (App pf x) (App ih t))))))
              (Case Result (fn x (fn t (fn rec
                (Ref congruent-row A (fn y (fn zs (Result A y zs)))
                  (App g (App g x)) (App g x)
                  (Ref visit A f g n (Ref visit A f g n t)) (Ref visit A f g n t)
                  (App pg x) (App ih t)))))))
            (Indices) xs))))))
      (Indices) k)))))))))

; A tool row skipped on startup cannot reappear at the front.
(: no-orphan (Definition
  (Pi A (Sort 0) (Pi f (Pi x A A) (Pi g (Pi x A A) (Pi k Nat (Pi xs (History A)
    (Id (History A) (Ref skip-tools A (Ref visit A f g k (Ref skip-tools A xs)))
                    (Ref visit A f g k (Ref skip-tools A xs))))))))
  (fn A (fn f (fn g (fn k
    (IndG Nat (Params)
      (fn n Nat (Pi xs (History A)
        (Id (History A) (Ref skip-tools A (Ref visit A f g n (Ref skip-tools A xs)))
                        (Ref visit A f g n (Ref skip-tools A xs)))))
      (Cases (Case zero (Ref strip-twice A))
        (Case succ (fn n (fn rec (fn xs
          (IndG History (Params A)
            (fn ys (Id (History A) (Ref skip-tools A (Ref visit A f g (succ n) (Ref skip-tools A ys)))
                                   (Ref visit A f g (succ n) (Ref skip-tools A ys))))
            (Cases (Case End (Refl (End A)))
              (Case Message (fn x (fn t (fn ih
                (Refl (Message A (App f x) (Ref visit A f g n t)))))))
              (Case Result (fn x (fn t (fn ih ih)))))
            (Indices) xs))))))
      (Indices) k)))))))

(: startup (Definition
  (Pi A (Sort 0) (Pi f (Pi x A A) (Pi g (Pi x A A)
    (Pi policy (Pi n Nat Nat) (Pi xs (History A) (History A))))))
  (fn A (fn f (fn g (fn policy (fn xs
    (Ref visit A f g (App policy (Ref hlen A (Ref skip-tools A xs))) (Ref skip-tools A xs)))))))))

; Remove the second strip, then use length preservation to recover
; the same cutoff. Only the last step needs idempotent cleaners.
(: restart (Definition
  (Pi A (Sort 0) (Pi f (Pi x A A) (Pi g (Pi x A A)
    (Pi pf (Pi x A (Id A (App f (App f x)) (App f x)))
      (Pi pg (Pi x A (Id A (App g (App g x)) (App g x)))
        (Pi policy (Pi n Nat Nat) (Pi k Nat (Pi xs (History A)
          (Pi cut (Id Nat (App policy (Ref hlen A (Ref skip-tools A xs))) k)
            (Id (History A)
              (Ref startup A f g policy (Ref visit A f g k (Ref skip-tools A xs)))
              (Ref visit A f g k (Ref skip-tools A xs))))))))))))
  (fn A (fn f (fn g (fn pf (fn pg (fn policy (fn k (fn xs (fn cut
    (Ref trans (History A)
      (Ref startup A f g policy (Ref visit A f g k (Ref skip-tools A xs)))
      (Ref visit A f g (App policy (Ref hlen A (Ref visit A f g k (Ref skip-tools A xs))))
        (Ref visit A f g k (Ref skip-tools A xs)))
      (Ref visit A f g k (Ref skip-tools A xs))
      (Ref cong (History A) (History A)
        (fn zs (Ref visit A f g (App policy (Ref hlen A zs)) zs))
        (Ref skip-tools A (Ref visit A f g k (Ref skip-tools A xs)))
        (Ref visit A f g k (Ref skip-tools A xs))
        (Ref no-orphan A f g k xs))
      (Ref trans (History A)
        (Ref visit A f g (App policy (Ref hlen A (Ref visit A f g k (Ref skip-tools A xs))))
          (Ref visit A f g k (Ref skip-tools A xs)))
        (Ref visit A f g k (Ref visit A f g k (Ref skip-tools A xs)))
        (Ref visit A f g k (Ref skip-tools A xs))
        (Ref cong Nat (History A) (fn n (Ref visit A f g n (Ref visit A f g k (Ref skip-tools A xs))))
          (App policy (Ref hlen A (Ref visit A f g k (Ref skip-tools A xs)))) k
          (Ref trans Nat (App policy (Ref hlen A (Ref visit A f g k (Ref skip-tools A xs))))
            (App policy (Ref hlen A (Ref skip-tools A xs))) k
            (Ref cong Nat Nat policy (Ref hlen A (Ref visit A f g k (Ref skip-tools A xs)))
              (Ref hlen A (Ref skip-tools A xs)) (Ref visit-length A f g k (Ref skip-tools A xs)))
            cut))
        (Ref visit-twice A f g pf pg k (Ref skip-tools A xs)))))))))))))))

(: startup-twice (Definition
  (Pi A (Sort 0) (Pi f (Pi x A A) (Pi g (Pi x A A)
    (Pi pf (Pi x A (Id A (App f (App f x)) (App f x)))
      (Pi pg (Pi x A (Id A (App g (App g x)) (App g x)))
        (Pi policy (Pi n Nat Nat) (Pi xs (History A)
          (Id (History A) (Ref startup A f g policy (Ref startup A f g policy xs))
                          (Ref startup A f g policy xs)))))))))
  (fn A (fn f (fn g (fn pf (fn pg (fn policy (fn xs
    (Ref restart A f g pf pg policy (App policy (Ref hlen A (Ref skip-tools A xs))) xs
      (Refl (App policy (Ref hlen A (Ref skip-tools A xs))))))))))))))

!(map-atom (visit-split visit-length visit-twice no-orphan startup-twice) $law (verify $law))
