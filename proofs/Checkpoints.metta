; All results belong to a contiguous block following one assistant
; message. No constraint is imposed on the payloads or on later work.
!(include "Pairing.metta")

(: extend-paired (Definition
  (Pi A (Sort 0) (Pi opens (Pi x A Bit) (Pi suffix (History A)
    (Pi ok (Pi b Bit (Paired A opens b suffix))
      (Pi prev Bit (Pi xs (History A) (Pi e (Paired A opens prev xs)
        (Paired A opens prev (Ref hcat A xs suffix)))))))))
  (fn A (fn opens (fn suffix (fn ok (fn prev (fn xs (fn e
    (IndG Paired (Params A opens)
      (fn b (fn ys (fn p (Paired A opens b (Ref hcat A ys suffix)))))
      (Cases
        (Case Finished (fn b (App ok b)))
        (Case Say (fn b (fn x (fn t (fn rest (fn ih
          (Say A opens b x (Ref hcat A t suffix) ih)))))))
        (Case Respond (fn x (fn t (fn rest (fn ih
          (Respond A opens x (Ref hcat A t suffix) ih)))))))
      (Indices prev xs) e))))))))))

(: replies (Definition (Pi A (Sort 0) (Pi ts (List A) (History A)))
  (fn A (fn ts
    (IndG List (Params A) (fn xs (History A))
      (Cases (Case nil (End A))
        (Case cons (fn x (fn t (fn ih (Result A x ih))))))
      (Indices) ts)))))

(: replies-paired (Definition
  (Pi A (Sort 0) (Pi opens (Pi x A Bit) (Pi ts (List A)
    (Paired A opens On (Ref replies A ts)))))
  (fn A (fn opens (fn ts
    (IndG List (Params A)
      (fn xs (Paired A opens On (Ref replies A xs)))
      (Cases (Case nil (Finished A opens On))
        (Case cons (fn x (fn t (fn ih (Respond A opens x (Ref replies A t) ih))))))
      (Indices) ts))))))

; The two components are role pairing and exact recovery of the saved prefix.
(: SafeCut (Definition
  (Pi A (Sort 0) (Pi opens (Pi x A Bit) (Pi saved (History A) (Sort 0))))
  (fn A (fn opens (fn saved
    (Sigma ok (Paired A opens Off saved)
      (Pi later (History A)
        (Id (History A) (Ref htake A (Ref hlen A saved) (Ref hcat A saved later)) saved))))))))

(: commit-block (Definition
  (Pi A (Sort 0) (Pi opens (Pi x A Bit)
    (Pi xs (History A) (Pi e (Paired A opens Off xs)
      (Pi x A (Pi t (History A) (Pi ready (Paired A opens (App opens x) t)
        (Ref SafeCut A opens (Ref hcat A xs (Message A x t))))))))))
  (fn A (fn opens (fn xs (fn e (fn x (fn t (fn ready
    (Pair
      (Ref extend-paired A opens (Message A x t)
        (fn b (Say A opens b x t ready)) Off xs e)
      (Ref recover A (Ref hcat A xs (Message A x t)))))))))))))

; A user message is committed before the model is called.
(: checkpoint-user (Definition
  (Pi A (Sort 0) (Pi opens (Pi x A Bit)
    (Pi xs (History A) (Pi e (Paired A opens Off xs) (Pi user A
      (Ref SafeCut A opens (Ref hcat A xs (Message A user (End A)))))))))
  (fn A (fn opens (fn xs (fn e (fn user
    (Ref commit-block A opens xs e user (End A) (Finished A opens (App opens user))))))))))

; The assistant and every retained result are committed together.
(: checkpoint-tools (Definition
  (Pi A (Sort 0) (Pi opens (Pi x A Bit)
    (Pi xs (History A) (Pi e (Paired A opens Off xs)
      (Pi a A (Pi assistant (Id Bit On (App opens a)) (Pi ts (List A)
        (Ref SafeCut A opens (Ref hcat A xs (Message A a (Ref replies A ts)))))))))))
  (fn A (fn opens (fn xs (fn e (fn a (fn assistant (fn ts
    (Ref commit-block A opens xs e a (Ref replies A ts)
      (J Bit On (fn b Bit (fn p (Id Bit On b) (Paired A opens b (Ref replies A ts))))
        (Ref replies-paired A opens ts) (App opens a) assistant)))))))))))

!(map-atom (extend-paired replies-paired commit-block checkpoint-user checkpoint-tools) $law (verify $law))

; On marks the assistant, Off the user. Commit the new user, then
; one reply block. A failure after another assistant message restores
; exactly the three committed occurrences, even with repeated payloads.
!(let* (($opens (quote (fn x x)))
        ($user (quote (Message Bit Off (End Bit))))
        ($first (quote (Ref checkpoint-user Bit $opens (End Bit) (Finished Bit $opens Off) Off)))
        ($second (quote (Ref checkpoint-tools Bit $opens $user (Fst $first)
                           On (Refl On) (cons Bit Off (nil Bit)))))
        ($partial (quote (Message Bit On (End Bit)))))
   (type:infer (App (Snd $second) $partial)))
