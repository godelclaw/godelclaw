; One live process of a turn scenario (tests/unit/input_ledger_processes.metta):
; its numbered operations from the file LEDGER_TURN_STEPS, each started when
; the operation before it completed (operation 0 when the file "go" exists, in
; LEDGER_TURN_DIRECTORY), through the agent's client on
; METTACLAW_INPUT_LEDGER_SOCKET. With LEDGER_TURN_FREE set to 1, every
; operation starts once "go" exists: clients race. Prints (LtcAnswer N ANSWER)
; per operation and LTC_DONE; exits 3 when a turn never comes.
!(import! &self ./ledger_operations.metta)
!(import! &self (library io))
!(import! &self (library fs))
!(import! &self (library path))
!(import! &self (library system))

(= (ltc:pause $ms) (let (io:pending $id) (io:submit (timer:after $ms)) (io:wait $id 30000)))
(= (ltc:wait $path $left)
   (if (fs:exists $path) True
     (if (<= $left 0) False (let $_ (ltc:pause 5) (ltc:wait $path (- $left 1))))))
(= (ltc:done $directory $n) (path:join $directory (str:concat "done-" (repr $n))))
(= (ltc:free?) (== (system:getenv-or-default "LEDGER_TURN_FREE" "") "1"))
(= (ltc:before $directory $n)
   (if (or (== $n 0) (ltc:free?)) (path:join $directory "go") (ltc:done $directory (- $n 1))))
(= (ltc:run $socket $directory $steps)
   (if (== $steps ()) True
     (let* ((($n $operation) (car-atom $steps))
            ($_ (if (ltc:wait (ltc:before $directory $n) 12000) True
                  (let $_ (println! (LtcTimedOut $n)) (system:exit 3))))
            ($answer (ltu:apply (LtuServer $socket) $operation))
            ($_ (println! (LtcAnswer $n $answer)))
            ($_ (fs:write (ltc:done $directory $n) "")))
       (ltc:run $socket $directory (cdr-atom $steps)))))

!(let* (($steps (parse (fs:read-text (system:getenv-or-default "LEDGER_TURN_STEPS" ""))))
        ($socket (system:getenv-or-default "METTACLAW_INPUT_LEDGER_SOCKET" ""))
        ($directory (system:getenv-or-default "LEDGER_TURN_DIRECTORY" ""))
        ($_ (ltc:run $socket $directory $steps)))
   (println! LTC_DONE))
