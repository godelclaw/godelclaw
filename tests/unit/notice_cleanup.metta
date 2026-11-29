; The receipt-driven notice cleanup (channels/telegram_notice_cleanup.metta)
; on the native ledger, its statements the ledger's notice-* verbs. Notices
; are registered and submitted as the channel does it; the cleanup's send and
; delete receipts, withdrawal (true once no notice of the task is
; outstanding), delete-key adoption, a definite non-delivery, the deletion
; selection and expiry are checked with the rows they leave.
; Delete keys are made per attempt from the clock, so only their shape and
; reuse are checked.
!(import! &self ../task_context_fixture.metta)
!(import! &self (library list))
!(import! &self (library db))
!(import! &self ../../src/notice_key.metta)
!(import! &self ../../channels/telegram_notice_cleanup.metta)

; A ledger that refuses every request for a delete key, while &ncu-refuse is
; True: the refusals are counted in &ncu-faults.
!(bind! &ncu-refuse (new-state False))
!(bind! &ncu-faults (new-state 0))
!(match &self (= (ledger-client:attempt $socket $route $request) $body) (add-atom &self (= (ncu:real-attempt $socket $route $request) $body)))
!(match &self (= (ledger-client:attempt $socket $route $request) $body) (remove-atom &self (= (ledger-client:attempt $socket $route $request) $body)))
(= (ledger-client:attempt $socket $route $request)
   (if (and (get-state &ncu-refuse) (case $request (((LedgerCallV1 "notice-cleanup-key" $arguments) True) ($other False))))
     (let $_ (change-state! &ncu-faults (+ 1 (get-state &ncu-faults))) (Error ledger-client:call (unanswered (NcuRefused))))
     (ncu:real-attempt $socket $route $request)))

(= (ncu:lane) "-42.0")
; A notice of TASK for the input UPDATE, registered at NOW and submitted: its send key.
(= (ncu:register $task $update $now)
   (let* (($lane (ncu:lane)) ($send-key (input-ledger:send-key "default" $lane $task))
          ($registered (tcf:call "register" ($task $update $lane $send-key $now)))
          ($submitted (tcf:call "submitted" ($task))))
     (if (and (not (== $registered False)) (not (== $submitted False))) $send-key (unregistered $task $registered $submitted))))
(= (ncu:delivery $key $outcome)
   (nc:receipt (JsonArray ((JsonString "delivery") (JsonString $key) (JsonNumber "0") (JsonNumber "1") $outcome))))
(= (ncu:delivered $number) (let $text (repr $number) (JsonArray ((JsonString "delivered") (JsonNumber $text)))))
(= (ncu:not-sent) (JsonArray ((JsonString "not-sent"))))
; Each notice's task and state, from the store.
(= (ncu:states)
   (let* (($db (db:connect (tcf:socket))) ($view (db:snapshot $db inputs))
          ($rows (collapse (match $view (input-notice $task $u $l $s $c $m $p $d $state $k) ($task $state))))
          ($_ (db:close $view)) ($_ (db:close $db)))
     (list:sort $rows)))
(= (ncu:key? $key) (if (== (get-type $key) String) (str:starts-with $key (str:concat (ncu:lane) ".")) False))
; The one deletable row: t2's, with its message, a stored key and its creation time.
(= (ncu:only-t2? $rows)
   (if (== (size-atom $rows) 1)
     (let ($task $lane $message $stored $created) (car-atom $rows)
       (and (and (== $task "t2") (== $lane "-42.0")) (and (== $message 102) (and (ncu:key? $stored) (== $created 1001.0)))))
     False))

!(let* (($_ (tcf:start "cleanup"))
        ($keys (map-atom (list:range 0 5) $n
                 (let* (($task (str:concat "t" (repr (+ $n 1)))) ($update (str:concat "u" (repr $n))))
                   (ncu:register $task $update (+ 1000.0 $n)))))
        (($k1 $k2 $k3 $k4 $k5) $keys)
        ; t1, t2 and t5 processed
        ($_ (tcf:call "mark-processed" (1100.0 ("u0" "u1" "u4"))))
        ($ready (nc:ready?))
        ($sent (map-atom ((0 101) (1 102) (2 103) (3 104)) $pair
                 (let ($index $message) $pair (ncu:delivery (index-atom $keys $index) (ncu:delivered $message)))))
        ($second-message (ncu:delivery $k1 (ncu:delivered 999)))
        ($withdrawn (map-atom ("t4" "t5" "nobody") $task (nc:withdraw $task)))
        ; A delete key is made once and adopted after; a delete of the message closes the notice.
        ($d1 (nc:delete-key "t1" (ncu:lane))) ($d1-again (nc:delete-key "t1" (ncu:lane)))
        ($d1-deleted (ncu:delivery $d1 (ncu:delivered 0)))
        ; A definite non-delivery clears the key; the next attempt makes another.
        ($d2 (nc:delete-key "t2" (ncu:lane))) ($d2-not-sent (ncu:delivery $d2 (ncu:not-sent))) ($d2-next (nc:delete-key "t2" (ncu:lane)))
        ; A withdrawn notice is deleted unprocessed, only for its own message id.
        ($d4 (nc:delete-key "t4" (ncu:lane))) ($d4-wrong (ncu:delivery $d4 (ncu:delivered 999))) ($d4-right (ncu:delivery $d4 (ncu:delivered 104)))
        ; An open notice without a message gets a key too; a task without a notice has none.
        ($d5 (nc:delete-key "t5" (ncu:lane))) ($nobody (nc:delete-key "nobody" (ncu:lane)))
        ($after (nc:deletable))
        ($states (ncu:states)))
   (nt:require the-cleanup-reads-and-writes-its-notices
     (and (and (and $ready (== $sent (True True True True))) (and (== $second-message False) (== $withdrawn (True True True))))
          (and (and (and (== $d1 $d1-again) (ncu:key? $d1)) (and $d1-deleted (and $d2-not-sent (not (== $d2 $d2-next)))))
               (and (and (== ($d4-wrong $d4-right) (False True)) (and (ncu:key? $d5) (== $nobody none)))
                    (and (ncu:only-t2? $after)
                         (== $states (("t1" deleted) ("t2" submitted) ("t3" submitted) ("t4" deleted) ("t5" withdrawing)))))))))

