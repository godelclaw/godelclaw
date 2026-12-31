; No predictor that sees pace alone can always recover fresh.
!(include "../../proofs/Iter.metta")
!(import! &self empty (Void))

(: pace-of (Definition (Pi d Decision Speed)
  (fn d (IndG Decision (Params) (fn x Speed)
    (Cases (Case Boundary (fn p (fn fresh (fn reset p))))) (Indices) d))))
(: is-off (Definition (Pi b Bit (Sort 0))
  (fn b (IndG Bit (Params) (fn x Bit (Sort 0))
    (Cases (Case Off Unit) (Case On Void)) (Indices) b))))
(: apart (Definition (Pi e (Id Bit Off On) Void)
  (fn e (J Bit Off (fn b Bit (fn p (Id Bit Off b) (Ref is-off b))) () On e))))

; With a full clock both inputs produce Rest. A perfect decoder would
; therefore give both values for the same argument.
(: no-pace-decoder (Definition
  (Pi f (Pi p Speed Bit)
    (Pi works (Pi seen Bit (Pi full Bit
      (Id Bit (App f (Ref pace-of (Ref finish seen full)))
              (Ref fresh (Ref finish seen full)))))
      Void))
  (fn f (fn works
    (Ref apart (Ref trans Bit Off (App f Rest) On
      (Ref sym Bit (App f Rest) Off (App (App works Off) On))
      (App (App works On) On)))))))
!(case (type:infer (Ref no-pace-decoder))
    (((Typed $_) (Proved no-pace-decoder)) ($bad $bad)))
