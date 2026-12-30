; The LLM call ledger in the native store (src/llm_ledger.metta), through its
; callers (src/llm_policy_cetta.metta, src/native_lifetime_cetta.metta), each
; scenario on a fresh store with fixed clocks and ticket names; after each,
; the store's derived records (the newest-first turn list and the history
; counter) follow its calls and events. A provider's cooldown denies admission
; until it passes, and a later, shorter one never shortens it; capacity
; refuses exactly the claim beyond it, and an invalid activity, purpose or
; capacity is refused; a stale completion changes nothing; a repeated request
; replays its answer and a changed payload under its id is refused; a failure,
; its event and its cooldown survive a crash together or not at all; capacity
; is shared by the processes of an agent and its coding sessions.
!(import! &self ../task_context_fixture.metta)
!(import! &self (library list))
!(import! &self (library json))
!(import! &self ../../src/native_lifetime_cetta.metta)

; The reserve the environment names, unless a case sets its own.
!(bind! &llr-reserve (new-state none))
!(match &self (= (lp:env $key $default) $body) (add-atom &self (= (llr:real-env $key $default) $body)))
!(match &self (= (lp:env $key $default) $body) (remove-atom &self (= (lp:env $key $default) $body)))
(= (lp:env $key $default)
   (if (and (== $key "METTACLAW_ACTIVITY_INTERACTIVE_RESERVE") (not (== (get-state &llr-reserve) none)))
     (get-state &llr-reserve) (llr:real-env $key $default)))

(= (llr:records $kind) (lp:native "llm-records" ($kind)))
(= (llr:lookup $pairs $key $missing)
   (let $found (filter-atom $pairs $pair (== (car-atom $pair) $key)) (if (== $found ()) $missing (index-atom (car-atom $found) 1))))
; From NODE along the older links of RECENT ((id older created) ...).
(= (llr:walk $recent $node)
   (if (== $node none) ()
     (let $row (filter-atom $recent $entry (== (car-atom $entry) $node))
       (if (== $row ()) (unknown-node $node)
         (cons-atom $node (llr:walk $recent (index-atom (car-atom $row) 1)))))))
(= (llr:nonincreasing? $values)
   (if (< (size-atom $values) 2) True
     (if (< (car-atom $values) (index-atom $values 1)) False (llr:nonincreasing? (cdr-atom $values)))))
(= (llr:id-order $left $right) (<= (str:compare $left $right) 0))
; The newest-first turn list holds exactly the turn calls, newest first with
; their own creation times, and the history counter is the last event's.
(= (llr:derived-ok?)
   (let* (($calls (filter-atom (llr:records "calls") $call (== (index-atom $call 16) "turn")))
          ($created (map-atom $calls $call ((index-atom $call 1) (index-atom $call 5))))
          ($recent (map-atom (llr:records "recent") $row ((index-atom $row 1) (index-atom $row 2) (index-atom $row 3))))
          ($states (map-atom (llr:records "states") $row ((index-atom $row 1) (index-atom $row 2))))
          ($walk (llr:walk $recent (llr:lookup $states "recent-turn" none)))
          ($walk-created (map-atom $walk $id (llr:lookup $created $id missing)))
          ($recent-created (map-atom $walk $id (let $row (car-atom (filter-atom $recent $entry (== (car-atom $entry) $id))) (index-atom $row 2))))
          ($events (llr:records "events"))
          ($tail (if (== $events ()) none (car-atom (list:sort-numbers (map-atom $events $event (- 0 (index-atom $event 1))))))))
     (and (and (== (list:sort-by llr:id-order $walk) (list:sort-by llr:id-order (map-atom $created $pair (car-atom $pair))))
               (and (== $recent-created $walk-created) (llr:nonincreasing? $walk-created)))
          (or (== $events ()) (== (llr:lookup $states "event-tail" none) (- 0 $tail))))))
(= (llr:admitted? $answer) (case $answer (((LedgerAdmitted $id) True) ($other False))))
(= (llr:answer $value)
   (case $value
     (((LedgerAdmitted $id) (admitted $id)) ((LedgerDenied $code $delay) (denied $code $delay))
      ((LedgerChanged $changed) (changed $changed)) ((LedgerCompletion $state) (completion $state))
      ((LedgerError (PythonException $class $message)) (error $class))
      ((LedgerInvalid (PythonException $class $message)) (error $class))
      ((LedgerError $error) (error)) ($other $other))))
