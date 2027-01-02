; The cognition's turn host on the native ledger (src/turn_frame_cetta.metta,
; src/request_state_cetta.metta). A receipt cursor pages the receipts it was
; made over, never newer arrivals; an answer closes a message only when its
; turn saw the whole context, the message has one input, and the answer went
; to the message's own chat.
!(import! &self ../task_context_fixture.metta)
!(import! &self (library list))
!(import! &self ../../src/request_state_cetta.metta)
!(import! &self ../../src/strategy_attempts_cetta.metta)
!(import! &self ../../channels/telegram.metta)

(= (thc:returned $text) (tcf:encoded (JsonObject ((JsonPair "result" (JsonString $text))))))
(= (thc:receipt-ids $page)
   (case (json-object-get $page "receipts")
     (((JsonArray $rows) (map-atom $rows $row (case (json-object-get $row "id") (((JsonString $id) $id) ($other $other)))))
      ($other ()))))

!(let* (($_ (tcf:start "cursor"))
        ($big (thc:returned (tcf:repeat "x" 10000)))
        ($_ (map-atom ("0" "1") $ticket
              (let $_ (tcf:call "attempt-begin" ($ticket 0 "[\"help\"]" (tcf:rid)))
                (tcf:call "attempt-result" ($ticket 0 "[\"help\"]" $big (tcf:rid))))))
        ($first (json-parse (turn:command-receipts)))
        ($cursor (case (json-object-get $first "next_cursor") (((JsonString $c) $c) ($none none))))
        ($_ (tcf:call "attempt-begin" ("new" 0 "[\"help\"]" (tcf:rid))))
        ($next (json-parse (turn:command-receipts $cursor))))
   (nt:require a-receipt-cursor-does-not-include-newer-arrivals
     (and (not (== $cursor none)) (not (preq:member? "new:0" (thc:receipt-ids $next))))))

(= (thc:status $request) (case (tcf:call "request-get" ($request none)) (((got $i $k $c $status $p $n $e) $status) ($other $other))))
!(let* (($_ (tcf:start "answers"))
        ($_ (map-atom ("arrival" "single") $name
              (let $_ (tcf:accept-kind $name "work" "message") (tcf:begin $name "operator-event" none "room" none))))
        ($_ (tcf:link-inputs "arrival" ("telegram-one" "telegram-two")))
        ($_ (tcf:link-inputs "single" ("telegram-three")))
        ($_ (turn:put "context-incomplete" 0))
        ; An arrival with other inputs than the answered one stays open.
        ($_ (turn:put "focus" "arrival"))
        ($_ (turn:close-answered ("send-telegram-chat" "room" "answer") "sent message 1"))
        ($arrival (thc:status "arrival"))
        ; A single input answered in another chat stays open; in its own chat it is addressed.
        ($_ (turn:put "focus" "single"))
        ($_ (turn:close-answered ("send" "answer") "sent message 2"))
        ($elsewhere (thc:status "single"))
        ($_ (turn:close-answered ("send-telegram-chat" "room" "answer") "sent message 3"))
        ($own (thc:status "single"))
        ($still (thc:status "arrival")))
   (nt:require an-answer-closes-only-its-own-single-input-message-in-its-own-chat
     (== ($arrival $elsewhere $own $still) ("active" "active" "addressed" "active"))))

!(let* (($_ (tcf:accept-kind "other-chat" "question" "message"))
        ($_ (tcf:begin "other-chat" "operator-event" none "-22" none))
        ($_ (tcf:link-inputs "other-chat" ("telegram:22")))
        ($_ (turn:put "focus" "other-chat"))
        ($_ (tg:set reply-chat "-22"))
        ($_ (turn:close-answered ("send" "ok") "sent message 7 to chat 11"))
        ($before (thc:status "other-chat"))
        ($_ (tg:set reply-chat "11"))
        ($_ (turn:close-answered ("send" "telegram:-22" "ok") "sent message 8 to chat -22 (in 2 parts: 8, 9)")))
   (nt:require delivery-receipt-identifies-the-actual-conversation
     (== ($before (thc:status "other-chat")) ("active" "addressed"))))

