; Process-local turn observations. The ledger remains the durable authority.
!(import! &self ./state_ledger.metta)
!(import! &self ./effect_receipt_values_cetta.metta)
!(import! &self ./input_scope_cetta.metta)
!(import! &self ./loop_modes_cetta.metta)
!(import! &self ./lifecycle_cetta.metta)
!(import! &self ./boot_state_cetta.metta)
!(import! &self ./turn_health_cetta.metta)
!(import! &self ./agent_history_cetta.metta)
!(bind! &turn-frame (new-state ()))

(= (strategy:enabled?) (== (system:getenv-or-default "METTACLAW_OBSERVED_STRATEGY" "0") "1"))

; A count or offset given to a command: a number, or the same number written
; as text ("0"), as the capability list spells some of them.
(= (turn:argument-number $value) (str:string->number (format-args "{}" (cons-atom $value ()))))
(= (strategy:enabled-flag) (if (strategy:enabled?) 1 0))

(= (turn:find $fields $key $default)
   (if (== $fields ()) $default
     (let (($name $value) $rest) (decons-atom $fields)
       (if (== $key $name) $value (turn:find $rest $key $default)))))
(= (turn:without $fields $key)
   (if (== $fields ()) ()
     (let (($name $value) $rest) (decons-atom $fields)
       (let $tail (turn:without $rest $key)
         (if (== $name $key) $tail (cons-atom ($name $value) $tail))))))
(= (turn:get $key $default) (turn:find (get-state &turn-frame) $key $default))
(= (turn:put $key $value)
   (let $rest (turn:without (get-state &turn-frame) $key)
     (let $_ (change-state! &turn-frame (cons-atom ($key $value) $rest)) $value)))
(= (turn:clear)
   (change-state! &turn-frame ()))
; A JsonFailureV1 is how json:parse answers text that is not JSON (and how
; json:stringify answers a value it cannot write): a failure, like an Error.
(= (turn:failed? $value)
   (case $value (((Error $_ $_) True) ((ContextPreparationFailed $_) True) ((JsonFailureV1 $_ $_ $_ $_) True) ($other False))))
(= (turn:text $value)
   ; A callable head remains a value; ($value) would invoke a nullary command.
   (if (== (get-type $value) String) $value (format-args "{}" (cons-atom $value ()))))
(= (turn:json $value)
   (json:stringify-python-with $value ((ensure-ascii False) (sort-keys True) (separators "," ":"))))
(: turn:command-json (-> Atom %Undefined%))
(= (turn:command-json $commands) (turn:json (erv:cross $commands)))
(: turn:syntax-text (-> Atom %Undefined%))
(= (turn:syntax-text $value) (repr (quote $value)))
(= (turn:digest $value) (str:sha256 (turn:json $value)))
(= (turn:write $verb $arguments)
   (let $id (state:request-id)
     (state:ledger $verb (list:append $arguments ($id)))))
(= (turn:checked $where $answer $expected)
   (if (== $answer $expected) True (Error $where $answer)))
(= (turn:owner)
   (let $cached (turn:get "owner" "")
     (if (not (== $cached "")) $cached
       (let $owner (turn:write "owner" ((system:uuid4-hex)))
         (if (== (get-type $owner) String) (turn:put "owner" $owner)
           (Error turn:owner $owner))))))
(= (turn:focus) (turn:get "focus" "autonomous"))
(= (turn:trigger) (turn:get "trigger" "continuation-tick"))
(= (turn:cognition-paused?)
   (case (lifecycle-native:enabled) ((1 False) ($unavailable True))))
(= (turn:sample) (turn:get "sample" none))
(= (turn:serial)
   (case (turn:sample) (((captured $serial $revision $mode $owner) $serial) ($none -1))))
(= (turn:commit-scope $activity)
   (if (and (strategy:enabled?) (or (== (turn:get "phase" "") "failed") (== (turn:get "phase" "") "begin")))
     (Error turn:commit-scope failed-turn)
     ((if (== $activity 1) (turn:get "inputs" ()) ()) (turn:get "message-focus" ""))))