; A call's metadata, as the native transport carries it.
(= (llr:meta $id $epoch $activity $lane $purpose $sent)
   (json:parse (str:join "" ("{\"id\":\"" $id "\",\"epoch\":\"" $epoch "\",\"guard\":\"revision\",\"cap\":1024,\"activity\":\"" $activity
                             "\",\"lane\":\"" $lane "\",\"purpose\":\"" $purpose "\",\"sent\":" (if $sent "true" "false") "}"))))

!(let* (($_ (tcf:start "cooldowns"))
        ($first (lp:admit "s1" "synthetic" 100 "fp1" 1000.0))
        ($origin (json:parse "{\"trigger\": \"telegram\", \"turn_id\": \"t1\"}"))
        ($_ (lp:describe-origin "s1" "m" "chat-completions" "turn" "native" $origin 1001.0))
        ($usage (json:parse "{\"prompt_tokens\": 12, \"completion_tokens\": 3, \"prompt_tokens_details\": {\"cached_tokens\": 4}}"))
        ($_ (lp:complete "s1" $usage "stop" 1003.0))
        ($_ (lp:admit "s2" "synthetic" 50 "fp2" 1003.0))
        ($_ (lp:fail "s2" True 429 "30" 1004.0))
        ($denied (lp:admit "s3" "synthetic" 10 "" 1005.0))
        ($elsewhere (lp:admit "s4" "anthropic" 10 "" 1005.0))
        ($later (lp:admit "s5" "synthetic" 10 "" 1045.0))
        ($_ (lp:admit "a1" "anthropic" 10 "" 1045.0)) ($_ (lp:admit "a2" "anthropic" 10 "" 1045.0))
        ($_ (lp:fail "a1" True 429 "300" 1045.0))
        ($_ (lp:fail "a2" True 429 "1" 1045.0))
        ($kept (lp:admit "a3" "anthropic" 10 "" 1050.0)))
   (nt:require a-cooldown-denies-its-provider-until-it-passes-and-a-shorter-one-never-shortens-it
     (and (and (llr:admitted? $first) (== (llr:answer $denied) (denied "provider-cooldown" 29.0)))
          (and (and (llr:admitted? $elsewhere) (llr:admitted? $later))
               (and (== (llr:answer $kept) (denied "provider-cooldown" 295.0)) (llr:derived-ok?))))))

!(let* (($_ (tcf:start "capacity"))
        ($_ (map-atom ("c1" "c2" "c3" "c4" "c5") $ticket (lp:admit $ticket "anthropic" 100 "" 1000.0)))
        ($claims (map-atom (("c1" "a" "agent-a" "interactive") ("c2" "b" "work-1" "background") ("c3" "c" "work-2" "background") ("c4" "d" "" ""))
                   $plan (let ($ticket $epoch $activity $lane) $plan
                           (let $answer (nl:claim (llr:meta $ticket $epoch $activity $lane "turn" False) 1001.0)
                             (let $_ (if (== $answer (LedgerChanged False)) (lp:fail $ticket False JsonNull JsonNull 1001.0) kept)
                               (llr:answer $answer))))))
        ($bad-id (llr:answer (nl:claim (llr:meta "c5" "e" "bad id!" "interactive" "turn" False) 1002.0)))
        ; capacity is judged before the purpose: with both calls held, a claim is refused
        ($full (llr:answer (nl:claim (llr:meta "c5" "e" "agent-z" "interactive" "nonsense" False) 1002.0)))
        ($_ (change-state! &llr-reserve "5"))
        ($bad-capacity (llr:answer (nl:claim (llr:meta "c5" "e" "agent-y" "interactive" "turn" False) 1002.0)))
        ($_ (change-state! &llr-reserve none))
        ($_ (map-atom ("c1" "c2") $held (lp:fail $held False JsonNull JsonNull 1003.0)))
        ($bad-purpose (llr:answer (nl:claim (llr:meta "c5" "e" "agent-z" "interactive" "nonsense" False) 1004.0))))
   (nt:require capacity-refuses-exactly-the-claim-beyond-it-and-invalid-plans
     ; an unscoped claim waits for every other call
     (and (and (== $claims ((changed True) (changed True) (changed False) (changed False))) (== $bad-id (error ValueError)))
          (and (and (== $full (changed False)) (== $bad-capacity (error ValueError)))
               (and (== $bad-purpose (error ValueError)) (llr:derived-ok?))))))

