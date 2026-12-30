; The public-work epoch is captured in the real command path
; (run-command-batch-once with the real effect receipts); only the worklog is
; a plugin that traces every transaction (tests/fixtures/worklog_trace_plugin).
; The epoch is captured before the command and its note published once;
; sharing off at capture publishes nothing; an off and on cycle after the
; capture drops the event; a failing status and a raising capture leave the
; command and its receipt as they are. Each batch runs in its own process.
!(import! &self ../native_test_support.metta)
!(import! &self ../../src/provider_request_cetta.metta)

(= (pwd:turn) 424242)
(= (pwd:replace $text $old $new) (str:join $new (str:split $old $text)))
(= (pwd:mentions $text $needle) (case (str:find $text $needle) (((TextNotFound $missing) False) ($found True))))
(= (pwd:lines $path)
   (if (fs:exists $path) (filter-atom (str:split "\n" (fs:read-text $path)) $line (not (== $line ""))) ()))
; The settings of an isolated process: every state, ledger, channel and
; worklog path under DIR, nothing live.
(= (pwd:env $dir $worklog $trace $status-fails)
   (preq:append
     (map-atom (("METTACLAW_GOALS_PATH" "goals.metta") ("METTACLAW_CONTROL_PATH" "control.json")
                ("METTACLAW_CHANNEL_PATH" "channel.metta") ("METTACLAW_FUEL_PATH" "fuel") ("METTACLAW_LOG_PATH" "runtime.log")
                ("METTACLAW_STREAM_DIR" "observer") ("METTACLAW_ACTIVE_QUERIES_PATH" "queries.json")
                ("METTACLAW_JOBS_DIR" "jobs")
                ("METTACLAW_COMMITMENT_STATE_PATH" "commitment.json") ("METTACLAW_TASK_PHASE_PATH" "task-phase.json")
                ("METTACLAW_STRATEGY_PATH" "strategy") ("METTACLAW_LLM_POLICY_PATH" "llm-policy.json")
                ("METTACLAW_MODEL_STATE_PATH" "model") ("METTACLAW_COGNITIVE_HEALTH_PATH" "health.json")
                ("METTACLAW_RECYCLE_REQUEST_PATH" "recycle") ("METTACLAW_WAKE_REQUEST_PATH" "wake")
                ("METTACLAW_DEPLOYMENT_STATE_PATH" "deployment.json") ("METTACLAW_WORKING_SET_PATH" "working.json")
                ("METTACLAW_LOOP_MODE_PATH" "loop-mode.json") ("METTACLAW_TELEGRAM_OFFSET_PATH" "offset")
                ("METTACLAW_TELEGRAM_OUTBOX_PATH" "outbox.jsonl") ("METTACLAW_TELEGRAM_SEQUENCE_PATH" "sequence")
                ("METTACLAW_TELEGRAM_HEALTH_PATH" "telegram-health.json") ("METTACLAW_TELEGRAM_ATTACHMENTS_DIR" "attachments")
                ("METTACLAW_ENERGY_PATH" "energy.json") ("METTACLAW_HISTORY_PATH" "history.metta")
                ("METTACLAW_PINS_PATH" "pins.txt") ("METTACLAW_TELEGRAM_LOG_PATH" "updates.jsonl")
                ("METTACLAW_MEMORY_BACKEND_CONFIG" "memory-backend.json") ("XDG_STATE_HOME" "state")
                ("XDG_CONFIG_HOME" "config") ("XDG_CACHE_HOME" "cache") ("TMPDIR" "") ("METTACLAW_ENGINE_STATE_PATH" "engine-selection")
                ("METTACLAW_LIFECYCLE_PATH" "lifecycle.json") ("METTACLAW_EFFECT_RECEIPT_PATH" "receipts.jsonl")
                ("METTACLAW_STIMULUS_FRONTIER_PATH" "stimulus-frontier")) $setting
       (let ($name $file) $setting ($name (if (== $file "") $dir (path:join $dir $file)))))
     (("METTACLAW_ENGINE" "cetta") ("METTACLAW_ACTIVE_ENGINE" "cetta") ("METTACLAW_SKIP_INITIALIZE" "1")
      ("METTACLAW_SKIP_CONFIG" "1") ("METTACLAW_OBSERVED_STRATEGY" "0") ("METTACLAW_PUBLIC_TOOL_RECEIPTS" "1")
      ("METTACLAW_PUBLIC_WORK_DIR" $worklog)
      ("METTACLAW_PUBLIC_WORK_LIB" (path:join (nt:required-env "TEST_REPOSITORY") "tests/fixtures/worklog_trace_plugin"))
      ("STUB_TRACE" $trace) ("STUB_STATUS_FAILS" (if $status-fails "1" "")))))
