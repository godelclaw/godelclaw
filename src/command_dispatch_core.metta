; Sequential MeTTa dispatcher. Callees precede callers for both engines.
; Command syntax and retained records remain data across helper calls.
(: dispatch:receipt (-> %Undefined% Atom Atom %Undefined% %Undefined%))
(: dispatch:result (-> %Undefined% Atom Atom %Undefined%))
(: dispatch:ordinary-invoke (-> Atom %Undefined%))
(: dispatch:invoke (-> Atom %Undefined%))
(: dispatch:ordinary (-> Atom %Undefined% %Undefined% %Undefined%))
(: dispatch:effect (-> Atom %Undefined%))
(: dispatch:command (-> %Undefined% Atom String %Undefined%))
(: dispatch:forget (-> Atom %Undefined%))
(: dispatch:new (-> %Undefined% Atom Atom %Undefined%))

(= (dispatch:receipt $turn $status $command $result) (eval (dispatch:record $turn $status (quote $command) $result)))

(= (dispatch:result $turn $command $value) (let* (($empty (== $value $command)) ($status (if $empty no_result (case $value (((Error $_ $_) exception) ($other returned))))) ($result (if $empty (Error command_failed "this command gave no result" $command) $value)) ($text (dispatch:normalize $result)) ($errors (if (== $status returned) () (if (== $status no_result) ((command_returned_no_result $command "command returned no result")) ((command_raised_exception $command $text))))) ($_ (dispatch:receipt $turn $status $command $text))) (dispatch:one (quote (COMMAND_RETURN: ($command $text))) (quote $errors))))

(= (dispatch:ordinary-invoke $command)
   (let $error (eval (dispatch:argument-error (quote $command)))
     (if (== (eval (dispatch:length $error)) 0) (eval $command) $error)))

; Inspect raw command syntax; a rest call in a pattern can itself reduce in
; the PeTTa profile. Scheduling starts only after its arguments are bound,
; and only when they pass the same argument check as any other command.
; What came of the work may follow either form. It is text: an expression
; written there is read as it stands and never run. () leaves the second out.
(= (dispatch:rest-args $command $arguments)
   (if (> (size-atom $arguments) 1)
     (let* (($seconds (car-atom $arguments)) ($later (cdr-atom $arguments)) ($continuation (car-atom $later))
            ($left-out (is-member (repr $continuation) ("()" "(quote ())")))
            ($report (map-atom (cdr-atom $later) $said (if (== (get-metatype $said) Expression) (repr $said) $said))))
       (if (and (== (get-metatype $continuation) Expression) (not $left-out))
         (let $error (eval (dispatch:argument-error (quote $command)))
           (if (== (eval (dispatch:length $error)) 0)
             (let $body (if (== (car-atom $continuation) quote)
                            (car-atom (cdr-atom $continuation)) $continuation)
               (if (== $report ()) (eval (rest-command $seconds (quote $body)))
                 (let $helped (car-atom $report)
                   (eval (rest:reported (rest-command $seconds (quote $body)) $helped)))))
             $error))
         (let* (($said (if $left-out (if (== $report ()) () (cons-atom "" $report)) (cons-atom $continuation $report)))
                ($plain (cons-atom rest (cons-atom $seconds $said))))
           (dispatch:ordinary-invoke $plain))))
     (dispatch:ordinary-invoke $command)))

(= (dispatch:invoke $command)
   (if (== (car-atom $command) rest)
       (dispatch:rest-args $command (cdr-atom $command))
       (dispatch:ordinary-invoke $command)))

(= (dispatch:ordinary $command $backend $state) (if (== (eval (dispatch:length $backend)) 0) (if (== (eval (dispatch:length $state)) 0) (dispatch:invoke $command) (Error command_failed "inconsistent shadow effect configuration")) (Error command_failed "unknown effect backend")))

(= (dispatch:effect $command) (let* (($backend (eval (dispatch:env "METTACLAW_EFFECT_BACKEND" ""))) ($state (eval (dispatch:env "METTACLAW_EFFECT_BACKEND_STATE" "")))) (if (== (eval (dispatch:compare $backend "tmux-shadow")) 0) (case (eval (dispatch:shadow (quote $command))) (((handled $value) $value) (("handled" $value) $value) ($error (Error invalid_shadow_effect_outcome $error)))) (dispatch:ordinary $command $backend $state))))