!(let* (($_ (tcf:accept-kind "terminal-task" "question" "message"))
        ($_ (tcf:begin "terminal-task" "operator-event" none "terminal" none))
        ($_ (tcf:link-inputs "terminal-task" ("mail:local")))
        ($_ (turn:put "focus" "terminal-task"))
        ($_ (turn:close-answered ("send" "mail:worker" "status") "MAILED worker id=a"))
        ($_ (turn:close-answered ("send" "retry") "MAIL_UNAVAILABLE: no local terminal"))
        ($before (thc:status "terminal-task"))
        ($_ (turn:close-answered ("send" "ok") "MAILED terminal id=b")))
   (nt:require only-a-terminal-receipt-addresses-its-request
     (== ($before (thc:status "terminal-task")) ("active" "addressed"))))

; A turn that saw an incomplete context, as a degraded history reply does,
; never closes its message: only a complete one does.
!(let* (($_ (tcf:start "degraded"))
        ($_ (tcf:accept-kind "arrival" "work" "message"))
        ($_ (tcf:begin "arrival" "operator-event" none "room" none))
        ($_ (tcf:link-inputs "arrival" ("telegram-one")))
        ($_ (turn:put "focus" "arrival"))
        ($_ (turn:put "context-incomplete" 1))
        ($_ (turn:close-answered ("send-telegram-chat" "room" "history unavailable") "sent message 1"))
        ($degraded (thc:status "arrival"))
        ($_ (turn:put "context-incomplete" 0))
        ($_ (turn:close-answered ("send-telegram-chat" "room" "answer") "sent message 2"))
        ($complete (thc:status "arrival")))
   (nt:require a-degraded-history-reply-cannot-close-its-work
     (== ($degraded $complete) ("active" "addressed"))))

; An exact-output checker finishes its request only on an observed result
; that is exactly the expected one, once; another result leaves it active.
(= (thc:router) (JsonObject ((JsonPair "advertised" (tcf:strings ("help"))) (JsonPair "executable" (tcf:strings ("help")))
                             (JsonPair "permitted" (tcf:strings ("help"))))))
(= (thc:exact-request $key $expected)
   (tcf:call "request-accept" ($key "specific output" (str:concat "sha256:" (turn:digest $expected)) "task" "specific output"
                               (tcf:digest (JsonString "specific output")) (tcf:rid))))
(= (thc:reported $key $payload)
   (let* (($serial (case (tcf:capture $key "request" (thc:router) "") (((captured $s $r $m $o) $s) ($not-captured $not-captured))))
          ($ticket (case (tcf:decide $serial "command" "help" "\"help\"") (((issued $t) $t) ($not-issued $not-issued))))
          ($_ (tcf:report $ticket $payload)))
     $ticket))
!(let* (($_ (tcf:start "exact"))
        ($_ (thc:exact-request "exact" "expected"))
        ($_ (thc:exact-request "other" "something else"))
        ($ticket (thc:reported "exact" "expected"))
        ($other-ticket (thc:reported "other" "expected"))
        ($unobserved (turn:finish-exact-results))
        ($digest (tcf:digest (JsonString "expected")))
        ($_ (tcf:observe (($ticket $digest) ($other-ticket $digest))))
        ($finished (turn:finish-exact-results))
        ($again (turn:finish-exact-results)))
   (nt:require an-exact-checker-finishes-only-its-observed-result-once
     (and (and (== ($unobserved $finished $again) (0 1 0)) (== (thc:status "exact") "achieved"))
          (== (thc:status "other") "active"))))

;; The prefix of an exact checker is ASCII case-insensitive: SHA256: names
;; the same checker, which finishes on its observed result.
!(let* (($_ (tcf:start "upper"))
        ($checker (str:concat "SHA256:" (turn:digest "expected")))
        ($content-digest (tcf:digest (JsonString "specific output")))
        ($_ (tcf:call "request-accept" ("upper" "specific output" $checker "task" "specific output" $content-digest (tcf:rid))))
        ($ticket (thc:reported "upper" "expected"))
        ($digest (tcf:digest (JsonString "expected")))
        ($_ (tcf:observe (($ticket $digest))))
        ($finished (turn:finish-exact-results)))
   (nt:require an-upper-case-checker-prefix-names-the-same-exact-checker
     (and (== $finished 1) (== (thc:status "upper") "achieved"))))

