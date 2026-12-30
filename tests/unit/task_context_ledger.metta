; The task context in the native ledger, with the requests and the turns in
; one collection. A batch begun in the same chat covers the earlier one, a
; batch of another chat stays active; a message's inputs are fixed once
; linked while a task gathers them; a turn's proposal can be repeated but not
; changed. Every lookup and update reads its own records whatever else
; the store holds: the store answers a pattern from one index, and the index
; keys only strings and symbols, so every field the ledger looks up by is one.
; The verbs run as a client over db:connect, so each candidate the store reads
; is one DbCandidateNextV1 request, which the counting server
; (tests/fixtures/counting_ledger_server.metta) counts.
!(import! &self ../task_context_fixture.metta)
!(import! &self (library list))
!(import! &self ../../src/input_ledger.metta)

(= (tcl:router) (JsonObject ((JsonPair "advertised" (tcf:strings ("tool"))) (JsonPair "executable" (tcf:strings ("tool")))
                             (JsonPair "permitted" (tcf:strings ("tool"))))))
(= (tcl:serial $captured) (case $captured (((captured $serial $revision $mode $owner) $serial) ($refused $refused))))
(= (tcl:ticket $issued) (case $issued (((issued $ticket) $ticket) ($refused $refused))))
(= (tcl:status $request) (case (tcf:call "request-get" ($request none)) (((got $id $kind $checker $status $processed $note $excerpt) $status) ($other $other))))
(= (tcl:failed? $answer) (case $answer (((Error $where $why) True) ($other False))))

!(let* (($_ (tcf:start "contexts"))
        ($_ (tcf:accept-kind "input:a" "first message" "message"))
        ($_ (tcf:accept-kind "input:b" "first and second" "message"))
        ($_ (tcf:accept-kind "input:c" "another chat" "message"))
        ($_ (tcf:accept "task-1" "child work"))
        ($_ (tcf:accept "waiting" "needs a reply"))
        ($links (map-atom (("input:a" ("u1")) ("input:b" ("u1" "u2")) ("input:c" ("u1")) ("input:b" ("u3"))
                           ("task-1" ("u9")) ("task-1" ("u8")))
                  $link (let ($request $inputs) $link (tcf:link-inputs $request $inputs))))
        ($linked (map-atom ("u1" "u9" "none") $input (tcf:call "linked" ($input))))
        ($_ (tcf:begin "input:a" "operator-event" none "chat-1" none))
        ($_ (tcf:begin "input:c" "operator-event" "input:a" "chat-2" none))
        ($_ (tcf:begin "input:b" "operator-event" "input:c" "chat-1" none))
        ($covered (map-atom ("input:a" "input:c") $request (tcl:status $request)))
        ($serial (tcl:serial (tcf:capture "task-1" "b1" (tcl:router) "")))
        ($commands (tcf:encoded (tcf:commands (("ls") ("cat" "f")))))
        ($listed (tcf:commands (("ls") ("cat" "f"))))
        ($ticket (tcl:ticket (tcf:decide $serial "command" "batch"
                   (tcf:encoded (JsonObject ((JsonPair "commands" $listed) (JsonPair "limit" (JsonNumber "2"))))))))
        ($first (tcf:call "task-proposal" ($serial "task-1" $commands "admitted" (tcf:rid))))
        ($again (tcf:call "task-proposal" ($serial "task-1" $commands "admitted" (tcf:rid))))
        ($changed (tcf:call "task-proposal" ($serial "task-1" (tcf:encoded (tcf:commands (("rm")))) "admitted" (tcf:rid)))))
   (nt:require a-batch-covers-its-chat-and-a-proposal-cannot-change
     (and (and (== $links (ok ok ok conflict ok ok)) (== (index-atom $linked 1) (("task-1" ("u8" "u9")))))
          (and (and (== (index-atom $linked 2) ()) (== $covered ("covered" "active")))
               (and (== ($first $again) (ok ok)) (== $changed conflict))))))

; Sixty turns, each with a proposal, a receipt and its observation; then the
; reads and updates of one request, each within its bound of candidate reads
; (the same counts hold at 20 turns as at 60: about twice each is allowed).
(= (tcl:count-file) (path:join (nt:required-env "HOME") "candidates"))
(= (tcl:count) (if (fs:exists (tcl:count-file)) (size-atom (filter-atom (str:split "\n" (fs:read-text (tcl:count-file))) $line (== $line "x"))) 0))
(= (tcl:cost $verb $arguments)
   (let* (($before (tcl:count))
          ($db (db:connect (tcf:socket)))
          ($answer (input-ledger:perform $db $verb $arguments))
          ($_ (db:close $db)))
     ($answer (- (tcl:count) $before))))
