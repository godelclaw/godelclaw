; Exact rational coordinates. Interior p q has p+1 parts for and
; q+1 against. Endpoint constructors avoid a zero denominator.
!(include "Counting.metta")

(: Frequency (Inductive 0 (Sort 0)
  (Constructors (Never Frequency) (Always Frequency)
    (Interior (Pi p Nat (Pi q Nat Frequency))))))
(: complement (Definition (Pi f Frequency Frequency)
  (fn f
    (IndG Frequency (Params) (fn x Frequency)
      (Cases (Case Never Always) (Case Always Never)
             (Case Interior (fn p (fn q (Interior q p)))))
      (Indices) f))))

; Cred n d represents n/(n+d+1). Mass n d represents n/(d+1).
; The odds conversions c/(1-c) and w/(w+1) preserve the coordinates.
(: Confidence (Inductive 0 (Sort 0)
  (Constructors (Cred (Pi n Nat (Pi d Nat Confidence))))))
(: Weight (Inductive 0 (Sort 0)
  (Constructors (Mass (Pi n Nat (Pi d Nat Weight))))))
(: c2w (Definition (Pi c Confidence Weight)
  (fn c (IndG Confidence (Params) (fn x Weight)
    (Cases (Case Cred (fn n (fn d (Mass n d))))) (Indices) c))))
(: w2c (Definition (Pi w Weight Confidence)
  (fn w (IndG Weight (Params) (fn x Confidence)
    (Cases (Case Mass (fn n (fn d (Cred n d))))) (Indices) w))))

(: confidence-roundtrip (Definition
  (Pi c Confidence (Id Confidence (Ref w2c (Ref c2w c)) c))
  (fn c (IndG Confidence (Params)
    (fn x (Id Confidence (Ref w2c (Ref c2w x)) x))
    (Cases (Case Cred (fn n (fn d (Refl (Cred n d)))))) (Indices) c))))
(: weight-roundtrip (Definition
  (Pi w Weight (Id Weight (Ref c2w (Ref w2c w)) w))
  (fn w (IndG Weight (Params)
    (fn x (Id Weight (Ref c2w (Ref w2c x)) x))
    (Cases (Case Mass (fn n (fn d (Refl (Mass n d)))))) (Indices) w))))

(: Truth (Inductive 0 (Sort 0)
  (Constructors (STV (Pi f Frequency (Pi c Confidence Truth))))))
(: negate-truth (Definition (Pi t Truth Truth)
  (fn t (IndG Truth (Params) (fn x Truth)
    (Cases (Case STV (fn f (fn c (STV (Ref complement f) c))))) (Indices) t))))
(: negate-twice (Definition
  (Pi t Truth (Id Truth (Ref negate-truth (Ref negate-truth t)) t))
  (fn t
    (IndG Truth (Params) (fn x (Id Truth (Ref negate-truth (Ref negate-truth x)) x))
      (Cases (Case STV (fn f (fn c
        (IndG Frequency (Params)
          (fn y (Id Truth (STV (Ref complement (Ref complement y)) c) (STV y c)))
          (Cases (Case Never (Refl (STV Never c))) (Case Always (Refl (STV Always c)))
            (Case Interior (fn p (fn q (Refl (STV (Interior p q) c))))))
          (Indices) f)))))
      (Indices) t))))

; Sufficient statistics for unit-weight binary observations from an
; empty prior. Frequency is successes / total when total is positive.
; Only the exact counts are updated. The historical file also rounds
; its displayed f and c and uses the rounded values on the next step.
(: RecordCounts (Inductive 0 (Sort 0)
  (Constructors (Counts (Pi yes Nat (Pi no Nat RecordCounts))))))
(: total (Definition (Pi s RecordCounts Nat)
  (fn s (IndG RecordCounts (Params) (fn r Nat)
    (Cases (Case Counts (fn y (fn n (+ y n))))) (Indices) s))))
(: add-vote (Definition (Pi s RecordCounts (Pi success Bit RecordCounts))
  (fn s (fn success
    (IndG RecordCounts (Params) (fn r RecordCounts)
      (Cases (Case Counts (fn y (fn n
        (IndG Bit (Params) (fn b RecordCounts)
          (Cases (Case Off (Counts y (succ n))) (Case On (Counts (succ y) n)))
          (Indices) success)))))
      (Indices) s)))))
(: one-more (Definition
  (Pi s RecordCounts (Pi b Bit (Id Nat (Ref total (Ref add-vote s b)) (succ (Ref total s)))))
  (fn s (fn b
    (IndG RecordCounts (Params)
      (fn r (Id Nat (Ref total (Ref add-vote r b)) (succ (Ref total r))))
      (Cases (Case Counts (fn y (fn n
        (IndG Bit (Params)
          (fn v (Id Nat (Ref total (Ref add-vote (Counts y n) v)) (succ (+ y n))))
          (Cases (Case Off (Ref plus-next y n)) (Case On (Refl (succ (+ y n)))))
          (Indices) b)))))
      (Indices) s)))))

