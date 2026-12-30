; The LLM call policy and the call-lifetime callers (src/llm_policy_cetta.metta,
; src/native_lifetime_cetta.metta, src/llm_accounting_cetta.metta) replayed
; against the Python oracle's recording (tests/fixtures/llm_policy_reference.metta).
; Each scenario seeds a fresh ledger with the writes the oracle's test made,
; runs each guest as it ran, behind the faults that stood in front of its
; ledger, and requires the guest's answers and the ledger's records at every
; point the test compared them to be the recording's. Owners of live processes
; and process identities are named, not compared; the process that seeded the
; recording is this unit here. Two claims the recording cannot hold are made
; directly: four concurrent claimant processes share activity exclusion,
; capacity and the interactive reserve; and an abandoned compaction call
; leaves no status and no notice.
!(import! &self ../task_context_fixture.metta)
!(import! &self ../../src/process_identity_cetta.metta)
!(import! &self (library list))
!(import! &self (library json))
!(import! &self (library str))
!(import! &self (library fs))
!(import! &self (library path))
!(import! &self (library proc))
!(import! &self ../fixtures/llm_policy_reference.metta)

(= (lpr:home) (nt:required-env "HOME"))
(= (lpr:root) (nt:required-env "TEST_REPOSITORY"))
(= (lpr:cetta) (path:join (nt:required-env "NATIVE_TEST_CORE") "cetta"))
(= (lpr:substitute $text) (str:join (lpr:home) (str:split "{home}" $text)))

; The guest program, as the oracle's harness wrote it.
(= (lpr:result-rule)
   (str:join "" ("(= (probe:result $value) (case $value "
     "(((LedgerAdmitted $id) (JsonArray (\"admitted\" $id))) "
     " ((LedgerDenied $code $delay) (JsonArray (\"denied\" $code $delay))) "
     " ((LedgerChanged $changed) (JsonArray (\"changed\" $changed))) "
     " (ok (JsonArray (\"ok\"))) "
     " ((LedgerError (PythonException $class $message)) (JsonArray (\"error\" (str:symbol->string $class) $message))) "
     " ((LedgerError $error) (JsonArray (\"error\"))) "
     " ((LedgerInvalid (PythonException $class $message)) (JsonArray (\"error\" (str:symbol->string $class) $message))) "
     " ((LedgerInvalid $error) (JsonArray (\"error\"))) "
     " ($other (JsonArray (\"unexpected\" (repr $other)))))))")))
; Each fault, (marker lose left once), closes a connection whose request
; carries its marker while it has times left (-1: always): before the request
; reaches the server ("request"), or after it commits, dropping the reply
; ("reply"). The client sees a lost call either way, and repeats it. Each
; counts the connections it closed; the guest writes the counts at its end.
(= (lpr:fault-preamble $faults)
   (if (== $faults ()) ""
     (let* (($counted (map-atom $faults $fault (let ($marker $lose $left $once) $fault ($marker $lose $left $once 0))))
            ($state (str:concat "!(bind! &lpf-faults (new-state " (str:concat (repr $counted) "))"))))
     (str:join "\n" (
       $state
       "!(match &self (= (ledger-client:attempt $s $route $req) $body) (add-atom &self (= (lpf:real-attempt $s $route $req) $body)))"
       "!(match &self (= (ledger-client:attempt $s $route $req) $body) (remove-atom &self (= (ledger-client:attempt $s $route $req) $body)))"
       "(= (lpf:contains $text $needle) (case (str:find $text $needle) (((TextNotFound $missing) False) ($found True))))"
       "(= (lpf:spent $left $once) (if $once 0 (if (> $left 0) (- $left 1) $left)))"
       "(= (lpf:take $faults $text) (if (== $faults ()) (miss) (let* ((($marker $lose $left $once $hits) (car-atom $faults)) ($rest (cdr-atom $faults))) (if (and (not (== $left 0)) (lpf:contains $text $marker)) (let* (($spent (lpf:spent $left $once)) ($more (+ $hits 1)) ($updated (cons-atom ($marker $lose $spent $once $more) $rest))) (hit $lose $updated)) (case (lpf:take $rest $text) (((hit $l $r) (let $kept (cons-atom ($marker $lose $left $once $hits) $r) (hit $l $kept))) ($m $m)))))))"
       "(= (ledger-client:attempt $s $route $req) (case (lpf:take (get-state &lpf-faults) (repr $req)) (((hit $lose $left) (let $_ (change-state! &lpf-faults $left) (if (== $lose \"request\") (Error ledger-client:call (unanswered (LpfConnectionClosed))) (let $_ (lpf:real-attempt $s $route $req) (Error ledger-client:call (unanswered (LpfReplyLost))))))) ($miss (lpf:real-attempt $s $route $req)))))"
       "")))))
