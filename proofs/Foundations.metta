; One entry per public result. Nested includes bring in the shared
; definitions without running each file's demonstration.
!(include "Truth.metta")
!(include "Startup.metta")
!(include "Checkpoints.metta")
!(include "Pacing.metta")
!(include "Transcript.metta")
!(include "Window.metta")
!(include "Fallback.metta")


(= (group $name $laws)
   (let $got (map-atom $laws $law (verify $law))
     (if (== $got (map-atom $laws $law (Checked $law)))
       (Verified $name (size-atom $laws))
       (Failed $name $got))))

!(group Counting (plus-next swap-counts fits raise-cap predecessor-bound))
!(group Truth (confidence-roundtrip weight-roundtrip negate-twice one-unit batches-commute))
!(group Rows (exact-cut strip-twice recover leave-suffix partition-rows))
!(group Pairing (strip-paired tail-paired trim-paired))
!(group Cleanup (count-map keep-recent retain-projection clean-twice clean-paired))
!(group Startup (visit-split visit-length visit-twice no-orphan startup-twice))
!(group Checkpoints (extend-paired replies-paired commit-block checkpoint-user checkpoint-tools))
!(group Pacing (direct-turn nop-on-any-turn same-turn turn-marks input-resets bounded-clock bounded-fast-run))
!(group Caps (cap-bound conserved smaller-cut fits-no-omission no-omission-fits))
!(group Transcript (feed-bounded discard-early chunk-invariance))
!(group Window (before-strip trim-bounded trim-safe trim-zero))
!(group Fallback (one-provider valid-primary refusal-switches backup-recovers double-error one-or-two-calls))

; Demand disagreement of the endpoints. A timeout, missing dependency
; or malformed type can never stand in for rejection of the old answer.
(= (counterexample $name $ty $computed $wrong)
   (case (type:check (Refl $wrong) (Id $ty $computed $wrong))
     (((Rejected endpoints $_) (Refuted $name))
      ($other (Unexpected $name $other)))))

!(counterexample InputMasksNop Decision (Ref pace On 0 On) (Boundary Fast Off Off))
!(counterexample PauseMeansDone Decision (Ref pace Off 0 Off) (Boundary Rest On On))
!(counterexample LoseFirstError (Outcome Bit)
    (Ref dispatch Bit Spare Unavailable Off Unavailable On) (FirstError Bit On))
!(counterexample KeepAllAtZero (History Bit)
    (Ref trim Bit 0 (Message Bit On (End Bit))) (Message Bit On (End Bit)))
!(counterexample KeepSpeculative (History Bit)
    (Ref htake Bit 1 (Message Bit Off (Message Bit On (Result Bit On (End Bit)))))
    (Message Bit Off (Message Bit On (Result Bit On (End Bit)))))
