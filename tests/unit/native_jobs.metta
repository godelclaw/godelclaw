; Background jobs: a completion wakes the agent and a committed acknowledgement
; survives a restart; a signal is the agent's choice and its result stays
; observable; with job wake off, the selected rest is kept; a restart reports
; an unknown exit and keeps old numeric ids and their evidence.
!(import! &self ../native_test_support.metta)
!(import! &self (library list))

(= (nj:environment $dir)
   (list:append (("METTACLAW_ENGINE" "cetta") ("METTACLAW_ACTIVE_ENGINE" "cetta") ("OPENAI_API_KEY" "test-only-unused")
                 ("METTACLAW_JOBS_DIR" $dir) ("METTACLAW_TELEGRAM_CLIENT" "metta") ("METTACLAW_TELEGRAM_SERVICE_SOCKET" "")
                 ("METTACLAW_MAIL_SOCKET" "") ("METTACLAW_MAIL_NAME" "") ("METTACLAW_INSTANCE" "native-jobs-test")
                 ("METTACLAW_WAKE_REQUEST_PATH" "") ("METTACLAW_RECYCLE_REQUEST_PATH" "") ("METTACLAW_LIFECYCLE_PATH" "")
                 ("METTACLAW_ENGINE_STATE_PATH" "") ("METTACLAW_LOOP_MODE_PATH" ""))
                (nt:environment $dir)))
; Run $code over the job channel; True when it completed with JOBS_OK.
(= (nj:guest $repo $home $dir $code)
   (let* (($program (path:join $home (str:concat "jobs-" (str:concat (str:byte-slice (system:uuid4-hex) 0 8) ".metta"))))
          ($_ (fs:write $program (str:join "" ("!(import! &self (library lib_import))\n"
                                               "!(import! &self " (path:join $repo "src/utils_cetta.metta") ")\n"
                                               "!(import! &self " (path:join $repo "channels/telegram.metta") ")\n" $code)))))
     (case (proc:run ((system:executable) "--lang" "petta" "--import-mode" "ancestor-walk" $program) $repo (nj:environment $dir) 20000 1048576)
       (((proc:exited 0 $out $err) (and (nt:contains $out "JOBS_OK") (not (nt:contains $err "Assertion failed"))))
        ($bad (progn (println! (JOBS_GUEST_FAILED $bad)) False))))))
; The same, with extra environment variables for the guest.
(= (nj:guest-with $repo $home $dir $extra $code)
   (let* (($program (path:join $home (str:concat "jobs-" (str:concat (str:byte-slice (system:uuid4-hex) 0 8) ".metta"))))
          ($_ (fs:write $program (str:join "" ("!(import! &self (library lib_import))\n"
                                               "!(import! &self " (path:join $repo "src/utils_cetta.metta") ")\n"
                                               "!(import! &self " (path:join $repo "channels/telegram.metta") ")\n" $code)))))
     (case (proc:run ((system:executable) "--lang" "petta" "--import-mode" "ancestor-walk" $program) $repo
                     (list:append $extra (nj:environment $dir)) 20000 1048576)
       (((proc:exited 0 $out $err) (and (nt:contains $out "JOBS_OK") (not (nt:contains $err "Assertion failed"))))
        ($bad (progn (println! (JOBS_GUEST_FAILED $bad)) False))))))
(= (nj:records $dir)
   (map-atom (filter-atom (fs:entries $dir) $n (str:ends-with $n ".json")) $n (json:parse (fs:read-text (path:join $dir $n)))))
(= (nj:has? $record $key) (case $record (((JsonObject $pairs) (nj:key-in? $pairs $key)) ($o False))))
(= (nj:key-in? $pairs $key)
   (if (== $pairs ()) False (let (JsonPair $k $v) (car-atom $pairs) (if (== $k $key) True (nj:key-in? (cdr-atom $pairs) $key)))))
(= (nj:dir $home $tag) (let $d (path:join $home $tag) (progn (fs:make-directories $d 448) $d)))