; One place for background calls, and three sessions that want it. Who is
; refused stands in line, and the place goes to whoever has waited longest; the
; one that had it cannot take it again before them. One that asks no more is
; out of the line after ten seconds. The interactive call does not wait in it.
(= (llr:want $activity $now)
   (let* (($ticket (str:join "" ($activity "-" (repr $now)))) ($_ (lp:admit $ticket "anthropic" 100 "" $now))
          ($answer (llr:answer (nl:claim (llr:meta $ticket "e" $activity "background" "coding" False) $now)))
          ($_ (if (== $answer (changed True)) kept (lp:fail $ticket False JsonNull JsonNull $now))))
     (== $answer (changed True))))
(= (llr:done $activity $at $now) (lp:fail (str:join "" ($activity "-" (repr $at))) False JsonNull JsonNull $now))
(= (llr:turn $activity $now) (lp:native "llm-turn" ($activity "background" 2 1 $now (lp:request-id))))
!(let* (($_ (tcf:start "turns"))
        ($taken ((llr:want "work-a" 1000.0) (llr:want "work-b" 1001.0) (llr:want "work-c" 1002.0)))
        ($waits ((llr:turn "work-c" 1003.0) (llr:turn "work-b" 1003.0)))
        ($_ (llr:done "work-a" 1000.0 1004.0))
        ($overtaking ((llr:want "work-a" 1004.0) (llr:want "work-c" 1004.0) (llr:turn "work-c" 1004.0)))
        ($next ((llr:turn "work-b" 1005.0) (llr:want "work-b" 1005.0)))
        ($_ (llr:done "work-b" 1005.0 1006.0))
        ($chat (llr:answer (let $_ (lp:admit "chat" "anthropic" 100 "" 1006.0) (nl:claim (llr:meta "chat" "e" "agent" "interactive" "turn" False) 1006.0))))
        ; work-c asks no more: at 1016 only work-a, which asks, is in the line
        ($later ((llr:want "work-a" 1012.0) (llr:want "work-a" 1016.0)))
        ($unnoted (llr:turn "work-d" 1040.0)))
   (nt:require background-calls-go-to-whoever-has-waited-longest
     (and (and (and (== $taken (True False False)) (== $waits (wait wait))) (== $overtaking (False False wait)))
          (and (and (== $next (go True)) (== $chat (changed True))) (and (== $later (False True)) (== $unnoted wait))))))

; The clock is set back while work-b waits, and later forward. It may cost
; work-b its place, but whoever goes on asking gets the call after one other.
!(let* (($_ (tcf:start "clock"))
        ($taken ((llr:want "work-a" 1000.0) (llr:want "work-b" 1001.0)))
        ($_ (llr:done "work-a" 1000.0 100.0))
        ($newcomer (llr:want "work-c" 100.0))
        ($back (llr:turn "work-b" 101.0)) ($_ (llr:done "work-c" 100.0 102.0))
        ($overtaking (llr:want "work-c" 102.0)) ($then (llr:want "work-b" 103.0))
        ($line (llr:want "work-c" 104.0)) ($_ (llr:done "work-b" 103.0 5000.0))
        ($again (llr:want "work-c" 5000.0)))
   (nt:require a-clock-set-anew-costs-a-place-in-the-line-and-blocks-nobody
     (== ($taken $newcomer $back $overtaking $then $line $again) ((True False) True wait False True False True))))

