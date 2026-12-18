;; An input that makes the turn fail, in a way nobody thought of, is let pass
;; after three attempts: the agent gets its plain words and goes on with what came
;; after it. No attempt that fails before the model is asked costs a call, and the
;; attempts come at growing intervals.
!(import! &self (library lib_import))
!(import! &self ./lib_mettaclaw)
!(import! &self ./tests/scripted_provider.metta)

(= (stuck:require $name $holds) (if $holds (println! (PASS $name)) (progn (println! (FAIL $name)) (assert False))))
(= (stuck:has $text $part) (case (str:find $text $part) (((TextNotFound $missing) False) ($at True))))
(= (stuck:history)
   (let $path (system:getenv-or-default "METTACLAW_HISTORY_PATH" "") (if (fs:exists $path) (fs:read-text $path) "")))
!(assert (not (== (system:getenv-or-default "NATIVE_TEST_WORLD" "") "")))
!(scripted:answer 1 "((nop))")
!(scripted:answer 2 "((nop))")
!(scripted:answer 3 "((nop))")
!(initMemory)
!(configure commchannel telegram)

;; A message cannot be taken in where it holds a certain line: one raises an error,
;; the other gives nothing at all.
!(match &self (= (turn:accept $request $message $kind) $body)
   (let $_ (remove-atom &self (= (turn:accept $request $message $kind) $body)) (add-atom &self (= (stuck:accept $request $message $kind) $body))))
(= (turn:accept $request $message $kind)
   (if (stuck:has $message "thorn\nline") (+ 1 $message)
     (if (stuck:has $message "void\nline") (empty) (stuck:accept $request $message $kind))))

(= (stuck:turn $state) (process-step $state (turnProcess (process-periphery $state))))
(= (stuck:waits) (let $record (health:read) (round-math (- (sf:get $record "retry_at" 0) (sf:get $record "last_failed_at" 0)))))
(= (stuck:settled $state) (let* (($saved (persistProcessState $state)) ($acked (settleActivityBatch)) ($_ (working:turn-commit-reset))) (and (== $saved 1) (== $acked 1))))
(= (stuck:passes $word $id $calls $state)
   (let* (($_ (tg:activity-add "" "probe" (str:concat $word "\nline") False "full" $id False))
          ($one (stuck:turn $state)) ($_ (cut)) ($first (stuck:waits)) ($two (stuck:turn $one)) ($_ (cut)) ($second (stuck:waits)) ($three (stuck:turn $two)) ($_ (cut)) ($third (stuck:waits))
          ($_ (println! (WAITS $first $second $third PENDING (tg:pending-count) CALLS (scripted:calls))))
          ($_ (stuck:require it-is-tried-three-times-at-growing-intervals (== ($first $second $third) (0 1 3))))
          ($_ (stuck:require no-such-attempt-costs-a-call (== (scripted:calls) $calls)))
          ($_ (stuck:require and-it-is-still-waiting (== (tg:pending-count) 1)))
          ($four (stuck:turn $three)) ($_ (cut))
          ($_ (stuck:require then-the-turn-goes-well-with-its-plain-words
                (and (== (scripted:calls) (+ $calls 1)) (and (stuck:has (stuck:history) "Your turn failed 3 times at this") (stuck:has (stuck:history) $word)))))
          ($_ (stuck:require and-it-is-settled (and (stuck:settled $four) (== (tg:pending-count) 0)))))
     $four))

!(let* (($initial (initLoop))
        ($after (stuck:passes "thorn" "801" 0 $initial))
        ($_ (tg:activity-add "" "probe" "what came behind it" False "full" "802" False))
        ($next (stuck:turn $after)) ($_ (cut))
        ($_ (stuck:require what-came-behind-it-is-read-as-ever
              (and (== (scripted:calls) 2) (and (stuck:has (stuck:history) "what came behind it") (stuck:settled $next)))))
        ($last (stuck:passes "void" "803" 2 $next)))
   (println! STUCK_INPUT_OK))