(= (lpr:hits-file) (path:join (lpr:home) "fault-hits"))
(= (lpr:hits-line $faults)
   (if (== $faults ()) ""
     (str:join "" ("!(fs:write " (repr (lpr:hits-file)) " (str:join \" \" (map-atom (get-state &lpf-faults) $f (repr (index-atom $f 4)))))"))))
(= (lpr:program $module $raw $forms $faults $output)
   (let* (($import (str:concat "!(import! &self " (str:concat (repr (path:join (path:join (lpr:root) "src") $module)) ")")))
          ($emit (str:concat "(= (probe:emit $value) (fs:append-text " (str:concat (repr $output) " (str:concat (json:stringify $value) \"\\n\")))")))
          ($lines (map-atom $forms $form
                    (let $text (lpr:substitute $form)
                      (if $raw (str:concat "!(probe:emit " (str:concat $text ")"))
                        (str:concat "!(probe:emit (probe:result " (str:concat $text "))"))))))
          ($rule (lpr:result-rule))
          ($preamble (lpr:fault-preamble $faults))
          ($hits (lpr:hits-line $faults)))
     (str:join "\n" (list:append ($import $rule $emit $preamble) (list:append $lines ($hits "!(probe:emit (lp:owner))" ""))))))
; The oracle's fixture settings, without those the scenario removed, with its own.
; It had two places for model calls, one of them the chat's.
(= (lpr:base-settings)
   (let $socket (tcf:socket)
     (("METTACLAW_INPUT_LEDGER_SOCKET" $socket) ("METTACLAW_LLM_POLICY" "managed") ("METTACLAW_LLM_POLICY_PATH" "")
      ("METTACLAW_INSTANCE" "fixture-agent") ("METTACLAW_ACTIVITY_CALL_SCOPE" "work-fixture") ("METTACLAW_ACTIVE_LOOP_MODE" "godelclaw")
      ("METTACLAW_ACTIVITY_CALL_CAPACITY" "2") ("METTACLAW_ACTIVITY_INTERACTIVE_RESERVE" "1"))))
(= (lpr:settings $settings $removed)
   (let* (($own (map-atom $settings $pair (let* ((($name $value) $pair) ($text (lpr:substitute $value))) ($name $text))))
          ($names (map-atom $own $named (car-atom $named)))
          ($kept (filter-atom (lpr:base-settings) $base
                   (let $setting (car-atom $base)
                     (and (not (preq:member? $setting $removed)) (not (preq:member? $setting $names)))))))
     (list:append (nt:environment (lpr:home)) (list:append $kept $own))))
; One guest run: (guest ANSWERS OWNER HITS), its answers as parsed JSON
; rows and HITS the connections each fault closed.
(= (lpr:run-guest $module $raw $forms $settings $removed $files $faults)
   (let* (($output (path:join (lpr:home) "results.jsonl"))
          ($_ (if (fs:exists $output) (fs:remove $output) True))
          ($_ (if (fs:exists (lpr:hits-file)) (fs:remove (lpr:hits-file)) True))
          ($_ (map-atom $files $file (let ($file-name $file-text) $file (fs:write (path:join (lpr:home) $file-name) $file-text))))
          ($probe (path:join (lpr:home) "probe.metta"))
          ($_ (fs:write $probe (lpr:program $module $raw $forms $faults $output)))
          ($cetta (lpr:cetta))
          ($argv ($cetta "--lang" "petta" "--import-mode" "ancestor-walk" "--quiet" $probe))
          ($env (lpr:settings $settings $removed))
          ($root (lpr:root))
          ($ran (proc:run $argv $root $env 120000 1048576))
          ($lines (if (fs:exists $output) (filter-atom (str:split "\n" (fs:read-text $output)) $line (not (== $line ""))) ())))
     (case $ran
       (((proc:exited 0 $guest-out $guest-err)
         (if (== $lines ()) (no-output $guest-err)
           (let* (($count (size-atom $lines))
                  ($answers (map-atom (list:take (- $count 1) $lines) $row (json:parse-python $row)))
                  ($owner (json:parse-python (index-atom $lines (- $count 1))))
                  ($hits (if (fs:exists (lpr:hits-file)) (fs:read-text (lpr:hits-file)) "")))
             (guest $answers $owner $hits))))
        ($failed (let $spelled (repr $failed) (guest-failed $spelled)))))))