(= (turn:context-presented $text)
   (case (catch (json:parse $text))
     (((JsonArray $ids) (let $_ (turn:put "presented" $ids) 1))
      ($bad (Error turn:context-presented invalid-call-identities)))))
(= (turn:context-prepared $digest $incomplete)
   (if (and (== (str:char-length $digest) 64) (or (== $incomplete 0) (== $incomplete 1)))
     (let* (($ids (turn:get "presented" ())) ($_ (turn:put "prepared" (PreparedContextV1 $digest $incomplete $ids)))
            ($_ (turn:put "presented" ()))) 1)
     (Error turn:context-prepared invalid-context-receipt)))
(= (turn:uint-string? $text)
   (case (str:find $text ".")
     (((TextNotFound $_)
       (case (str:find $text "e")
         (((TextNotFound $_)
           (case (str:find $text "E")
             (((TextNotFound $_) True) ($other False))))
          ($other False))))
      ($other False))))
(= (turn:call-id $identity)
   (let* (($parts (str:split ":" $identity)) ($n (size-atom $parts)))
     (if (< $n 2) none
       (let* (($pos-str (index-atom $parts (- $n 1)))
              ($ticket (str:join ":" (list:take (- $n 1) $parts))))
         (if (or (== $ticket "") (not (turn:uint-string? $pos-str))) none
           (let $position (str:string->number $pos-str)
             (if (not (== (get-type $position) Number)) none
               (if (and (>= $position 0) (== (repr $position) $pos-str))
                 ($ticket $position) none))))))))
(= (turn:presented-id-text $id)
   (case $id
     (((JsonString $text) $text)
      ($other (if (== (get-type $other) String) $other none)))))
(= (turn:presented-pairs $ids)
   (if (== $ids ()) ()
     (let* (($id (car-atom $ids)) ($rest (turn:presented-pairs (cdr-atom $ids))))
       (case (turn:presented-id-text $id)
         ((none $rest)
          ($text (case (turn:call-id $text) ((none $rest) ($pair (cons-atom $pair $rest))))))))))
(= (turn:observe-chunks $pairs)
   (if (== $pairs ()) True
     (let $answer (turn:write "observe" ((list:take 20 $pairs)))
       (if (== $answer True) (turn:observe-chunks (list:drop 20 $pairs)) $answer))))
(= (turn:observe-presented)
   (let* (($ids (turn:get "answered-presented" ())) ($_ (turn:put "answered-presented" ()))
          ($calls (turn:presented-pairs $ids)))
     (if (== $calls ()) True
       (let $pairs (state:ledger "presented-receipts" ($calls))
         (if (turn:failed? $pairs) $pairs (turn:observe-chunks $pairs))))))
(= (turn:capture $prompt $wake)
   (if (not (strategy:enabled?)) 1
     (if (!= (turn:get "phase" "") "preparing") (Error turn:capture turn-not-prepared)
       (turn:capture-ready $prompt $wake))))
(= (turn:capture-ready $prompt $wake)
   (if (not (strategy:enabled?)) 1
     (let* (($control (turn:write "control" (none (turn:cognition-paused?) none)))
            ($owner (turn:owner)))
       (if (or (turn:failed? $control) (turn:failed? $owner)) (Error turn:capture unavailable)
         (let $sample (turn:write "capture" ((turn:focus) (turn:digest $prompt) "{}" "" $owner))
           (case $sample
             (((captured $serial $revision $mode $captured-owner)
               (let* (($digest (str:sha256 $prompt))
                      ($receipt (turn:get "prepared" none))
                      ($exact (case $receipt (((PreparedContextV1 $wanted $_ $_) (== $wanted $digest)) ($other False))))
                      ($_ (turn:put "sample" $sample))
                      ($_ (turn:put "context-incomplete"
                            (if $exact (case $receipt (((PreparedContextV1 $_ $flag $_) $flag))) 1)))
                      ($_ (turn:put "answered-presented"
                            (if $exact (case $receipt (((PreparedContextV1 $_ $_ $ids) $ids))) ())))
                      ($_ (turn:put "prepared" none))
                      ($_ (turn:put "phase" "captured"))) 1))
              (paused 0)
              ($bad (Error turn:capture $bad)))))))))
