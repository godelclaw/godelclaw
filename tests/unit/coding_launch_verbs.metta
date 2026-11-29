; Coding sessions through the agent's verbs where the estate views take part:
; a reservation that is still launching, a pin from before run tokens, a torn
; run log with the resume setting, and a delayed launch that keeps its own
; descriptor while the worker checks its bundle (src/coding_work.metta,
; src/coding_io_cetta.metta, src/coding_estate_cetta.metta). The authority
; protocol itself is claimed in scripts/test_coding_authority_cetta.metta.
!(import! &self ../coding_native_world.metta)

(= (clv:dir $world) (path:dirname (nq:path $world "x")))
; A world whose folder holds guidance above every workspace, which a
; workspace's own repository keeps out.
(= (clv:world $name)
   (let* (($world (cw:world $name))
          ($_ (fs:write (nq:path $world "AGENTS.md") "# Ancestor guidance outside workspace root\n"))
          ($_ (fs:make-directories (nq:path $world "stream") 448)))
     $world))
; A mailer that accepts each mail under its occurrence id.
(= (clv:mailer $world)
   (let* (($path (nq:path $world "fake-claw-mail"))
          ($_ (fs:write $path (str:join "" ("#!/bin/sh\nid=no-id; previous=\"\"\n"
                                            "for argument in \"$@\"; do if [ \"$previous\" = \"--id\" ]; then id=\"$argument\"; fi; previous=\"$argument\"; done\n"
                                            "printf '%s\\n' \"$*\" >> " (repr (nq:path $world "mail.log")) "\n"
                                            "printf '{\"status\":\"accepted\",\"id\":\"%s\"}\\n' \"$id\"\n"))))
          ($_ (proc:run ("chmod" "755" $path) "/" (nt:environment (nt:required-env "HOME")) 10000 4096)))
     $path))
(= (clv:settings $world)
   (list:append (cw:fake-verb-scope $world)
     (("METTACLAW_STREAM_DIR" (nq:path $world "stream")) ("METTACLAW_WORK_MAIL" (clv:mailer $world))
      ("METTACLAW_MAIL_NAME" "requester-agent") ("METTACLAW_MAIL_SPACE" "test-space"))))
(= (clv:session $world $name $status $owner)
   (let* (($session (nq:path $world (str:concat "memory/coding/" $name))) ($_ (fs:make-directories $session 448))
          ($workspace (nq:path $world "workspace")) ($_ (fs:make-directories (path:join $workspace ".git") 448))
          ($_ (fs:write (path:join $session "task.json")
                (str:join "" ("{\"task\": \"Inspect workspace\", \"workdir\": " (cw:text $workspace)
                              ", \"requester\": \"requester-agent\", \"requester_space\": \"test-space\", \"model\": \"fixture-model\", \"effort\": \"default\"}"))))
          ($delivery (if (== $status "running") "none" "pending"))
          ($_ (fs:write (path:join $session "state.json")
                (str:join "" ("{\"status\": " (cw:text $status) ", \"steps\": 2, \"progress\": \"step 2\", \"delivery\": " (cw:text $delivery)
                              ", \"delivery_version\": 2, \"worker_owner\": " (cw:text $owner) ", \"inbox\": 0, \"updated\": 1761200000.0}")))))
     $session))
; A probe of the agent's verbs, run from the world's folder; a failed probe
; answers its exit and output instead of its output.
(= (clv:probe $world $forms $settings)
   (let $ran (cw:probe $world $forms "coding_work.metta" (clv:dir $world) $settings)
     (if (== (cw:exit $ran) 0) (cw:stdout $ran) (str:join " " ("PROBE_FAILED" (repr (cw:exit $ran)) (cw:stdout $ran))))))
; A reservation by the native freeze, as (work ...) and (work-resume ...) make one.
(= (clv:freeze $world $root $session $settings)
   (clv:probe $world (str:join "" ("!(println! (cio:freeze-runtime " (repr $root) " " (repr $session) " NoNote))\n")) $settings))
(= (clv:manifest $session) (preq:parse (fs:read-text (path:join $session "runtime.json"))))
(= (clv:field $object $key) (cw:plain (preq:get $object $key JsonNull)))
(= (clv:matches? $pattern $text) (== (re:is-match (re:compile $pattern) $text) True))
(= (clv:hex? $text) (and (== (get-type $text) String) (clv:matches? "^[0-9a-f]+$" $text)))
(= (clv:key $pair) (case $pair (((JsonPair $key $value) $key) ($other none))))
(= (clv:without $object $keys)
   (case $object (((JsonObject $pairs) (let $kept (filter-atom $pairs $pair (not (preq:member? (clv:key $pair) $keys))) (JsonObject $kept))) ($other $other))))
