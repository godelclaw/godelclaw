!(import! &self (library lib_import))
!(import! &self ./lib_mettaclaw)
!(import! &self ./tests/scripted_provider.metta)
(= (assertEqual $a $b) (assert (== $a $b)))
; The control responder's status file, written as the responder writes it:
; ready with one operator message 40 s old, or failed.
(= (rc:status $ready)
   (let* (($now (system:wall-time)) ($old (- $now 40))
          ($dir (case (rt:mode-state) (((Val $d) $d) ($other (Error rc:status no-mode-state)))))
          ($_ (fs:make-directories $dir 448)))
     (fs:write (path:join $dir "control-status.json")
       (str:join "" ("{\"observed_at\": " (repr $now) ", \"channel_ready\": " (if $ready "true" "false")
                     ", \"operator_inbox\": {\"pending\": 1, \"newestMessageAt\": " (repr $old)
                     ", \"oldestMessageAt\": " (repr $old) ", \"observedAt\": " (repr $now) "}}")))))

;; Exercise the real protected preparation/capture boundary: the runtime facts
;; each prompt carries, a channel that stops reporting, and their omission.
!(scripted:default "((help vitals))")
;; The control responder's status: ready with one operator message 40 s old,
;; or failed.
!(rc:status True)
!(initMemory)
!(configure commchannel telegram)

;; What request $n says to the agent, after its standing text.
(= (rc:now $n)
   (let (JsonArray $messages)
        (json:get (json:parse (fs:read-text (scripted:path (format-args "request-{}.body" ($n))))) "messages")
     (str:join "\n" (map-atom (cdr-atom $messages) $message (json:get $message "content")))))
(= (rc:says? $n $words) (case (str:find (rc:now $n) $words) (((TextNotFound $missing) False) ($at True))))
(= (rc:cut-off) "Your chat channel is not connected right now.")

!(let* (($initial (initLoop))
         ($first (process-step $initial (turnProcess (process-periphery $initial))))
         ;; A channel that works is nothing to speak of.
         ($_ (assertEqual (rc:says? 1 "[now]") True))
         ($_ (assertEqual (rc:says? 1 (rc:cut-off)) False))
         ($_ (rc:status False))
         ($second (process-step $first (turnProcess (process-periphery $first))))
         ;; One that failed is said, once.
         ($_ (assertEqual (size-atom (str:split (rc:cut-off) (rc:now 2))) 2))
         ;; Left out, nothing is said of it.
         ($_ (collapse (match &self (= (runtime:projection) $body)
                  (remove-atom &self (= (runtime:projection) $body)))))
         ($_ (add-atom &self (= (runtime:projection) "")))
         ($third (process-step $second (turnProcess (process-periphery $second))))
         ($_ (assertEqual (rc:says? 3 (rc:cut-off)) False))
         ($_ (assertEqual (scripted:calls) 3))
         ;; Observations do not complete retained work.
         ($_ (assertEqual (size-atom (state:ledger "actions" ("all"))) 3))
         ($_ (assertEqual (> (size-atom (state:ledger "request-rows" (active))) 0) True)))
   (println! RUNTIME_CONTEXT_OK))