(= (turn:broker-turn $fallback)
   (if (or (not (strategy:enabled?)) (< (turn:serial) 0)) $fallback (+ (turn:serial) 1)))
(= (turn:feedback $reason)
   (let $_ (turn:put "broker-feedback" $reason)
     (0 "")))
(= (turn:broker-feedback)
   (turn:json (JsonObject ((JsonPair "reason" (JsonString (turn:get "broker-feedback" "no-current-capture")))))))
(: turn:broker-begin (-> Number Atom Number %Undefined%))
(= (turn:broker-begin $turn $commands $limit)
   (let $calls (case $commands (((quote $items) $items) ($items $items)))
     (if (not (strategy:enabled?)) (1 "")
       (if (or (< (turn:serial) 0) (!= $turn (+ (turn:serial) 1)))
         (turn:feedback "no-current-capture")
         (case (state:meta "pending")
           (((JsonNumber $pending)
             (if (!= (str:string->number $pending) (turn:serial)) (turn:feedback "capture-already-settled")
               (turn:decide-batch $turn $calls)))
            ($other (turn:feedback "capture-already-settled"))))))))
(: turn:decide-batch (-> Number Atom %Undefined%))
(= (turn:decide-batch $turn $calls)
   (let* (($serial (turn:serial)) ($focus (turn:focus)) ($commands (turn:command-json $calls))
          ($proposed (turn:write "task-proposal" ($serial $focus $commands "not run: batch interrupted"))))
     (if (!= $proposed ok) (Error turn:broker-begin $proposed)
       (let* (($empty (== $calls ()))
              ($command (if $empty ""
                (turn:json (JsonObject ((JsonPair "commands" (erv:cross $calls))
                                       (JsonPair "limit" (size-atom $calls)))))))
              ($decided (turn:write "decide" ($serial (if $empty "text" "command") (if $empty "" "batch") $command))))
         (case $decided
           (((issued $ticket) (turn:admitted $turn $ticket))
            ((decided $kind) (turn:admitted $turn ""))
            (ignored (turn:feedback "capture-already-settled"))
            ($bad (Error turn:broker-begin $bad))))))))
(= (turn:admitted $turn $ticket)
   (let* (($_ (turn:put "turn" (turn:text $turn))) ($_ (turn:put "ticket" $ticket))
          ($_ (turn:put "broker-feedback" "recorded")) ($_ (turn:put "phase" "executing"))
          ($observed (turn:observe-presented))
          ($_ (if (turn:failed? $observed) (println! (OBSERVE_PRESENTED_FAILED $observed)) True))
          ($finished (turn:finish-exact-results)))
     (let $_ (if (turn:failed? $finished) (println! (EXACT_RESULTS_FAILED $finished)) True)
       (1 $ticket))))

; An operator-registered exact-output checker, "sha256:" and the digest of the
; expected result, achieves its request when one of the request's observed
; actions returned exactly that result: the action is attested and the request
; finished, oldest action first. Only this check achieves a request
; (TurnLedger achieved_only_by_check). Answers how many it finished.
(= (turn:exact-digest $checker)
   (if (== (get-type $checker) String)
     (if (== (str:lower (str:char-slice $checker 0 7)) "sha256:") (str:char-slice $checker 7 (str:char-length $checker)) none)
     none))
(= (turn:finish-exact-results)
   (let $rows (state:ledger "request-rows" (active))
     (if (turn:failed? $rows) $rows (turn:finish-exact-rows $rows 0))))
(= (turn:finish-exact-rows $rows $count)
   (if (== $rows ()) $count
     (let* (($done (case (car-atom $rows)
                     (((row $id $content $status $checker $kind $processed $note)
                       (let $expected (turn:exact-digest $checker)
                         (if (== $expected none) 0 (turn:finish-exact-request $id $expected))))
                      ($other 0)))))
       (if (turn:failed? $done) $done (turn:finish-exact-rows (cdr-atom $rows) (+ $count $done))))))
