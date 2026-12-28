; Row payloads are arbitrary. A cut has already dropped a prefix of the
; transcript. Skip the results whose opening message went with that prefix.
(: History (Inductive 1 (Pi A (Sort 0) (Sort 0))
  (Constructors
    (End (Pi A (Sort 0) (History A)))
    (Message (Pi A (Sort 0) (Pi data A (Pi tail (History A) (History A)))))
    (Result (Pi A (Sort 0) (Pi data A (Pi tail (History A) (History A))))))))

(: skip-tools (Definition
  (Pi A (Sort 0) (Pi xs (History A) (History A)))
  (fn A (fn xs
    (IndG History (Params A) (fn ys (History A))
      (Cases (Case End (End A))
             (Case Message (fn data (fn tail (fn rec (Message A data tail)))))
             (Case Result (fn data (fn tail (fn rec rec)))))
      (Indices) xs)))))

; Evidence describes both endpoints. At the first non-tool message, its
; entire remaining transcript must occur unchanged on the right.
(: Cut (Inductive 1
  (Pi A (Sort 0) (Pi input (History A) (Pi output (History A) (Sort 0))))
  (Constructors
    (Done (Pi A (Sort 0) (Cut A (End A) (End A))))
    (Keep (Pi A (Sort 0) (Pi data A (Pi tail (History A)
      (Cut A (Message A data tail) (Message A data tail))))))
    (Skip (Pi A (Sort 0) (Pi data A (Pi tail (History A) (Pi kept (History A)
      (Pi step (Cut A tail kept) (Cut A (Result A data tail) kept))))))))))

(: exact-cut (Definition
  (Pi A (Sort 0) (Pi xs (History A) (Cut A xs (Ref skip-tools A xs))))
  (fn A (fn xs
    (IndG History (Params A) (fn ys (Cut A ys (Ref skip-tools A ys)))
      (Cases (Case End (Done A))
             (Case Message (fn data (fn tail (fn ih (Keep A data tail)))))
             (Case Result (fn data (fn tail (fn ih (Skip A data tail (Ref skip-tools A tail) ih))))))
      (Indices) xs)))))

(: Row (Inductive 0 (Sort 0) (Constructors (Old Row) (Call Row) (Reply Row))))
!(type:normal (Ref skip-tools Row (Result Row Old (Message Row Call (Result Row Reply (End Row))))))
!(case (type:infer (Ref exact-cut))
   (((Typed $_) (Checked exact-cut)) ($error $error)))
