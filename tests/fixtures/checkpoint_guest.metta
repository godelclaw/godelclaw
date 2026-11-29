; A client of the native checkpoint (src/checkpoint_ledger_cetta.metta) at
; METTACLAW_INPUT_LEDGER_SOCKET for tests/unit/checkpoint_ledger.metta. Each
; case prints what it read or wrote; CHECKPOINT_CASE names the case and
; CHECKPOINT_TEXT a file whose text a case writes.
!(import! &self ../../src/checkpoint_ledger_cetta.metta)
!(import! &self (library fs))
!(import! &self (library system))

(= (ckg:case) (system:getenv-or-default "CHECKPOINT_CASE" ""))
(= (ckg:text) (fs:read-text (system:getenv-or-default "CHECKPOINT_TEXT" "")))
(= (ckg:run "read") (READ (checkpoint:read)))
(= (ckg:run "write-empty") (WROTE (checkpoint:write "" () "" 1.0)))
(= (ckg:run "failed-read") (FAILED (erv:failed? (checkpoint:read))))
; The same occurrence replays; another payload under its id is refused; a new
; occurrence of an equal payload applies.
(= (ckg:run "occurrences")
   (let* (($a (checkpoint:write-with-id "A" ("" "one" "one") "" 1.0 "ck1.a"))
          ($b (checkpoint:write-with-id "B" ("two") "" 2.0 "ck1.b"))
          ($replayed (checkpoint:write-with-id "A" ("" "one" "one") "" 1.0 "ck1.a"))
          ($after-replay (checkpoint:read))
          ($collision (erv:failed? (checkpoint:write-with-id "wrong" () "" 1.0 "ck1.a")))
          ($after-collision (checkpoint:read))
          ($new (checkpoint:write-with-id "A" ("one") "" 1.0 "ck1.new-a"))
          ($last (checkpoint:read)))
     (OCCURRENCES $a $b $replayed $after-replay $collision $after-collision $new $last)))
; Full writes allocate distinct occurrences for equal payloads.
(= (ckg:run "full-writes")
   (let* (($a (checkpoint:write "A" () "" 1.0)) ($b (checkpoint:write "B" () "" 2.0)) ($again (checkpoint:write "A" () "" 1.0)))
     (FULL $a $b $again (checkpoint:read))))
(= (ckg:run "write-text")
   (let* (($text (ckg:text)) ($wrote (checkpoint:write $text ("large") "" 3.0)) ($read (checkpoint:read)))
     (WROTE $wrote (== $read (1 $text)))))
(= (ckg:run "same-text") (let $text (ckg:text) (SAME (== (checkpoint:read) (1 $text)))))
; A write the server refuses leaves the checkpoint as it was, and the server serves the next.
(= (ckg:run "refused")
   (let* (($before (checkpoint:write "before" () "" 1.0))
          ($refused (erv:failed? (checkpoint:write (ckg:text) ("refused") "" 2.0)))
          ($kept (checkpoint:read))
          ($after (checkpoint:write "after" () "" 3.0)))
     (REFUSED $before $refused $kept $after (checkpoint:read))))
(= (ckg:run "stalled") (FAILED (erv:failed? (checkpoint:call-with-timeout "working-set" () 50))))

!(println! (ckg:run (ckg:case)))
!(println! CHECKPOINT_GUEST_DONE)