(: dispatch:reserved-command (-> %Undefined% Atom String %Undefined%))
(= (dispatch:reserved-command $turn $command $claim)
   (if (== (eval (dispatch:stopped)) 1)
     (let* (($reason "you had been stopped (/stop)")
            ;; This branch cannot invoke the effect. Commit timer custody here,
            ;; before any receipt/report, so restart needn't infer no effect.
            ($deferred (if (== $claim "") 0 (eval (dispatch:rest-defer $claim $command))))
            ($_ (dispatch:receipt $turn withheld $command $reason)))
       (if (== $deferred 0)
         (dispatch:one (quote (COMMAND_NOT_RUN: ($command $reason))) (quote ()))
         (dispatch:rest-stopped $deferred (quote (COMMAND_NOT_RUN: ($command $reason))))))
     (let $answers (collapse (catch (dispatch:effect $command)))
       (let $value (if (== $answers ()) $command (car-atom $answers))
         (dispatch:result $turn $command $value)))))
(= (dispatch:command $turn $command $claim)
   (let $reservation
       (if (== (eval (dispatch:compare (eval (dispatch:env "METTACLAW_OBSERVED_STRATEGY" "0")) "1")) 0)
         (eval (dispatch:reserve $turn (quote $command))) 0)
     (case $reservation
       (((Error $where $reason)
         (dispatch:admission-failed (quote (COMMAND_NOT_RUN: ($command (Error $where $reason))))
                                    (quote ((command_admission_failed $command $reason)))))
        ((Withheld $reason)
         (dispatch:admission-failed (quote (COMMAND_NOT_RUN: ($command $reason))) (quote ())))
        ($accepted (dispatch:reserved-command $turn $command $claim))))))

;; A continuation has exactly one command and a fresh durable claim. Do not
;; reuse an ordinary batch's cached result or authorize deferral for a batch.
(= (dispatch:rest-command $turn $claim $commands)
   (if (== (size-atom $commands) 1)
     (let* (($_ (eval (dispatch:capture $turn)))
            ($command (car-atom $commands))
            ($outcome (dispatch:command $turn $command $claim)))
       (case (car-atom $outcome)
         ((dispatch:rest-stopped
           (let (dispatch:rest-stopped $deferred (quote $record)) $outcome
             (RestDispatchV1 $deferred (quote ($record)))))
          (dispatch:admission-failed
           (let (dispatch:admission-failed (quote $record) $_) $outcome
             (RestDispatchV1 0 (quote ($record)))))
          ($other (let (dispatch:one (quote $record) $_) $outcome
             (RestDispatchV1 0 (quote ($record))))))))
     (RestDispatchV1 (Error dispatch:rest-command expected-one-command) (quote ()))))

(= (dispatch:list $turn $commands)
   (if (== $commands ()) (dispatch:ran (quote ()) (quote ()))
     (let* (($command (car-atom $commands)) ($outcome (dispatch:command $turn $command "")))
       (if (== (car-atom $outcome) dispatch:admission-failed)
         (let (dispatch:admission-failed (quote $record) (quote $errors)) $outcome
           (dispatch:ran (quote ($record)) (quote $errors)))
         (let* (((dispatch:one (quote $record) (quote $errors)) $outcome)
                ((dispatch:ran (quote $records) (quote $rest-errors)) (dispatch:list $turn (cdr-atom $commands)))
                ($joined-records (cons-atom $record $records))
                ($joined-errors (append $errors $rest-errors)))
           (dispatch:ran (quote $joined-records) (quote $joined-errors)))))))

(= (dispatch:forget $cache) (case $cache ((((dispatch:cached $turn $commands $records $errors)) (remove-atom &self (dispatch:cache $turn $commands $records $errors))) ($other ()))))

(= (dispatch:new $turn $commands $cache) (let (dispatch:ran (quote $records) (quote $errors)) (let $_ (eval (dispatch:capture $turn)) (dispatch:list $turn $commands)) (progn (dispatch:forget $cache) (add-atom &self (dispatch:cache $turn (quote $commands) (quote $records) (quote $errors))) $records)))

(= (run-command-batch-once $turn $unused $commands) (let $cache (collapse (match &self (dispatch:cache $t $cs $rs $es) (dispatch:cached $t $cs $rs $es))) (case $cache ((((dispatch:cached $turn (quote $previous) (quote $records) $_)) (if (== (quote $previous) (quote $commands)) (quote $records) ((COMMAND_BATCH_REJECTED: turn_arguments_changed)))) ($other (dispatch:new $turn $commands $cache))))))

(= (command-batch-errors $turn) (let $errors (collapse (match &self (dispatch:cache $turn $_ $_ (quote $errors)) (quote $errors))) (if (== $errors ()) () (let (quote $result) (car-atom $errors) $result))))
