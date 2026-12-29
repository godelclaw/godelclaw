; Run the published examples with the same files a reader supplies.
; Each invocation must return all named results, even on a zero exit.
!(import! &self ../native_test_support.metta)
!(import! &self (library list))

(= (proof:run $file $inputs $expected)
   (let* (($args (list:append ((system:executable) "--quiet" "--lang" "relay")
                              (list:append $inputs ($file))))
          ($job (proc:run $args (nt:required-env "TEST_REPOSITORY")
                          (nt:environment (nt:required-env "HOME")) 240000 65536))
          ($lines (str:split "\n" (str:trim (nt:exit-ok $job)))))
     (if (== $lines $expected) True
       (let $_ (println! (Unexpected $file $lines)) False))))
(= (proof:trace)
   ("--relay-text" "trace" "modes/conformance/IterTrace.module"
    "--relay-text" "source" "modes/iter/Iter.module"))

!(nt:require the-two-paths-replay
   (proof:run "proofs/Turn.metta" (proof:trace)
      ("[(Turns (Ordinary True) (Nop True))]")))
!(nt:require only-the-affected-path-needs-new-evidence
   (proof:run "proofs/Revision.metta" (proof:trace)
      ("[((Review Length (Prior Rejected) (Fresh Checked)) (Review Empty (Prior Checked) (Fresh Checked)))]")))
!(nt:require iter-batch-laws
   (proof:run "proofs/Iter.metta" ()
      ("[(Normal Decision (Boundary Rest Off On))]" "[(Normal Decision (Boundary Rest On On))]"
       "[((Checked stays-on) (Checked resume) (Checked nop-anywhere) (Checked sufficient) (Checked necessary))]")))
!(nt:require checked-task-laws
   (proof:run "proofs/GodelClaw.metta" () ("[((Checked checked-nop) (Checked checked-limit))]")))
!(nt:require history-cut-law
   (proof:run "proofs/History.metta" ()
      ("[(Normal (History Row) (Message Row Call (Result Row Reply (End Row))))]" "[(Checked exact-cut)]")))
!(nt:require source-and-compiled-rules-agree
   (proof:run "proofs/Replay.metta"
      ("--relay-text" "source" "modes/iter/Iter.module"
       "--relay-text" "runtimeSource" "src/AgentRuntime.module"
       "--relay-text" "image" "src/iteration_rules.metta")
      ("[(TallyAndFinish True)]" "[(Poll True)]" "[(Retry True)]" "[(Dispatch True)]"
       "[(HostBoundary True)]" "[(CheckTask True)]" "[(Debit True)]"
       "[(Verification True True)]" "[(Continuation True True)]")))
!(nt:all-ran 6)
!(println! UNIT_ITER_PROOFS_OK)
