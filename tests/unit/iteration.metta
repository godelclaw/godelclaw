; Exercise the generated Transform program through the same entry points
; used by the agent. Empty, ambiguous or incomplete answers fail the test.
!(import! &self ../native_test_support.metta)
!(import! &self ../../modes/iter/core.metta)

(= (it:check $signal $burst $post $purpose $phase $clock)
   (== (iteration:prepare $signal $burst $post) ("Prepare" $purpose $phase $clock)))
(= (it:modes $signal)
   (and (it:check $signal False False ("Continue") ("Focus") ("Advance"))
     (and (it:check $signal False True ("Explore") ("Auto") ("Advance"))
       (and (it:check $signal True True ("Select") ("Auto") ("Advance"))
            (it:check $signal True False ("Select") ("Auto") ("Advance"))))))
!(nt:require input-always-selects-the-user-task
   (and (and (it:check ("User") True True ("Direct") ("Focus") ("Reset"))
             (it:check ("User") True False ("Direct") ("Focus") ("Reset")))
        (and (it:check ("User") False True ("Direct") ("Focus") ("Reset"))
             (it:check ("User") False False ("Direct") ("Focus") ("Reset")))))
!(nt:require notices-do-not-claim-the-task (and (it:modes ("Quiet")) (it:modes ("Notice"))))
!(nt:require only-nop-starts-a-new-burst
   (and (== (iteration:finish True True) ("Boundary" ("Rest") ("On") ("On")))
     (and (== (iteration:finish True False) ("Boundary" ("Rest") ("On") ("On")))
       (and (== (iteration:finish False True) ("Boundary" ("Rest") ("Off") ("On")))
            (== (iteration:finish False False) ("Boundary" ("Fast") ("Off") ("Off")))))))
!(nt:require request-outcomes-have-different-continuations
   (== (map-atom (("Calls") ("Empty") ("Length") ("Failed")) $r (iteration:response $r))
       (("Handle" ("Dispatch")) ("Handle" ("Retry")) ("Handle" ("Shorter")) ("Handle" ("Recover")))))
!(nt:require only-valid-edits-replace-the-request
   (and (== (iteration:edit True) ("Install")) (== (iteration:edit False) ("Keep"))))

; No mixing up budget accounts. Log the two equal operations separately.
!(let* (($one ("Credit" ("Tool") ("None")))
        ($both ("Credit" ("Tool") $one))
        ((Transition $r $remaining $past) (iteration:issue ("Tool") True $both ("Nil")))
        ((Transition $s $empty $seen) (iteration:issue ("Tool") True $remaining $past))
        ($_ (nt:require two-equal-issues-leave-two-marks
             (and (== $empty ("None")) (== $seen ("Sent" ("Tool") ("Sent" ("Tool") ("Nil")))))))
        ($_ (nt:require no-credit-no-transition (== (iteration:issue ("Tool") True $empty $seen) Refused)))
        ($_ (nt:require a-credit-is-no-permission (== (iteration:issue ("Tool") False $one $seen) Refused)))
        ($_ (nt:require model-and-tool-budgets-are-separate (== (iteration:issue ("Model") True $one $seen) Refused)))
        ($_ (nt:require the-wrong-key-does-not-open-a-tool
             (== (iteration:step ("Issue" ("Tool")) ("Allow" ("Model") ("Refuse")) $one $seen) Refused))))
   (nt:require no-charge-on-replay
     (== (iteration:step ("Complete" ("Ordinary") ("Other") ("Off")) ("Refuse") $one $seen)
         (Transition ("Replay") $one $seen))))
!(nt:require completion-projects-once
   (and (== (iteration:publication False False True)
            (Transition ("Publish" ("On") ("Off")) ("None") ("Booked" ("Ordinary") ("Other") ("Nil"))))
     (and (== (iteration:publication True True True)
              (Transition ("Publish" ("Off") ("On")) ("None") ("Booked" ("Maintenance") ("Anthropic") ("Nil"))))
          (== (iteration:publication True True False) (Transition ("Replay") ("None") ("Nil"))))))

!(let* (($job (iter:channel (JsonObject ((JsonPair "message" "same") (JsonPair "user_task" False)))))
        ($user (iter:channel "same"))
        ($neither (iter:join $job $job))
        ($both (iter:join $job $user))
        ($_ (nt:require a-result-is-a-wake (and (iter:has-input? $neither) (== (iter:signal $neither) ("Notice")))))
        ($_ (nt:require input-wins-in-a-mixed-batch (== (iter:signal $both) ("User"))))
        ($_ (change-state! &iter-control (False 17 False $neither)))
        ($read (iter:control-of (json:parse (turn:json (iter:control-json)))))
        ($_ (nt:require a-restart-keeps-the-pace-and-both-equal-events
             (case $read (((False 17 False (IterInput ($a $b) False ())) (== $a $b)) ($other False)))))
        ($bad (iter:channel (JsonObject ((JsonPair "message" "bad") (JsonPair "user_task" "false"))))))
   (nt:require invalid-input-is-only-temporary
     (case $bad (((IterInput () False ($error)) True) ($other False)))))
