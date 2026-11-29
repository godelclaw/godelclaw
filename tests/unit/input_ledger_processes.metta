; Cognition and control are separate processes in the live agent, and both
; reach one input ledger through its server. Quotes, backslashes, non-ASCII
; ids and every state of a notice round-trip the server as a store of this
; process answers them; two live client processes in a commit order fixed in
; advance see each other's writes, and get the answers and the records that
; one process doing the same operations gets; receipts the service never sends
; grant nothing, and a delivered message id of any size is kept exactly.
; The sequential model is the same operations on a store this process opens,
; through the same verb table the server runs (input-ledger:call).
!(import! &self ../task_context_fixture.metta)
!(import! &self ../support/ledger_operations.metta)
!(import! &self ../support/ledger_clients.metta)
!(import! &self ../../src/input_ledger.metta)
!(import! &self (library db))
!(import! &self (library list))

(= (lpu:root) (nt:required-env "TEST_REPOSITORY"))
(= (lpu:home) (nt:required-env "HOME"))
(= (lpu:stop $label $seen) (let* (($_ (println! (LPU_STEP_FAILED $label $seen))) ($_ (tcf:stop))) (system:exit 1)))
; Answers are compared as text: a Boolean read back from the wire and one
; answered in this process print alike.
(= (lpu:same? $a $b) (== (repr $a) (repr $b)))
(= (lpu:member? $x $xs) (if (== $xs ()) False (if (== (car-atom $xs) $x) True (lpu:member? $x (cdr-atom $xs)))))

;; ------------------------------------------------------------ records

(= (lpu:dump-of $db)
   (let* (($view (db:snapshot $db inputs))
          ($notices (collapse (match $view (input-notice $t $u $l $s $c $m $p $d $st $k) (input-notice $t $u $l $s $c $m $p $d $st $k))))
          ($processed (collapse (match $view (processed-input $id $time) (processed-input $id $time))))
          ($_ (db:close $view)))
     (LpuDumpV1 (list:sort $notices) (list:sort $processed))))
(= (lpu:server-dump)
   (let* (($socket (tcf:socket)) ($db (db:connect $socket)) ($dump (lpu:dump-of $db)) ($_ (db:close $db))) $dump))
; OPERATIONS on a store of this process: (LpuModelV1 answers dump).
(= (lpu:model $name $operations)
   (let* (($db (db:open (path:join (lpu:home) (str:concat "model-" $name))))
          ($_ (input-ledger:ensure $db))
          ($answers (ltu:run (LtuLocal $db) $operations))
          ($dump (lpu:dump-of $db))
          ($_ (db:close $db)))
     (LpuModelV1 $answers $dump)))
(= (lpu:states $notices) (list:sort (unique-atom (map-atom $notices $row (index-atom $row 9)))))
(= (lpu:processed-ids $processed) (map-atom $processed $row (index-atom $row 1)))
(= (lpu:processed-at $processed $id)
   (let $rows (filter-atom $processed $row (== (index-atom $row 1) $id))
     (if (== (size-atom $rows) 1) (index-atom (car-atom $rows) 2) (Error lpu:processed-at ($id $rows)))))

;; ------------------------------------------------------------ awkward data through the server

(= (lpu:every-state)
   (let* (($root (lpu:root))
          ($operations (ltu:scenario $root every-state))
          ($_ (tcf:start "every-state"))
          ($socket (tcf:socket))
          ($served (ltu:run (LtuServer $socket) $operations))
          ($dump (lpu:server-dump))
          ($_ (tcf:stop))
          ((LpuModelV1 $answers $model) (lpu:model "every-state" $operations))
          ((LpuDumpV1 $notices $processed) $dump)
          ($ids (lpu:processed-ids $processed)))
     (if (and (and (lpu:same? $served $answers) (lpu:same? $dump $model))
              (and (lpu:same? (lpu:states $notices) (parse "(deleted expired registered submitted)"))
                   (and (lpu:member? "uä\"q 日本" $ids) (lpu:member? "back\\slash" $ids))))
       True (lpu:stop every-state ($served $answers $dump $model)))))

;; ------------------------------------------------------------ two live processes in turns

; ((OWNER OPERATION) ...) numbered from N: ((N OWNER OPERATION) ...).
(= (lpu:numbered $entries $n)
   (if (== $entries ()) ()
     (let* ((($owner $operation) (car-atom $entries)) ($rest (lpu:numbered (cdr-atom $entries) (+ $n 1))))
       (cons-atom ($n $owner $operation) $rest))))
(= (lpu:steps-of $numbered $who)
   (let $mine (filter-atom $numbered $entry (== (index-atom $entry 1) $who))
     (map-atom $mine $entry (let* (($n (index-atom $entry 0)) ($operation (index-atom $entry 2))) ($n $operation)))))
