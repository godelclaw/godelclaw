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
!(nt:all-ran 16)
!(println! UNIT_ITERATION_OK)