(= (turn:exact-serial-order $left $right) (<= (index-atom $left 3) (index-atom $right 3)))
(= (turn:exact-candidate? $action $expected)
   (case $action
     (((action $ticket $request $serial $tool $command $status $observed (receipt $disposition $domain) $payload)
       (and (or (== $observed 1) (== $observed True)) (== (turn:digest $payload) $expected)))
      ($other False))))
(= (turn:finish-exact-request $request $expected)
   (let $actions (state:ledger "actions" ((request $request)))
     (if (turn:failed? $actions) $actions
       (let $matching (filter-atom (list:sort-by turn:exact-serial-order $actions) $action (turn:exact-candidate? $action $expected))
         (if (== $matching ()) 0
           (let* (($ticket (index-atom (car-atom $matching) 1))
                  ($_ (turn:write "attest" ($request $ticket)))
                  ($finished (turn:write "finish" ($request $ticket))))
             (if (== $finished True) 1 0)))))))
(= (turn:report $ticket $payload)
   (turn:write "report" ($ticket $payload "returned" "unknown" (turn:digest $payload) (str:char-length $payload))))
(: turn:after-broker-report (-> Number String %Undefined%))
(= (turn:after-broker-report $turn $ticket) True)
(: turn:broker-end (-> Number Atom %Undefined%))
(= (turn:broker-end $turn $records)
   (if (== (turn:get "phase" "") "failed") (Error turn:broker-end failed-attempt)
    (if (and (strategy:enabled?) (== (turn:text $turn) (turn:get "turn" "")))
     (let $ticket (turn:get "ticket" "")
       (if (== $ticket "") $records
         (let $answer (turn:report $ticket (turn:syntax-text $records))
           (if (turn:failed? $answer) $answer
             (let* (($_ (turn:put "phase" "reported"))
                    ($after (turn:after-broker-report $turn $ticket)))
               (if (turn:failed? $after) $after $records))))))
     $records)))
(= (turn:provider-failed)
   (let $_ (turn:put "answered-presented" ())
     (if (< (turn:serial) 0) 1
       (let $answer (turn:write "decide" ((turn:serial) "failure" "" ""))
         (if (turn:failed? $answer) $answer 1)))))
(= (turn:goal-review-save $digest $entries) "Goal inventory reviews are no longer required. Use goals and goal-write as needed.")
(= (turn:wake $now) 0)
(= (turn:autonomous-ready $scheduled) $scheduled)

; A fresh turn resets volatile observations, never the durable input set.
(= (turn:boot)
   (if (turn:get "booted" False) True
     (let* (($owner (turn:owner)) ($restored (turn:write "restore" ())))
       (if (or (turn:failed? $owner) (!= $restored True)) (Error turn:boot unavailable)
         (let $recovered (turn:recover-actions)
           (if (turn:failed? $recovered) $recovered (turn:put "booted" True)))))))
(= (turn:current-focus)
   (case (state:meta "context_focus")
     (((JsonString $focus) $focus) (JsonNull none) ($error $error))))
; True or False, or the ledger's own (Error ...) when it cannot answer: an
; unavailable ledger is not an unknown or finished request.
(= (turn:selectable? $request)
   (case (state:ledger "request-get" ($request head))
     (((got $id $kind $checker $status $processed $note $content)
       (or (== $status "active") (and (== $status "processed") (or (== $kind "message") (== $kind "notification")))))
      ((Error $where $why) (Error $where $why))
      ($other False))))
(= (turn:accept $request $message $kind)
   (let $answer (turn:write "request-accept"
                 ($request $message "operator" $kind
                   (str:char-slice $message 0 (min 180 (str:char-length $message))) (turn:digest $message)))
     ; The same deliveries read again may be worded anew, as after a change of
     ; release; what was recorded first stands.
     (case $answer ((created True) (exists True) (conflict True) ($bad (Error turn:accept $bad))))))
(= (turn:begin $turn $source $message)
   (turn:begin $turn $source $message (input-scope:json)))
