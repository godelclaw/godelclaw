; The command dispatcher's receipts end to end, in a guest engine. With
; cognition running, a batch records one durable receipt per command, with
; the command's text and the result's own text; a repeated batch is answered
; without new receipts; the display finishes each command after its receipt,
; in the same order; without a strategy, occurrences are fresh version-4 ids;
; public notes carry neither the command's path nor the file's text; the
; context names the receipts the way its strategy asks; importing the context
; sources keeps the publication owner. With no running lifecycle, every
; command is withheld, and its receipt says why; a withheld command is never
; evaluated, and once admitted it runs once.
!(import! &self ../native_test_support.metta)
!(import! &self (library list))
!(import! &self (library re))

(= (rd:root) (nt:required-env "TEST_REPOSITORY"))
(= (rd:home) (nt:required-env "HOME"))
(= (rd:engine) (path:join (nt:required-env "NATIVE_TEST_CORE") "cetta"))
(= (rd:contents) "generated harmless file🙂\nsecond line\n")
(= (rd:pick $pairs $key $default)
   (if (== $pairs ()) $default
     (case (car-atom $pairs)
       (((JsonPair $name $found) (if (== $name $key) $found (rd:pick (cdr-atom $pairs) $key $default)))
        ($odd (rd:pick (cdr-atom $pairs) $key $default))))))
(= (rd:get $object $key $default)
   (case $object (((JsonObject $pairs) (rd:pick $pairs $key $default)) ($other $default))))
(= (rd:sh $script $arguments)
   (nt:exit-ok (proc:run (list:append ("/bin/sh" "-c" $script "rd") $arguments) (rd:home)
                         (nt:environment (rd:home)) 60000 1048576)))

; The guest: the dispatcher, the same batch twice, then the context sources.
(= (rd:import $relative) (str:concat "!(import! &self " (str:concat (path:join (rd:root) $relative) ")")))
(= (rd:program $dir)
   (let* (($fixture (repr (path:join $dir "fixture.txt")))
          ($batch (str:concat "(run-command-batch-once 123 5 (quote ((read-file " (str:concat $fixture
                    (str:concat ") (read-lines " (str:concat $fixture " 1 2))))")))))
          ($api (rd:import "src/api_registry.metta"))
          ($files (rd:import "src/file_io.metta"))
          ($dispatch (rd:import "src/command_dispatch.metta"))
          ($context (rd:import "src/context_sources_cetta.metta"))
          ($first (str:concat "!(println! (Batch " (str:concat $batch "))")))
          ($again (str:concat "!(println! (CachedBatch " (str:concat $batch "))"))))
     (str:join "\n" ("!(import! &self (library lib_import))" "!(import! &self (library fs))"
                     "!(import! &self (library str))" "!(import! &self (library json))"
                     "!(import! &self (library system))" "!(import! &self (library path))"
                     "!(import! &self (library math))" $api $files $dispatch $first $again $context
                     "!(println! (ImportOwner (size-atom (get-state &er-published)) (get-state &er-captured)))"
                     "!(println! (Wire (json:stringify-python-with (context-bundle:with-views () \"fixture conversation\") ((ensure-ascii True)))))"
                     ""))))
(= (rd:files)
   (("EFFECT_RECEIPT_PATH" "receipts.jsonl") ("PUBLIC_WORK_DIR" "public-work") ("STREAM_DIR" "stream")
    ("HISTORY_PATH" "history.metta") ("GOALS_PATH" "goals.metta")
    ("PINS_PATH" "pins.txt") ("STRATEGY_PATH" "strategy.sqlite3") ("LLM_LEDGER_PATH" "ledger.db")
    ("ENGINE_STATE_PATH" "engine-state") ("WORKING_SET_PATH" "working.json") ("RECYCLE_REQUEST_PATH" "recycle")
    ("WAKE_REQUEST_PATH" "wake") ("LIFECYCLE_PATH" "lifecycle.json") ("CONTROL_PATH" "control.json")
    ("CHANNEL_PATH" "channel.metta") ("FUEL_PATH" "fuel") ("LOG_PATH" "runtime.log")
    ("TELEGRAM_LOG_PATH" "updates.jsonl") ("TELEGRAM_OUTBOX_PATH" "outbox.jsonl")
    ("TELEGRAM_SEQUENCE_PATH" "sequence") ("TELEGRAM_HEALTH_PATH" "health.json")
    ("TELEGRAM_ATTACHMENTS_DIR" "attachments") ("PROJECT_REGISTRY_PATH" "registry.json")
    ("ITER_PROCESS_DIR" "transformations") ("REPORTS_ROOT" "reports") ("REPOS_DIR" "repos")))
