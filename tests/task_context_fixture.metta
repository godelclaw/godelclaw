; A task store built the way the agents' turns build it, for tests: requests
; accepted, tasks begun, turns captured, proposed, decided, attempted,
; reported and observed, on the native ledger at METTACLAW_INPUT_LEDGER_SOCKET,
; with the arguments the ledger verbs take. (tcf:fresh NAME) starts a ledger on
; a store of its own and accepts the task "guide" (chat "research"), as each
; scenario began.
!(import! &self ./native_test_support.metta)
!(import! &self ../src/ledger_client.metta)
!(import! &self ../src/provider_request_cetta.metta)
!(import! &self ../src/state_ledger.metta)

!(bind! &tcf-ledger (new-state none))
(= (tcf:socket) (nt:required-env "METTACLAW_INPUT_LEDGER_SOCKET"))
(= (tcf:wait-socket $server $left)
   (if (fs:exists (tcf:socket)) True
     (if (<= $left 0) False (let $_ (proc:wait $server 20) (tcf:wait-socket $server (- $left 1))))))
(= (tcf:stop)
   (case (get-state &tcf-ledger)
     ((none True)
      ($server (let* (($_ (proc:cancel $server)) ($_ (proc:wait $server 10000)) ($_ (change-state! &tcf-ledger none)))
                 (if (fs:exists (tcf:socket)) (fs:remove (tcf:socket)) True))))))
; A ledger on the store NAME under HOME, the previous one stopped.
(= (tcf:start $name)
   (let* (($_ (tcf:stop)) ($home (nt:required-env "HOME")) ($root (nt:required-env "TEST_REPOSITORY"))
          ($server (proc:spawn ((path:join (nt:required-env "NATIVE_TEST_CORE") "cetta-value-worker")
                                "--value-bytes" "268435456" "--serve" "--lang" "petta"
                                (path:join $root "src/input_ledger_server.metta") "db-server:configuration")
                     ((cwd $root)
                      (env (cons-atom ("CETTA_DB_SOURCE" (path:join $home (str:concat "store-" $name)))
                             (cons-atom ("CETTA_DB_SOCKET" (tcf:socket)) (nt:environment $home))))
                      (max-bytes 65536) (lifetime owner))))
          ($_ (change-state! &tcf-ledger $server)))
     (if (tcf:wait-socket $server 500) $name (nt:require ledger-started False))))
(= (tcf:fresh $name) (tcf:fresh-owned $name none))
; OWNER, unless none, is the candidate the store takes when it first needs one.
!(bind! &tcf-candidate (new-state none))
(= (tcf:fresh-owned $name $owner)
   (let* (($_ (change-state! &tcf-candidate $owner)) ($_ (tcf:start $name))
          ($_ (tcf:accept "guide" "Explain the API conditions; distinguish source inspection from compilation."))
          ($_ (tcf:begin "guide" "operator-event" none "research" none)))
     $name))

(= (tcf:rid) (str:concat "rq1." (system:uuid4-hex)))
; One verb; a refusal is printed where it happened and answered as it is.
(= (tcf:call $verb $arguments)
   (let $answer (ledger-client:call (tcf:socket) $verb $arguments)
     (case $answer
       (((Error $where $why) (let $_ (println! (TCF_LEDGER_ERROR $verb $answer)) $answer))
        ($value $value)))))
; JSON text as the store keeps it: sorted keys, no spaces, characters as written.
(= (tcf:encoded $value) (state:encoded $value))
(= (tcf:digest $value) (str:sha256 (tcf:encoded $value)))
(= (tcf:strings $texts) (JsonArray (map-atom $texts $text (JsonString $text))))
(= (tcf:commands $commands) (JsonArray (map-atom $commands $command (tcf:strings $command))))

(= (tcf:kind $key)
   (if (str:starts-with $key "input:") "message"
     (if (str:starts-with $key "goal:") "goal" (if (== $key "autonomous") "autonomous" "task"))))
(= (tcf:accept $key $content) (tcf:accept-kind $key $content (tcf:kind $key)))
(= (tcf:accept-kind $key $content $kind)
   (tcf:call "request-accept" ($key $content "operator" $kind (str:char-slice $content 0 (min 180 (str:char-length $content)))
                               (tcf:digest (JsonString $content)) (tcf:rid))))
; PREVIOUS and PARENT are request names or none.
(= (tcf:begin $request $trigger $previous $chat $parent)
   (tcf:call "task-begin" ($request $trigger $previous $chat $parent (tcf:rid))))