(= (turn:begin $turn $source $message $ids-json)
   (case (catch (json:parse $ids-json))
     (((JsonArray $items)
       (case (input-scope:decode-ids $items)
         (((InputScopeIdsV1 $ids)
           (turn:begin-ids $turn (turn:text $source) $message (sort-strings (unique-atom $ids))))
          ($bad (Error turn:begin invalid-delivery-identities)))))
      ($bad (Error turn:begin invalid-delivery-identities)))))
(= (turn:begin-ids $turn $source $message $ids)
   (let $incoming (and (!= (str:trim $message) "") (or (== $source "operator-event") (== $source "channel-event")))
     (if (and (strategy:enabled?) (and $incoming (== $ids ()))) (Error turn:begin missing-transport-delivery-identities)
       (let* (($_ (turn:put "inputs" $ids)) ($_ (turn:put "turn" (turn:text $turn)))
              ($_ (turn:put "sample" none)) ($_ (turn:put "ticket" ""))
              ($_ (turn:put "prepared" none)) ($_ (turn:put "presented" ()))
              ($_ (turn:put "now" "")) ($_ (turn:put "answer" JsonNull)) ($_ (turn:put "beside" ""))
              ($_ (turn:put "answered-presented" ()))
              ($_ (turn:put "message-focus" "")) ($_ (turn:put "trigger" $source))
              ($_ (turn:put "phase" "begin")))
         (if (not (strategy:enabled?)) 1
           (let $ready (turn:boot)
             (if (turn:failed? $ready) $ready
               (turn:begin-managed $source $message $ids $incoming))))))))
; Why a turn could not begin, as its health records it: a delivery identity
; already naming other input is an input-identity conflict; a begin refused
; for its delivery identities names that refusal; anything else leaves the
; strategy not ready.
(= (turn:begin-failure-code $receipt)
   (case $receipt
     (((Error turn:accept conflict) "input-identity-conflict")
      ((Error turn:begin $why) (if (== (get-metatype $why) Symbol) (repr $why) "strategy-not-ready"))
      ($other "strategy-not-ready"))))
(= (turn:begin-failure-reason)
   (let $code (turn:get "begin-failure" "") (if (== $code "") "strategy-not-ready" $code)))
(= (turn:input-focus $ids)
   (str:concat "input:"
     (turn:digest (JsonArray
       ((JsonString (system:getenv-or-default "METTACLAW_INSTANCE" "default"))
        (JsonArray (input-scope:tag-ids $ids)))))))
(= (turn:resume-focus $previous $source)
   (let $resumed (state:ledger "task-resume" ($previous))
     (if (and (== $resumed none) (!= $previous none))
       (if (or (== $source "operator-event") (== $source "channel-event")) none
         (case (state:ledger "request-get" ($previous head))
           (((got $_ $_ $_ "addressed" $_ $_ $_) $previous) ($other none))))
       $resumed)))
; What another loop wrote since this loop's last turn joins the conversation
; first, so this turn's input follows it.
(= (turn:begin-managed $source $message $ids $incoming)
   (let* (($_ (collapse (agent-history:catch-up)))
          ($previous (turn:get "focus" (turn:current-focus)))
          ($continued (turn:resume-focus $previous $source))
          ($control (turn:write "control"
                      ((loop-mode:process) (turn:cognition-paused?) (turn:json "sequential-tools-v1")))))
     (if (or (turn:failed? $continued) (turn:failed? $control)) (Error turn:begin unavailable)
       (let $focus (if $incoming (turn:input-focus $ids)
                       (if (== $continued none) "autonomous" $continued))
         (turn:begin-task $focus $previous $continued $source $message $ids $incoming)))))
(= (turn:begin-task $focus $previous $continued $source $message $ids $incoming)
   (let $accepted
       (if $incoming (turn:accept $focus $message (if (== $source "operator-event") "message" "notification"))
         (if (== $continued none)
           (turn:accept $focus "Ongoing autonomous work; rest and nop do not certify task completion." "autonomous") True))
     (if (turn:failed? $accepted) $accepted
       (turn:link-task $focus $previous $source $ids $incoming))))
