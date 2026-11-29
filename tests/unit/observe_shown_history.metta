; scripts/observe_shown_history_cetta.metta marks the receipts carried before
; the conversation window. Four batches on the native ledger, each of two calls
; and a receipt; the second batch's last call was interrupted, and the window
; starts after the second batch's entries. A dry run marks nothing; --apply
; marks the first batch, whose calls all lie before the start, and not the
; interrupted one (the rule an answered prompt uses) nor the two after the
; start. A second run finds nothing left. A start inside the third batch counts
; its window call as carried too, across two prompts.
!(import! &self ../task_context_fixture.metta)
!(import! &self (library list))

(= (osh-unit:router) (JsonObject ((JsonPair "advertised" (tcf:strings ("tool"))) (JsonPair "executable" (tcf:strings ("tool")))
                                  (JsonPair "permitted" (tcf:strings ("tool"))))))
(= (osh-unit:returned $result) (JsonObject ((JsonPair "disposition" (JsonString "returned")) (JsonPair "result" (JsonString $result)))))
(= (osh-unit:field $object $name)
   (case $object
     (((JsonObject $pairs)
       (let $found (filter-atom $pairs $pair (case $pair (((JsonPair $key $value) (== $key $name)) ($other False))))
         (if (== $found ()) missing (case (car-atom $found) (((JsonPair $found-key $found-value) $found-value))))))
      ($other-object missing))))
(= (osh-unit:plain $value)
   (case $value
     (((JsonString $text) $text) ((JsonNumber $digits) (str:string->number $digits))
      ((JsonBool $truth) (preq:member? $truth (True true))) ((JsonArray $items) (map-atom $items $item (osh-unit:plain $item)))
      ($other $other))))
; The script on the ledger, as an operator runs it: (code report stderr).
(= (osh-unit:script $arguments)
   (case (proc:run (list:append ((system:executable) "--no-results" "--lang" "petta" "--profile" "extended" "--import-mode" "ancestor-walk"
                                 (path:join (nt:required-env "TEST_REPOSITORY") "scripts/observe_shown_history_cetta.metta"))
                                $arguments)
                   (nt:required-env "TEST_REPOSITORY") (nt:environment (nt:required-env "HOME")) 120000 1048576)
     (((proc:exited $code $out $err) ($code (if (== $code 0) (json-parse $out) none) $err))
      ($failed (failed (repr $failed) none "")))))
(= (osh-unit:run $flags)
   (case (osh-unit:script (list:append ("--socket" (tcf:socket)) $flags))
     (((0 $report $err)
       (map-atom ("window" "start" "applied" "tickets") $name (osh-unit:plain (osh-unit:field $report $name))))
      ($other (let $_ (println! (OSH_SCRIPT_FAILED $flags $other)) failed)))))
; Each ticket and whether it is observed, in the order given.
(= (osh-unit:observed $tickets)
   (let $actions (tcf:call "actions" ("all"))
     (map-atom $tickets $ticket
       (let $rows (filter-atom $actions $row (== (index-atom $row 1) $ticket))
         (case $rows ((($only) (preq:member? (index-atom $only 7) (1 True true))) ($other-rows (rows $other-rows))))))))
(= (osh-unit:window $start $id)
   (tcf:call "meta-put" ((str:concat "task_window:conversation:" (tcf:owner))
                         (str:join "" ("{\"version\": 1, \"start\": " (repr $start) ", \"summary\": \"\"}")) $id)))

!(let* (($_ (tcf:start "shown"))
        ($_ (tcf:accept "r1" "work"))
        ($_ (tcf:begin "r1" "operator-event" none "chat" none))
        ($tickets (map-atom (list:range 0 4) $n
                    (let* (((captured $serial $revision $mode $owner) (tcf:capture "r1" (str:concat "b" (repr $n)) (osh-unit:router) ""))
                           ($commands (("shell" (str:concat "ls " (repr $n))) ("shell" (str:concat "cat " (repr $n)))))
                           ((issued $ticket) (tcf:decide $serial "command" "batch"
                                               (tcf:encoded (JsonObject ((JsonPair "commands" (tcf:commands $commands)) (JsonPair "limit" (JsonNumber "2")))))))
                           ($_ (tcf:call "task-proposal" ($serial "r1" (tcf:encoded (tcf:commands $commands)) "admitted" (tcf:rid))))
                           ($_ (tcf:attempt $ticket 0 (tcf:strings (car-atom $commands)) (osh-unit:returned "a")))
                           ; batch 1 was interrupted
                           ($_ (tcf:attempt $ticket 1 (tcf:strings (index-atom $commands 1)) (if (== $n 1) none (osh-unit:returned "b"))))
                           ($_ (tcf:report $ticket (str:concat "batch " (repr $n)))))
                      $ticket)))
        (($t0 $t1 $t2 $t3) $tickets)
        ($key (str:concat "task_window:conversation:" (tcf:owner)))
        ; Entries: the input, then two calls per batch: the window starts at the third batch.
        ($_ (osh-unit:window 5 "window-1"))
        ($dry (osh-unit:run ()))
        ($untouched (osh-unit:observed $tickets))
        ($applied (osh-unit:run ("--apply")))
        ($first (osh-unit:observed $tickets))
        ($again (osh-unit:run ("--apply")))
        ; A start inside the third batch: its first call lies before the start, its
        ; second is the window's first entry. Its results were carried, across two prompts.
        ($_ (osh-unit:window 6 "window-2"))
        ($straddling (osh-unit:run ("--apply")))
        ($second (osh-unit:observed $tickets)))
   (nt:require the-calls-before-the-window-count-as-carried
     (and (and (== $dry ($key 5 False ($t0))) (== $untouched (False False False False)))
          (and (and (== $applied ($key 5 True ($t0))) (== $first (True False False False)))
               (and (== (index-atom $again 3) ())
                    (and (== $straddling ($key 6 True ($t2))) (== $second (True False True False))))))))

; Without a ledger the script says how to name one, and a ledger it cannot
; reach ends it with the reason; a start that is not an integer leaves the
; window unset.
!(let* ((($bare-code $bare-report $bare-err) (osh-unit:script ()))
        (($gone-code $gone-report $gone-err) (osh-unit:script ("--socket" (path:join (nt:required-env "HOME") "absent.sock"))))
        (($bad-code $bad-report $bad-err) (osh-unit:script ("--socket")))
        ($_ (tcf:start "unset"))
        ($_ (tcf:accept "r1" "work"))
        ($_ (tcf:call "meta-put" ((str:concat "task_window:conversation:" (tcf:owner)) "{\"version\": 1, \"start\": 2.5}" "w")))
        ($fractional (osh-unit:run ())))
   (nt:require the-script-names-a-missing-ledger-and-a-start-it-cannot-use
     (and (and (== $bare-code 2) (tcf:has-text $bare-err "no native ledger"))
          (and (and (== $gone-code 1) (== $bad-code 2))
               (== $fractional (JsonNull 0 False ()))))))

!(let* (($_ (tcf:stop)) ($_ (nt:all-ran 2))) (println! UNIT_OBSERVE_SHOWN_HISTORY_OK))
