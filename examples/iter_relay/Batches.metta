; Replay a retained batch through the same suspended call as the host.
; Use actual port replies. A rejected nop still contributes its name.
!(include "Iter.metta")
!(bind! &collect (advance (advance (start) (Input User)) Calls))

(= (name On) Nop)
(= (name Off) Other)
(= (batch $calls $full)
   (drain (advance &collect (Retained $calls $full)) $calls))
(= (drain $port $calls)
   (case ($port $calls)
     ((((Port (Save $pace $fresh $reset) (Ready $again Focus)) ())
       (if (== $fresh $again) (Boundary $pace $fresh $reset) (Invalid resume)))
      (((Port (Invoke $actual) $_) $xs)
       (let ($want $rest) (decons-atom $xs)
         (if (== $actual $want)
             (drain (advance $port (Result Rejected)) $rest)
             (Invalid invocation))))
      ($bad (Incomplete $bad)))))

; Ask for the judgment used to resume a one-call batch. The continuation
; comes from the current rules, so an edit to RunCalls is observable too.
(= (resumption $named $full)
   (let* (((Port RunTools (Collect $k $_)) &collect)
          ((Burst $seen) (read-step (Tally Off $named))))
     (AfterTools $k $seen $full)))