(= (turn:link-task $focus $previous $source $ids $incoming)
   (let $linked (if $incoming (turn:write "link-inputs" ($focus $ids)) ok)
     (if (!= $linked ok) (Error turn:begin $linked)
       (let $begun (turn:write "task-begin" ($focus $source $previous (turn:get "reply-chat" "") none))
         (if (!= $begun ok) (Error turn:begin $begun)
           (let* (($_ (turn:put "focus" $focus))
                  ($_ (turn:put "message-focus" (if $incoming $focus "")))
                  ($_ (turn:put "input-turn"
                        (or $incoming (and (turn:get "input-turn" False) (== $source "continuation-tick")))))
                  ($_ (turn:put "phase" "preparing"))) 1))))))
(: turn:begin-continuation (-> Number Atom %Undefined%))
(= (turn:begin-continuation $turn $commands)
   (let $begun (turn:begin $turn "scheduled-command" "" "[]")
     (if (turn:failed? $begun) $begun
       (let $captured (turn:capture "agent scheduled continuation" 0)
         (if (!= $captured 1) ($turn "")
           (let* (($actual (+ (turn:serial) 1)) (($admitted $ticket) (turn:broker-begin $actual $commands 1)))
             ($actual $ticket)))))))
(= (turn:fault)
   (let* (($restored (if (strategy:enabled?) (turn:write "restore" ()) True))
          ($_ (turn:put "sample" none)) ($_ (turn:put "ticket" ""))
          ($_ (turn:put "answered-presented" ()))
          ($_ (turn:put "phase" "failed")))
     (if (!= $restored True) (Error turn:fault $restored)
       (let $recovered (if (strategy:enabled?) (turn:recover-actions) True)
         (if (turn:failed? $recovered) (Error turn:fault $recovered)
           (if (not (strategy:enabled?)) 1
             (case (boot-state:recycle)
               ((True 1)
                (False (if (== (health:fault) 1) 1
                         (Error turn:fault health-publication-unavailable)))
                ($unknown (Error turn:fault recycle-observation-unavailable))))))))))
(: turn:command-result (-> Number Atom Atom Atom Number %Undefined%))
(= (turn:command-result $turn $disposition $command $result $position)
   (let $shown (erv:metta-command $command)
     (turn:command-result-shown $turn $disposition $command $result $position $shown)))
; SHOWN is the call's MeTTa text (erv:metta-command, as its receipt shows it).
; The outcome keeps it as "call", which the history shows in place of the
; command's JSON: JSON cannot tell a symbol from a string, so a computed
; argument or a bare comma would come back changed.
(: turn:command-result-shown (-> Number Atom Atom Atom Number Atom %Undefined%))
(= (turn:command-result-shown $turn $disposition $command $result $position $shown)
   (if (and (strategy:enabled?) (== (turn:text $turn) (turn:get "turn" "")))
     (let $ticket (turn:get "ticket" "")
       (if (== $ticket "") 1
         (let* (($command-text (turn:command-json $command))
                ($result-text (erv:str (erv:cross $result)))
                ($outcome (turn:json (JsonObject (append (turn:outcome-pairs $disposition $result-text $shown) (turn:step-pairs $position)))))
                ($recorded (turn:write "attempt-result" ($ticket $position $command-text $outcome))))
           (if (turn:failed? $recorded) $recorded
             (let $_ (turn:close-answered $command $result-text) 1)))))
     1))
(= (turn:outcome-pairs $disposition $result $shown)
   (let $pairs ((JsonPair "disposition" (JsonString (turn:text $disposition))) (JsonPair "result" (JsonString $result))
                (JsonPair "at" (JsonString (system:format-time "%Y-%m-%d %H:%M" (system:wall-time) "local"))))
     (if (== (get-type $shown) String) (cons-atom (JsonPair "call" (JsonString $shown)) $pairs) $pairs)))
; What the model was told of the moment, and its answer as it gave it, are kept
; with the first command of the answer: the conversation goes on from there
; unchanged (src/conversation_view.metta).
(= (turn:step-pairs $position)
   (if (!= $position 0) ()
     (let* (($now (turn:get "now" "")) ($answer (turn:get "answer" JsonNull)) ($_ (turn:put "now" "")) ($_ (turn:put "answer" JsonNull)) ($_ (turn:put "aside" ())))
       (append (if (== $now "") () ((JsonPair "now" (JsonString $now)))) (if (== $answer JsonNull) () ((JsonPair "answer" $answer)))))))