!(let* (($_ (tcf:start "callers"))
        ($_ (lp:native "llm-admit" ("p-dead" "anthropic" 100 "fp" "managed" "godelclaw" "999999999:1" "{\"provider\":\"anthropic\"}" 100.0 "rq1.seed-p-dead")))
        ($usage (json:parse "{\"input_tokens\": 7, \"output_tokens\": 3}"))
        ($trigger (json:parse "{\"trigger\": \"x\"}"))
        ($m1 (llr:meta "t1" "e1" "agent-m" "interactive" "turn" False))
        ($stale (llr:meta "t1" "stale" "agent-m" "interactive" "turn" False))
        ($m2 (llr:meta "t2" "e2" "agent-m" "interactive" "turn" True))
        ($a0 (lp:admit "t1" "anthropic" 100 "fp" 1000.0))
        ($a1 (lp:describe-origin "t1" "m" "p" "turn" "native" $trigger 1000.5))
        ($a2 (nl:claim $m1 1001.0))
        ($a3 (nl:submitted $m1 (json:parse "7") 1002.0))
        ($a4 (nl:progress $m1 10 20 0 1003.0))
        ($a5 (nl:complete $stale $usage "stop" "STALE" 0 1003.5))
        ($a6 (nl:complete $m1 $usage "stop" "CANON" 0 1004.0))
        ($a7 (nl:completion-state $m1 "CANON"))
        ($a8 (nl:completion-state $m1 "OTHER"))
        ($a9 (nl:command-output-rejected $m1 "invalid-envelope" 1005.0))
        ($a10 (lp:admit "t2" "chatgpt" 100 "fp" 1006.0))
        ($a11 (nl:claim $m2 1007.0))
        ($a12 (nl:submitted $m2 (json:parse "8") 1008.0))
        ($a13 (nl:fail $m2 "transport-error" 429 JsonNull 0 1009.0))
        ($a14 (nl:fail $m2 "transport-error" 429 JsonNull 0 1009.5))
        ($a15 (lp:admit "t3" "chatgpt" 100 "fp" 1010.0))
        ($answers (map-atom ($a0 $a1 $a2 $a3 $a4 $a5 $a6 $a7 $a8 $a9 $a10 $a11 $a12 $a13 $a14 $a15) $a (llr:answer $a))))
   (nt:require a-stale-completion-changes-nothing-and-a-failure-cools-its-provider
     (and (and (== (index-atom $answers 5) (changed False)) (== (index-atom $answers 15) (denied "provider-cooldown" 299.0)))
          (and (and (== (index-atom $answers 7) (completion committed)) (== (index-atom $answers 8) (completion conflict)))
               (and (== (index-atom $answers 14) (changed False)) (llr:derived-ok?))))))

!(let* (($_ (tcf:start "replays"))
        ($owner (lp:owner))
        ($arguments ("t1" "anthropic" 100 "fp" "managed" "godelclaw" $owner "{\"x\":1}" 1000.0 "rq1.same"))
        ($changed-arguments ("t1" "anthropic" 100 "fp" "managed" "godelclaw" $owner "{\"x\":2}" 1000.0 "rq1.same"))
        ($first (ledger-client:call (tcf:socket) "llm-admit" $arguments))
        ($again (ledger-client:call (tcf:socket) "llm-admit" $arguments))
        ($changed (ledger-client:call (tcf:socket) "llm-admit" $changed-arguments)))
   (nt:require a-repeated-request-replays-and-a-changed-payload-is-refused
     (and (and (== $first (LedgerAdmitted "t1")) (== $first $again))
          (and (== $changed (Error db:transaction (KnowledgeRefusedV1 receipt-collision)))
               (== (size-atom (llr:records "requests")) 1)))))

; A guest of tests/fixtures/llm_ledger_guest.metta in MODE with SETTINGS.
(= (llr:guest-argv)
   (let* (($engine (path:join (nt:required-env "NATIVE_TEST_CORE") "cetta"))
          ($guest (path:join (nt:required-env "TEST_REPOSITORY") "tests/fixtures/llm_ledger_guest.metta")))
     ($engine "--lang" "petta" "--import-mode" "ancestor-walk" $guest)))
(= (llr:guest-env $mode $settings)
   (let* (($base (nt:environment (nt:required-env "HOME"))) ($socket (tcf:socket)))
     (list:append $base
       (list:append (("METTACLAW_INPUT_LEDGER_SOCKET" $socket) ("LLM_GUEST" $mode)
                     ("METTACLAW_ACTIVITY_CALL_CAPACITY" "2") ("METTACLAW_ACTIVITY_INTERACTIVE_RESERVE" "1")
                     ("METTACLAW_ACTIVE_LOOP_MODE" "godelclaw") ("METTACLAW_INSTANCE" "fixture")) $settings))))
(= (llr:kill-server) (let $pid (tcf:server-pid) (proc:run ("kill" "-KILL" $pid) "/" (nt:environment (nt:required-env "HOME")) 10000 4096)))