; Records as the recording names them: true and false as Booleans, the owner
; of a live process (this unit or a guest) "<live-owner>", a call's process
; identity "<pid>" and "<start>"; compared by spelling, in spelling order.
(= (lpr:plain $value)
   (if (== (get-metatype $value) Expression)
     (map-atom $value $item (lpr:plain $item))
     (if (== $value true) True (if (== $value false) False $value))))
(= (lpr:replace-at $items $index $value)
   (list:append (list:take $index $items) (cons-atom $value (list:drop (+ $index 1) $items))))
(= (lpr:named $kind $row $owners)
   (if (== $kind "requests")
     (if (preq:member? (index-atom $row 9) $owners) (lpr:replace-at $row 9 "<live-owner>") $row)
     (if (== $kind "calls") (lpr:replace-at (lpr:replace-at $row 3 "<pid>") 4 "<start>") $row)))
(= (lpr:text-order $left $right) (<= (str:compare $left $right) 0))
(= (lpr:spelled $rows) (list:sort-by lpr:text-order (map-atom $rows $row (repr (lpr:plain $row)))))
(= (lpr:ledger-rows $kind $owners)
   (let $rows (ledger-client:call (tcf:socket) "llm-records" ($kind))
     (if (== (get-metatype $rows) Expression)
       (if (== $rows ()) ()
         (if (== (car-atom $rows) Error) ((unreadable $rows)) (map-atom $rows $row (lpr:named $kind $row $owners))))
       ((unreadable $rows)))))
(= (lpr:without $items $others) (filter-atom $items $item (not (preq:member? $item $others))))
(= (lpr:kind-verdict $k $kind $recorded $owners)
   (let* (($now (lpr:spelled (lpr:ledger-rows $kind $owners))) ($want (lpr:spelled $recorded)))
     (if (== $now $want) ok
       (let* (($unexpected (lpr:without $now $want)) ($missing (lpr:without $want $now)))
         (records $k $kind (unexpected $unexpected) (missing $missing))))))
(= (lpr:records-problems $k $requests $cooldowns $events $calls $results $owners)
   (filter-atom
     (map-atom (("requests" $requests) ("cooldowns" $cooldowns) ("events" $events) ("calls" $calls) ("results" $results)) $pair
       (let ($kind $recorded) $pair (lpr:kind-verdict $k $kind $recorded $owners)))
     $verdict (not (== $verdict ok))))

; A seeding write, the recording process's identity this unit's.
(= (lpr:fill $value)
   (if (== $value lpr:owner) (process:owner)
     (if (== $value lpr:pid) (system:pid)
       (if (== $value lpr:start) (process:birth (system:pid)) $value))))
(= (lpr:write-problems $k $verb $arguments $answer)
   (let* (($filled (map-atom $arguments $argument (lpr:fill $argument)))
          ($got (ledger-client:call (tcf:socket) $verb $filled)))
     (if (== (repr (lpr:plain $got)) (repr (lpr:plain $answer))) () ((write $k $verb $got $answer)))))