;; Attest and finish guard the ledger's record of an action: nothing attests
;; an unknown request, another request's ticket or an unobserved return, and
;; nothing finishes before an attest; each moves once, and only the finish
;; achieves the request.
(= (thc:same? $a $b) (== (repr $a) (repr $b)))
!(let* (($_ (tcf:start "guards"))
        ($_ (tcf:accept "w1" "work one"))
        ($_ (tcf:accept "w2" "work two"))
        ($t1 (thc:reported "w1" "payload1"))
        ($t2 (thc:reported "w2" "payload2"))
        ($early (tcf:call "finish" ("w1" $t1 (tcf:rid))))
        ($unknown (tcf:call "attest" ("nope" $t1 (tcf:rid))))
        ($foreign (tcf:call "attest" ("w1" $t2 (tcf:rid))))
        ($unobserved (tcf:call "attest" ("w1" $t1 (tcf:rid))))
        ($d1 (tcf:digest (JsonString "payload1")))
        ($_ (tcf:observe (($t1 $d1))))
        ($before (thc:status "w1"))
        ($attested (tcf:call "attest" ("w1" $t1 (tcf:rid))))
        ($attested-again (tcf:call "attest" ("w1" $t1 (tcf:rid))))
        ($between (thc:status "w1"))
        ($finished (tcf:call "finish" ("w1" $t1 (tcf:rid))))
        ($finished-again (tcf:call "finish" ("w1" $t1 (tcf:rid))))
        ($after (thc:status "w1")))
   (nt:require attest-and-finish-guard-the-record-of-an-action
     (and (thc:same? ($early $unknown $foreign $unobserved) (False False False False))
          (and (thc:same? ($attested $attested-again $finished $finished-again) (True False True False))
               (== ($before $between $after) ("active" "active" "achieved"))))))

;; A send that did not go out closes nothing, even for a single-input message
;; answered in its own chat.
!(let* (($_ (tcf:start "unsent"))
        ($_ (tcf:accept-kind "single" "work" "message"))
        ($_ (tcf:begin "single" "operator-event" none "room" none))
        ($_ (tcf:link-inputs "single" ("telegram-three")))
        ($_ (turn:put "context-incomplete" 0))
        ($_ (turn:put "focus" "single"))
        ($unsent (turn:close-answered ("send-telegram-chat" "room" "answer") "not sent"))
        ($status (thc:status "single"))
        ($sent (turn:close-answered ("send-telegram-chat" "room" "answer") "sent message 4"))
        ($closed (thc:status "single")))
   (nt:require a-send-that-did-not-go-out-closes-nothing
     (and (and (== $unsent 0) (== $status "active")) (== $closed "addressed"))))

; A turn up to its capture: begun, its context presented and prepared, the
; prepared text captured. Answers (begun captured).
(= (thc:capture-turn $n $prompt)
   (let* (($begun (turn:begin $n "continuation-tick" "" "[]"))
          ($_ (turn:context-presented "[]"))
          ($_ (turn:context-prepared (str:sha256 $prompt) 0))
          ($captured (turn:capture $prompt 0)))
     ($begun $captured)))
(= (thc:open $n $commands $limit)
   (let* (($turn (turn:broker-turn $n)) ($answer (turn:broker-begin $turn $commands $limit)))
     (case $answer
       (((1 $ticket) (let $_ (strategy:open-batch $turn $ticket) ($turn $ticket)))
        ($refused (refused $refused))))))

!(let* (($_ (tcf:start "broker")) ($_ (lifecycle-native:start))
        ($first (thc:capture-turn 1 "turn one"))
        ($stray (turn:broker-begin 5 (quote ((help))) 1))
        ($admitted (turn:broker-begin (turn:broker-turn 1) (quote ((help))) 1))
        ($second (thc:capture-turn 2 "turn two"))
        ($empty (turn:broker-begin (turn:broker-turn 2) (quote ()) 0)))
   (nt:require the-broker-answers-its-ticket
     (and (and (== ($first $second) ((1 1) (1 1))) (== $stray (0 "")))
          (and (case $admitted (((1 $ticket) (not (== $ticket ""))) ($other False))) (== $empty (1 ""))))))

!(let* (($_ (tcf:start "failed-provider")) ($_ (lifecycle-native:start))
        ($_ (thc:capture-turn 1 "turn one"))
        ($_ (turn:provider-failed))
        ($stale (turn:broker-begin (turn:broker-turn 1) (quote (())) 1))
        ($reason (turn:broker-feedback))
        ($actions (tcf:actions)))
   (nt:require a-failed-provider-cannot-admit-an-empty-or-stale-batch
     (and (== $stale (0 "")) (and (== $reason "{\"reason\":\"capture-already-settled\"}") (== $actions ())))))

