; The turns and their actions in the native ledger, each scenario on a store
; of its own (tests/task_context_fixture.metta): an answered prompt marks an
; action observed only when it carried every attempt's result and the
; receipt exists, and the protected view moves on; topics keep the implicit
; conversation, their notes and revisions; the ledger's clock orders turns
; among requests.
!(import! &self ../task_context_fixture.metta)
!(import! &self (library lib_import))
!(import! &self (library list))
!(import! &self ../../src/state_ledger.metta)

(= (tec:router) (JsonObject ((JsonPair "advertised" (tcf:strings ("tool"))) (JsonPair "executable" (tcf:strings ("tool")))
                             (JsonPair "permitted" (tcf:strings ("tool"))))))
(= (tec:batch $commands $limit)
   (tcf:encoded (JsonObject ((JsonPair "commands" (tcf:commands $commands)) (JsonPair "limit" (JsonNumber (repr $limit)))))))
(= (tec:returned $result) (JsonObject ((JsonPair "disposition" (JsonString "returned")) (JsonPair "result" (JsonString $result)))))
(= (tec:lookup $pairs $key)
   (let $found (filter-atom $pairs $pair (== (car-atom $pair) $key)) (if (== $found ()) -1 (index-atom (car-atom $found) 1))))
(= (tec:serial $captured) (case $captured (((captured $serial $revision $mode $owner) $serial) ($refused $refused))))
(= (tec:ticket $issued) (case $issued (((issued $ticket) $ticket) ($refused $refused))))
(= (tec:observed $actions)
   (filter-atom (map-atom $actions $row (if (preq:member? (index-atom $row 7) (1 True true)) (index-atom $row 1) none)) $ticket (not (== $ticket none))))

; An answered prompt marks an action observed only when it carried every
; attempt's result and the receipt exists (lean/pettaclaw/ObservedReceipts.lean);
; the protected view then moves on.
!(let* (($_ (tcf:start "presentations"))
        ($_ (tcf:accept "r1" "work one"))
        ($tickets (map-atom (list:range 0 4) $n
                    (let $serial (tec:serial (tcf:capture "r1" (str:concat "b" (repr $n)) (tec:router) ""))
                      (tec:ticket (tcf:decide $serial "command" "batch"
                        (tec:batch (("shell" (str:concat "ls " (repr $n))) ("shell" (str:concat "cat " (repr $n)))) 2))))))
        (($one $two $three $four) $tickets)
        ($_ (map-atom ($one $two $three) $t (tcf:attempt $t 0 (tcf:strings ("shell" "ls")) (tec:returned "a"))))
        ($_ (map-atom ($one $two) $t (tcf:attempt $t 1 (tcf:strings ("shell" "cat")) (tec:returned "b"))))
        ($_ (tcf:attempt $three 1 (tcf:strings ("shell" "cat")) none))
        ($_ (tcf:attempt $four 0 (tcf:strings ("shell" "ls")) (tec:returned "c")))
        ($_ (map-atom ($one $two $three) $t (tcf:report $t (str:concat "batch " $t))))
        ($before (tcf:protected-tickets "r1"))
        ($counts (map-atom ((($one 0)) () (($one 0) ($one 1) ("elsewhere:9" 0)) (($one 0) ($one 1))
                            (($three 0) ($three 1)) (($four 0))) $calls (tcf:observe-presented $calls)))
        ($between (tcf:protected-tickets "r1"))
        ($second (tcf:observe-presented (($two 1) ($two 0) ($three 0))))
        ($after (tcf:protected-tickets "r1"))
        ($observed (tec:observed (tcf:actions))))
   (nt:require an-answered-prompt-marks-only-wholly-carried-receipted-actions
     (and (and (== (size-atom $before) 2) (== (preq:append $counts ($second)) (0 0 1 0 0 0 1)))
          (and (and (== (car-atom $between) (index-atom $before 1))
                    (not (preq:member? (car-atom $before) (preq:append $after $between))))
               (and (== (size-atom $observed) 2)
                    (and (preq:member? (car-atom $before) $observed) (preq:member? (index-atom $before 1) $observed)))))))

; Topics: the implicit conversation, a selected topic with its notes and
; revision, the quiet conversation, a reselection that keeps the notes; any
; non-empty text names a topic, and an empty name is refused.
(= (tec:foreground)
   (case (state:ledger "topics" ())
     (((ledger:topics $active $rows)
       (let $found (filter-atom $rows $row (== (car-atom $row) $active))
         (if (== $found ()) none (car-atom $found))))
      ($unread none))))