(= (tcf:note $request $text $sources) (tcf:call "task-note" ($request $text $sources (tcf:rid))))
(= (tcf:settle $key) (tcf:call "request-settle" ($key (system:wall-time) (tcf:rid))))
(= (tcf:dispose $key $disposition $note) (tcf:call "request-disposition" ($key $disposition $note (tcf:rid))))
(= (tcf:link-inputs $request $inputs) (tcf:call "link-inputs" ($request $inputs (tcf:rid))))
(= (tcf:state-value $key)
   (let $found (filter-atom (tcf:call "state" ()) $entry (case $entry ((($name $value) (== $name $key)) ($other-entry False))))
     (if (== $found ()) none (index-atom (car-atom $found) 1))))
; The store's owner: the first caller names it.
(= (tcf:owner)
   (let $owner (tcf:state-value "owner")
     (if (== $owner none)
       (let $candidate (case (get-state &tcf-candidate) ((none (system:uuid4-hex)) ($chosen $chosen)))
         (tcf:call "owner" ($candidate (tcf:rid))))
       $owner)))
; The arrivals 0 .. N-1 as text in sorted order, as a request's inputs are kept.
(= (tcf:inputs $n) (if (<= $n 0) () (cons-atom "0" (tcf:inputs-from 1 $n))))
(= (tcf:inputs-from $digit $n)
   (if (or (> $digit 9) (>= $digit $n)) ()
     (preq:append (cons-atom (repr $digit) (tcf:inputs-under $digit $n 0)) (tcf:inputs-from (+ $digit 1) $n))))
(= (tcf:inputs-under $prefix $n $digit)
   (if (> $digit 9) ()
     (let $value (+ (* $prefix 10) $digit)
       (if (>= $value $n) ()
         (preq:append (cons-atom (repr $value) (tcf:inputs-under $value $n 0)) (tcf:inputs-under $prefix $n (+ $digit 1)))))))

; One turn on REQUEST with COMMANDS, each a list of texts: captured, proposed
; (when PROPOSE), decided and attempted; OUTPUTS holds the results of the
; first commands in order, none for one that never returned. A turn whose
; every output is known is reported and observed. Answers the turn's ticket.
(= (tcf:turn $commands $outputs $request $propose)
   (let* (($tools (map-atom $commands $command (car-atom $command)))
          ($router (JsonObject ((JsonPair "advertised" (tcf:strings $tools)) (JsonPair "executable" (tcf:strings $tools))
                                (JsonPair "permitted" (tcf:strings $tools)))))
          ($owner (tcf:owner))
          ((captured $serial $revision $mode $captured-owner)
            (tcf:call "capture" ($request (tcf:digest (JsonString "context")) (tcf:encoded $router) "" $owner (tcf:rid))))
          ($_ (if $propose (tcf:call "task-proposal" ($serial $request (tcf:encoded (tcf:commands $commands)) "not run; reconsider" (tcf:rid))) ok))
          ($decision (JsonObject ((JsonPair "commands" (tcf:commands $commands)) (JsonPair "limit" (JsonNumber (repr (size-atom $commands)))))))
          ((issued $ticket) (tcf:call "decide" ($serial "command" (car-atom $tools) (tcf:encoded $decision) (tcf:rid))))
          ($_ (tcf:attempts $ticket $commands $outputs 0))
          ($complete (== (filter-atom $outputs $output (== $output none)) ())))
     (if (not $complete) $ticket
       (let* (($payload (tcf:encoded (tcf:strings $outputs))) ($digest (tcf:digest (JsonString $payload)))
              ($_ (tcf:call "report" ($ticket $payload "returned" "unknown" $digest (str:char-length $payload) (tcf:rid))))
              ($_ (tcf:call "observe" ((($ticket $digest)) (tcf:rid)))))
         $ticket))))
; Each output's command is attempted; a command past the outputs never was.
(= (tcf:attempts $ticket $commands $outputs $position)
   (if (== $outputs ()) ok
     (let* (($command (tcf:encoded (tcf:strings (car-atom $commands))))
            ($_ (tcf:call "attempt-begin" ($ticket $position $command (tcf:rid))))
            ($output (car-atom $outputs))
            ($_ (if (== $output none) ok
                  (tcf:call "attempt-result" ($ticket $position $command
                    (tcf:encoded (JsonObject ((JsonPair "disposition" (JsonString "returned")) (JsonPair "result" (JsonString $output)))))
                    (tcf:rid))))))
       (tcf:attempts $ticket (cdr-atom $commands) (cdr-atom $outputs) (+ $position 1)))))
(= (tcf:call-turn $commands $outputs) (tcf:turn $commands $outputs "guide" True))

; Reading a view: its encoded text, a field's text, a list's items.
(= (tcf:text $view) (state:encoded $view))
(= (tcf:has $view $needle) (case (str:find (tcf:text $view) $needle) (((TextNotFound $missing) False) ($found True))))
(= (tcf:repeat $text $n) (if (<= $n 0) "" (str:concat $text (tcf:repeat $text (- $n 1)))))