(: one-unit (Definition
  (Pi s RecordCounts (Pi b Bit
    (Id Weight (Ref c2w (Cred (Ref total (Ref add-vote s b)) zero))
               (Mass (succ (Ref total s)) zero))))
  (fn s (fn b
    (Ref cong Nat Weight (fn k (Mass k zero))
      (Ref total (Ref add-vote s b)) (succ (Ref total s)) (Ref one-more s b))))))

; Here a batch contains observation bits, On for success and Off
; for failure. Add appends one observation on the right.
(: votes (Definition (Pi xs Batch (Pi prior RecordCounts RecordCounts))
  (fn xs (fn prior
    (IndG Batch (Params) (fn bs RecordCounts)
      (Cases (Case Empty prior)
             (Case Add (fn tail (fn b (fn ih (Ref add-vote ih b))))))
      (Indices) xs)))))

(: Commute (Definition
  (Pi s RecordCounts (Pi a Bit (Pi b Bit (Sort 0))))
  (fn s (fn a (fn b
    (Id RecordCounts (Ref add-vote (Ref add-vote s a) b)
                     (Ref add-vote (Ref add-vote s b) a)))))))
(: vote-swap (Definition (Pi s RecordCounts (Pi a Bit (Pi b Bit (Ref Commute s a b))))
  (fn s (fn a (fn b
    (IndG RecordCounts (Params) (fn r (Ref Commute r a b))
      (Cases (Case Counts (fn y (fn n
        (IndG Bit (Params) (fn v (Ref Commute (Counts y n) v b))
          (Cases
            (Case Off (IndG Bit (Params) (fn v (Ref Commute (Counts y n) Off v))
              (Cases (Case Off (Refl (Counts y (succ (succ n)))))
                     (Case On (Refl (Counts (succ y) (succ n))))) (Indices) b))
            (Case On (IndG Bit (Params) (fn v (Ref Commute (Counts y n) On v))
              (Cases (Case Off (Refl (Counts (succ y) (succ n))))
                     (Case On (Refl (Counts (succ (succ y)) n)))) (Indices) b)))
          (Indices) a)))))
      (Indices) s))))))

(: move-vote (Definition
  (Pi s RecordCounts (Pi v Bit (Pi xs Batch
    (Id RecordCounts (Ref votes xs (Ref add-vote s v)) (Ref add-vote (Ref votes xs s) v)))))
  (fn s (fn v (fn xs
    (IndG Batch (Params)
      (fn bs (Id RecordCounts (Ref votes bs (Ref add-vote s v)) (Ref add-vote (Ref votes bs s) v)))
      (Cases (Case Empty (Refl (Ref add-vote s v)))
        (Case Add (fn t (fn b (fn ih
          (Ref trans RecordCounts
            (Ref add-vote (Ref votes t (Ref add-vote s v)) b)
            (Ref add-vote (Ref add-vote (Ref votes t s) v) b)
            (Ref add-vote (Ref add-vote (Ref votes t s) b) v)
            (Ref cong RecordCounts RecordCounts (fn r (Ref add-vote r b))
              (Ref votes t (Ref add-vote s v)) (Ref add-vote (Ref votes t s) v) ih)
            (Ref vote-swap (Ref votes t s) v b)))))))
      (Indices) xs))))))

(: batches-commute (Definition
  (Pi s RecordCounts (Pi xs Batch (Pi ys Batch
    (Id RecordCounts (Ref votes xs (Ref votes ys s)) (Ref votes ys (Ref votes xs s))))))
  (fn s (fn xs (fn ys
    (IndG Batch (Params)
      (fn bs (Id RecordCounts (Ref votes bs (Ref votes ys s)) (Ref votes ys (Ref votes bs s))))
      (Cases (Case Empty (Refl (Ref votes ys s)))
        (Case Add (fn t (fn b (fn ih
          (Ref trans RecordCounts
            (Ref add-vote (Ref votes t (Ref votes ys s)) b)
            (Ref add-vote (Ref votes ys (Ref votes t s)) b)
            (Ref votes ys (Ref add-vote (Ref votes t s) b))
            (Ref cong RecordCounts RecordCounts (fn r (Ref add-vote r b))
              (Ref votes t (Ref votes ys s)) (Ref votes ys (Ref votes t s)) ih)
            (Ref sym RecordCounts
              (Ref votes ys (Ref add-vote (Ref votes t s) b))
              (Ref add-vote (Ref votes ys (Ref votes t s)) b)
              (Ref move-vote (Ref votes t s) b ys))))))))
      (Indices) xs))))))

!(map-atom (confidence-roundtrip weight-roundtrip negate-twice one-unit batches-commute)
    $law (verify $law))

; Two successes and four failures in opposite orders, as in the
; historical reliability fixture. Both leave exactly two and four.
!(let* (($yes (quote (Add (Add Empty On) On)))
        ($no (quote (Add (Add (Add (Add Empty Off) Off) Off) Off))))
   (Orders
     (type:normal (Ref votes $no (Ref votes $yes (Counts 0 0))))
     (type:normal (Ref votes $yes (Ref votes $no (Counts 0 0))))))
