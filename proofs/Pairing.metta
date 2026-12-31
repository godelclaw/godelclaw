; opens marks assistant messages. Ordinary messages close the block.
; prev permits a result only after an assistant message or another result.
!(include "Rows.metta")
!(import! &self lists (List nil cons))

(: Paired (Inductive 2
  (Pi A (Sort 0) (Pi opens (Pi x A Bit)
    (Pi prev Bit (Pi xs (History A) (Sort 0)))))
  (Constructors
    (Finished (Pi A (Sort 0) (Pi opens (Pi x A Bit) (Pi prev Bit
      (Paired A opens prev (End A))))))
    (Say (Pi A (Sort 0) (Pi opens (Pi x A Bit) (Pi prev Bit
      (Pi x A (Pi t (History A)
        (Pi rest (Paired A opens (App opens x) t)
          (Paired A opens prev (Message A x t)))))))))
    (Respond (Pi A (Sort 0) (Pi opens (Pi x A Bit)
      (Pi x A (Pi t (History A)
        (Pi rest (Paired A opens On t)
          (Paired A opens On (Result A x t)))))))))))

; Strip a prefix of results after losing the preceding context.
(: strip-paired (Definition
  (Pi A (Sort 0) (Pi opens (Pi x A Bit) (Pi prev Bit (Pi xs (History A)
    (Pi e (Paired A opens prev xs)
      (Paired A opens Off (Ref skip-tools A xs)))))))
  (fn A (fn opens (fn prev (fn xs (fn e
    (IndG Paired (Params A opens)
      (fn b (fn ys (fn p (Paired A opens Off (Ref skip-tools A ys)))))
      (Cases
        (Case Finished (fn b (Finished A opens Off)))
        (Case Say (fn b (fn x (fn t (fn rest (fn ih (Say A opens Off x t rest)))))))
        (Case Respond (fn x (fn t (fn rest (fn ih ih))))))
      (Indices prev xs) e))))))))

(: after-head (Definition
  (Pi A (Sort 0) (Pi opens (Pi x A Bit) (Pi xs (History A) Bit)))
  (fn A (fn opens (fn xs
    (IndG History (Params A) (fn ys Bit)
      (Cases (Case End Off)
        (Case Message (fn x (fn t (fn ih (App opens x)))))
        (Case Result (fn x (fn t (fn ih On)))))
      (Indices) xs))))))

(: tail-paired (Definition
  (Pi A (Sort 0) (Pi opens (Pi x A Bit) (Pi prev Bit (Pi xs (History A)
    (Pi e (Paired A opens prev xs)
      (Paired A opens (Ref after-head A opens xs) (Ref htail A xs)))))))
  (fn A (fn opens (fn prev (fn xs (fn e
    (IndG Paired (Params A opens)
      (fn b (fn ys (fn p (Paired A opens (Ref after-head A opens ys) (Ref htail A ys)))))
      (Cases
        (Case Finished (fn b (Finished A opens Off)))
        (Case Say (fn b (fn x (fn t (fn rest (fn ih rest))))))
        (Case Respond (fn x (fn t (fn rest (fn ih rest))))))
      (Indices prev xs) e))))))))

; A cut of any size, including a cut in the middle of a tool block.
(: trim-paired (Definition
  (Pi A (Sort 0) (Pi opens (Pi x A Bit) (Pi k Nat
    (Pi prev Bit (Pi xs (History A) (Pi e (Paired A opens prev xs)
      (Paired A opens Off (Ref skip-tools A (Ref hdrop A k xs)))))))))
  (fn A (fn opens (fn k
    (IndG Nat (Params)
      (fn n Nat (Pi b Bit (Pi ys (History A) (Pi p (Paired A opens b ys)
        (Paired A opens Off (Ref skip-tools A (Ref hdrop A n ys)))))))
      (Cases
        (Case zero (Ref strip-paired A opens))
        (Case succ (fn n (fn ih (fn b (fn ys (fn p
          (App (App (App ih (Ref after-head A opens ys)) (Ref htail A ys))
            (Ref tail-paired A opens b ys p)))))))))
      (Indices) k))))))

!(map-atom (strip-paired tail-paired trim-paired) $law (verify $law))