(= (rd:env $dir $strategy)
   (list:append
     (("PATH" (system:getenv-or-default "PATH" "/usr/bin:/bin")) ("HOME" (path:join $dir "home")) ("TMPDIR" $dir)
      ("LANG" "C.UTF-8") ("TZ" "Europe/Paris") ("XDG_STATE_HOME" (path:join $dir "xdg-state"))
      ("XDG_CONFIG_HOME" (path:join $dir "xdg-config")) ("XDG_CACHE_HOME" (path:join $dir "xdg-cache"))
      ("METTACLAW_ENGINE" "cetta") ("METTACLAW_ACTIVE_ENGINE" "cetta") ("METTACLAW_SKIP_INITIALIZE" "1")
      ("METTACLAW_OBSERVED_STRATEGY" $strategy) ("METTACLAW_PUBLIC_TOOL_RECEIPTS" "1"))
     (map-atom (rd:files) $pair (let ($name $file) $pair ((str:concat "METTACLAW_" $name) (path:join $dir $file))))))
; One guest run in a fresh directory: (RdRun stdout before after) or (RdFailed result).
(= (rd:run $name $strategy $running)
   (let* (($dir (path:join (rd:home) $name))
          ($_ (rd:sh "mkdir -p \"$1/home\" \"$1/xdg-state\" \"$1/xdg-config\" \"$1/xdg-cache\" \"$1/public-work\"" ($dir)))
          ($_ (fs:write (path:join $dir "fixture.txt") (rd:contents)))
          ($_ (fs:write (path:join $dir "public-work/state.json") "{\"enabled\": true, \"seq\": 0, \"epoch\": 7}"))
          ($_ (fs:write (path:join $dir "registry.json") "{\"schema\":1,\"projects\":[]}\n"))
          ($_ (if $running (fs:write (path:join $dir "lifecycle.json") "{\"schema\": 1, \"state\": \"running\"}") True))
          ($source (path:join $dir "guest.metta"))
          ($_ (fs:write $source (rd:program $dir)))
          ($before (system:wall-time))
          ($ran (proc:run ((rd:engine) "--lang" "petta" "--import-mode" "ancestor-walk" $source) (rd:root)
                          (rd:env $dir $strategy) 180000 16777216))
          ($after (system:wall-time)))
     (case $ran
       (((proc:exited 0 $out $err) (RdRun $dir $out $before $after))
        ((proc:result (proc:exited 0) proc:normal $out $err $capture) (RdRun $dir $out $before $after))
        ($other (let $_ (println! (RD_GUEST_FAILED $name $other)) (RdFailed $other)))))))
!(bind! &rd-runs (new-state ()))
(= (rd:memo $name $strategy $running)
   (let $seen (filter-atom (get-state &rd-runs) $entry (== (index-atom $entry 0) $name))
     (if (== $seen ()) (let* (($run (rd:run $name $strategy $running))
                              ($_ (change-state! &rd-runs (cons-atom ($name $run) (get-state &rd-runs)))))
                         $run)
       (index-atom (car-atom $seen) 1))))
(= (rd:zero) (rd:memo "strategy-0" "0" True))
(= (rd:one) (rd:memo "strategy-1" "1" True))
(= (rd:stopped) (rd:memo "stopped" "0" False))