!(let* (($_ (tcf:start-module "costs" 268435456 "tests/fixtures/counting_ledger_server.metta" (("CANDIDATE_COUNT_FILE" (tcl:count-file)))))
        ($turns (map-atom (list:range 0 60) $n
                  (let* (($key (str:concat "r" (repr $n)))
                         ($_ (tcf:accept $key (str:concat "work " (repr $n))))
                         ($serial (tcl:serial (tcf:capture $key "b" (tcl:router) "")))
                         ($digits (repr $n))
                         ($number (JsonArray ((JsonNumber $digits))))
                         ($ticket (tcl:ticket (tcf:decide $serial "command" "t" (tcf:encoded $number))))
                         ($_ (tcf:call "task-proposal" ($serial $key (tcf:encoded (JsonArray ($number))) "admitted" (tcf:rid))))
                         ($payload (str:concat "out " (repr $n)))
                         ($_ (tcf:report $ticket $payload))
                         ($digest (tcf:digest (JsonString $payload)))
                         ($_ (tcf:observe (($ticket $digest)))))
                    $ticket)))
        ($_ (tcf:begin "r1" "tick" none "" none))
        ((census $processed $notices $requests $others) (tcf:call "census" ()))
        ($ticket (index-atom $turns 7))
        ($bounds (("request-get" ("r7" none) 4) ("actions" ((ticket $ticket)) 8) ("task-family" ("r7") 22)
                  ("task-resume" ("r7") 14) ("task-call" (7 $ticket) 6) ("task-view" (("r7")) 66)
                  ("task-begin" ("r7" "tick" none "" none "rq1.cost") 30) ("decide" (999 "text" "" "" "rq1.cost2") 4)))
        ($costs (map-atom $bounds $bound
                  (let ($verb $arguments $most) $bound
                    (let ($answer $reads) (tcl:cost $verb $arguments)
                      ($verb $reads $most (tcl:failed? $answer)))))))
   (nt:require reads-and-updates-touch-their-own-records-and-not-the-store
     (and (> (+ (+ $processed $notices) (+ $requests $others)) 500)
          ; every verb read some candidates, none more than its bound
          (== (filter-atom $costs $cost (let ($verb $reads $most $failed) $cost (or $failed (or (< $reads 1) (> $reads $most))))) ()))))

; A question waits for its person. What they write in the same chat, or where
; no chat is named, is the reply; a notice, or what is said in another, is not.
(= (tcl:reply $name $source $chat)
   (let* (($_ (tcf:start $name)) ($_ (tcf:accept-kind "question" "which folder?" "message"))
          ($_ (tcf:begin "question" "operator-event" "" "research" none)) ($_ (tcf:dispose "question" "waiting-user" "which folder?"))
          ($_ (tcf:accept-kind "next" "this one" (if (== $source "operator-event") "message" "notification")))
          ($_ (tcf:begin "next" $source "question" $chat none)))
     (tcf:call "task-family" ("next"))))
!(nt:require neither-a-notice-nor-another-chat-answers-a-question
   (== ((tcl:reply "same" "operator-event" "research") (tcl:reply "console" "operator-event" "")
        (tcl:reply "other" "operator-event" "elsewhere") (tcl:reply "notice" "channel-event" "research"))
       ((family "question" ("question" "next")) (family "question" ("question" "next")) (family "next" ("next")) (family "next" ("next")))))

; A request is cancelled after its commands were decided: the next one does not
; begin, and the one under way still gets its result. Nor does anything begin
; that was asked of the model before and decided after. What is asked later is
; decided knowing of it, as the agent's own work is that goes on.
(= (tcl:asked $request) (tcl:serial (tcf:capture $request "prompt" (tcl:router) "")))
(= (tcl:decided $serial) (tcl:ticket (tcf:decide $serial "command" "batch" "synthetic")))
(= (tcl:begins $ticket $position) (tcf:call "attempt-begin" ($ticket $position "command" (tcf:rid))))
(= (tcl:cancelled $name $request $kind)
   (let* (($_ (tcf:start $name)) ($_ (tcf:accept-kind $request "do two things" $kind)) ($_ (tcf:begin $request "operator-event" "" "research" none))
          ($ticket (tcl:decided (tcl:asked $request))) ($first (tcl:begins $ticket 0)) ($pending (tcl:asked $request))
          ($cancel (tcf:call "request-cancel" ($request (tcf:rid))))
          ($result (tcf:call "attempt-result" ($ticket 0 "command" "done" (tcf:rid)))) ($second (tcl:begins $ticket 1))
          ($late (tcl:begins (tcl:decided $pending) 0)) ($anew (tcl:begins (tcl:decided (tcl:asked $request)) 0)))
     ($first $cancel $result $second $late $anew)))
!(nt:require nothing-decided-before-the-cancellation-begins-after-it
   (== ((tcl:cancelled "cancelled" "job" "message") (tcl:cancelled "own" "autonomous" "autonomous"))
       ((created True True withheld withheld created) (created True True withheld withheld created))))

!(let* (($_ (tcf:stop)) ($_ (nt:all-ran 4))) (println! UNIT_TASK_CONTEXT_LEDGER_OK))