!(let* (($_ (tcf:start "topics"))
        ($initial (topics))
        ($selected (topic-select "research"))
        ($_ (topic-note "first notes é \"quoted\""))
        ($_ (topic-note "second notes"))
        ($after (tec:foreground))
        ($_ (topic-select "conversation"))
        ($quiet ((topics:context) (tec:foreground)))
        ($_ (topic-select "research"))
        ($kept (topics:context))
        ($bad (topic-select "bad name!")))
   (nt:require topics-keep-the-conversation-their-notes-and-revisions
     (and (and (tcf:has-text $initial "\"active\":\"conversation\"") (== $after ("research" 2)))
          (and (and (== $quiet ("" ("conversation" 0))) (tcf:has-text $kept "second notes"))
               (and (== $bad "active topic: bad name!")
                    (and (== (map-atom ("a" "čeština" "research é" (tcf:repeat "x" 200)) $good (topics:valid-name? $good)) (True True True True))
                         (and (== (map-atom ("" research 7) $refused (topics:valid-name? $refused)) (False False False))
                              (== (topic-select "") "topic-select: a topic is named by non-empty text"))))))))

; The ledger's clock orders turns among requests.
!(let* (($_ (tcf:start "clock"))
        ($_ (tcf:accept "a" "first"))
        ($first (tec:serial (tcf:capture "a" "b" (tec:router) "")))
        ($_ (tcf:accept "b" "second"))
        ($second (tec:serial (tcf:capture "b" "b" (tec:router) "")))
        ((dump $meta $turns $arrivals) (tcf:call "turn-dump" ()))
        ; A turn is (turn serial state revision mode owner focus digest router guard position).
        ($turn-at (map-atom $turns $turn (let $fields (cdr-atom $turn) ((car-atom $fields) (index-atom $fields 9)))))
        ($first-at (tec:lookup $turn-at $first)) ($second-at (tec:lookup $turn-at $second))
        ($a (tec:lookup $arrivals "a")) ($b (tec:lookup $arrivals "b")))
   (nt:require the-clock-orders-turns-among-requests
     (and (< $a $first-at) (and (< $first-at $b) (< $b $second-at)))))