; The noninterference guest (tests/fixtures/receipt_dispatch_counter.metta).
(= (rd:fill $text $mark $value) (str:join $value (str:split $mark $text)))
(= (rd:counter)
   (let* (($dir (path:join (rd:home) "counter"))
          ($_ (rd:sh "mkdir -p \"$1/home\" \"$1/xdg-state\" \"$1/xdg-config\" \"$1/xdg-cache\" \"$1/public-work\"" ($dir)))
          ($_ (fs:write (path:join $dir "public-work/state.json") "{\"enabled\":true,\"seq\":0,\"epoch\":7}"))
          ($_ (fs:write (path:join $dir "registry.json") "{\"schema\":1,\"projects\":[]}\n"))
          ($template (fs:read-text (path:join (rd:root) "tests/fixtures/receipt_dispatch_counter.metta")))
          ($program (rd:fill (rd:fill $template "{root}" (rd:root)) "{lifecycle}" (path:join $dir "lifecycle.json")))
          ($source (path:join $dir "guest.metta"))
          ($_ (fs:write $source $program))
          ($ran (proc:run ((rd:engine) "--lang" "petta" "--import-mode" "ancestor-walk" $source) (rd:root)
                          (rd:env $dir "0") 180000 16777216)))
     (case $ran
       (((proc:exited 0 $out $err) (RdRun $dir $out 0 0))
        ((proc:result (proc:exited 0) proc:normal $out $err $capture) (RdRun $dir $out 0 0))
        ($other (let $_ (println! (RD_GUEST_FAILED counter $other)) (RdFailed $other)))))))
(= (rd:noninterfering (RdRun $dir $out $before $after))
   (let $notes (map-atom (rd:lines (path:join $dir "public-work/notes.jsonl")) $line (rd:get (json:parse-python $line) "text" ""))
     (and (and (nt:contains $out "(Effects 0)") (nt:contains $out "(Effects 1)"))
       (and (== (size-atom $notes) 2)
         (and (and (nt:contains (index-atom $notes 0) "The command did not run.")
                   (nt:contains (index-atom $notes 1) "not a success verdict"))
              (rd:all? (map-atom $notes $note (and (not (nt:contains $note "private-"))
                                                   (not (nt:contains $note "failure evidence"))))))))))

; What a run left.
(= (rd:lines $path)
   (if (not (fs:exists $path)) ()
     (filter-atom (str:split "\n" (fs:read-text $path)) $line (not (== $line "")))))
(= (rd:receipts (RdRun $dir $out $before $after))
   (map-atom (rd:lines (path:join $dir "receipts.jsonl")) $line (json:parse-python $line)))
(= (rd:finished (RdRun $dir $out $before $after))
   (let* (($stream (path:join $dir "stream"))
          ($names (if (fs:exists $stream) (list:sort (fs:entries $stream)) ()))
          ($rows (foldl-atom $names () $all $name (list:append $all (rd:lines (path:join $stream $name)))))
          ($records (map-atom $rows $row (json:parse-python $row))))
     (filter-atom $records $record (== (rd:get $record "kind" "") "tool.finished"))))
(= (rd:out (RdRun $dir $out $before $after)) $out)
(= (rd:fields $records $key) (map-atom $records $record (rd:get $record $key JsonNull)))
(= (rd:all? $flags) (== (filter-atom $flags $flag (not (== $flag True))) ()))
(= (rd:pairwise $left $right)
   (if (or (== $left ()) (== $right ())) ()
     (cons-atom ((car-atom $left) (car-atom $right)) (rd:pairwise (cdr-atom $left) (cdr-atom $right)))))

(= (rd:recorded-each-command $run)
   (let* (($receipts (rd:receipts $run))
          ($path (repr (path:join (rd:home) "strategy-0/fixture.txt"))))
     (and (== (size-atom $receipts) 2)
       (and (== (rd:fields $receipts "turn") (123 123))
         (and (== (rd:fields $receipts "disposition") ("returned" "returned"))
           (and (== (rd:fields $receipts "command")
                    ((str:concat "(read-file " (str:concat $path ")")) (str:concat "(read-lines " (str:concat $path " 1 2)"))))
             (== (car-atom (rd:fields $receipts "result")) (rd:contents))))))))
