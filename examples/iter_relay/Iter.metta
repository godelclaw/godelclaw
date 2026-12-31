; A port carries the operation and the state to resume. Each event
; consumes one port. The host owns the clock, the transcript and I/O.
!(include "Kernel.metta")

(= (start) (Port Poll (Ready On Focus)))
(= (step (Port Poll (Ready $fresh $phase)) (Input $signal))
   (let (Prompt $goal $mode $clock $ask) (read-step (StartTurn $signal $fresh $phase))
     (Port (AskFor $goal First) (Await $mode $clock $ask))))
(= (step (Port (AskFor $goal $_) (Await $phase $clock $ask)) $reply)
   (case (read-step (Received $ask $reply))
     (((AskAgain $why $k) (Port (AskFor $goal $why) (Await $phase $clock $k)))
      ((Execute $k) (Port RunTools (Collect (Execute $k) $phase)))
      (FailureStep (Port Rollback (Ready Off $phase)))
      ($bad (Stopped $bad)))))
(= (step (Port RunTools (Collect $k $phase)) (Retained $calls $full))
   (invoke $calls Off $full $k $phase))
(= (step (Port (Invoke $call) (Batch $tail $seen $full $k $phase)) (Result $_))
   (let (Burst $bit) (read-step (Tally $seen (if (== $call Nop) On Off)))
     (invoke $tail $bit $full $k $phase)))
(= (step (Port (Save $_ $fresh $_reset) $state) Saved) (Port Poll $state))
(= (step (Port Rollback $state) Recovered) (Port Poll $state))

(= (invoke $calls $seen $full $k $phase)
   (case $calls
     ((() (let (Boundary $pace $new $reset) (read-step (AfterTools $k $seen $full))
            (Port (Save $pace $new $reset) (Ready $new $phase))))
      ($xs (let ($head $tail) (decons-atom $xs)
             (Port (Invoke $head) (Batch $tail $seen $full $k $phase)))))))

; One proposed operation, or an explicit stop. Never take the first of a race.
(= (advance $port $event)
   (case (answers:values (collapse (step $port $event)))
     ((((Port $op $s)) (Port $op $s))
      ($other (Stopped $port $event)))))
