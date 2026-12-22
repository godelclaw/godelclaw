; Native process ownership and incremental file observation. The saved record
; is evidence, never permission to relaunch a process after a restart.
!(import! &self io)
!(import! &self fs)
!(import! &self system)
!(import! &self str)
!(import! &self ./src/coding_values.metta)
!(import! &self ./src/display_cetta.metta)
!(import! &self ./src/coding_io_cetta.metta)
!(import! &self ./src/coding_checkpoint.metta)

(= (coding:execution $id)
   (collapse (match &self (CodingProcess $id $handle $reader $decoder $dir $log $start)
      (CodingProcess $id $handle $reader $decoder $dir $log $start))))
(= (coding:output $id $reader $decoder $budget)
   (if (<= $budget 0) $decoder
     (case (fs:read-chunk $reader 16384)
       (((fs:chunk $bytes $offset)
         (case (str:utf8-feed $decoder $bytes False)
           (((Utf8DecodedV1 $text $next)
             (progn (display:event "tool.output" $id $text)
               (coding:output $id $reader $next (- $budget 1))))
            ($bad $decoder))))
        ($end $decoder)))))
(= (coding:observe $record) (coding:observe $record "excerpt"))
(= (coding:observe $record $view)
   (let (CodingProcess $id $handle $reader $decoder $dir $log $start) $record
     (let* (($next (coding:output $id $reader $decoder 8))
            ($status (io:status $handle)))
       (case $status
         (((proc:finished $pid $state $code $out $err)
           (let* (($_ (io:poll $handle))
                  ($_ (fs:close $reader))
                  ($_ (remove-atom &self $record))
                  ($seconds (/ (- (system:monotonic-ns) $start) 1000000000.0))
                  ($result (cio:execution-finish $dir $id (repr $state) $code $seconds $view))
                  ($_ (display:tool-finished $id (repr $state) $code $log)))
             $result))
          ($running
            (let* (($_ (remove-atom &self $record))
                   ($_ (add-atom &self (CodingProcess $id $handle $reader $next $dir $log $start))))
              (coding:pending-result $id $log "Still running."))))))))
(= (coding:harvest-list $records)
   (if (== $records ()) 1
     (progn (coding:observe (car-atom $records)) (coding:harvest-list (cdr-atom $records)))))
(= (coding:harvest)
   (let $records (collapse (match &self
     (CodingProcess $id $handle $reader $decoder $dir $log $start)
     (CodingProcess $id $handle $reader $decoder $dir $log $start)))
     (coding:harvest-list $records)))
(= (coding:pending-result $id $log $reason)
   (str:join "" ("Execution ID: " $id "\n" $reason
                 " Use exec_await for completion, exec_poll for a sample, or exec_cancel.\nOutput artifact: " $log)))

(= (coding:wait-left $deadline)
   (if (== $deadline 0) 2147483647
     (max 0 (math:ceil (/ (- $deadline (system:monotonic-ns)) 1000000)))))

(= (coding:watch $directory $names)
   (let $request (fs:changed $directory $names modified)
     (case (io:try-submit $request) (((io:pending $watch) $watch) ($unavailable 0)))))
(= (coding:close-watch $watch)
   (if (== $watch 0) () (io:cancel $watch)))
(= (coding:watch-set $handle $control $output)
   (case ($control $output)
     (((0 0) (io:ids $handle))
      ((0 $log-watch) (io:ids $handle $log-watch))
      (($control-watch 0) (io:ids $handle $control-watch))
      (($control-watch $log-watch) (io:ids $handle $control-watch $log-watch)))))

(= (coding:control-reason $dir $mode)
   (if (== $mode "cancel") ""
     (if (fs:is-file (coding:file $dir "stop")) "Still running. Session stop requested."
       (if (!= $mode "await") ""
         (let $inbox (coding:file $dir "inbox.jsonl")
           (if (not (fs:is-file $inbox)) ""
             (let* (($state (sf:object (coding:file $dir "state.json")))
                    ($consumed (coding:number (coding:field $state "inbox") 0)))
               (if (> (size-atom (coding:json-lines $inbox)) $consumed)
                 "Requester steering is ready; this execution remains observable." ""))))))))

(= (coding:control-watch $dir $mode)
   (case $mode
     (("await" (coding:watch $dir ("stop" "inbox.jsonl")))
      ("poll" (coding:watch $dir ("stop")))
      ($cancel 0))))