(= (rd:within-the-run (RdRun $dir $out $before $after))
   (rd:all? (map-atom (rd:fields (rd:receipts (RdRun $dir $out $before $after)) "recorded_at") $at
              (and (<= $before $at) (<= $at $after)))))
(= (rd:display-follows $run)
   (let* (($receipts (rd:receipts $run)) ($finished (rd:finished $run)))
     (and (== (rd:fields $finished "item") (rd:fields $receipts "occurrence"))
       (and (== (rd:get (car-atom $finished) "text" "") (rd:contents))
         (and (== (rd:get (car-atom $finished) "command" "") (car-atom (rd:fields $receipts "command")))
           (rd:all? (map-atom (rd:pairwise (rd:fields $finished "time") (rd:fields $receipts "recorded_at")) $pair
                      (>= (index-atom $pair 0) (index-atom $pair 1)))))))))
(= (rd:version-4? $id)
   (let $pattern (re:compile "^[0-9a-f]{12}4[0-9a-f]{19}$") (re:is-match $pattern $id)))
(= (rd:fresh-ids $run)
   (let $ids (rd:fields (rd:receipts $run) "occurrence")
     (and (== (size-atom (unique-atom $ids)) 2) (rd:all? (map-atom $ids $id (rd:version-4? $id))))))
(= (rd:notes-private (RdRun $dir $out $before $after))
   (let $notes (if (fs:exists (path:join $dir "public-work/notes.jsonl")) (fs:read-text (path:join $dir "public-work/notes.jsonl")) "")
     (and (not (== $notes ""))
       (and (not (nt:contains $notes (path:join $dir "fixture.txt"))) (not (nt:contains $notes "generated harmless file"))))))
(= (rd:withheld $run)
   (let $receipts (rd:receipts $run)
     (and (nt:contains (rd:out $run) "COMMAND_NOT_RUN:")
       (and (== (rd:fields $receipts "disposition") ("withheld" "withheld"))
         (rd:all? (map-atom $receipts $receipt (nt:contains (repr $receipt) "operator stopped cognition")))))))

!(nt:require running-batches-record-each-command-and-the-result-text (rd:recorded-each-command (rd:zero)))
!(nt:require receipts-are-recorded-within-the-run (rd:within-the-run (rd:zero)))
!(nt:require a-repeated-batch-adds-no-receipts
   (and (nt:contains (rd:out (rd:zero)) "(CachedBatch ((COMMAND_RETURN:") (== (size-atom (rd:receipts (rd:zero))) 2)))
!(nt:require the-display-finishes-each-command-after-its-receipt (rd:display-follows (rd:zero)))
!(nt:require occurrences-without-a-strategy-are-fresh-version-4-ids (rd:fresh-ids (rd:zero)))
!(nt:require public-notes-carry-neither-path-nor-text (and (rd:notes-private (rd:zero)) (rd:notes-private (rd:one))))
!(nt:require the-context-names-receipts-as-its-strategy-asks
   (and (and (nt:contains (rd:out (rd:zero)) "AUTHORITATIVE BROKER RECEIPTS:") (nt:contains (rd:out (rd:zero)) "command="))
        (not (nt:contains (rd:out (rd:one)) "AUTHORITATIVE BROKER RECEIPTS:"))))
!(nt:require importing-the-context-sources-keeps-the-publication-owner
   (and (nt:contains (rd:out (rd:zero)) "(ImportOwner 2 ((123 7)))") (nt:contains (rd:out (rd:one)) "(ImportOwner 2 ((123 7)))")))
!(nt:require without-a-running-lifecycle-commands-are-withheld (rd:withheld (rd:stopped)))

!(nt:require a-withheld-command-is-never-evaluated-and-runs-once-admitted (rd:noninterfering (rd:counter)))

!(let $_ (nt:all-ran 10) (println! UNIT_RECEIPT_DISPATCH_OK))