!(let* (($_ (tcf:start "no-call")) ($_ (lifecycle-native:start))
        ($_ (thc:capture-turn 1 "turn one"))
        (($turn $ticket) (thc:open 1 (quote (3)) 1))
        ($reserved (strategy:reserve $turn 3))
        ($recorded (turn:command-result $turn returned 3 "COMMAND_ERROR: expected (skill arguments...)" 0))
        ($attempts (tcf:call "attempts" ((ticket $ticket)))))
   (nt:require a-command-that-is-no-call-keeps-its-result
     (and (== ($reserved $recorded) (1 1))
          (case $attempts ((((attempt $id 0 "3" $outcome $carried)) (tcf:has-text $outcome "COMMAND_ERROR: expected")) ($other False))))))

; Router edits between the calls, a missing file and an unknown tool cancel
; nothing: every call of the batch is recorded.
!(let* (($_ (tcf:start "metadata")) ($_ (lifecycle-native:start))
        ($_ (thc:capture-turn 1 "turn one"))
        ($commands (quote ((read-file "missing") (unknown-tool) (shell "printf later"))))
        (($turn $ticket) (thc:open 1 $commands 3))
        ($recorded (map-atom ((read-file "missing") (unknown-tool) (shell "printf later")) $command
                     (let* (($_ (tcf:control none none "changed"))
                            ($position (size-atom (tcf:call "attempts" ((ticket $ticket)))))
                            ($_ (strategy:reserve $turn $command)))
                       (turn:command-result $turn returned $command "result" $position))))
        ($attempts (tcf:call "attempts" ((ticket $ticket)))))
   (nt:require metadata-edits-and-bad-calls-do-not-cancel-the-batch
     (and (== $recorded (1 1 1)) (== (size-atom $attempts) 3))))

; A restart leaves the unfinished call uncertain; the next turn's fresh command
; still starts at its own first position, and the late receipt still lands.
!(let* (($_ (tcf:start "late")) ($_ (lifecycle-native:start))
        ($_ (thc:capture-turn 1 "turn one"))
        (($turn $old) (thc:open 1 (quote ((recent-messages "room" 6))) 1))
        ($_ (strategy:reserve $turn (recent-messages "room" 6)))
        ; the process restarts: the frame forgets it booted
        ($_ (turn:put "booted" False))
        ($_ (thc:capture-turn 2 "turn two"))
        ($uncertain (index-atom (car-atom (filter-atom (tcf:actions) $row (== (index-atom $row 1) $old))) 6))
        (($fresh-turn $fresh) (thc:open 2 (quote ((shell "fresh mutation"))) 1))
        ($late (tcf:report $old "late information"))
        ($_ (strategy:reserve $fresh-turn (shell "fresh mutation")))
        ($positions (map-atom (tcf:call "attempts" ((ticket $fresh))) $attempt (index-atom $attempt 2))))
   (nt:require a-late-receipt-does-not-cancel-a-fresh-command
     (and (and (== $uncertain "uncertain") (not (== $fresh $old)))
          (and (== $late True) (== $positions (0))))))

; Each command of a batch is reserved in its place, and the batch's action
; records its limit.
!(let* (($_ (tcf:start "envelope")) ($_ (lifecycle-native:start))
        ($_ (thc:capture-turn 1 "turn one"))
        (($turn $ticket) (thc:open 1 (quote ((pin "note") (send "message"))) 2))
        ($first (strategy:reserve $turn (pin "note")))
        ($_ (turn:command-result $turn returned (pin "note") "pinned" 0))
        ($second (strategy:reserve $turn (send "message")))
        ($positions (map-atom (tcf:call "attempts" ((ticket $ticket))) $attempt (index-atom $attempt 2)))
        ($limit (json-object-get (json-parse (index-atom (car-atom (tcf:actions)) 5)) "limit")))
   (nt:require a-batch-reserves-its-commands-in-order
     (and (== ($first $second) (1 1)) (and (== $positions (0 1)) (== $limit (JsonNumber "2"))))))