(= (clv:lines $path) (filter-atom (str:split "\n" (fs:read-text $path)) $line (not (== $line ""))))
(= (clv:remove $path) (proc:run ("rm" "-rf" "--" $path) "/" (nt:environment (nt:required-env "HOME")) 30000 4096))
; A worker for SESSION with TOKEN, run from CWD's coding_main.metta (the
; checkout's when CWD holds none), as a launcher starts it: its exit code.
(= (clv:worker $world $session $token $cwd $settings)
   (let* (($env (cw:env $world (cons-atom ("METTACLAW_CODING_RUN_TOKEN" $token) $settings)))
          ($cetta (path:join (cw:core) "cetta"))
          ($own (path:join $cwd "coding_main.metta"))
          ($main (if (fs:exists $own) $own (path:join (cw:root) "coding_main.metta"))))
     (cw:exit (proc:run ($cetta "--lang" "petta" "--import-mode" "ancestor-walk" $main $session) $cwd $env 90000 4194304))))

; A reserved, unconsumed manifest shows as launching in the context view and
; in work-status; the next resume supersedes it with a fresh token, and the
; launch carries that token.
!(let* (($world (clv:world "verbs-launching")) ($settings (clv:settings $world))
        ($session (clv:session $world "work-launching" "stopped" "400:1"))
        ($frozen (clv:freeze $world (cw:root) $session $settings))
        ($first (clv:manifest $session)) ($t1 (clv:field $first "run"))
        ($view (clv:probe $world (str:join "" ("!(println! (estate:context-view-root " (repr (clv:dir $world)) " \"2026-11-06\"))\n")) $settings))
        ($status (clv:probe $world "!(println! (work-status \"work-launching\"))\n" $settings))
        ($resumed (clv:probe $world "!(println! (work-resume \"work-launching\"))\n" $settings))
        ($second (clv:manifest $session)) ($t2 (clv:field $second "run"))
        ($launched (cw:wait-exists (nq:path $world "scope-launches") True 20 250))
        ($_ (nq:close $world)))
   (nt:require a-launching-reservation-is-displayed-and-superseded-by-the-next-resume
     (and (and (and (nt:contains $frozen "(CodingLaunch ") (== (clv:field $first "phase") "reserved"))
               (and (nt:contains $view "1 launching") (clv:matches? "work-launching launching since [0-9]{4}-[0-9]{2}-[0-9]{2}" $view)))
          (and (and (clv:matches? "work-launching · launching since [0-9]{4}-[0-9]{2}-[0-9]{2}" $status) (nt:contains $resumed "WORK_RESUMING work-launching"))
               (and (and (not (== $t1 $t2)) (== (clv:field $second "phase") "reserved"))
                    (and $launched (nt:contains (cw:launches $world) (str:concat "METTACLAW_CODING_RUN_TOKEN=" $t2))))))))

; A pin frozen before run tokens has no phase: a plain resume refuses it and
; names the ways forward.
!(let* (($world (clv:world "verbs-pretoken")) ($settings (clv:settings $world))
        ($session (clv:session $world "work-pretoken" "stopped" "500:1"))
        ($frozen (clv:freeze $world (cw:root) $session $settings))
        ($legacy (clv:without (clv:manifest $session) ("phase" "run" "checkpoint" "previous" "at")))
        ($_ (fs:write (path:join $session "runtime.json") (json:stringify $legacy)))
        ($out (clv:probe $world "!(println! (work-resume \"work-pretoken\"))\n" $settings))
        ($_ (nq:close $world)))
   (nt:require a-pin-from-before-run-tokens-refuses-a-plain-resume
     (and (nt:contains $frozen "(CodingLaunch ")
          (nt:contains $out "work-resume: its runtime predates run tokens; this session cannot resume on its pin. Move it to the current runtime with (work-resume \\\"work-pretoken\\\" \\\"current\\\"), start a new session with (work \\\"...\\\"), or set it aside with (work-archive \\\"work-pretoken\\\" \\\"why\\\")."))))