; The steps of one scenario from step K, with the live owners so far.
(= (lpr:replay $name $k $steps $owners $problems)
   (if (>= $k $steps) $problems
     (case (collapse (match &self (lpr:step $name $k $step) $step))
       ((((native $module $raw $forms $settings $removed $files $faults $recorded-hits $rows))
         (case (lpr:run-guest $module $raw $forms $settings $removed $files $faults)
           (((guest $answers $owner $hits)
             (let* (($expected (map-atom $rows $row (json:parse-python $row)))
                    ($wrong-answers (if (== $answers $expected) () ((answers $k $answers $expected))))
                    ($wrong-hits (if (== $hits $recorded-hits) () ((fault-hits $k $hits $recorded-hits))))
                    ($wrong (list:append $wrong-answers $wrong-hits)))
               (lpr:replay $name (+ $k 1) $steps (cons-atom $owner $owners) (list:append $problems $wrong))))
            ($failed (list:append $problems ((guest $k $failed)))))))
        (((records $requests $cooldowns $events $calls $results))
         (lpr:replay $name (+ $k 1) $steps $owners
           (list:append $problems (lpr:records-problems $k $requests $cooldowns $events $calls $results $owners))))
        (((write $verb $arguments $answer))
         (lpr:replay $name (+ $k 1) $steps $owners (list:append $problems (lpr:write-problems $k $verb $arguments $answer))))
        ($missing (list:append $problems ((missing-step $k $missing))))))))

; After the compaction scenario, as the oracle's status() and notify() read it
; at 1003: nothing is listed and nothing is announced.
(= (lpr:recover $now) (let $rid (tcf:rid) (ledger-client:call (tcf:socket) "llm-recover" ($now $rid))))
(= (lpr:after $name)
   (if (== $name "test_compaction_uncertain_is_abandoned_but_accounting_stays_unknown")
     (let* (($_ (lpr:recover 1003))
            ($status (ledger-client:call (tcf:socket) "llm-status" ()))
            ($_ (lpr:recover 1003))
            ($notices (ledger-client:call (tcf:socket) "llm-notices" ())))
       (if (and (== $status ()) (== $notices ())) () ((compaction-evidence $status $notices))))
     ()))

(= (lpr:scenario $name $steps)
   (let* (($_ (tcf:start (str:concat "lp-" (str:sha256 $name))))
          ($me (process:owner))
          ($problems (list:append (lpr:replay $name 0 $steps ($me) ()) (lpr:after $name))))
     (if (== $problems ()) passed (let $_ (println! (LPR_SCENARIO_FAILED $name $problems)) failed))))

!(let* (($scenarios (collapse (match &self (lpr:test $name $steps) ($name $steps))))
        ($verdicts (map-atom $scenarios $scenario (let ($name $steps) $scenario (lpr:scenario $name $steps)))))
   (nt:require every-scenario-answers-and-records-as-the-oracle-did
     (and (== (size-atom $scenarios) 34) (== (filter-atom $verdicts $verdict (not (== $verdict passed))) ()))))

; Four claimant processes, admitted by this one, claim at once and stay alive
; until all have answered. Activity exclusion admits one of the two
; foreground claims, which share an activity; the reserve kept for
; interactive calls (capacity 2, reserve 1) admits one of the two background
; claims. So two claim, one per lane and activity, two are refused, and every
; request stays pending.
(= (lpr:claimant $id $activity $lane)
   (JsonObject ((JsonPair "id" (JsonString $id)) (JsonPair "epoch" (JsonString "epoch")) (JsonPair "guard" (JsonString "revision"))
                (JsonPair "cap" 1024) (JsonPair "activity" (JsonString $activity)) (JsonPair "lane" (JsonString $lane))
                (JsonPair "purpose" (JsonString "turn")))))
(= (lpr:claimants)
   (("a" "foreground" "interactive") ("b" "foreground" "interactive") ("c" "background-one" "background") ("d" "background-two" "background")))
(= (lpr:claimant-script $id $metadata)
   (let* (($module (repr (path:join (lpr:root) "src/native_lifetime_cetta.metta")))
          ($import (str:concat "!(import! &self " (str:concat $module ")")))
          ($json (repr (json:stringify $metadata)))
          ($out (repr (path:join (lpr:home) (str:concat $id ".out"))))
          ($claim (str:join "" ("!(let $answer (nl:claim (json:parse " $json ") 1000) (fs:write " $out " (repr $answer)))"))))
     (str:join "\n" ($import "!(system:read-line)" $claim "!(system:read-line)" ""))))