; Independent histories permit different actions on the very same
; notice. Neither an unrelated receipt nor an unrelated grant suffices.
!(let* (($source ("Job"))
        ($read ("Inspect" $source)) ($key ("Ack" $source ("Refuse")))
        ($budget ("Credit" ("Model") ("None"))) ($settled ("Settled" $source ("Nil")))
        ($_ (nt:require pending-is-presented
              (== (iteration:delivery $source False)
                  (Transition ("Offer" $source) ("None") ("Offered" $source ("Nil"))))))
        ($_ (nt:require no-evidence-means-no-disposition
              (== (iteration:delivery $source Unavailable)
                  (Transition ("Defer" $source) ("None") ("Unknown" $source ("Nil"))))))
        ($_ (nt:require recovering-ack-costs-no-additional-call
              (== (iteration:step $read $key $budget $settled)
                  (Transition ("Retire" $source) $budget $settled))))
        ($_ (nt:require settlement-does-not-give-the-key
              (== (iteration:step $read ("Refuse") $budget $settled) Refused))))
   (nt:require one-mail-receipt-cannot-retire-a-job
     (== (iteration:step $read $key $budget ("Settled" ("Mail") ("Nil"))) Refused)))
!(nt:require fractional-balance-cannot-buy-a-whole-action
   (and (== (iteration:debit ("Model") True 0.1) Refused)
        (== (iteration:debit ("Model") True 1.1) Refused)))
!(nt:require an-ack-grant-is-independent-of-spending-authority
   (== (iteration:step ("Issue" ("Tool")) ("Ack" ("Job") ("Refuse"))
                       ("Credit" ("Tool") ("None")) ("Nil")) Refused))
!(let* (((Reserved $left $open) (iteration:reserve ("Tool") True 1))
        ((Transition $answer ("None") $closed) (iteration:resolve ("Tool") ("Uncertain") $open))
        ($_ (nt:require an-uncertain-call-keeps-its-debit
              (== ($left $answer $closed)
                  (0 ("Closed" ("Tool") ("Uncertain")) ("Result" ("Tool") ("Uncertain") ("Nil"))))))
        ($_ (nt:require mismatched-result-refused
              (== (iteration:resolve ("Model") ("Returned") $open) Refused))))
   (nt:require a-second-result-cannot-replace-the-first
      (== (iteration:resolve ("Tool") ("Returned") $closed) Refused)))
!(nt:require a-tool-cannot-report-failure-with-a-prefix-alone
   (== (iter:classify ("Tool execution failed: just text")) (Outcome ("Returned") "Tool execution failed: just text")))
; A compatibility witness for the name test in upstream Iter. Even a
; rejected proposal named nop affects pacing. There is no executable
; component in this snapshot and no tool receipt can be issued.
(= (it:rejected $name $args)
   (let* (($fn (JsonObject ((JsonPair "name" $name) (JsonPair "arguments" $args))))
          ($call (JsonObject ((JsonPair "id" "a") (JsonPair "function" $fn))))
          ($calls (ih:box (JsonArray ($call))))
          ($tools (ih:object)) ($_ (ih:put $tools "snapshot" (ComponentSetV1 () 0 "")))
          ($history (ih:list))
          ($nop (iter:dispatch-all $history $tools $calls 0 False 1))
          ($item (ih:get $history 0))
          ($receipt (ih:get $item "iter_receipt"))
          (("Boundary" $wait $fresh $_) (iteration:finish $nop False))
          ($next (iteration:prepare ("Quiet") (== $fresh ("On")) False)))
     ($receipt $wait $next (ih:get $item "content"))))
!(let* ((($a $first $next $text) (it:rejected "nop" "{}"))
        (($b $second $other $bad) (it:rejected "nop" "!"))
        (($c $third $same $missing) (it:rejected "other" "{}"))
        ($_ (nt:require refused-nop-still-starts-a-burst
              (and (nt:contains $text "Unknown tool")
                   (== ($a $first $next) (JsonNull ("Rest") ("Prepare" ("Select") ("Auto") ("Advance")))))))
        ($_ (nt:require malformed-nop-has-the-same-pacing
              (and (nt:contains $bad "Invalid tool arguments") (== ($b $second $other) ($a $first $next))))))
   (nt:require other-unknown-names-keep-the-task
     (and (nt:contains $missing "Unknown tool")
          (== ($c $third $same) (JsonNull ("Fast") ("Prepare" ("Continue") ("Focus") ("Advance")))))))
!(nt:all-ran 30)
!(println! UNIT_ITERATION_OK)
