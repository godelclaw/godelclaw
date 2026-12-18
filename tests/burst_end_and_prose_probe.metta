!(import! &self (library lib_import))
!(import! &self ./lib_mettaclaw)
!(import! &self ./tests/scripted_provider.metta)

(= (assertEqual $A $B) (assert (== $A $B)))

;; Each turn has its own number, as the loop gives it.
(= (next-turn $periphery)
   (coordinate-set iteration (+ 1 (loop-iteration $periphery)) $periphery))

;; Renewal preserves unfinished work even when the previous burst ended with
;; nop. Prose outside
;; the command envelope is shown to the next turn and kept in history, marked
;; undelivered. The model answers from a script.
!(scripted:answer 1 "Hello there, I finished.")
!(scripted:default "((nop))")
(= (burst:history-has $text)
   (let $path (system:getenv-or-default "METTACLAW_HISTORY_PATH" "")
     (if (fs:exists $path)
       (case (str:find (fs:read-text $path) $text) (((TextNotFound $missing) 0) ($found 1)))
       0)))
!(initMemory)
!(configure commchannel telegram)

!(let* (($_ (loop-mode:set "godelclaw"))
         ($start (process-periphery (initLoop)))
         ;; A renewal keeps how the finished burst ended and starts anew.
         ($after-nop (applyAutonomousBurst (coordinate-set burst-end nop $start) True))
         ($_ (assertEqual (coordinate-get-or renewed-after none $after-nop) nop))
         ($_ (assertEqual (coordinate-get-or burst-end none $after-nop) budget))
         ($ran-out (applyAutonomousBurst $start True))
         ($_ (assertEqual (coordinate-get-or renewed-after none $ran-out) budget))
         ;; A renewal after running out continues the task. The model
         ;; answers in prose, which reaches no one.
         ($first (cognitiveTurn $ran-out "" False False True False))
         ($_ (assertEqual (scripted:prompt-has 1 "Nobody has written since your last step.") 1))
         ($_ (assertEqual (burst:history-has "these did not arrive") 1))
         ($_ (assertEqual (burst:history-has "Hello there, I finished.") 1))
         ;; The next turn sees that prose, marked undelivered; it ends the
         ;; burst with nop.
         ($second (cognitiveTurn (next-turn $first) "" False False False False))
         ($_ (assertEqual (scripted:prompt-has 2 "Words outside a command reach nobody; these did not arrive: ") 1))
         ($_ (assertEqual (scripted:prompt-has 2 "Hello there, I finished.") 1))
         ($_ (assertEqual (coordinate-get-or burst-end none $second) nop))
         ;; The renewal after nop reconsiders work without claiming completion.
         ($third (cognitiveTurn (applyAutonomousBurst (next-turn $second) True) "" False False True False))
         ($_ (assertEqual (scripted:prompt-has 3 "Nobody has written since your last step.") 1))
         ($_ (assertEqual (scripted:prompt-has 3 "these did not arrive") 0))
         ($_ (assertEqual (scripted:calls) 3))
         ;; Every assertion has succeeded and the scripted effects are not
         ;; repeatable. End the fixture's residual choice points here, after
         ;; those assertions; an earlier failure must still fail the probe.
         ($_ (cut)))
     (println! BURST_END_AND_PROSE_OK))