; A torn last line of runs.jsonl is ignored, and the resume setting "current"
; makes a plain resume re-pin: the re-pin's record follows the earlier one.
!(let* (($world (clv:world "verbs-torn-setting")) ($settings (clv:settings $world))
        ($session (clv:session $world "work-torn-and-setting" "stopped" "950:1"))
        ($nines (str:join "" (map-atom (list:range 0 16) $i "9999")))
        ($as (str:join "" (map-atom (list:range 0 16) $j "aaaa")))
        ($zeros (str:join "" (map-atom (list:range 0 16) $k "0000")))
        ($old (nq:path $world (str:concat "memory/coding-runtimes/" $nines)))
        ($_ (fs:make-directories (path:join $old "src") 448))
        ($_ (fs:write (path:join $old "coding_main.metta") "; old\n"))
        ($_ (fs:write (path:join $session "runtime.json")
              (str:join "" ("{\"root\": " (cw:text $old) ", \"digest\": " (cw:text $nines) ", \"binary\": \"/missing/cetta\", \"binary_sha256\": " (cw:text $as) "}"))))
        ($_ (fs:write (path:join $session "runs.jsonl")
              (str:join "" ("{\"at\": 1761200000.0, \"from\": " (cw:text $zeros) ", \"to\": " (cw:text $nines) ", \"run\": \"r1\"}\n"
                            "{\"at\": 1761200100.0, \"from\": \"torn-line-without-closing-brace"))))
        ($out (clv:probe $world (str:join "" ("!(println! (setting \"work\" \"resume\"))\n!(println! (setting \"work\" \"resume\" \"current\"))\n"
                                              "!(println! (setting \"work\" \"resume\"))\n!(println! (work-resume \"work-torn-and-setting\"))\n")) $settings))
        ($runs (map-atom (clv:lines (path:join $session "runs.jsonl")) $line (preq:parse $line)))
        ($records (filter-atom $runs $run (== (get-metatype $run) Expression)))
        ($_ (nq:close $world)))
   (nt:require a-torn-run-log-tail-is-ignored-and-the-resume-setting-repins
     (and (and (nt:contains $out "pinned") (nt:contains $out "(WorkConfigured \"resume\" \"current\""))
          (and (nt:contains $out "WORK_RESUMING work-torn-and-setting")
               (and (and (== (size-atom $runs) 2) (== (size-atom $records) 2)) (== (clv:field (car-atom $runs) "run") "r1"))))))

; A launch delayed past a re-pin keeps its own descriptor: it starts bundle A
; with A's token, worker A then exits leaving B reserved, a worker run from
; bundle A with B's token is refused, and worker B completes the session.
; With a pending ending, two resumes (one superseded) leave the one outbox
; message that delivery:preserve alone writes.
(= (clv:runtime-source $world $name $marker)
   (let* (($source (nq:path $world $name)) ($_ (fs:make-directories $source 448))
          ($listing (preq:parse (fs:read-text (path:join (cw:root) "config/runtime-files.json"))))
          ($names (case $listing (((JsonObject $pairs) (cw:items (preq:get $listing "files" (JsonArray ())))) ($array (cw:items $array)))))
          ($files (cons-atom "config/runtime-files.json" (map-atom $names $entry (cw:plain $entry))))
          ($argv (cons-atom "cp" (cons-atom "--parents" (list:append $files ($source)))))
          ($copied (proc:run $argv (cw:root) (nt:environment (nt:required-env "HOME")) 120000 65536))
          ($main (path:join $source "coding_main.metta"))
          ($_ (fs:write $main (str:concat (fs:read-text $main) (str:join "" ("\n; bundle-marker: " $marker "\n"))))))
     (if (== (cw:exit $copied) 0) $source (str:concat "COPY_FAILED " (cw:stdout $copied)))))
(= (clv:outbox $session)
   (let $outbox (path:join $session "report-outbox")
     (if (fs:exists $outbox) (filter-atom (fs:entries $outbox) $name (str:ends-with $name ".json")) ())))
