; Eight steps of the live controller. Only the observations are scripted.
; A shortened request returns a nop after an earlier tool fault.
!(import! &self ../src/iteration.metta)
!(import! &self ../tests/native_test_support.metta)

(= (iter-bench:turn $verdict)
   (let* ((("Clean" ("Delay" ("ReadInput"))) (iteration:read ("StartCycle")))
          (("Prompt" ("Continue") ("Focus") ("Advance") $ask)
            (iteration:read ("StartTurn" ("Quiet") ("Off") ("Focus"))))
          (("AskAgain" ("Shorter") $retry) (iteration:read ("Received" $ask ("Length"))))
          ($batch (iteration:read ("Received" $retry ("Calls"))))
          ($grant ("Allow" ("Tool") ("Refuse")))
          ($spare ("Credit" ("Tool") ("None")))
          ($past ("Result" ("Tool") ("Fault") ("Nil")))
          ((Transition $call $left $sent)
            (iteration:step ("Propose" ("On") ("Object") ("Off")) $grant ("Credit" ("Tool") $spare) $past))
          ((Transition ("Burst" $next) $spare ("Result" ("Tool") $verdict $past))
            (iteration:step ("ReturnedTo" $call $verdict) ("Refuse") $left $sent))
          (("Boundary" $pace $fresh $_) (iteration:read ("Batch" $batch $next ("Off") ("On")))))
     (iteration:read ("Saved" $pace $fresh ("Task" ("On"))))))

(= (iter-bench:pairs $n)
   (if (== $n 0) True
     (let* ((("Check" ("Pause" ("Off"))) (iter-bench:turn ("Returned")))
            (("Check" ("Again")) (iter-bench:turn ("Fault"))))
       (iter-bench:pairs (- $n 1)))))
!(nt:require 4000-iter-steps (iter-bench:pairs 250))