(= (coding:poll-until $dir $id $deadline) (coding:poll-until $dir $id $deadline "excerpt" "poll"))
(= (coding:poll-until $dir $id $deadline $view) (coding:poll-until $dir $id $deadline $view "poll"))
(= (coding:poll-until $dir $id $deadline $view $mode)
   (let $live (coding:execution $id)
     (if (== $live ()) (cio:execution-result $dir $id $view)
       (let $owned (car-atom $live)
         (if (== (coding:wait-left $deadline) 0) (coding:observe $owned $view)
           (coding:wait-armed $owned $deadline $view $mode))))))

; Arm both watches before observing. Changes during either observation remain
; visible to the next readiness call. Watch handles belong only to this wait.
(= (coding:wait-armed
      (CodingProcess $id $handle $reader $decoder $dir $log $start) $deadline $view $mode)
   (let* (($control (coding:control-watch $dir $mode))
          ($output (coding:watch (path:dirname $log) ((str:concat $id ".log"))))
          ($reason (coding:control-reason $dir $mode))
          ($outcome (if (!= $reason "") (coding:pending-result $id $log $reason)
                      (coding:observe (CodingProcess $id $handle $reader $decoder $dir $log $start) $view)))
          ($left (coding:wait-left $deadline))
          ($continue (and (== $reason "") (and (> $left 0) (!= (coding:execution $id) ()))))
          ($need-control (!= $mode "cancel"))
          ($readiness (if $continue
             (let* (($interest (coding:watch-set $handle $control $output))
                    ($wait (if (or (and $need-control (== $control 0)) (== $output 0)) (min $left 100) $left)))
               (collapse (catch (io:wait-ready $interest $wait))))
             ()))
          ($_ (coding:close-watch $control))
          ($_ (coding:close-watch $output)))
     (if (not $continue) $outcome
       (case $readiness
         ((((io:ready $_)) (coding:poll-until $dir $id $deadline $view $mode))
          (((io:idle)) (coding:poll-until $dir $id $deadline $view $mode))
          ($unavailable (coding:pending-result $id $log "Readiness is unavailable; completion is unconfirmed.")))))))

(= (coding:output-view $args)
   (if (== (coding:text (coding:field $args "output")) "summary") "summary" "excerpt"))
(= (coding:poll $dir $args)
   (let* (($id (coding:text (coding:field $args "execution_id")))
          ($wait (max 0 (coding:number (coding:field $args "yield_time_ms") 30000))))
     (coding:poll-until $dir $id (+ (system:monotonic-ns) (* $wait 1000000)) (coding:output-view $args) "poll")))
(= (coding:await $dir $args)
   (let $id (coding:text (coding:field $args "execution_id"))
     (coding:poll-until $dir $id 0 "summary" "await")))
(= (coding:cancel $dir $args)
   (let* (($id (coding:text (coding:field $args "execution_id")))
          ($live (coding:execution $id)))
     (if (== $live ()) (cio:execution-result $dir $id)
       (let (CodingProcess $_ $handle $_ $_ $_ $_ $_) (car-atom $live)
         (progn (io:signal $handle 15)
           (coding:poll-until $dir $id (+ (system:monotonic-ns) 1000000000) "excerpt" "cancel"))))))
(= (coding:exec-owned $dir $workdir $args)
   (let* (($id (system:uuid4-hex))
          ($cmd (coding:text (coding:field $args "cmd")))
          ($given (coding:text (coding:field $args "workdir")))
          ($cwd (if (== $given "") $workdir (coding:within $workdir $given)))
          ($timeout (max 0 (coding:number (coding:field $args "timeout_ms") 600000)))
          ($yield (max 0 (coding:number (coding:field $args "yield_time_ms") (+ $timeout 1000))))
          ($created (cio:execution-create $dir $id $cmd))
          ($log (case $created (((ExecutionLog $path) $path) ($refused ""))))
          ($start (system:monotonic-ns))
          ($_ (display:event "tool.dispatching" $id $cmd "dispatching" "exec_command"))
          ($submitted (if (== $log "") $created
            (catch (io:submit (proc:request
              ("bash" "-lc" (coding:workspace-shell $cmd)) $cwd inherit $timeout $log $log))))))
     (case $submitted
       (((io:pending $handle)
         (let* (($reader (fs:open-read $log)) ($decoder (str:utf8-new ignore))
                ($_ (add-atom &self (CodingProcess $id $handle $reader $decoder $dir $log $start)))
                ($_ (display:event "tool.started" $id $cmd "running" "exec_command")))
           (coding:poll-until $dir $id (+ $start (* $yield 1000000)) (coding:output-view $args))))
        ($failure
          (let $result (cio:execution-finish $dir $id "not_started" 0 0)
            (progn (display:tool-finished $id "not_started" 0 $log)
              (str:concat "The command could not run: " (repr $failure)))))))))