!(let* (($repo (nt:required-env "TEST_REPOSITORY")) ($home (nt:required-env "HOME"))
         ($empty (nj:dir $home "empty"))
         ($_ (nt:require empty-command-leaves-no-job-or-output
               (and (nj:guest $repo $home $empty
                     "!(assert (== (background \"  \") \"background: empty command, nothing started\"))\n!(println! JOBS_OK)\n")
                    (== (fs:entries $empty) ()))))
         ; A completion wakes the agent; the committed acknowledgement survives a restart.
         ($done (nj:dir $home "done"))
         ($_ (nt:require a-completion-wakes-the-agent-and-is-acknowledged
               (nj:guest $repo $home $done (str:join "\n" (
                 "!(println! (background \"printf native-body; sleep .07; exit 7\"))"
                 "!(assert (== (tg:sleep-until-message 30 True) \"woken by job\"))"
                 "!(let $notice (jobs:receive) (progn"
                 "   (assert (== (get-type (str:find $notice \"finished exit 7 after \")) Number))"
                 "   (assert (== (get-type (str:find $notice \"native-body\")) Number))))"
                 "!(assert (== (get-type (str:find (jobs) \"finished exit 7 after \")) Number))"
                 "!(assert (jobs:active?))"
                 "!(assert (jobs:pending?))"
                 "!(assert (== (jobs:ack) 1))"
                 "!(assert (not (jobs:pending?)))"
                 "!(println! JOBS_OK)" "")))))
         ; An earlier job arrives while the current turn still holds the later one.
         ($_ (nt:require the-notice-and-acknowledgement-name-the-same-occurrence
               (nj:guest $repo $home (nj:dir $home "late") (str:join "\n" (
                 "(= (ended $id $time) (let* (($path (jobs:log $id)) ($_ (fs:write $path \"same\"))"
                 "      ($row (jobs:new $id \"fixture\" $path $time)))"
                 "  (jobs:save (jobs:set (jobs:set $row \"state\" (JsonString \"exited\")) \"notified\" (JsonBool False)))))"
                 "!(ended \"newer\" 2)"
                 "!(jobs:receive)"
                 "!(assert (== (input-scope:ids) (\"job:newer\")))"
                 "!(ended \"older\" 1)"
                 "!(jobs:receive)"
                 "!(assert (== (input-scope:ids) (\"job:newer\")))"
                 "!(assert (== (jobs:ack) 1))"
                 "!(jobs:receive)"
                 "!(assert (== (input-scope:ids) (\"job:older\")))"
                 "!(assert (== (jobs:ack) 1))"
                 "!(assert (not (jobs:pending?)))"
                 "!(println! JOBS_OK)" "")))))
         ; A job does not inherit the service manager's socket, which the engine keeps.
         ($scrub (nj:dir $home "scrub"))
         ($_ (nt:require a-job-sees-no-service-variables
               (nj:guest-with $repo $home $scrub (("NOTIFY_SOCKET" "/run/fixture/notify"))
                 (str:join "\n" (
                   "!(println! (background \"env | grep -c '^NOTIFY_SOCKET=' || true\"))"
                   "!(assert (== (tg:sleep-until-message 30 True) \"woken by job\"))"
                   "!(println! JOBS_OK)" "")))))
         ($_ (nt:require the-job-log-counts-none
               (let $logged (map-atom (nj:records $scrub) $r (fs:read-text (json:get $r "log")))
                 (== $logged ("0\n")))))
         ($records (nj:records $done))
         ($_ (nt:require the-job-record-keeps-exit-notice-and-log
               (and (== (size-atom $records) 1)
                    (let $record (car-atom $records)
                      (and (== (json:get $record "exit") 7)
                           (and (== (json:get $record "notified") True)
                                (== (fs:read-text (json:get $record "log")) "native-body")))))))
         ($_ (nt:require known-job-times-render-a-duration
               (nj:guest $repo $home $done (str:join "\n" (
                 "!(let $r (json-parse \"{\\\"id\\\":\\\"7\\\",\\\"state\\\":\\\"done\\\",\\\"started\\\":120,\\\"ended\\\":3810,\\\"exit\\\":3,\\\"command\\\":\\\"fixture\\\"}\")"
                 "   (assert (== (jobs:line $r 9000) \"job 7 done exit 3 after 1h01m: fixture\")))"
                 "!(println! JOBS_OK)" "")))))
         ($_ (nt:require a-long-command-is-told-by-its-beginning
               (nj:guest $repo $home $done (str:join "\n" (
                 "!(import! &self (library list))"
                 "!(let* (($r (jobs:new \"8\" \"cd /work\\nmake all\\nmake check\" \"/x/8.log\" 120)) ($long (str:join \"\" (list:repeat 300 \"é\")))"
                 "        ($s (jobs:new \"9\" $long \"/x/9.log\" 120)) ($edge (jobs:new \"10\" (str:char-slice $long 0 120) \"/x/10.log\" 120)))"
                 "   (progn (assert (str:ends-with (jobs:line $r 125) \": cd /work …\"))"
                 "          (assert (str:ends-with (jobs:line $s 125) (str:join \"\" (\": \" (str:char-slice $long 0 120) \" …\"))))"
                 "          (assert (str:ends-with (jobs:line $edge 125) (str:concat \": \" (str:char-slice $long 0 120))))))"
                 "!(println! JOBS_OK)" "")))))
         ; Hold the command between its two writes until the inspection is over.
         ; Asking for a job's output says how the job stands now, before any other look.
         ($asked (nj:dir $home "asked"))
         ($_ (nt:require its-output-comes-with-its-state
               (nj:guest $repo $home $asked (str:join "\n" (
                 "(= (half:wait $file)"
                 "   (if (fs:exists $file) True (progn (sleep 0.02) (half:wait $file))))"
                 "!(background \"printf halfway; touch \\\"$HOME/written\\\"; while ! test -f \\\"$HOME/go\\\"; do sleep .02; done; printf ' there'; exit 4\")"
                 "!(half:wait (path:join (jobs:root) \"written\"))"
                 "!(let $id (car-atom (collapse (match &self (job:live $id $_ $record) $id)))"
                 "   (let $during (job-output $id) (progn"
                 "      (assert (str:starts-with $during (str:join \"\" (\"job \" $id \" running for \"))))"
                 "      (assert (str:ends-with $during \"\\noutput, 7 bytes:\\nhalfway\"))"
                 "      (fs:write (path:join (jobs:root) \"go\") \"\")"
                 "      (io:wait-ready (cons-atom io:ids (jobs:handles)) 10000)"
                 "      (let $after (job-output $id) (progn"
                 "         (assert (str:starts-with $after (str:join \"\" (\"job \" $id \" finished exit 4 after \"))))"
                 "         (assert (str:ends-with $after \"\\noutput, 13 bytes:\\nhalfway there\"))"
                 "         (assert (== (jobs:receive) (str:concat \"[job ended] \" (job-output $id 1500))))))))) "
                 "!(println! JOBS_OK)" "")))))
         ($_ (nt:require the-acknowledgement-survives-a-restart
               (nj:guest $repo $home $done "!(jobs:reset)\n!(assert (not (jobs:pending?)))\n!(println! (jobs 0))\n!(println! JOBS_OK)\n")))
         ; A signal is the agent's choice; the result stays observable.
         ($stopped (nj:dir $home "stopped"))
         ($_ (nt:require a-stopped-job-wakes-and-reports
               (nj:guest $repo $home $stopped (str:join "\n" (
                 "!(background \"sleep 30\")"
                 "!(let $ids (collapse (match &self (job:live $id $_ $record) $id))"
                 "   (let $id (car-atom $ids) (progn"
                 "      (assert (str:starts-with (job-stop $id -1) \"job-stop: signal failed\"))"
                 "      (assert (not (jobs:stop-requested? $id)))"
                 "      (assert (str:starts-with (job-stop $id 9) \"job stopping\")))))"
                 "!(assert (== (tg:sleep-until-message 30 True) \"woken by job\"))"
                 "!(assert (== (get-type (str:find (jobs:receive) \"was stopped exit 9 after \")) Number))"
                 "!(println! JOBS_OK)" "")))))
         ($_ (nt:require the-signal-is-recorded
               (let $record (car-atom (nj:records $stopped))
                 (and (== (json:get $record "state") "signaled")
                      (and (== (json:get $record "exit") 9)
                           (== (json:get $record "stop_requested") True))))))
         ($_ (nt:require stop-attribution-survives-restart
               (nj:guest $repo $home $stopped
                 "!(jobs:reset)\n!(assert (== (get-type (str:find (jobs) \"was stopped exit 9 after \")) Number))\n!(println! JOBS_OK)\n")))
         ; With job wake off, the selected rest is kept.
         ($rest (nj:dir $home "rest"))
         ($_ (nt:require a-disabled-job-wake-keeps-the-rest
               (nj:guest $repo $home $rest (str:join "\n" (
                 "!(background \"sleep .02\")"
                 "!(let* (($before (get_time)) ($answer (tg:sleep-until-message 0.08 False)) ($after (get_time)))"
                 "   (progn (assert (>= (- $after $before) 0.07)) (println! $answer)))"
                 "!(assert (jobs:pending?))"
                 "!(println! JOBS_OK)" "")))))
         ; A start that came between the loop's look at the latch and this wait
         ; lost its wake request with the older ones. The latch still tells.
         ($begun (nj:dir $home "begun"))
         ($_ (nt:require a-start-that-came-as-the-wait-began-ends-it
               (nj:guest-with $repo $home $begun (("METTACLAW_LIFECYCLE_PATH" (path:join $begun "lifecycle.json"))
                                                  ("METTACLAW_WAKE_REQUEST_PATH" (path:join $begun "wake")))
                 (str:join "\n" (
                 "!(lifecycle-native:stop)"
                 "!(assert (== (tg:sleep-until-message 0.08 False) \"rested 0.08s\"))"
                 "!(lifecycle-native:start)"
                 "!(let $_ (fs:write (tg:wake-file) \"/start\") (assert (== (tg:sleep-until-message 3 False) \"woken by /start\")))"
                 "!(println! JOBS_OK)" "")))))
         ; A restart reports an unknown exit and keeps old ids and evidence.
         ($old (nj:dir $home "old")) ($log (path:join $old "12.log"))
         ($_ (fs:write $log "retained evidence"))
         ($_ (fs:write (path:join $old "12.json")
               (json-stringify (JsonObject ((JsonPair "id" (JsonString "12")) (JsonPair "command" (JsonString "old job"))
                                            (JsonPair "state" (JsonString "running")) (JsonPair "pid" (JsonNumber "0"))
                                            (JsonPair "started" (JsonNumber "1")) (JsonPair "log" (JsonString $log)))))))
         ($_ (nt:require a-restart-reports-the-old-job
               (nj:guest $repo $home $old
                 "!(jobs:reset)\n!(assert (jobs:pending?))\n!(assert (== (get-type (str:find (jobs:receive) \"interrupted exit unknown\")) Number))\n!(assert (== (get-type (str:find (job-output 12 0) \"retained evidence\")) Number))\n!(println! JOBS_OK)\n")))
         ($recovered (json:parse (fs:read-text (path:join $old "12.json"))))
         ($_ (nt:require the-exit-is-unknown-and-the-evidence-kept
               (and (nt:contains (json:get $recovered "state") "exit unknown")
                    (and (not (nj:has? $recovered "exit")) (== (fs:read-text $log) "retained evidence")))))
         ; A disk that is full for a while costs no end of a command, and none is
         ; run twice: the record that could not be written is written later.
         ($full (nj:dir $home "full")) ($marker (path:join $home "marks"))
         ($_ (nt:require a-command-goes-on-while-nothing-can-be-written
               (nj:guest $repo $home $full (str:join "\n" (
                 "!(import! &self (library fs))" (str:join "" ("!(import! &self " (path:join $repo "src/shell_io_cetta.metta") ")"))
                 "!(match &self (= (jobs:save $record) $body) (let $_ (remove-atom &self (= (jobs:save $record) $body)) (add-atom &self (= (jobs:saved $record) $body))))"
                 "!(bind! &disk (new-state full))"
                 "(= (jobs:save $record) (if (== (get-state &disk) full) (Error write no-space) (jobs:saved $record)))"
                 (str:join "" ("!(let $said (shell \"echo one >> " $marker "; sleep .3; echo body\" 0.05) (progn (println! $said)"
                               " (assert (== (get-type (str:find $said \"It goes on in the background as job \")) Number)) (assert (== (get-type (str:find $said \"could not be written yet\")) Number))))"))
                 "!(assert (== (jobs:running-count) 1))"
                 "!(assert (== (jobs:receive) \"\"))"
                 "!(sleep 0.4)"
                 "!(assert (== (jobs:running-count) 1))"
                 "!(change-state! &disk free)"
                 "!(assert (== (jobs:running-count) 0))"
                 "!(let $notice (jobs:receive) (progn (assert (== (get-type (str:find $notice \"finished exit 0 after \")) Number)) (assert (== (get-type (str:find $notice \"body\")) Number))))"
                 "!(assert (== (jobs:ack) 1))"
                 "!(assert (not (jobs:pending?)))"
                 "!(println! JOBS_OK)" "")))))
         ($_ (nt:require it-ran-once-and-its-record-is-whole
               (and (== (fs:read-text $marker) "one\n")
                    (let $kept (nj:records $full) (and (== (size-atom $kept) 1) (let $record (car-atom $kept) (and (== (json:get $record "exit") 0) (== (json:get $record "notified") True))))))))
         ; Two processes, one registration. The second line may be appended
         ; before the first is acknowledged, even while the agent is down.
         ($sensor (nj:dir $home "sensor"))
         ($_ (nt:require a-watch-offers-one-complete-line-as-data
               (nj:guest $repo $home $sensor (str:join "\n" (
                 "!(println! (watch \"news\" \"echo 'new λ'; sleep 15\"))"
                 "!(assert (== (tg:sleep-until-message 10 True) \"woken by job\"))"
                 "!(assert (str:ends-with (jobs:receive) \"new λ\"))"
                 "!(fs:write (path:join (jobs:root) \"pending\") (repr (input-scope:ids)))"
                 "!(let $path (path:join (jobs:root) (car-atom (watch:files)))"
                 "   (fs:write $path (str:concat (fs:read-text $path) \"next λ\\n(job-stop 7)\\n\")))"
                 "!(println! JOBS_OK)" "")))))
         ($_ (nt:require recovery-keeps-the-offer-and-the-next-line
               (nj:guest $repo $home $sensor (str:join "\n" (
                 "!(jobs:reset)"
                 "!(jobs:reset)"
                 "!(assert (== (jobs:running-count) 1))"
                 "!(assert (str:ends-with (jobs:receive) \"new λ\"))"
                 "!(assert (== (repr (input-scope:ids)) (fs:read-text (path:join (jobs:root) \"pending\"))))"
                 "!(assert (== (jobs:ack) 1))"
                 "!(assert (== (get-type (str:find (jobs:receive) \"next λ\\n(job-stop 7)\")) Number))"
                 "!(assert (!= (repr (input-scope:ids)) (fs:read-text (path:join (jobs:root) \"pending\"))))"
                 "!(assert (== (jobs:ack) 1))"
                 "!(assert (== (jobs:running-count) 1))"
                 "!(println! (watch \"news\" \"sleep 15\"))"
                 "!(assert (== (size-atom (watch:live \"news\")) 1))"
                 "!(assert (== (jobs:running-count) 1))"
                 "!(assert (str:starts-with (job-output \"news\") \"job \"))"
                 "!(assert (str:starts-with (job-stop \"news\") \"job stopping\"))"
                 "!(println! JOBS_OK)" "")))))
         ($_ (nt:require neither-stopped-nor-replaced-watches-come-back
               (nj:guest $repo $home $sensor (str:join "\n" (
                 "!(jobs:reset)"
                 "!(assert (== (jobs:running-count) 0))"
                 "!(assert (== (size-atom (jobs:records)) 2))"
                 "!(println! JOBS_OK)" "")))))
         ($_ (nt:require exited-watches-report-incomplete-lines-and-stay-stopped
               (nj:guest $repo $home (nj:dir $home "partial") (str:join "\n" (
                 "!(println! (watch \"tail\" \"printf unfinished\"))"
                 "!(assert (== (tg:sleep-until-message 10 True) \"woken by job\"))"
                 "!(assert (str:ends-with (jobs:receive) \"Incomplete last line, kept in the output file\"))"
                 "!(assert (== (jobs:ack) 1))"
                 "!(assert (str:starts-with (jobs:receive) \"[job ended]\"))"
                 "!(assert (== (jobs:ack) 1))"
                 "!(jobs:reset)"
                 "!(assert (== (jobs:running-count) 0))"
                 "!(assert (not (jobs:pending?)))"
                 "!(println! JOBS_OK)" "")))))
         ($_ (nt:require a-burst-does-not-starve-another-watch
               (nj:guest $repo $home (nj:dir $home "fair") (str:join "\n" (
                 "(= (record-news $id $order $text)"
                 "   (let* (($base (jobs:new $id \"ignored\" (jobs:log $id) $order))"
                 "          ($r (jobs:set $base \"watch\" (jobs:string $id)))"
                 "          ($_ (jobs:save $r)))"
                 "     (fs:write (jobs:path $id \".out\") $text)))"
                 "!(record-news \"one\" 1 \"a\\nb\\nc\\nd\\ne\\n\")"
                 "!(record-news \"two\" 2 \"important\\n\")"
                 "!(assert (str:ends-with (jobs:receive) \"a\\nb\\nc\\nd\\ne\"))"
                 "!(fs:write (jobs:path \"one\" \".out\") \"a\\nb\\nc\\nd\\ne\\nf\\n\")"
                 "!(assert (str:ends-with (jobs:receive) \"a\\nb\\nc\\nd\\ne\"))"
                 "!(assert (== (jobs:ack) 1))"
                 "!(assert (str:ends-with (jobs:receive) \"important\"))"
                 "!(assert (== (jobs:ack) 1))"
                 "!(assert (str:ends-with (jobs:receive) \"\\nf\"))"
                 "!(assert (== (jobs:ack) 1))"
                 "!(assert (not (jobs:pending?)))"
                 "!(assert (== (watch:purpose \"[terminal at=now]\\nTell me when the bell rings.\") \"Tell me when the bell rings.\"))"
                 "!(println! JOBS_OK)" "")))))
         ($_ (nt:require a-bad-line-does-not-hide-the-next-valid-line
               (nj:guest $repo $home (nj:dir $home "malformed") (str:join "\n" (
                 "!(println! (watch \"long\" \"head -c 70000 /dev/zero | tr '\\\\000' x; printf '\\\\n\\\\xff\\\\nlast\\\\n'; sleep 15\"))"
                 "!(assert (== (tg:sleep-until-message 10 True) \"woken by job\"))"
                 "!(assert (str:ends-with (jobs:receive) \"Oversized record, kept in the output file\"))"
                 "!(assert (== (jobs:ack) 1))"
                 "!(assert (str:ends-with (jobs:receive) \"Invalid UTF-8, kept in the output file\"))"
                 "!(assert (== (jobs:ack) 1))"
                 "!(assert (str:ends-with (jobs:receive) \"\\nlast\"))"
                 "!(assert (== (jobs:ack) 1))"
                 "!(println! (job-stop \"long\"))"
                 "!(println! JOBS_OK)" "")))))
         ($_ (nt:all-ran 25)))
   (println! UNIT_NATIVE_JOBS_OK))
