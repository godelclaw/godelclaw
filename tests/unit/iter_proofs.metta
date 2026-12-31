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
!(nt:require iter-dependent-laws
   (proof:run "proofs/Foundations.metta" ()
      ("[(Verified Counting 5)]" "[(Verified Truth 5)]"
       "[(Verified Rows 5)]" "[(Verified Pairing 3)]"
       "[(Verified Cleanup 5)]" "[(Verified Startup 5)]"
       "[(Verified Checkpoints 5)]" "[(Verified Pacing 7)]"
       "[(Verified Caps 5)]" "[(Verified Transcript 3)]"
       "[(Verified Window 4)]" "[(Verified Fallback 6)]"
       "[(Refuted InputMasksNop)]" "[(Refuted PauseMeansDone)]"
       "[(Refuted LoseFirstError)]" "[(Refuted KeepAllAtZero)]"
       "[(Refuted KeepSpeculative)]")))
!(nt:require iter-set-laws
   (proof:run "proofs/IterSets.metta" ()
      ("[(SetLaw Retained (Checked HOTG) (Rejected article))]"
       "[(SetLaw InputAndNop (Checked HOTG) (Rejected article))]"
       "[(SetLaw Masked (Checked HOTG) (Rejected article))]"
       "[(SetLaw Pause (Checked HOTG) (Rejected article))]"
       "[(SetLaw Rollback (Checked HOTG) (Rejected article))]")))
!(nt:require source-and-compiled-rules-agree
   (proof:run "proofs/Replay.metta"
      ("--relay-text" "source" "modes/iter/Iter.module"
       "--relay-text" "runtimeSource" "src/AgentRuntime.module"
       "--relay-text" "image" "src/iteration_rules.metta")
      ("[(TallyAndFinish True)]" "[(Poll True)]" "[(Retry True)]" "[(Dispatch True)]"
       "[(HostBoundary True)]" "[(CheckTask True)]" "[(Debit True)]"
       "[(Verification True True)]" "[(Continuation True True)]")))
!(nt:require saved-batch-stream
   (proof:run "examples/iter_relay/prefixes.metta"
     ("--relay-text" "driver" "examples/iter_relay/Driver.module"
      "--relay-text" "rules" "modes/iter/Iter.module"
      "--relay-text" "page" "examples/iter_relay/BatchStream.module")
     ("[(Review (Clock Off (Tally Off On On On) (Boundary Fast Off Off) (Boundary Rest On On) Same Same) (Clock On (Tally Off On On On) (Boundary Rest Off On) (Boundary Rest On On) Same Same))]"
      "[(Stream (Edges True) (SeenStaysFresh established) (ClearStaysFresh refuted) (CanFinishFresh established) (MustEnd refuted))]")))
!(nt:all-ran 9)
!(println! UNIT_ITER_PROOFS_OK)