!(let* (($_ (tcf:start "expiry"))
        ($keys (map-atom (list:range 0 3) $n
                 (let* (($task (str:concat "t" (repr (+ $n 1)))) ($update (str:concat "u" (repr $n))))
                   (ncu:register $task $update (+ 1000.0 $n)))))
        ($_ (tcf:call "mark-processed" (1100.0 ("u0" "u1" "u2"))))
        ($_ (map-atom (list:range 0 3) $n (ncu:delivery (index-atom $keys $n) (ncu:delivered (+ 101 $n)))))
        ($held (nc:delete-key "t1" (ncu:lane)))
        ; Through a ledger that refuses every request for a delete key: t1 holds one, t2 does not.
        ($_ (change-state! &ncu-refuse True))
        ($t1 (nc:delete (car-atom (nc:deletable)) 1100.0))
        ($faults-t1 (get-state &ncu-faults))
        ($t2 (nc:delete (car-atom (cdr-atom (nc:deletable))) 1100.0))
        ($faults-t2 (get-state &ncu-faults))
        ($_ (change-state! &ncu-refuse False))
        ; Past Telegram's 48 hours every notice is expired, once, and none is deletable.
        ($pumped (nc:delete-rows (nc:deletable) (+ 1002.0 172801)))
        ($left (nc:deletable))
        ($states (ncu:states)))
   (nt:require a-stored-key-is-used-and-a-notice-past-48-hours-expires-once
     (and (and (ncu:key? $held) (and (== $faults-t1 0) (> $faults-t2 0)))
          (and (and (== $pumped 0) (== $left ()))
               (== $states (("t1" expired) ("t2" expired) ("t3" expired)))))))

; One owned notice: registered, submitted, delivered as message 501, its
; input processed when PROCESSED; on the store NAME. Its send key.
(= (ncu:seed $name $processed)
   (let* (($_ (tcf:start $name))
          ($send (ncu:register "own" "7" 0.0))
          ($_ (ncu:delivery $send (ncu:delivered 501)))
          ($_ (if $processed (tcf:call "mark-processed" (1.0 ("7"))) unprocessed)))
     $send))
; The notice of TASK as (task update lane send created message processed delete state checked).
(= (ncu:notice $task)
   (let* (($db (db:connect (tcf:socket))) ($view (db:snapshot $db inputs))
          ($rows (collapse (match $view (input-notice $task $u $l $s $c $m $p $d $st $k) ($task $u $l $s $c $m $p $d $st $k))))
          ($_ (db:close $view)) ($_ (db:close $db)))
     (if (== $rows ()) none (car-atom $rows))))
(= (ncu:processed)
   (let* (($db (db:connect (tcf:socket))) ($view (db:snapshot $db inputs))
          ($ids (collapse (match $view (processed-input $id $time) $id)))
          ($_ (db:close $view)) ($_ (db:close $db)))
     $ids))

!(let* (($send (ncu:seed "send-receipt" True))
        ($replaced (ncu:delivery $send (ncu:delivered 999))))
   (nt:require a-send-receipt-cannot-replace-the-owned-message
     (and (== $replaced False) (== (index-atom (ncu:notice "own") 5) 501))))

!(let* (($_ (ncu:seed "delete-receipt" True))
        ($key (nc:delete-key "own" (ncu:lane)))
        ($wrong (ncu:delivery $key (ncu:delivered 999)))
        ($own (ncu:delivery $key (ncu:delivered 0))))
   (nt:require a-delete-receipt-must-match-its-target-and-an-eligible-notice
     (and (and (== $wrong False) (== $own True)) (== (index-atom (ncu:notice "own") 8) deleted))))

!(let* (($_ (ncu:seed "not-sent" True))
        ($old (nc:delete-key "own" (ncu:lane)))
        ($failed (ncu:delivery $old (ncu:not-sent)))
        ($key (nc:delete-key "own" (ncu:lane)))
        ($same (nc:delete-key "own" (ncu:lane)))
        ($stored (index-atom (ncu:notice "own") 7))
        ($digits (index-atom (str:split "." $stored) 2)))
   (nt:require a-definitely-unsent-delete-gets-a-fresh-persisted-identity
     (and (and (== $failed True) (not (== $stored $old)))
          (and (and (ncu:key? $stored) (== (str:char-length $digits) 20))
               (and (== $key $stored) (== $same $stored))))))

!(let* (($_ (ncu:seed "mistaken" False))
        ($key (nc:delete-key "own" (ncu:lane)))
        ($early (ncu:delivery $key (ncu:delivered 0)))
        ($withdrawn (nc:withdraw "own"))
        ($done (ncu:delivery $key (ncu:delivered 0)))
        ($other (ncu:delivery (str:concat (ncu:lane) ".999") (ncu:delivered 0)))
        ($notice (ncu:notice "own")))
   (nt:require a-mistaken-notice-is-withdrawn-without-completing-its-input
     (and (and (== ($early $withdrawn $done $other) (False True True False)) (== (index-atom $notice 6) 0))
          (and (== (index-atom $notice 8) deleted) (== (ncu:processed) ())))))

!(let* (($_ (tcf:stop)) ($_ (nt:all-ran 6))) (println! UNIT_NOTICE_CLEANUP_OK))