; The request is cancelled while its commands run: the next one is not to run,
; which is no failure of the turn. It reports what was done and ends as usual.
!(let* (($_ (tcf:start "cancelled-meanwhile")) ($_ (lifecycle-native:start))
        ($begun (turn:begin 1 "operator-event" "do two things" "[\"job\"]"))
        ($_ (turn:context-presented "[]")) ($_ (turn:context-prepared (str:sha256 "turn one") 0)) ($_ (turn:capture "turn one" 0))
        (($turn $ticket) (thc:open 1 (quote ((pin "note") (send "message"))) 2))
        ($first (strategy:reserve $turn (pin "note")))
        ($_ (turn:command-result $turn returned (pin "note") "pinned" 0))
        ($cancelled (tcf:call "request-cancel" ((turn:focus) (tcf:rid))))
        ($second (strategy:reserve $turn (send "message")))
        ($ended (turn:broker-end $turn (quote ("pinned" "not run"))))
        ($status (map-atom (tcf:actions) $action (index-atom $action 6))))
   (nt:require a-command-of-a-cancelled-request-is-withheld-and-the-turn-ends-as-usual
     (and (and (== ($begun $first $cancelled) (1 1 True)) (== $second (Withheld "the request it was for was cancelled")))
          (and (== (turn:get "phase" "") "reported") (== $status ("returned"))))))

; A host fault re-enters the same iteration under a fresh broker identity:
; the faulted turn's number admits nothing more, the fresh one admits, and the
; recorded result is kept and carried into the next preparation.
!(import! &self ../../src/state_io.metta)
!(let* (($_ (tcf:start "fault")) ($_ (lifecycle-native:start))
        ($_ (thc:capture-turn 1 "turn one"))
        ($first-turn (turn:broker-turn 1))
        (($turn $ticket) (thc:open 1 (quote ((shell "printf first"))) 1))
        ($_ (strategy:reserve $turn (shell "printf first")))
        ($_ (turn:command-result $turn returned (shell "printf first") "first" 0))
        ($faulted (turn:fault))
        ($begun (turn:begin 1 "continuation-tick" "" "[]"))
        ($prompt (state:prepare-context "after the fault" 32768))
        ($captured (turn:capture $prompt 0))
        ($second-turn (turn:broker-turn 1))
        ($stale (turn:broker-begin $first-turn (quote ((help shell))) 1))
        ($fresh (turn:broker-begin $second-turn (quote ((help shell))) 1))
        ($actions (map-atom (tcf:actions) $a ((index-atom $a 3) (index-atom $a 6)))))
   (nt:require a-host-fault-reenters-the-same-iteration-with-a-fresh-broker-identity
     (and (and (== ($faulted $begun $captured) (1 1 1)) (not (== $first-turn $second-turn)))
          (and (and (== $stale (0 "")) (== (car-atom $fresh) 1))
               (and (== $actions ((0 "returned") (1 "issued"))) (tcf:has-text $prompt "first"))))))

; A failed provider call drops nothing the turn before presented: the next
; preparation still carries the recorded result.
!(let* (($_ (tcf:start "failed-carry")) ($_ (lifecycle-native:start))
        ($_ (thc:capture-turn 1 "turn one"))
        (($turn $ticket) (thc:open 1 (quote ((help shell))) 1))
        ($_ (strategy:reserve $turn (help shell)))
        ($_ (turn:command-result $turn returned (help shell) "durable witness" 0))
        ($_ (turn:broker-end $turn "durable witness"))
        ($_ (thc:capture-turn 2 "turn two"))
        ($_ (turn:provider-failed))
        ($_ (turn:begin 3 "continuation-tick" "" "[]"))
        ($prompt (state:prepare-context "retry after failure" 32768)))
   (nt:require a-failed-provider-does-not-drop-the-presented-result (tcf:has-text $prompt "durable witness")))

; The context capacity takes the selected provider's window and never
; invents one: the output reserve comes off the reported one, a configured
; limit may only lower what is left, and with neither known the capacity is
; unknown. A limit smaller than the model's longest answer still holds. A Kimi
; model's window comes from its own catalog.
!(import! &self ../../src/context_budget_cetta.metta)
(= (thc:observations $kimi $models)
   (fs:write (nt:required-env "METTACLAW_PROVIDER_OBSERVATION_PATH")
     (json-stringify (JsonObject ((JsonPair "schema" (JsonNumber "1"))
                                  (JsonPair "kimi-models" (JsonObject ((JsonPair "value" (JsonArray $kimi)))))
                                  (JsonPair "models" (JsonObject ((JsonPair "value" (JsonArray $models))))))))))