(= (lpr:spawn-claimant $claimant $env)
   (let* ((($id $activity $lane) $claimant)
          ($script (path:join (lpr:home) (str:concat $id ".metta")))
          ($metadata (lpr:claimant $id $activity $lane))
          ($_ (fs:write $script (lpr:claimant-script $id $metadata)))
          ($cetta (lpr:cetta))
          ($root (lpr:root)))
     (proc:spawn ($cetta "--lang" "petta" "--import-mode" "ancestor-walk" "--quiet" $script)
                 ((cwd $root) (env $env) (mode stream) (max-bytes 65536) (lifetime owner)))))
(= (lpr:outputs) (map-atom (lpr:claimants) $claimant (path:join (lpr:home) (str:concat (car-atom $claimant) ".out"))))
; A claimant's answer is there once its file holds text, not when the file is made.
(= (lpr:written? $output) (if (fs:exists $output) (!= (fs:read-text $output) "") False))
(= (lpr:await-outputs $left)
   (if (== (filter-atom (lpr:outputs) $output (not (lpr:written? $output))) ()) True
     (if (<= $left 0) False (let $_ (host:wait () 10) (lpr:await-outputs (- $left 1))))))
; A stream-mode wait answers (proc:result (proc:exited CODE) ...).
(= (lpr:exit-code $ended)
   (if (== (get-metatype $ended) Expression)
     (if (== (car-atom $ended) proc:result) (lpr:exit-code (index-atom $ended 1))
       (if (== (car-atom $ended) proc:exited) (index-atom $ended 1) (repr $ended)))
     (repr $ended)))
(= (lpr:release $child)
   (let* (($_ (proc:write $child "release\n")) ($ended (proc:wait $child 5000)))
     (if (== $ended proc:pending) (let $_ (proc:cancel $child) pending) (lpr:exit-code $ended))))
(= (lpr:count $items $item) (size-atom (filter-atom $items $each (== $each $item))))
(= (lpr:distinct $items)
   (if (== $items ()) ()
     (let* (($first (car-atom $items)) ($rest (lpr:distinct (cdr-atom $items))))
       (if (preq:member? $first $rest) $rest (cons-atom $first $rest)))))

!(let* (($_ (tcf:start "concurrent-claimants"))
        ($me (process:owner))
        ($_ (map-atom (lpr:claimants) $claimant
              (let* (($id (car-atom $claimant)) ($rid (tcf:rid)))
                (ledger-client:call (tcf:socket) "llm-admit"
                  ($id "synthetic" 10 "" "managed" "godelclaw" $me "{\"provider\":\"synthetic\"}" 900.0 $rid)))))
        ($env (lpr:settings () ()))
        ($children (map-atom (lpr:claimants) $claimant (lpr:spawn-claimant $claimant $env)))
        ($_ (map-atom $children $child (proc:write $child "claim\n")))
        ($published (lpr:await-outputs 2000))
        ($answers (map-atom (lpr:outputs) $output (if (fs:exists $output) (str:lower (fs:read-text $output)) "")))
        ($calls (ledger-client:call (tcf:socket) "llm-records" ("calls")))
        ($claimed (filter-atom $calls $call (== (index-atom $call 7) "claimed")))
        ($lanes (list:sort-by lpr:text-order (map-atom $claimed $call (index-atom $call 15))))
        ($activities (lpr:distinct (map-atom $claimed $call (index-atom $call 14))))
        ($requests (ledger-client:call (tcf:socket) "llm-records" ("requests")))
        ($pending (filter-atom $requests $request (== (index-atom $request 4) "pending")))
        ($codes (map-atom $children $child (lpr:release $child)))
        ($shared (and (and $published (and (== (lpr:count $answers "(ledgerchanged true)") 2) (== (lpr:count $answers "(ledgerchanged false)") 2)))
                      (and (and (== $lanes ("background" "interactive")) (== (size-atom $activities) 2))
                           (and (== (size-atom $pending) 4) (== $codes (0 0 0 0))))))
        ($_ (if $shared True (println! (LPR_CLAIMANTS $published $answers $lanes $activities (size-atom $pending) $codes)))))
   (nt:require concurrent-claimants-share-exclusion-capacity-and-reserve $shared))

!(let* (($_ (tcf:stop)) ($_ (nt:all-ran 2))) (println! UNIT_LLM_POLICY_REPLAY_OK))
