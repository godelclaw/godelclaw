; Exercise the generated Transform program through the same entry points
; used by the agent. Empty, ambiguous or incomplete answers fail the test.
!(import! &self ../native_test_support.metta)
; Default also defines @. The Transform continuation must reach CeTTa as data.
!(import! &self (library lib_patrick))
!(import! &self ../../src/iter_host_cetta.metta)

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
              (== (iteration:delivery $source False ("Refuse"))
                  (Transition ("Offer" $source) ("None") ("Offered" $source ("Nil"))))))
        ($_ (nt:require no-evidence-means-no-disposition
              (== (iteration:delivery $source Unavailable ("Refuse"))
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
   (== (ih:classify ("Tool execution failed: just text")) (Outcome ("Returned") "Tool execution failed: just text")))
; Rejection leaves no receipt. The retained name still determines pacing.
(= (it:rejected $name $args)
   (let* (($fn (JsonObject ((JsonPair "name" $name) (JsonPair "arguments" $args))))
          ($call (JsonObject ((JsonPair "id" "a") (JsonPair "function" $fn))))
          ($calls (ih:box (JsonArray ($call))))
          ($tools (ih:object)) ($_ (ih:put $tools "snapshot" (ComponentSetV1 () 0 "")))
          ($history (ih:list))
          ($nop (ih:dispatch-all $history $tools $calls 1))
          ($item (ih:get $history 0))
          ($receipt (ih:get $item "iter_receipt"))
          (("Boundary" $wait $fresh $_) (iteration:finish $nop False))
          ($next (iteration:prepare ("Quiet") (== $fresh ("On")) False)))
     ($receipt $wait $next (ih:get $item "content"))))
!(let* ((($a $first $next $text) (it:rejected "nop" "{}"))
        (($b $second $other $bad) (it:rejected "nop" "!"))
        (($c $third $same $missing) (it:rejected "other" "{}"))
        ($_ (nt:require refused-nop-still-declares-completion
              (and (nt:contains $text "Unknown tool")
                   (== ($a $first $next) (JsonNull ("Rest") ("Prepare" ("Select") ("Auto") ("Advance")))))))
        ($_ (nt:require malformed-nop-has-the-same-pacing
              (and (nt:contains $bad "Invalid tool arguments") (== ($b $second $other) ($a $first $next))))))
   (nt:require other-unknown-names-keep-the-task
     (and (nt:contains $missing "Unknown tool")
          (== ($c $third $same) (JsonNull ("Fast") ("Prepare" ("Continue") ("Focus") ("Advance")))))))
; Only persistence and the exceptional tool responses are fixtures.
; Reserve, classify, close and attach each occurrence through the native host.
!(match &self (= (ih:issuing $h $i $c $r) $body)
   (remove-atom &self (= (ih:issuing $h $i $c $r) $body)))
(= (ih:issuing $h $i $c $r) True)
!(match &self (= (ih:invoke $tools $name $args) $body)
   (remove-atom &self (= (ih:invoke $tools $name $args) $body)))
(= (ih:invoke $tools $name $args)
   (case (ih:get $args "kind")
     (("fault" (Error tool (Fault "tests still failing")))
      ("uncertain" (Error tool (Incomplete "worker interrupted")))
      ("text" "Tool execution failed: just text")
      ($normal (component:invoke (ih:get $tools "snapshot") $name (ih:json $args))))))
(= (it:call ($name $json))
   (JsonObject ((JsonPair "id" $name)
     (JsonPair "function" (JsonObject ((JsonPair "name" $name) (JsonPair "arguments" $json)))))))
(= (it:result $item)
   (let $mark (ih:get $item "iter_receipt")
     (if (== $mark JsonNull) none ((ih:get $mark "outcome") (ih:get $mark "remaining")))))
(= (it:batch $specs $balance)
   (let* (($tools (ih:object))
          ($refs (map-atom ("nop" "other") $name
                   (NativeComponentV1 $name "" () (ComponentBuiltinV1 "nop") "fixture")))
          ($_ (ih:put $tools "snapshot" (ComponentSetV1 $refs 0 "")))
          ($_ (ih:put $tools "provider_call_id" "turn"))
          ($calls (ih:box (JsonArray (map-atom $specs $spec (it:call $spec)))))
          ($history (ih:list))
          ($done (ih:dispatch-all $history $tools $calls $balance)))
     ($done (map-atom (ih:values $history) $item (it:result $item)))))
!(nt:require nonobject-nop-counts-without-a-receipt
   (== (it:batch (("nop" "[]")) 1) (True (none))))
!(nt:require nop-outside-the-allowance-does-not-count
   (== (it:batch (("other" "{}") ("nop" "{}")) 1) (False (("returned" 0) none))))
!(nt:require failed-and-uncertain-nops-remain-charged
   (== (it:batch (("nop" "{\"kind\":\"fault\"}") ("nop" "{\"kind\":\"uncertain\"}")) 2)
       (True (("fault" 1) ("uncertain" 0)))))
!(nt:require later-error-does-not-erase-nop
   (== (it:batch (("nop" "{}") ("other" "{\"kind\":\"fault\"}")) 2)
       (True (("returned" 1) ("fault" 0)))))
!(nt:require a-later-return-counts-even-if-its-text-sounds-like-an-error
   (== (it:batch (("nop" "{") ("nop" "{\"kind\":\"text\"}")) 2)
       (True (none ("returned" 1)))))
(= (it:execute) (iteration:read ("Received" (iteration:read ("Request")) ("Calls"))))
!(nt:require a-checked-nop-rests-with-the-task-still-open
   (and (== (iteration:read ("Batch" (it:execute) ("On") ("Off") ("On"))) ("Boundary" ("Rest") ("Off") ("On")))
        (== (iteration:read ("Batch" (it:execute) ("On") ("On") ("On"))) ("Boundary" ("Rest") ("Off") ("On")))))
!(nt:require unchecked-batches-keep-their-original-pace
   (let* ((("RunTools" $k) (iteration:effect ("Run" (it:execute))))
          (("SaveTurn" $p $n $z $_) (iteration:effect (@apply $k ("On") ("Off") ("Off")))))
     (and (== ("Boundary" $p $n $z) (iteration:finish True False))
          (== (iteration:read ("Batch" (it:execute) ("Off") ("Off") ("On"))) (iteration:finish False False)))))
; These are the commands the host executes, including their continuations.
!(nt:require chat-listens-before-the-first-request
   (and (== (iteration:read ("Enter" ("On"))) ("WaitInput" ("Pause" ("On"))))
        (== (iteration:read ("Enter" ("Off"))) ("Clean" ("Delay" ("ReadInput"))))))
!(nt:require an-open-signal-cannot-claim-the-user-task
   (turn:failed? (catch (iteration:read ("Poll" $signal ("On") ("Auto"))))))
!(nt:require an-open-proposal-cannot-select-a-tool
   (and (turn:failed? (catch (iteration:read ("Propose" $nop ("Object") ("Off")))))
        (turn:failed? (catch (iteration:read ("Propose" ("On") $shape ("Off")))))))
!(nt:require a-foreign-signal-is-not-a-quiet-poll
   (let $poll ("Poll" ("Other") ("On") ("Auto"))
     (and (turn:failed? (catch (iteration:read $poll)))
          (case (catch (iteration:step $poll ("Refuse") ("None") ("Nil")))
            ((Refused True) ((Error iteration:step incomplete-or-ambiguous) True) ($other False))))))
; Compare returned functions in Transform, where renaming a binder
; preserves it and interchanging its arguments does not.
(= (it:same $a $b)
   (case (tcalc:step "(transform same (take (pair $x $x)) (make (equal)))" "step=one" ((pair $a $b)))
     ((($_ (successor (equal)) (stepped (successors 1) (finished true))) True) ($_ False))))
; Upstream keeps requesting a call. A shorter prompt is a hint for
; one attempt, and no retry counter expires in the core.
!(let* (($ask (iteration:read ("Request")))
        (("AskAgain" ("Shorter") $second) (iteration:read ("Received" $ask ("Length"))))
        (("AskAgain" ("Retry") $third) (iteration:read ("Received" $second ("Empty"))))
        ($_ (nt:require length-requests-a-shorter-call-even-after-two-retries
             (and (it:same (iteration:read ("Received" $third ("Length"))) ("AskAgain" ("Shorter") $ask))
                  (it:same (iteration:read ("Received" $ask ("Length"))) ("AskAgain" ("Shorter") $second))))))
   (nt:require a-late-answer-can-still-run-tools
     (it:same (iteration:read ("Received" $third ("Calls"))) ("Execute" (n. (f. ("Finish" n f)))))))
; Same reply, different continuations. Only the first uses its argument.
!(nt:require the-suspended-binder-decides-how-to-use-the-reply
   (and (it:same (iteration:read ("Received" ("Ask" (z. ("Response" z))) ("Length")))
                 ("AskAgain" ("Shorter") (iteration:read ("Request"))))
        (it:same (iteration:read ("Received" ("Ask" (z. ("Response" ("Calls")))) ("Length")))
                 ("Execute" (n. (f. ("Finish" n f)))))))
!(nt:require only-the-unchecked-task-exits-at-rest
   (== (map-atom (("Ongoing" ("Off")) ("Ongoing" ("On")) ("Task" ("Off"))) $mode
         (iteration:read ("Saved" ("Rest") ("On") $mode)))
       (("Pause" ("Off")) ("Pause" ("On")) ("Rested"))))
!(nt:require a-check-guards-both-continuations
   (== (map-atom (("Fast") ("Rest")) $pace
         (iteration:read ("Saved" $pace ("Off") ("Task" ("On")))))
       (("Check" ("Again")) ("Check" ("Pause" ("Off"))))))
!(nt:require the-chat-clock-cannot-invent-a-task
   (== (map-atom (("Off") ("On")) $heard (iteration:read ("Wake" $heard ("On") ("On"))))
       (("Listen" ("Pause" ("On"))) ("Again"))))
!(nt:require only-an-empty-backoff-needs-to-poll
   (== (map-atom (("Off") ("On")) $pending (iteration:read ("Broken" ("Off") $pending)))
       (("Pause" ("Off")) ("Delay" ("Again")))))
!(nt:require an-unchanged-refused-request-cannot-reach-the-backup
   (== (iteration:read ("Connect" ("Same") ("Spare"))) ("WaitForChange")))
!(nt:require a-backup-is-the-last-attempt
   (let ("Backup" $next) (iteration:read ("Receive" ("Spare") ("Declined")))
     (== (map-atom (("AnsweredRequest") ("Declined") ("Unavailable")) $v
           (iteration:read ("Receive" $next $v)))
         (("Deliver") ("Deliver") ("Raise")))))
!(nt:require an-error-can-select-only-the-configured-backup
   (and (== (iteration:read ("Receive" ("Spare") ("Unavailable"))) ("Backup" ("Last")))
        (== (iteration:read ("Receive" ("Last") ("Unavailable"))) ("Raise"))))
; The same nested Issue consumes the credit and adds the actual pending
; receipt. An unrelated receipt underneath survives both completions.
!(let* (($past ("Result" ("Tool") ("Fault") ("Nil")))
        ($credit ("Credit" ("Tool") ("None")))
        ($grant ("Allow" ("Tool") ("Refuse")))
        ($proposal ("Propose" ("On") ("Object") ("Off")))
        ($_ (nt:require proposing-is-not-permission
              (== (iteration:step $proposal ("Refuse") $credit $past)
                  (Transition ("Decision" ("On") ("UnknownTool")) $credit $past))))
        ($_ (nt:require the-inner-operation-needs-its-own-credit
              (== (iteration:step $proposal $grant ("Credit" ("Model") ("None")) $past) Refused)))
        ((Transition ("Decision" ("On") $call) $rest $sent) (iteration:step $proposal $grant ("Credit" ("Tool") $credit) $past))
        ($_ (nt:require a-nested-issue-preserves-the-tail
              (and (== $rest $credit) (== $sent ("Sent" ("Tool") $past)))))
        ($answer ("ReturnedTo" $call ("Returned")))
        ($closed ("Result" ("Tool") ("Returned") $past))
        ($_ (nt:require a-nested-return-keeps-the-older-receipt
              (== (iteration:step $answer ("Refuse") $rest $sent) (Transition ("Closed" ("Tool") ("Returned")) $credit $closed))))
        ($_ (nt:require a-closed-batch-cannot-complete-twice
              (== (iteration:step $answer ("Refuse") $rest $closed) Refused)))
        ($_ (nt:require an-interrupted-position-is-not-a-new-issue
              (== (iteration:step ("Resume" ("Slot" ("Slot" ("End")))) ("Refuse") $rest $sent)
                  (Transition ("InterruptedAt" ("Skip" ("Slot" ("End")))) $rest ("Result" ("Tool") ("Uncertain") $past)))))
        ($_ (nt:require a-reservation-needs-a-real-position
              (== (iteration:step ("Resume" ("End")) ("Refuse") $rest $sent) Refused))))
   (nt:require recovery-requires-an-unsettled-reservation
     (== (iteration:step ("Resume" ("Slot" ("End"))) ("Refuse") $rest $closed) Refused)))
!(nt:require a-ledger-answer-does-not-create-an-ack-grant
    (and (== (iteration:delivery ("Job") True ("Refuse")) Refused)
         (== (iteration:delivery ("Job") True ("Ack" ("Mail") ("Refuse"))) Refused)))
!(nt:require an-impossible-pace-has-no-successor
   (and (turn:failed? (catch (iteration:read ("Saved" ("Fast") ("On") ("Task" ("Off"))))))
        (turn:failed? (catch (iteration:read ("Saved" ("Rest") ("On") ("Task" ("On"))))))))
; The same observations are fed to two different two-argument continuations.
!(nt:require tool-continuation-preserves-argument-order
   (let* (($swapped ("Execute" (a. (b. ("Finish" b a)))))
          ($seen (iteration:read ("AfterTools" $swapped ("On") ("Off")))))
     (and (== $seen (iteration:finish False True))
          (== (iteration:read ("AfterTools" (it:execute) ("On") ("Off"))) (iteration:finish True False)))))
; A plausible first answer cannot license an effect if the search is
; ambiguous, cyclic or unfinished.
!(let* (($state ("Run" ("Again")))
        ($one "(step one) (transform yes (take (turn (\"Run\" $x))) (make (turn (\"Yield\" (\"StopVerified\")))))")
        ($other "(transform no (take (turn (\"Run\" $x))) (make (turn (\"Yield\" (\"StopRested\")))))")
        ($loop "(transform loop (take (turn (\"Run\" $x))) (make (turn (\"Run\" $x))))"))
   (nt:require only-a-unique-complete-yield-reaches-the-host
     (and (== (iteration:drive $one $state "outcomes=turn") ("StopVerified"))
       (and (turn:failed? (catch (iteration:drive (str:concat $one $other) $state "outcomes=turn")))
         (and (turn:failed? (catch (iteration:drive (str:concat $one $loop) $state "outcomes=turn")))
              (turn:failed? (catch (iteration:drive (iteration:program) $state "outcomes=turn;budget=1"))))))))
!(let ("PollChannel" $poll) (iteration:effect ("Run" ("ReadInput")))
   (nt:require a-poll-needs-a-closed-channel-signal
     (and (turn:failed? (catch (iteration:effect (@apply $poll $open ("On") ("Auto")))))
          (turn:failed? (catch (iteration:effect (@apply $poll ("Calls") ("On") ("Auto"))))))))
!(nt:all-ran 64)
!(println! UNIT_ITERATION_OK)