; One shell command through the dispatcher: (Dispatched stdout trace notes receipts).
(= (pwd:run $name $tail $enabled $status-fails $raising)
   (let* (($root (nt:required-env "TEST_REPOSITORY"))
          ($dir (path:join (nt:required-env "HOME") $name)) ($worklog (path:join $dir "worklog"))
          ($_ (fs:make-directories $worklog 448)) ($_ (fs:make-directories (path:join $dir "home") 448))
          ($_ (fs:write (path:join $worklog "state.json") (if $enabled "{\"enabled\": true, \"epoch\": 1}" "{\"enabled\": false, \"epoch\": 1}")))
          ($trace (path:join $dir "trace")) ($_ (fs:write $trace ""))
          ($effect (path:join $dir "effect.log"))
          ($shell (str:join "" ("echo command >> " $trace "; echo ran >> " $effect (pwd:replace $tail "@ROOT@" $worklog))))
          ($probe (path:join $dir "probe.metta"))
          ($_ (fs:write $probe (str:join "" (
                "!(import! &self (library lib_import))\n!(import! &self " (preq:repr (path:join $root "src/skills.metta")) ")\n"
                (if $raising (str:join "" ("!(match &self (= (effect-receipts:capture-public-epoch $turn) $body) "
                                            "(remove-atom &self (= (effect-receipts:capture-public-epoch $turn) $body)))\n"
                                            "(= (effect-receipts:capture-public-epoch $turn) (Error fixture \"capture exploded\"))\n")) "")
                "!(println! (run-command-batch-once " (repr (pwd:turn)) " 5 (quote ((shell " (preq:repr $shell) ")))))\n"))))
          ($_ (fs:write (path:join $dir "stimulus-frontier") (str:join "" ("1 " (repr (pwd:turn)) " 0 0\n"))))
          ($_ (fs:write (path:join $dir "lifecycle.json") "{\"schema\":1,\"state\":\"running\"}\n"))
          ($ran (proc:run ((path:join (nt:required-env "NATIVE_TEST_CORE") "cetta") "--lang" "petta" "--import-mode" "ancestor-walk" $probe)
                          $root (preq:append (nt:environment (path:join $dir "home")) (pwd:env $dir $worklog $trace $status-fails)) 60000 4194304))
          ($stdout (case $ran (((proc:exited 0 $out $err) $out) ($failed (let $_ (println! (PWD_FAILED $name $failed)) "")))))
          ($_ (nt:require the-command-ran-exactly-once (== (pwd:lines $effect) ("ran")))))
     (Dispatched $stdout (pwd:lines $trace)
       (map-atom (pwd:lines (path:join $worklog "notes.jsonl")) $line (json:get (json:parse $line) "text"))
       (map-atom (pwd:lines (path:join $dir "receipts.jsonl")) $row (json:parse $row))
       $dir)))
; One receipt, of this turn, returned.
(= (pwd:receipt-ok? $receipts)
   (and (== (size-atom $receipts) 1)
        (and (== (json:get (car-atom $receipts) "turn") (pwd:turn)) (== (json:get (car-atom $receipts) "disposition") "returned"))))
; A receipt's command and result, with its scenario's directory named <D>.
(= (pwd:comparable $receipts $dir)
   (map-atom $receipts $receipt
     (map-atom ("turn" "disposition" "command" "result") $key (pwd:replace (format-args "{}" ((json:get $receipt $key))) $dir "<D>"))))

!(let (Dispatched $out $trace $notes $receipts $dir) (pwd:run "published" "" True False False)
   (nt:require the-epoch-is-captured-before-the-command-and-published-once
     (and (and (== $trace ("status" "command" "add")) (== (size-atom $notes) 1))
          (and (and (str:starts-with (car-atom $notes) "Activity · shell\n") (pwd:mentions (car-atom $notes) "Receipt: returned"))
               (pwd:receipt-ok? $receipts)))))

!(let (Dispatched $out $trace $notes $receipts $dir) (pwd:run "sharing-off" "" False False False)
   (nt:require sharing-off-at-capture-publishes-nothing
     (and (and (== $trace ("status" "command")) (== $notes ())) (pwd:receipt-ok? $receipts))))

!(let (Dispatched $out $trace $notes $receipts $dir)
      (pwd:run "off-on" "; printf '{\"enabled\": false, \"epoch\": 2}' > @ROOT@/state.json; printf '{\"enabled\": true, \"epoch\": 3}' > @ROOT@/state.json" True False False)
   (nt:require an-off-and-on-cycle-after-capture-drops-the-event
     (and (and (== $notes ()) (== $trace ("status" "command" "add" "add-rejected"))) (pwd:receipt-ok? $receipts))))

!(let (Dispatched $out $trace $notes $receipts $dir) (pwd:run "status-fails" "" True True False)
   (nt:require a-failing-status-leaves-the-command-and-receipt-unchanged
     (and (and (== $notes ()) (pwd:mentions $out "COMMAND_RETURN:")) (pwd:receipt-ok? $receipts))))

!(let* (((Dispatched $reference-out $reference-trace $reference-notes $reference $reference-dir) (pwd:run "reference" "" False False False))
        ((Dispatched $out $trace $notes $receipts $dir) (pwd:run "raising-capture" "" True False True)))
   (nt:require a-raising-capture-leaves-the-command-and-receipt-unchanged
     (and (and (== $trace ("command")) (== $notes ()))
          (and (and (pwd:mentions $out "COMMAND_RETURN:") (pwd:receipt-ok? $receipts))
               (== (pwd:comparable $receipts $dir) (pwd:comparable $reference $reference-dir))))))

!(let $_ (nt:all-ran 11) (println! UNIT_PUBLIC_WORK_DISPATCH_OK))
