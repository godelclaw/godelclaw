; Eight steps of the live controller. Only the observations are scripted.
; A shortened request returns a call after an earlier tool fault.
!(import! &self ../src/iteration.metta)
!(import! &self ../tests/native_test_support.metta)

(= (iter-bench:turn $nop $verdict)
   (let* ((("Clean" ("Delay" ("ReadInput"))) (iteration:read ("StartCycle")))
          (("Prompt" ("Continue") ("Focus") ("Advance") $ask)
            (iteration:read ("StartTurn" ("Quiet") ("Off") ("Focus"))))
          (("AskAgain" ("Shorter") $retry) (iteration:read ("Received" $ask ("Length"))))
          ($batch (iteration:read ("Received" $retry ("Calls"))))
          ($grant ("Allow" ("Tool") ("Refuse")))
          ($spare ("Credit" ("Tool") ("None")))
          ($past ("Result" ("Tool") ("Fault") ("Nil")))
          ((Transition ("Decision" $next $call) $left $sent)
            (iteration:step ("Propose" $nop ("Object") ("Off")) $grant ("Credit" ("Tool") $spare) $past))
          ((Transition ("Closed" ("Tool") $verdict) $spare ("Result" ("Tool") $verdict $past))
            (iteration:step ("ReturnedTo" $call $verdict) ("Refuse") $left $sent))
          (("Boundary" $pace $fresh $_) (iteration:read ("Batch" $batch $next ("Off") ("On")))))
     (iteration:read ("Saved" $pace $fresh ("Task" ("On"))))))

(= (iter-bench:pairs $n)
   (if (== $n 0) True
     (let* ((("Check" ("Pause" ("Off"))) (iter-bench:turn ("On") ("Fault")))
            (("Check" ("Again")) (iter-bench:turn ("Off") ("Returned"))))
       (iter-bench:pairs (- $n 1)))))
!(nt:require 4000-iter-steps (iter-bench:pairs 250))
