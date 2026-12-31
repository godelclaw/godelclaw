; Compare the six decisions of the guest with the dependent function.
; The guest decides whether to call the backup. The payload surviving
; two exceptions is an extra prediction of the dependent model.
!(include "Kernel.metta")
!(include "../../proofs/Fallback.metta")

(= (kinds) (AnsweredRequest Declined Unavailable))
(= (response-row $r $p)
   (let* (($step (read-step (Receive $r $p)))
          ($decision (type:normal (Ref receive $r $p))))
     (if (== $decision (Normal Action $step))
       (Row $r $p $step
         (map-atom (kinds) $b
           (case (type:normal (Ref dispatch Bit $r $p Off $b On))
             (((Normal (Outcome Bit) $answer) $answer)
              ($_ InvalidOutcome)))))
       (Mismatch $r $p))))
(= (providers)
   (Providers (map-atom (Last Spare) $r (map-atom (kinds) $p (response-row $r $p)))))