(= (thc:model-row $id $context) (JsonObject ((JsonPair "id" (JsonString $id)) (JsonPair "context" (JsonNumber (repr $context))))))
(= (thc:select-model $id) (fs:write (nt:required-env "METTACLAW_MODEL_STATE_PATH") (str:join "" ("(active-model " $id ")\n"))))
!(let* (($pure (map-atom (("" 1000000) ("" JsonNull) ("872000" JsonNull) ("2000000" 1000000) ("872000" 1000000) ("20000" 1000000)) $case
                 (let ($configured $reported) $case (budget:capacity $configured $reported 32768))))
        ($kimi-row (thc:model-row "kimi:k3.1-pro" 1048576)) ($listed-row (thc:model-row "kimi:k3.1-pro" 200000))
        ($claude-row (thc:model-row "claude-test" 1000000))
        ($_ (thc:observations ($kimi-row) ($listed-row $claude-row)))
        ($_ (thc:select-model "kimi:k3.1-pro"))
        ($kimi (turn:context-capacity 32768))
        ($_ (thc:select-model "claude-test"))
        ($claude (turn:context-capacity 32768)))
   (nt:require the-context-capacity-takes-the-selected-window-and-never-invents-one
     (and (== $pure (967232 "" 839232 967232 872000 20000)) (== ($kimi $claude) (1015808 967232)))))

; The same delivery read again in other words, as after a change of release, is
; still that delivery: the words recorded first stand, and the turn goes on.
!(let* (($_ (tcf:start "identity")) ($_ (lifecycle-native:start))
        ($first (turn:begin 2 "operator-event" "first input" "[\"tg:7\"]"))
        ($focus (turn:focus))
        ($second (turn:begin 3 "operator-event" "different input" "[\"tg:7\"]"))
        ($rows (tcf:call "request-rows" (all))))
   ; and the turn's health names a failure it meets, not a strategy that was never ready
   (nt:require the-words-recorded-first-for-a-delivery-stand
     (and (and (and (== $first 1) (== $second 1))
               (case $rows ((((row $id "first input" "active" "operator" "message" 0 "")) (== $id $focus)) ($other False))))
          (and (== (map-atom ((Error turn:accept conflict) (Error turn:begin missing-transport-delivery-identities) (Error turn:capture unavailable)) $receipt
                     (turn:begin-failure-code $receipt))
                   ("input-identity-conflict" "missing-transport-delivery-identities" "strategy-not-ready"))
               (== (let $_ (turn:put "begin-failure" "") (turn:begin-failure-reason)) "strategy-not-ready")))))

; A marking the ledger cannot make never fails the answered turn: the decision
; is still admitted and recorded, and the carried result stays unobserved.
!(bind! &thc-marking-down (new-state False))
!(match &self (= (state:ledger $verb $arguments) $body) (add-atom &self (= (thc:real-ledger $verb $arguments) $body)))
!(match &self (= (state:ledger $verb $arguments) $body) (remove-atom &self (= (state:ledger $verb $arguments) $body)))
(= (state:ledger $verb $arguments)
   (if (and (get-state &thc-marking-down) (== $verb "presented-receipts"))
     (Error state:ledger (Incomplete (ledger-down $verb)))
     (thc:real-ledger $verb $arguments)))
!(let* (($_ (tcf:start "marking-down")) ($_ (lifecycle-native:start))
        ($_ (thc:capture-turn 1 "turn one"))
        (($turn $ticket) (thc:open 1 (quote ((help shell))) 1))
        ($_ (strategy:reserve $turn (help shell)))
        ($_ (turn:command-result $turn returned (help shell) "carried result" 0))
        ($_ (turn:broker-end $turn "carried result"))
        ($_ (turn:begin 2 "continuation-tick" "" "[]"))
        ($_ (turn:context-presented (str:concat "[\"" (str:concat $ticket ":0\"]"))))
        ($_ (turn:context-prepared (str:sha256 "turn two") 0))
        ($_ (turn:capture "turn two" 0))
        ($_ (change-state! &thc-marking-down True))
        ($admitted (turn:broker-begin (turn:broker-turn 2) (quote ((help shell))) 1))
        ($_ (change-state! &thc-marking-down False))
        ($observed (index-atom (car-atom (filter-atom (tcf:actions) $row (== (index-atom $row 1) $ticket))) 7)))
   (nt:require a-failed-marking-never-fails-the-answered-turn
     (and (case $admitted (((1 $new) (not (== $new ""))) ($other False))) (== $observed 0))))

!(let* (($_ (tcf:stop)) ($_ (nt:all-ran 21))) (println! UNIT_TURN_HOST_CLAIMS_OK))