!(let* (($world (clv:world "verbs-launch-race")) ($settings (clv:settings $world))
        ($identity "work-launch-race")
        ($session (clv:session $world $identity "stopped" "840:1"))
        ($_ (fs:write (path:join $session "messages.jsonl") "{\"role\": \"system\", \"content\": \"sys\"}\n{\"role\": \"user\", \"content\": \"Complete task\"}\n"))
        ($source-a (clv:runtime-source $world "runtime_src_a" "bundle-A"))
        ($source-b (clv:runtime-source $world "runtime_src_b" "bundle-B"))
        ; Freeze A, then re-pin to B before work:launch-at runs with A's descriptor.
        ($_ (clv:probe $world (str:join "" ("!(let $desc_a (cio:freeze-runtime " (repr $source-a) " " (repr $session) " NoNote)\n"
                                            "   (let $_ (cio:repin " (repr $source-b) " " (repr $session) ")\n"
                                            "     (println! (work:launch-at " (repr $identity) " $desc_a))))\n")) $settings))
        ($launched (cw:wait-exists (nq:path $world "scope-launches") True 50 100))
        ($manifest-b (clv:manifest $session))
        ($token-b (clv:field $manifest-b "run")) ($bundle-b (clv:field $manifest-b "root"))
        ($command (cw:launches $world))
        ($frozen-a (clv:probe $world (str:join "" ("!(println! (cio:freeze-bundle " (repr $source-a) " " (repr (nq:path $world "memory/coding-runtimes")) "))\n")) $settings))
        ; (FrozenBundle "PATH" "DIGEST"): the path is the first quoted text.
        ($bundle-a (let $quoted (str:split "\"" $frozen-a) (if (>= (size-atom $quoted) 3) (index-atom $quoted 1) "")))
        ($token-a (let $after (str:split "METTACLAW_CODING_RUN_TOKEN=" $command)
                    (if (>= (size-atom $after) 2) (car-atom (str:split "\n" (index-atom $after 1))) "")))
        ($own-launch (and (and (== (cw:launch-count $world) 1) (not (nt:contains $command (str:concat "METTACLAW_CODING_RUN_TOKEN=" $token-b))))
                          (and (and (not (== $bundle-a $bundle-b)) (nt:contains $command $bundle-a))
                               (and (clv:hex? $token-a) (not (== $token-a $token-b))))))
        ; Worker A, from its own bundle with its own token, exits and leaves B reserved.
        ($worker-a (clv:worker $world $session $token-a $bundle-a $settings))
        ($after-a (clv:manifest $session))
        ; A mis-assembled worker, bundle A with B's token, is refused by the bundle check.
        ($misassembled (clv:worker $world $session $token-b $bundle-a $settings))
        ($after-misassembled (clv:manifest $session))
        ($held (and (and (== $worker-a 0) (and (== (clv:field $after-a "run") $token-b) (== (clv:field $after-a "phase") "reserved")))
                    (and (== $misassembled 0) (and (== (clv:field $after-misassembled "run") $token-b) (== (clv:field $after-misassembled "phase") "reserved")))))
        ($_ (cw:script $world ((cw:reply "Completed by bundle B."))))
        ($worker-b (clv:worker $world $session $token-b $bundle-b $settings))
        ($completed (and (== $worker-b 0) (and (== (clv:field (preq:parse (fs:read-text (path:join $session "state.json"))) "status") "done") (nt:contains (fs:read-text (path:join $session "report.txt")) "Completed by bundle B."))))
        ; One delivery:preserve: the message it writes alone is the one two resumes leave.
        ($outbox (path:join $session "report-outbox"))
        ($_ (clv:remove $outbox))
        ($_ (clv:probe $world (str:join "" ("!(println! (delivery:preserve " (repr $session) "))\n")) $settings))
        ($expected (clv:outbox $session))
        ($expected-text (if (== (size-atom $expected) 1) (fs:read-text (path:join $outbox (car-atom $expected))) ""))
        ($_ (clv:remove $outbox))
        ($_ (clv:probe $world (str:join "" ("!(println! (work-resume " (repr $identity) "))\n!(println! (work-resume " (repr $identity) " \"current\"))\n")) $settings))
        ($actual (clv:outbox $session))
        ($actual-text (if (== (size-atom $actual) 1) (fs:read-text (path:join $outbox (car-atom $actual))) "missing"))
        ($_ (nq:close $world)))
   (nt:require a-delayed-launch-keeps-its-own-descriptor-and-the-worker-checks-its-bundle
     (and (and (and $launched $own-launch) (and $held $completed))
          (and (== (size-atom $expected) 1) (and (== $actual $expected) (== $actual-text $expected-text))))))

!(let* (($_ (cw:remove-outside)) ($_ (nt:all-ran 4))) (println! UNIT_CODING_LAUNCH_VERBS_OK))