; Read the recipient from the completed effect. Old receipts without a
; recipient keep their explicit chat or the legacy primary-chat selection.
(= (turn:receipt-chat $command $result)
   (if (str:starts-with $result "MAILED terminal id=") "terminal"
     (if (not (str:starts-with $result "sent message ")) ""
       (case (str:split " to chat " $result)
         ((($_ $tail) (car-atom (str:split " " $tail)))
          ($legacy (if (== (turn:text (car-atom $command)) "send-telegram-chat")
                     (turn:text (index-atom $command 1)) (tg:reply-target ""))))))))
(: turn:close-answered (-> Atom String %Undefined%))
(= (turn:close-answered $command $result)
   (if (or (!= (turn:get "context-incomplete" 1) 0) (== $command ())) 0
     (let $name (turn:text (car-atom $command))
       (if (not (or (== $name "send") (== $name "send-telegram-chat"))) 0
         (let* (($focus (turn:focus)) ($target (turn:receipt-chat $command $result)))
           (if (== $target "") 0
             (case (state:ledger "request-get" ($focus head))
               (((got $_ $kind $_ $_ $_ $_ $_)
                 (if (not (or (== $kind "message") (== $kind "notification"))) 0
                   (case (state:ledger "request-context" ($focus))
                     (((context $chat ($one)) (if (== $chat $target) (turn:write "request-answered" ($focus)) 0))
                      ($other 0)))))
                ($other 0)))))))))
(= (turn:recover-actions)
   (let $actions (state:ledger "actions" ((status "uncertain")))
     (if (turn:failed? $actions) $actions (turn:recover-rows $actions 0))))
(= (turn:recover-rows $actions $count)
   (if (== $actions ()) $count
     (let* (($row (car-atom $actions)) ($rest (cdr-atom $actions))
            ($recovered (turn:recover-one $row)))
       (if (turn:failed? $recovered) $recovered
         (turn:recover-rows $rest (+ $count (if (== $recovered True) 1 0)))))))
(= (turn:recover-one $row)
   (case $row
     (((action $ticket $request $serial $tool $command $status $observed $receipt $payload)
       (let* (($proposal (catch (json:parse $command)))
              ($commands (state:json-field $proposal "commands"))
              ($limit (erv:get $proposal "limit" -1))
              ($attempts (state:ledger "attempts" ((ticket $ticket)))))
         (if (turn:failed? $attempts) $attempts
           (case $commands
             (((JsonArray $calls)
               (let $expected (min (size-atom $calls) $limit)
                 (if (or (< $limit 0) (!= (size-atom $attempts) $expected)) False
                   (case (turn:recover-results $attempts $calls 0 ())
                     (((RecoveredV1 $results)
                       (turn:report $ticket (turn:json (JsonObject
                         ((JsonPair "recovered_results" (JsonArray $results))
                          (JsonPair "deferred_commands" (JsonArray (list:drop $expected $calls))))))))
                      ($incomplete False))))))
              ($other False))))))
      ($bad (Error turn:recover $bad)))))
(= (turn:recover-results $attempts $commands $position $reverse)
   (if (== $attempts ()) (RecoveredV1 (list:reverse $reverse))
     (case (car-atom $attempts)
       (((attempt $ticket $at $command $result $order)
         (if (or (!= $at $position) (== $result none)) IncompleteRecoveryV1
           (let $decoded (catch (json:parse $command))
             (if (!= (state:canonical $decoded) (state:canonical (index-atom $commands $position))) IncompleteRecoveryV1
               (let $answer (catch (json:parse $result))
                 (if (turn:failed? $answer) IncompleteRecoveryV1
                   (turn:recover-results (cdr-atom $attempts) $commands (+ $position 1)
                     (cons-atom $answer $reverse))))))))
        ($other IncompleteRecoveryV1)))))