; Six failures, each sent while the server is killed a little later each time;
; the server restarts after the caller has finished.
!(let* (($_ (tcf:start "crash"))
        ($tickets (map-atom (list:range 0 6) $n (let $ticket (str:concat "k" (repr $n)) (let $_ (lp:admit $ticket "anthropic" 10 "" 1000.0) $ticket))))
        ($_ (map-atom (list:range 0 6) $n
              (let* (($ticket (index-atom $tickets $n))
                     ($until (repr (+ 1400.0 $n))) ($request (str:concat "rq1.crash" (repr $n)))
                     ($env (llr:guest-env "fail" (("LLM_TICKET" $ticket) ("LLM_UNTIL" $until) ("LLM_REQUEST" $request))))
                     ($argv (llr:guest-argv)) ($root (nt:required-env "TEST_REPOSITORY"))
                     ($caller (proc:spawn $argv ((cwd $root) (env $env) (max-bytes 65536) (lifetime owner))))
                     ($_ (proc:wait $caller (* 20 $n)))
                     ($_ (llr:kill-server))
                     ($_ (proc:wait $caller 60000))
                     ($_ (tcf:start "crash")))
                $ticket)))
        ($requests (map-atom (llr:records "requests") $row ((index-atom $row 1) (index-atom $row 4))))
        ($events (map-atom (llr:records "events") $row ((index-atom $row 2) (index-atom $row 3))))
        ($cooldowns (map-atom (llr:records "cooldowns") $row (index-atom $row 2)))
        ($committed (filter-atom (list:range 0 6) $n (== (llr:lookup $requests (index-atom $tickets $n) none) "failed")))
        ($together (map-atom $tickets $ticket
                     (== (not (== (filter-atom $events $event (== $event ($ticket "failed"))) ()))
                         (== (llr:lookup $requests $ticket none) "failed"))))
        ($newest (if (== $committed ()) none (- 1400.0 (car-atom (list:sort-numbers (map-atom $committed $c (- 0 $c)))))))
        ($expected-cooldowns (if (== $committed ()) () ($newest))))
   (nt:require a-failure-its-event-and-its-cooldown-survive-a-crash-together
     (and (== $together (True True True True True True)) (== $cooldowns $expected-cooldowns))))

; Four claimants of one capacity of two with one call reserved for the
; interactive lane, each alive until all have claimed.
(= (llr:claimed-line $claimant $text $left)
   (if (tcf:has-text $text "(CLAIMED ")
     (car-atom (filter-atom (str:split "\n" $text) $line (str:starts-with $line "(CLAIMED ")))
     (if (<= $left 0) (let $_ (println! (LLR_CLAIMANT_SILENT $text)) silent)
       (case (proc:read $claimant stdout 50)
         (((proc:chunk $chunk) (llr:claimed-line $claimant (str:concat $text $chunk) (- $left 1)))
          ($other (llr:claimed-line $claimant $text (- $left 1))))))))
!(let* (($_ (tcf:start "shared"))
        ($claimants (map-atom (("work-1" "background") ("work-2" "background") ("agent-x" "interactive") ("agent-y" "interactive")) $plan
                      (let ($activity $lane) $plan
                        (let* (($env (llr:guest-env "claim" (("LLM_ACTIVITY" $activity) ("LLM_LANE" $lane))))
                               ($argv (llr:guest-argv)) ($root (nt:required-env "TEST_REPOSITORY"))
                               ($claimant (proc:spawn $argv ((cwd $root) (env $env) (mode stream) (max-bytes 65536) (lifetime owner))))
                               ($line (llr:claimed-line $claimant "" 600)))
                          ($claimant $line)))))
        ($lines (map-atom $claimants $pair (index-atom $pair 1)))
        ($_ (map-atom $claimants $pair (let $claimant (car-atom $pair) (let $_ (proc:close-input $claimant) (proc:await $claimant))))))
   (nt:require capacity-is-shared-by-the-agent-and-its-coding-sessions
     (== $lines ("(CLAIMED (LedgerChanged true))" "(CLAIMED (LedgerChanged false))" "(CLAIMED (LedgerChanged true))" "(CLAIMED (LedgerChanged false))"))))

!(let* (($_ (tcf:stop)) ($_ (nt:all-ran 8))) (println! UNIT_LLM_LEDGER_RECORDS_OK))