; Every turn and effect method once, with the refusals and repeats each one
; has. The ledger attests a receipted, observed action and finishes its
; request once; restored turns cannot be decided; the native recovery reports
; the one batch whose admitted commands all have durable results, and only
; once; the store keeps its mode.
!(import! &self ../../src/turn_frame_cetta.metta)
; A presented receipt: its ticket and the digest of the payload it carried.
(= (tec:present $ticket $payload) (tcf:observe (($ticket (tcf:digest (JsonString $payload))))))
(= (tec:truth $answer) (preq:member? $answer (True true)))
!(let* (($_ (tcf:start "lifecycle"))
        ($_ (tcf:accept "task-1" "do the thing"))
        ($_ (tcf:call "request-accept" ("verified" "exact" (str:concat "sha256:" (tcf:digest (JsonString "exact output"))) "task" "exact"
                                        (tcf:digest (JsonString "exact")) (tcf:rid))))
        ($_ (tcf:accept-kind "input:1" "a message" "message"))
        ($_ (tcf:control "research" none none)) ($_ (tcf:control "research" none none))
        ($_ (tcf:control none True none))
        ($paused (tcf:capture "task-1" "boundary" (tec:router) ""))
        ($_ (tcf:control none False none))
        ($_ (tcf:control none none "{\"r\":3}")) ($_ (tcf:control none none "{\"r\":3}"))
        ($serial (tec:serial (tcf:capture "task-1" "boundary" (tec:router) "g")))
        ($early (tcf:decide (+ $serial 1) "command" "shell" "\"ls\""))
        ($ticket (tec:ticket (tcf:decide $serial "command" "shell" (tcf:encoded (JsonObject ((JsonPair "argv" (tcf:strings ("ls" "-l")))))))))
        ($repeat (tcf:decide $serial "text" "" ""))
        ($reports ((tcf:report $ticket (tcf:repeat "out é\n" 3)) (tcf:report $ticket "again") (tcf:report "nobody:1" "x")))
        ($_ (tcf:observe (($ticket "wrong"))))
        ($unobserved (tec:observed (tcf:actions)))
        ($_ (tec:present $ticket (tcf:repeat "out é\n" 3)))
        ($observed (tec:observed (tcf:actions)))
        ($attested (tcf:call "attest" ("task-1" $ticket (tcf:rid))))
        ($finished ((tcf:call "finish" ("task-1" $ticket (tcf:rid))) (tcf:call "finish" ("task-1" $ticket (tcf:rid)))))
        ($text-turn (tec:serial (tcf:capture "verified" "b2" (tec:router) "")))
        ($_ (tcf:decide $text-turn "text" "" ""))
        ($exact-turn (tec:serial (tcf:capture "verified" "b3" (tec:router) "")))
        ($exact (tec:ticket (tcf:decide $exact-turn "command" "shell" "\"cat\"")))
        ($_ (tcf:report $exact "exact output"))
        ($_ (tec:present $exact "exact output"))
        ($interrupted (tec:serial (tcf:capture "input:1" "b4" (tec:router) "")))
        ($_ (tcf:restore))
        ($after-restore (tcf:decide $interrupted "text" "" ""))
        ($commands (("argv" "one") ("argv" "two") ("argv" "three")))
        ($argv (map-atom ("one" "two" "three") $word (JsonObject ((JsonPair "argv" (tcf:strings ($word)))))))
        ($batch-turn (tec:serial (tcf:capture "input:1" "b5" (tec:router) "")))
        ($batch (tec:ticket (tcf:decide $batch-turn "command" "batch"
                  (tcf:encoded (JsonObject ((JsonPair "commands" (JsonArray $argv)) (JsonPair "limit" (JsonNumber "2"))))))))
        ($half-turn (tec:serial (tcf:capture "input:1" "b6" (tec:router) "")))
        ($half (tec:ticket (tcf:decide $half-turn "command" "batch"
                 (tcf:encoded (JsonObject ((JsonPair "commands" (JsonArray ((car-atom $argv)))) (JsonPair "limit" (JsonNumber "1"))))))))
        ($_ (tcf:attempt $batch 0 (car-atom $argv) (JsonObject ((JsonPair "disposition" (JsonString "ok")) (JsonPair "result" (JsonString "1"))))))
        ($_ (tcf:attempt $batch 1 (index-atom $argv 1) (JsonObject ((JsonPair "disposition" (JsonString "ok")) (JsonPair "result" (JsonString "2"))))))
        ($_ (tcf:attempt $half 0 (car-atom $argv) none))
        ($_ (tcf:restore))
        ($recovered ((turn:recover-actions) (turn:recover-actions)))
        ($mode (tcf:state-value "mode")))
   (nt:require every-turn-and-effect-method-has-its-refusals-and-repeats
     (and (and (== (map-atom $reports $r (tec:truth $r)) (True False False)) (and (== $unobserved ()) (== $observed ($ticket))))
          (and (and (tec:truth $attested) (== (map-atom $finished $f (tec:truth $f)) (True False)))
               (and (and (== $recovered (1 0)) (== $mode "research"))
                    (and (== $paused paused) (== (map-atom ($early $repeat $after-restore) $d (== $d ignored)) (True True True))))))))

; The command receipts page a large result, and a command's position is
; reserved once: each attempt as the native dispatcher records it.
!(import! &self ../../src/request_state_cetta.metta)
(= (tec:pages $cursor $left)
   (let $page (json-parse (turn:command-receipts $cursor))
     (case (json-object-get $page "next_cursor")
       (((JsonString $next) (if (<= $left 0) ($page) (cons-atom $page (tec:pages $next (- $left 1)))))
        ($last ($page))))))
!(let* (($_ (tcf:start "receipts"))
        ($big (tcf:repeat "🧪 \"quoted\"\\n" 3000))
        ($reserved (map-atom ((0 ("help")) (1 ("shell" "ls")) (2 ("cat" "x"))) $entry
                     (let ($n $command) $entry
                       (let* (($text (tcf:encoded (tcf:strings $command)))
                              ($begun (tcf:call "attempt-begin" ("t" $n $text (tcf:rid))))
                              ($result (if (== $n 0) $big "small"))
                              ($outcome (tcf:encoded (JsonObject ((JsonPair "disposition" (JsonString "returned")) (JsonPair "result" (JsonString $result))))))
                              ($_ (if (== $n 1) ok (tcf:call "attempt-result" ("t" $n $text $outcome (tcf:rid))))))
                         $begun))))
        ($repeat (tcf:call "attempt-begin" ("t" 0 (tcf:encoded (tcf:strings ("help"))) (tcf:rid))))
        ($pages (tec:pages "" 100))
        ($recent (json-parse (turn:command-receipts "2:0"))))
   (nt:require the-receipts-page-a-large-result-and-a-position-is-reserved-once
     (and (and (== $reserved (created created created)) (not (== $repeat created)))
          (and (> (size-atom $pages) 3) (not (== (json-object-get $recent "receipts") JsonNull))))))

!(let* (($_ (tcf:stop)) ($_ (nt:all-ran 5))) (println! UNIT_TURN_EFFECT_CLAIMS_OK))