(= (lpu:answer-at $pairs $n)
   (let $found (filter-atom $pairs $pair (== (index-atom $pair 0) $n))
     (if (== (size-atom $found) 1) (index-atom (car-atom $found) 1) (Error lpu:answer-at ($n $found)))))
(= (lpu:in-order $pairs $n $total)
   (if (>= $n $total) ()
     (let* (($answer (lpu:answer-at $pairs $n)) ($rest (lpu:in-order $pairs (+ $n 1) $total))) (cons-atom $answer $rest))))
(= (lpu:has-delete-key? $notices) (not (== (filter-atom $notices $row (not (== (index-atom $row 8) none))) ())))

(= (lpu:turns)
   (let* (($root (lpu:root))
          ($numbered (lpu:numbered (ltu:scenario $root turns) 0))
          ($operations (map-atom $numbered $entry (index-atom $entry 2)))
          ($_ (tcf:start "turns"))
          ($directory (path:join (lpu:home) "turns"))
          ($_ (fs:make-directories $directory 448))
          ($socket (tcf:socket))
          ($cognition (lcl:client "cognition" (lpu:steps-of $numbered C) $directory $socket))
          ($control (lcl:client "control" (lpu:steps-of $numbered K) $directory $socket))
          ($_ (fs:write (path:join $directory "go") ""))
          ($pairs (list:append (lcl:answers-of cognition $cognition) (lcl:answers-of control $control)))
          ($served (lpu:in-order $pairs 0 (size-atom $numbered)))
          ($dump (lpu:server-dump))
          ($_ (tcf:stop))
          ((LpuModelV1 $answers $model) (lpu:model "turns" $operations))
          ((LpuDumpV1 $notices $processed) $dump)
          ($ids (lpu:processed-ids $processed)))
     (if (and (and (== (size-atom $pairs) (size-atom $numbered)) (and (lpu:same? $served $answers) (lpu:same? $dump $model)))
              (and (and (lpu:member? expired (lpu:states $notices)) (lpu:has-delete-key? $notices))
                   (and (== (lpu:processed-at $processed "u1") 210.0) (lpu:member? "u\"quoted é 日本" $ids))))
       True (lpu:stop turns ($pairs $answers $dump $model)))))

;; ------------------------------------------------------------ receipts the service never sends

(= (lpu:message-id $task)
   (let (LpuDumpV1 $notices $processed) (lpu:server-dump)
     (let $rows (filter-atom $notices $row (== (index-atom $row 1) $task))
       (if (== (size-atom $rows) 1) (index-atom (car-atom $rows) 6) (Error lpu:message-id $rows)))))
(= (lpu:receipts)
   (let* (($_ (tcf:start "receipts"))
          ($socket (tcf:socket))
          ($route (LtuServer $socket))
          ($key (ltu:send-key "t1" "42.0"))
          ($registered (ltu:apply $route (parse "(register \"t1\" \"u1\" \"42.0\" 1.0)")))
          ($delivered (parse "(delivered 1)"))
          ($unknown (map-atom (parse "(5 none \"\" \"no.such\")") $other (ltu:call $route "receipt" ($other $delivered))))
          ; Evidence of a failure, or a message id that is no integer, is seen (1) and grants nothing.
          ($odd (map-atom (parse "((failed \"x\") (delivered 1.0) (delivered True) (delivered \"7\") \"x\" (1))") $outcome
                  (ltu:call $route "receipt" ($key $outcome))))
          ($unset (lpu:message-id "t1"))
          ($huge (parse "(delivered 9223372036854775808)"))
          ($large (ltu:call $route "receipt" ($key $huge)))
          ($stored (lpu:message-id "t1"))
          ($another (parse "(delivered 77)"))
          ($second (ltu:call $route "receipt" ($key $another)))
          ($kept (lpu:message-id "t1"))
          ($_ (tcf:stop)))
     (if (and (and (and (== $registered $key) (lpu:same? $unknown (0 0 0 0))) (and (lpu:same? $odd (1 1 1 1 1 1)) (== $unset none)))
              (and (and (== $large 1) (lpu:same? $stored (parse "9223372036854775808"))) (and (== $second 0) (lpu:same? $kept $stored))))
       True (lpu:stop receipts ($registered $unknown $odd $unset $large $stored $second $kept)))))

!(nt:require awkward-data-and-every-notice-state-round-trip-the-server-as-a-local-store-answers-them (lpu:every-state))
!(nt:require two-live-processes-in-turns-get-the-answers-and-records-of-one-process (lpu:turns))
!(nt:require receipts-the-service-never-sends-grant-nothing-and-a-message-id-is-kept-exactly (lpu:receipts))

!(let $_ (nt:all-ran 3) (println! UNIT_INPUT_LEDGER_PROCESSES_OK))
