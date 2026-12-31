; A policy supplies independent transformations for ordinary messages
; and tool results. The chosen suffix stays outside both functions.
!(include "Pairing.metta")

(: map-rows (Definition
  (Pi A (Sort 0) (Pi B (Sort 0) (Pi f (Pi x A B) (Pi g (Pi x A B)
    (Pi xs (History A) (History B))))))
  (fn A (fn B (fn f (fn g (fn xs
    (IndG History (Params A) (fn ys (History B))
      (Cases (Case End (End B))
        (Case Message (fn x (fn tail (fn ih (Message B (App f x) ih)))))
        (Case Result (fn x (fn tail (fn ih (Result B (App g x) ih))))))
      (Indices) xs))))))))

(: count-map (Definition
  (Pi A (Sort 0) (Pi B (Sort 0) (Pi f (Pi x A B) (Pi g (Pi x A B)
    (Pi xs (History A)
      (Id Nat (Ref hlen B (Ref map-rows A B f g xs)) (Ref hlen A xs)))))))
  (fn A (fn B (fn f (fn g (fn xs
    (IndG History (Params A)
      (fn ys (Id Nat (Ref hlen B (Ref map-rows A B f g ys)) (Ref hlen A ys)))
      (Cases (Case End (Refl zero))
        (Case Message (fn x (fn t (fn ih
          (Ref cong Nat Nat (fn n (succ n)) (Ref hlen B (Ref map-rows A B f g t)) (Ref hlen A t) ih)))))
        (Case Result (fn x (fn t (fn ih
          (Ref cong Nat Nat (fn n (succ n)) (Ref hlen B (Ref map-rows A B f g t)) (Ref hlen A t) ih))))))
      (Indices) xs))))))))

(: cleanup (Definition
  (Pi A (Sort 0) (Pi f (Pi x A A) (Pi g (Pi x A A)
    (Pi old (History A) (Pi recent (History A) (History A))))))
  (fn A (fn f (fn g (fn old (fn recent
    (Ref hcat A (Ref map-rows A A f g old) recent))))))))

(: keep-recent (Definition
  (Pi A (Sort 0) (Pi f (Pi x A A) (Pi g (Pi x A A)
    (Pi old (History A) (Pi recent (History A)
      (Id (History A) (Ref hdrop A (Ref hlen A old) (Ref cleanup A f g old recent)) recent))))))
  (fn A (fn f (fn g (fn old (fn recent
    (Ref trans (History A)
      (Ref hdrop A (Ref hlen A old) (Ref cleanup A f g old recent))
      (Ref hdrop A (Ref hlen A (Ref map-rows A A f g old)) (Ref cleanup A f g old recent)) recent
      (Ref cong Nat (History A) (fn n (Ref hdrop A n (Ref cleanup A f g old recent)))
        (Ref hlen A old) (Ref hlen A (Ref map-rows A A f g old))
        (Ref sym Nat (Ref hlen A (Ref map-rows A A f g old)) (Ref hlen A old)
          (Ref count-map A A f g old)))
      (Ref leave-suffix A (Ref map-rows A A f g old) recent)))))))))

(: congruent-row (Definition
  (Pi A (Sort 0) (Pi put (Pi x A (Pi xs (History A) (History A)))
    (Pi x A (Pi y A (Pi xs (History A) (Pi ys (History A)
      (Pi p (Id A x y) (Pi q (Id (History A) xs ys)
        (Id (History A) (App (App put x) xs) (App (App put y) ys))))))))))
  (fn A (fn put (fn x (fn y (fn xs (fn ys (fn p (fn q
    (Ref trans (History A) (App (App put x) xs) (App (App put y) xs) (App (App put y) ys)
      (Ref cong A (History A) (fn z (App (App put z) xs)) x y p)
      (Ref cong (History A) (History A) (App put y) xs ys q))))))))))))

; Any role projection preserved by the two cleaners is preserved
; pointwise over the entire history, including positions and duplicates.
(: retain-projection (Definition
  (Pi A (Sort 0) (Pi B (Sort 0)
    (Pi f (Pi x A A) (Pi g (Pi x A A) (Pi m (Pi x A B) (Pi r (Pi x A B)
      (Pi pm (Pi x A (Id B (App m (App f x)) (App m x)))
        (Pi pr (Pi x A (Id B (App r (App g x)) (App r x)))
          (Pi xs (History A) (Id (History B)
            (Ref map-rows A B m r (Ref map-rows A A f g xs))
            (Ref map-rows A B m r xs)))))))))))
  (fn A (fn B (fn f (fn g (fn m (fn r (fn pm (fn pr (fn xs
    (IndG History (Params A)
      (fn ys (Id (History B)
        (Ref map-rows A B m r (Ref map-rows A A f g ys)) (Ref map-rows A B m r ys)))
      (Cases (Case End (Refl (End B)))
        (Case Message (fn x (fn t (fn ih
          (Ref congruent-row B (fn y (fn zs (Message B y zs)))
            (App m (App f x)) (App m x)
            (Ref map-rows A B m r (Ref map-rows A A f g t))
            (Ref map-rows A B m r t) (App pm x) ih)))))
        (Case Result (fn x (fn t (fn ih
          (Ref congruent-row B (fn y (fn zs (Result B y zs)))
            (App r (App g x)) (App r x)
            (Ref map-rows A B m r (Ref map-rows A A f g t))
            (Ref map-rows A B m r t) (App pr x) ih))))))
      (Indices) xs))))))))))))

; Projecting by the cleaners themselves gives conditional idempotence.
(: clean-twice (Definition
  (Pi A (Sort 0) (Pi f (Pi x A A) (Pi g (Pi x A A)
    (Pi pf (Pi x A (Id A (App f (App f x)) (App f x)))
      (Pi pg (Pi x A (Id A (App g (App g x)) (App g x)))
        (Pi xs (History A) (Id (History A)
          (Ref map-rows A A f g (Ref map-rows A A f g xs))
          (Ref map-rows A A f g xs))))))))
  (fn A (fn f (fn g (fn pf (fn pg (Ref retain-projection A A f g f g pf pg))))))))

(: clean-paired (Definition
  (Pi A (Sort 0) (Pi opens (Pi x A Bit) (Pi f (Pi x A A) (Pi g (Pi x A A)
    (Pi ok (Pi x A (Id Bit (App opens x) (App opens (App f x))))
      (Pi prev Bit (Pi xs (History A) (Pi e (Paired A opens prev xs)
        (Paired A opens prev (Ref map-rows A A f g xs))))))))))
  (fn A (fn opens (fn f (fn g (fn ok (fn prev (fn xs (fn e
    (IndG Paired (Params A opens)
      (fn b (fn ys (fn p (Paired A opens b (Ref map-rows A A f g ys)))))
      (Cases
        (Case Finished (fn b (Finished A opens b)))
        (Case Say (fn b (fn x (fn t (fn rest (fn ih
          (Say A opens b (App f x) (Ref map-rows A A f g t)
            (J Bit (App opens x)
              (fn a Bit (fn p (Id Bit (App opens x) a)
                (Paired A opens a (Ref map-rows A A f g t))))
              ih (App opens (App f x)) (App ok x)))))))))
        (Case Respond (fn x (fn t (fn rest (fn ih
          (Respond A opens (App g x) (Ref map-rows A A f g t) ih)))))))
      (Indices prev xs) e)))))))))))

!(map-atom (count-map keep-recent retain-projection clean-twice clean-paired) $law (verify $law))
