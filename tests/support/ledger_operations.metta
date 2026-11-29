; The operations of the input ledger scenarios, as cognition and control make
; them, run either through the agent's client on a served socket,
; (LtuServer SOCKET), or on a store this process opened itself,
; (LtuLocal DB), the sequential model. Local runs need src/input_ledger.metta,
; which the caller imports; a client process needs only this file.
;   (register TASK UPDATE LANE NOW)    the send key derived as the channel does
;   (submitted TASK)
;   (receipt KEY OUTCOME)              KEY: (send TASK LANE), (delete TASK LANE) or text
;   (mark IDS NOW)                     cognition's processed write
;   (committed IDS)
;   (pump NOW)                         the store half of the cleanup pass: due 32,
;                                      then one check per due notice; its checks' answers
;   (accept ID CONTENT KIND)           a request the operator gave, with a fresh request id
;   (settle ID NOW)                    a turn settling it, with a fresh request id
; Every answer is one value; anything else is an (Error ltu:... ...).
!(import! &self ../../src/ledger_client.metta)
!(import! &self ../../src/notice_key.metta)
!(import! &self (library list))
!(import! &self (library system))

(= (ltu:max-age) 172800)
(= (ltu:error? $value)
   (if (== (get-metatype $value) Expression) (if (== $value ()) False (== (car-atom $value) Error)) False))
(= (ltu:call (LtuServer $socket) $verb $arguments) (ledger-client:call $socket $verb $arguments))
(= (ltu:call (LtuLocal $db) $verb $arguments)
   (case (collapse (input-ledger:call $db $verb $arguments))
     ((($one) $one)
      ($many (Error ltu:local (answers $verb $many))))))
(= (ltu:send-key $task $lane) (input-ledger:send-key "default" $lane $task))
(= (ltu:key $spec)
   (case $spec
     (((send $task $lane) (ltu:send-key $task $lane))
      ((delete $task $lane) (let $send (ltu:send-key $task $lane) (input-ledger:delete-key $lane $send)))
      ($text $text))))
(= (ltu:apply $route $operation)
   (case $operation
     (((register $task $update $lane $now)
       (let $key (ltu:send-key $task $lane) (ltu:call $route "register" ($task $update $lane $key $now))))
      ((submitted $task) (ltu:call $route "submitted" ($task)))
      ((receipt $spec $outcome) (let $key (ltu:key $spec) (ltu:call $route "receipt" ($key $outcome))))
      ((mark $ids $now) (ltu:call $route "mark-processed" ($now $ids)))
      ((committed $ids) (ltu:call $route "committed" ($ids)))
      ((pump $now) (ltu:pump $route $now))
      ((accept $id $content $kind)
       (let* (($summary (str:char-slice $content 0 (min 180 (str:char-length $content))))
              ($digest (str:sha256 $content)) ($rid (system:uuid4-hex)))
         (ltu:call $route "request-accept" ($id $content "operator" $kind $summary $digest $rid))))
      ((settle $id $now) (let $rid (system:uuid4-hex) (ltu:call $route "request-settle" ($id $now $rid))))
      ($other (Error ltu:apply (unknown-operation $other))))))
(= (ltu:pump $route $now)
   (let $rows (ltu:call $route "due" (32))
     (if (ltu:error? $rows) $rows (ltu:checks $route $rows $now))))
(= (ltu:checks $route $rows $now)
   (if (== $rows ()) ()
     (let* (($task (index-atom (car-atom $rows) 1))
            ($max-age (ltu:max-age))
            ($answer (ltu:call $route "check" ($task $now $max-age)))
            ($rest (ltu:checks $route (cdr-atom $rows) $now)))
       (cons-atom $answer $rest))))
; Every operation in order on ROUTE: the answers, in order.
(= (ltu:run $route $operations)
   (if (== $operations ()) ()
     (let* (($answer (ltu:apply $route (car-atom $operations)))
            ($rest (ltu:run $route (cdr-atom $operations))))
       (cons-atom $answer $rest))))

; A scenario of tests/fixtures/input_ledger_scenarios.metta: data, never code.
(= (ltu:scenario $root $name)
   (let* (($text (fs:read-text (path:join $root "tests/fixtures/input_ledger_scenarios.metta")))
          ($lines (filter-atom (str:split "\n" $text) $line (not (str:starts-with $line ";"))))
          ($scenarios (parse (str:join "\n" $lines))))
     (ltu:named $scenarios $name)))
(= (ltu:named $scenarios $name)
   (if (== $scenarios ()) (Error ltu:scenario (missing $name))
     (let $first (car-atom $scenarios)
       (if (== (index-atom $first 0) $name) (index-atom $first 1) (ltu:named (cdr-atom $scenarios) $name)))))
