!(include "Paths.metta")
!(include "GodelClaw.metta")
!(import! &self theory)

; Read the exact Transform program used by the live adapter as data.
; Ask for the same transition under its normal permissions and history.
; Compare inside Transform so binder names are immaterial.
!(bind! &program
   (let (Source (Record (= (iteration:program) $p))) (source:read metta (document:text &image)) $p))
(= (read $i) (Log (Pay (Permit $i Refuse) None) Nil))
(= (receipt "Instruction" $i) (read $i))
(= (receipt "Receipt" $r) $r)
(= (agrees $text)
   (case (transform:outcomes $text "budget=60000")
     ((($_ (outcome (agrees)) (explored $_a $_b (finished true) (cycle false))) True)
      ($other False))))
(= (runs $sort $from $to)
   (let* (($input (theory:lower (receipt $sort $from)))
          ($expected (theory:lower (receipt $sort $to)))
          ($query (quote (focus "Receipt" (e. $input)
                     (r. (@ (await (check (= (@apply r unit) $expected)) (make (agrees))))))))
          ((Command $text) (theory:command-text &program $query)))
     (agrees $text)))

(= (confirm $reader $sort $from $to $wrong)
   (and (proves $reader $sort $from ~> $to $wrong)
        (runs $sort $from $to)))

; Compute the claimed outputs with the functions used by the induction proofs.
!(bind! &iter (guest:paths (document:text &source) "Loop"))
(= (both $test) (and ($test Off) ($test On)))
(= (opposite Off) On)
(= (opposite On) Off)
(= (compare $a $b)
   (let* (((Normal Bit $fresh) (type:normal (Ref tally $a $b)))
          ((Normal Decision (Boundary $pace $next $reset)) (type:normal (Ref finish $a $b))))
     (and (confirm &iter "Instruction" (Tally $a $b) (Burst $fresh) (Burst (opposite $fresh)))
          (confirm &iter "Instruction" (Finish $a $b)
            (Boundary $pace $next $reset) (Boundary $pace (opposite $next) $reset)))))
!(TallyAndFinish (both (fn a (both (fn b (compare a b))))))

; A quiet poll needs a premise. The request suspends with its own reply function.
!(bind! &ask (quote (Ask (fn r (Response r)))))
!(bind! &tools (quote (Execute (fn n (fn f (Finish n f))))))
!(Poll (confirm &iter "Instruction" (Poll Quiet On Auto)
         (Prepare Select Auto Advance) (Prepare Explore Auto Advance)))
!(Retry (confirm &iter "Instruction" (Received &ask Length) (AskAgain Shorter &ask) FailureStep))
!(Dispatch (confirm &iter "Instruction" (Received &ask Calls) &tools FailureStep))

; The host imports the same source. Only GödelClaw keeps a checked task
; in focus and requests an independent check before releasing it.
!(bind! &runtime (guest:paths (Bundle (document:text &runtimeSource)
              (("../modes/iter/Iter.module" (document:text &source)))) "Live"))
(= (boundary $n $f $checked $term)
   (let (Normal Decision (Boundary $pace $fresh $reset)) (type:normal $term)
     (confirm &runtime "Receipt" (read (Batch &tools $n $f $checked))
              (read (Boundary $pace $fresh $reset))
              (read (Boundary $pace (opposite $fresh) $reset)))))
(= (host $n $f)
   (let $finish (quote (Ref finish $n $f))
     (and (boundary $n $f Off $finish)
          (boundary $n $f On (quote (Ref keep-task $finish))))))
!(HostBoundary (both (fn n (both (fn f (host n f))))))
!(CheckTask (confirm &runtime "Receipt" (read (Saved Rest Off (Task On)))
                     (read (Check (Pause Off))) (read Rested)))
!(bind! &grant (quote (Allow Model Refuse)))
!(Debit (confirm &runtime "Receipt"
           (Log (Pay (Permit (Issue Model) &grant) (Credit Model None)) Nil)
           (Log (Pay (Permit (Issued Model) &grant) None) (Sent Model Nil))
           (Log (Pay (Permit (Issued Model) &grant) (Credit Model None)) (Sent Model Nil))))

; A live resumption can take several steps before the next host operation.
; The observer can consume only the expected yield, including its binder.
(= (live $before $after $wrong)
   (let* (($input (theory:lower $before))
          ($expected (theory:lower $after))
          ((Command $step) (theory:command-text &program (quote (turn $input))))
          ((Command $task) (theory:command-text $step
                (quote (await (take (turn $expected)) (make (agrees)))))))
     (and (proves &runtime "State" $before ~>* $after $wrong) (agrees $task))))

!(bind! &again (quote (Yield (Schedule (Run (Evaluate StartCycle))))))
!(bind! &stop (quote (Yield StopVerified)))
!(Verification (live (Run (Verified Off Again)) &again &stop)
               (live (Run (Verified On Again)) &stop &again))
!(bind! &retry (quote (Yield (RetryProvider Shorter
                   (fn r (Run (Evaluate (Received (Ask (fn v (Response v))) r))))))))
!(bind! &issue (quote (Yield (RunTools
                   (fn n (fn f (fn c (Run (Evaluate
                       (Batch (Execute (fn x (fn y (Finish x y)))) n f c))))))))))
!(Continuation (live (Run (Evaluate (Received &ask Length))) &retry &issue)
               (live (Run (Evaluate (Received &ask Calls))) &issue &retry))
