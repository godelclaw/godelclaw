; The activity worker's cache and controller (src/activity_worker_cetta.metta):
; owned starts and results, recovery to uncertainty, bounded retention with
; durable receipts, the CWP1 stream and hand-over, and spooled tool output.
; The service is a scripted cwp:call; a claim that needs its own settings runs
; in a child process.
!(import! &self ../native_test_support.metta)
!(import! &self ../../src/activity_worker_cetta.metta)
!(import! &self (library list))

;; A scripted service: a stream of N tasks named tN, then idle; results stored.
!(bind! &awt-mode (new-state (AwtIdleV1)))
!(bind! &awt-last (new-state none))
!(match &self (= (cwp:call $p $c $n $b $t) $body) (remove-atom &self (= (cwp:call $p $c $n $b $t) $body)))
(= (cwp:call $path $code $name $body $timeout)
   (let $_ (change-state! &awt-last ($code $name))
     (if (== $code 2) (cwp:reply 66 $name "")
       (case (get-state &awt-mode)
         (((AwtStreamV1 $next $total)
           (if (< $next $total)
             (let $_ (change-state! &awt-mode (AwtStreamV1 (+ $next 1) $total)) (cwp:reply 65 (str:concat "t" (repr $next)) "body"))
             (cwp:reply 64 "" "")))
          ($idle (cwp:reply 64 "" "")))))))

(= (awt:dir $name) (let* (($dir (path:join (nt:required-env "HOME") $name)) ($_ (fs:make-directories $dir 448))) $dir))
(= (awt:open $dir $retained) (actw:open $dir "version" $retained))
(= (awt:packed $status $value) (actw:packed (JsonObject ((JsonPair "status" $status) (JsonPair "value" $value)))))
(= (awt:result-of $row) (actw:parse (actw:field $row "result" "")))
(= (awt:ids $rows) (map-atom $rows $row (actw:field $row "id" "")))
(= (awt:options $state $tools)
   (let* (($engine (path:join (nt:required-env "NATIVE_TEST_CORE") "cetta")) ($journal (awt:dir "journal")))
     (AwOptionsV1 $engine "/fixture/worker.sock" $state $journal (path:join $state "budget") "hf:fixture" 64 2 20 1 0 $tools)))
(= (awt:far) (+ (system:monotonic-ns) 60000000000))
; Runs until none is left, or LEFT ticks of 20 ms pass.
(= (awt:collect-all $controller $runs $left)
   (if (or (== $runs ()) (<= $left 0)) $runs
     (let* (($next (actw:collect $controller $runs)) ($_ (actw:pause 20))) (awt:collect-all $controller $next (- $left 1)))))
; A child process running FORMS against the worker module with ENV added.
(= (awt:child $forms $extra)
   (let* (($root (nt:required-env "TEST_REPOSITORY")) ($home (nt:required-env "HOME"))
          ($probe (path:join $home "activity_probe.metta"))
          ($_ (fs:write $probe (str:join "" ("!(import! &self " (repr (path:join $root "src/activity_worker_cetta.metta")) ")\n" $forms))))
          ($env (list:append (nt:environment $home) (cons-atom ("NATIVE_TEST_CORE" (nt:required-env "NATIVE_TEST_CORE")) $extra))))
     (proc:run ((system:executable) "--lang" "petta" "--import-mode" "ancestor-walk" "--quiet" $probe) $root $env 120000 4194304)))
(= (awt:stdout $ran) (case $ran (((proc:exited $code $out $err) (str:concat $out $err)) ($other (repr $other)))))

; The model process's environment keeps its configured ledger and the
; controller's engine; an ambient engine selection or value worker never enters.
!(let* (($forms (str:join "" (
          "(= (probe:get $env $name) (let $found (filter-atom $env $pair (== (car-atom $pair) $name)) (if (== $found ()) none (index-atom (car-atom $found) 1))))\n"
          "!(let* (($opts (AwOptionsV1 \"/fixture/bundle/cetta\" \"/s\" \"/st\" \"/j\" \"/fixture/budget\" \"hf:fixture\" 64 3 20 1 0 ()))\n"
          "        ($value (JsonObject ((JsonPair \"lane\" \"background\") (JsonPair \"model\" \"hf:fixture\"))))\n"
          "        ($dir (path:join (system:getenv-or-default \"HOME\" \"\") \"owned-call\")) ($_ (fs:make-directories $dir 448))\n"
          "        ($env (actw:model-environment $opts \"owned-call\" $dir $value))\n"
          "        ($socket (probe:get $env \"METTACLAW_INPUT_LEDGER_SOCKET\")) ($bin (probe:get $env \"CETTA_BIN\"))\n"
          "        ($worker (probe:get $env \"CETTA_VALUE_WORKER_BIN\")) ($state (probe:get $env \"METTACLAW_ENGINE_STATE_PATH\")))\n"
          "   (println! (MODEL_ENV $socket $bin $worker $state $dir)))\n")))
        ($out (awt:stdout (awt:child $forms (("METTACLAW_INPUT_LEDGER_SOCKET" "/fixture/policy.sock") ("CETTA_BIN" "/unrelated/cetta")
                                              ("CETTA_VALUE_WORKER_BIN" "/unrelated/cetta-value-worker") ("METTACLAW_ENGINE_STATE_PATH" "/unrelated/state"))))))
   (nt:require the-model-process-keeps-its-configured-ledger-and-the-controller-engine
     (and (nt:contains $out "(MODEL_ENV \"/fixture/policy.sock\" \"/fixture/bundle/cetta\" none ")
          (nt:contains $out "owned-call/engine_state.json\" "))))

!(let* (($dir (awt:dir "started")) ($first (awt:open $dir 2))
        ($_ (actw:add $first "call" "captured" "background")) ($_ (actw:start $first "call")) ($_ (actw:close $first))
        ($again (awt:open $dir 0))
        ($queued (actw:rows $again "queued")) ($started (actw:rows $again "started")) ($results (actw:rows $again "result"))
        ($_ (actw:close $again)))
   (nt:require a-started-job-recovers-unknown-without-becoming-runnable
     (and (and (== $queued ()) (== $started ()))
          (and (== (size-atom $results) 1) (== (actw:field (awt:result-of (car-atom $results)) "status" "") "unknown")))))

!(let* (($dir (awt:dir "recorded")) ($first (awt:open $dir 2))
        ($_ (actw:add $first "call" "captured" "background")) ($_ (actw:start $first "call"))
        ($job (path:join $dir "call")) ($_ (fs:make-directories $job 448))
        ($_ (sf:replace (path:join $job "result.json") (awt:packed "completed" "(shell \"inert\")") 384 True))
        ($_ (actw:close $first))
        ($again (awt:open $dir 0))
        ($results (actw:rows $again "result")) ($queued (actw:rows $again "queued"))
        ($_ (actw:close $again)))
   (nt:require a-recorded-result-recovers-without-a-provider-replay
     (and (== (size-atom $results) 1)
          (and (== (actw:field (awt:result-of (car-atom $results)) "value" "") "(shell \"inert\")") (== $queued ())))))

!(let* (($dir (awt:dir "conflict")) ($owner (awt:open $dir 2))
        ($first (actw:add $owner "call" "captured" "background")) ($same (actw:add $owner "call" "captured" "background"))
        ($changed (actw:add $owner "call" "changed" "background")) ($_ (actw:close $owner)))
   (nt:require the-same-id-with-a-different-observation-is-a-conflict
     (and (and (== $first AwAddedV1) (== $same AwKnownV1)) (== $changed (AwRefusedV1 conflicting-captured-job)))))

!(let* (($dir (awt:dir "artifacts")) ($owner (awt:open $dir 2))
        ($_ (actw:add $owner "call" "captured" "background")) ($_ (actw:start $owner "call"))
        ($_ (actw:result $owner "call" (awt:packed "completed" "stored")))
        ($job (path:join $dir "call")) ($_ (fs:make-directories $job 448)) ($_ (fs:write (path:join $job "buffer") "retire only after receipt"))
        ($_ (actw:move $dir (actw:record $dir "call") "reported" ()))
        ($_ (actw:close $owner))
        ($again (awt:open $dir 0)) ($reported (actw:rows $again "reported")) ($_ (actw:close $again)))
   (nt:require recovery-preserves-tool-artifacts-after-the-stored-receipt
     (and (fs:exists (path:join $job "buffer")) (== (size-atom $reported) 1))))

; A launch whose adapter changed since the job was captured refuses before
; any process or provider starts.
!(let* (($dir (awt:dir "adapter")) ($owner (awt:open $dir 2))
        ($_ (actw:add $owner "call" "captured" "background"))
        ($controller (AwControllerV1 (awt:options $dir ()) $owner))
        ($launched (actw:launch $controller (car-atom (actw:rows $owner "queued"))))
        ($results (actw:rows $owner "result")) ($_ (actw:close $owner)))
   (nt:require a-changed-adapter-is-rejected-before-a-process-or-provider-start
     (and (and (== (size-atom $results) 1) (== (actw:field (awt:result-of (car-atom $results)) "reason" "") "captured-adapter-changed"))
          (not (fs:exists (path:join $dir "call"))))))

(= (awt:settle-many $owner $prefix $n $start)
   (map-atom (list:range 0 $n) $i
     (let* (($id (str:concat $prefix (repr $i))) ($_ (actw:add $owner $id "capture" "background"))
            ($_ (if $start (actw:start $owner $id) True)) ($_ (actw:result $owner $id (awt:packed "completed" "result"))))
       (actw:reported $owner $id))))
!(let* (($dir (awt:dir "retention")) ($owner (awt:open $dir 2))
        ($_ (actw:add $owner "pending" "owned" "interactive")) ($_ (actw:start $owner "pending"))
        ($_ (awt:settle-many $owner "r" 5 True))
        ($reported (actw:rows $owner "reported")) ($started (awt:ids (actw:rows $owner "started")))
        ($again (actw:add $owner "r0" "capture" "background")) ($_ (actw:close $owner)))
   (nt:require retention-releases-only-reported-work-and-keeps-receipts
     (and (and (== (size-atom $reported) 2) (== $started ("pending")))
          (== $again (AwRefusedV1 settled-task-was-unexpectedly-reintroduced)))))

!(let* (($dir (awt:dir "default-retention")) ($owner (awt:open $dir 0))
        ($_ (map-atom (list:range 0 300) $i
              (let* (($id (str:concat "retained-" (repr $i))) ($_ (actw:add $owner $id "captured" "background"))
                     ($_ (actw:result $owner $id (awt:packed "completed" "evidence"))))
                (actw:reported $owner $id))))
        ($reported (size-atom (actw:names (actw:state-dir $dir "reported" "")))) ($_ (actw:close $owner))
        ($again (awt:open $dir 0)) ($retry (actw:add $again "retained-0" "different" "background"))
        ($kept (actw:field (actw:record $dir "retained-299") "state" "")) ($_ (actw:close $again)))
   (nt:require the-default-retention-keeps-every-completed-identity
     (and (and (== $reported 300) (== $kept "reported")) (actw:refused? $retry))))

!(let* (($dir (awt:dir "stream")) ($owner (awt:open $dir 0))
        ($controller (AwControllerV1 (awt:options $dir ()) $owner))
        ($_ (change-state! &awt-mode (AwtStreamV1 0 1024)))
        ($taken (actw:intake $controller "" (awt:far)))
        ($queued (size-atom (actw:names (actw:state-dir $dir "queued" "interactive"))))
        ($last (get-state &awt-last)) ($_ (change-state! &awt-mode (AwtIdleV1))) ($_ (actw:close $owner)))
   (nt:require the-pending-worker-stream-continues-past-128
     (and (and (== $taken (AwAfterV1 "")) (== $queued 1024)) (== $last (1 "t1023")))))

; Tool output is spooled to artifacts by digest, and what the tool made in its
; working directory survives the stored receipt.
!(let* (($dir (awt:dir "tool")) ($owner (awt:open $dir 0))
        ($_ (actw:close $owner))
        ($options (awt:options $dir (("fixture" "/bin/sh"))))
        ($controller (AwControllerV1 $options (actw:open $dir (actw:fingerprint $options) 0)))
        ($script "printf retained > produced.txt; head -c 2000000 /dev/zero | tr '\\000' x; head -c 100000 /dev/zero | tr '\\000' e >&2")
        ($arguments (cons-atom "-c" (cons-atom $script (map-atom (list:range 0 32) $i "arg"))))
        ($body (actw:packed (JsonObject ((JsonPair "kind" "tool") (JsonPair "lane" "interactive") (JsonPair "tool" "fixture")
                                         (JsonPair "arguments" (JsonArray $arguments))))))
        ((AwControllerV1 $o $live) $controller)
        ($_ (actw:add $live "large-tool" $body "interactive"))
        ($run (actw:launch $controller (car-atom (actw:rows $live "queued"))))
        ($left (awt:collect-all $controller ($run) 500))
        ($row (car-atom (actw:rows $live "result"))) ($value (awt:result-of $row))
        ($artifact (actw:field $value "output_artifact" JsonNull)) ($errors (actw:field $value "stderr_artifact" JsonNull))
        ($raw (actw:field $artifact "path" "")) ($err-path (actw:field $errors "path" ""))
        ($digest (actw:file-digest $raw))
        ($_ (actw:reported $live "large-tool"))
        ($produced (let $made (path:join (path:join $dir "large-tool") "produced.txt") (if (fs:exists $made) (fs:read-text $made) "")))
        ($_ (actw:close $live)))
   (nt:require tool-output-is-spooled-and-artifacts-survive-reporting
     (and (and (and (== $left ()) (== (actw:field $value "status" "") "completed"))
               (and (== (actw:field $value "output_bytes" 0) 2000000) (== (fs:read-text $raw) (str:join "" (map-atom (list:range 0 20000) $i "xxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxx")))))
          (and (and (== $digest (actw:field $value "output_digest" "")) (== (str:byte-length (fs:read-text $err-path)) 100000))
               (== $produced "retained")))))

; Storage that would fall below its reserve cancels the tool; its effects stay unknown.
!(let* (($forms (str:join "" (
          "(= (probe:collect $controller $runs $left) (if (or (== $runs ()) (<= $left 0)) $runs (let* (($next (actw:collect $controller $runs)) ($_ (actw:pause 20))) (probe:collect $controller $next (- $left 1)))))\n"
          "!(let* (($dir (path:join (system:getenv-or-default \"HOME\" \"\") \"full-disk\")) ($_ (fs:make-directories $dir 448))\n"
          "        ($engine (path:join (system:getenv-or-default \"NATIVE_TEST_CORE\" \"\") \"cetta\"))\n"
          "        ($options (AwOptionsV1 $engine \"/s\" $dir $dir (path:join $dir \"budget\") \"hf:fixture\" 64 2 20 1 0 ((\"fixture\" \"/bin/sh\"))))\n"
          "        ($owner (actw:open $dir (actw:fingerprint $options) 0)) ($controller (AwControllerV1 $options $owner))\n"
          "        ($body (actw:packed (JsonObject ((JsonPair \"kind\" \"tool\") (JsonPair \"lane\" \"interactive\") (JsonPair \"tool\" \"fixture\") (JsonPair \"arguments\" (JsonArray (\"-c\" \"head -c 2000000 /dev/zero | tr '\\\\000' x\")))))))\n"
          "        ($_ (actw:add $owner \"full-disk-tool\" $body \"interactive\"))\n"
          "        ($run (actw:launch $controller (car-atom (actw:rows $owner \"queued\"))))\n"
          "        ($left (probe:collect $controller ($run) 250))\n"
          "        ($row (car-atom (actw:rows $owner \"result\"))))\n"
          "   (println! (FULL_DISK (actw:field $row \"result\" \"\"))))\n")))
        ($out (awt:stdout (awt:child $forms (("METTACLAW_TOOL_STORAGE_RESERVE_BYTES" "9223372036854775808"))))))
   (nt:require storage-exhaustion-cancels-a-tool-without-claiming-no-effect
     (and (and (nt:contains $out "\\\"status\\\":\\\"unknown\\\"") (nt:contains $out "\\\"reason\\\":\\\"storage-exhausted\\\""))
          (and (nt:contains $out "\\\"effects\\\":\\\"unknown\\\"") (nt:contains $out "\\\"complete\\\":false")))))

; Many small retained records, far past the old database ceiling.
!(let* (($dir (awt:dir "history")) ($owner (awt:open $dir 0)) ($_ (actw:close $owner))
        ($payload (str:join "" (map-atom (list:range 0 4096) $i "x")))
        ($_ (map-atom (list:range 0 9000) $n
              (let* (($id (str:concat "history-" (repr $n)))
                     ($record (JsonObject ((JsonPair "id" $id) (JsonPair "body" $payload) (JsonPair "version" "version")
                                (JsonPair "state" "reported") (JsonPair "lane" "background") (JsonPair "result" JsonNull)
                                (JsonPair "updated" 0) (JsonPair "seq" $n))))
                     ($path (actw:job-file $dir "reported" "" $n $id)))
                (fs:write $path (json:stringify-python $record)))))
        ($again (awt:open $dir 0))
        ($count (size-atom (actw:names (actw:state-dir $dir "reported" ""))))
        ($last (actw:record $dir "history-8999")) ($_ (actw:close $again)))
   (nt:require retained-job-history-grows-beyond-the-old-database-ceiling
     (and (== $count 9000) (== (str:byte-length (actw:field $last "body" "")) 4096))))

(= (awt:steps $controller $left)
   (if (<= $left 0) True
     (let (AwControllerV1 $options $owner) $controller
       (if (== (actw:result-ids $owner) ()) True
         (let $_ (actw:step $controller () "") (awt:steps $controller (- $left 1)))))))
; Reporting yields at its deadline, hands over at least one result per step,
; and loses none: a later step finishes the rest.
!(let* (($dir (awt:dir "yield")) ($owner (awt:open $dir 0))
        ($_ (map-atom (list:range 0 300) $n
              (let* (($id (str:concat "report-" (repr $n))) ($_ (actw:add $owner $id "captured" "interactive")))
                (actw:result $owner $id (awt:packed "completed" "evidence")))))
        ($options (AwOptionsV1 "/e" "/s" $dir $dir "/b" "hf:fixture" 64 2 0.00001 1 0 ()))
        ($controller (AwControllerV1 $options $owner))
        ($_ (awt:steps $controller 310))
        ($left (size-atom (actw:result-ids $owner)))
        ($reported (size-atom (actw:names (actw:state-dir $dir "reported" "")))) ($_ (actw:close $owner)))
   (nt:require reporting-yields-without-losing-results-or-blocking-later-steps
     (and (== $left 0) (== $reported 300))))

; A tool whose program is gone by its launch never started: its job fails
; as not started, never as an unknown outcome.
!(let* (($dir (awt:dir "unlaunchable"))
        ($options (awt:options $dir (("gone" "/nonexistent/activity-tool"))))
        ($owner (actw:open $dir (actw:fingerprint $options) 0)) ($controller (AwControllerV1 $options $owner))
        ($body (actw:packed (JsonObject ((JsonPair "kind" "tool") (JsonPair "lane" "interactive") (JsonPair "tool" "gone")
                                         (JsonPair "arguments" (JsonArray ()))))))
        ($_ (actw:add $owner "gone-tool" $body "interactive"))
        ($run (actw:launch $controller (car-atom (actw:rows $owner "queued"))))
        ($left (case $run (((AwRunV1 $a $b $c $d $e $f $g $h $i $j $k $l) (awt:collect-all $controller ($run) 250)) ($settled ()))))
        ($rows (actw:rows $owner "result")) ($_ (actw:close $owner)))
   (nt:require a-tool-that-cannot-start-fails-as-not-started
     (and (== (size-atom $rows) 1)
          (and (== (actw:field (awt:result-of (car-atom $rows)) "status" "") "failed")
               (== (actw:field (awt:result-of (car-atom $rows)) "reason" "") "process-not-started")))))

!(let* (($dir (awt:dir "owned")) ($first (awt:open $dir 0)) ($second (awt:open $dir 0)) ($_ (actw:close $first)))
   (nt:require a-second-controller-cannot-acquire-the-cache (== $second (AwRefusedV1 cache-is-owned))))

!(let* (($dir (awt:dir "overwrite")) ($owner (awt:open $dir 0))
        ($_ (actw:add $owner "call" "capture" "interactive"))
        ($first (actw:result $owner "call" (awt:packed "completed" "first")))
        ($different (actw:result $owner "call" (awt:packed "completed" "different"))) ($_ (actw:close $owner)))
   (nt:require a-saved-result-is-never-overwritten-by-a-different-result
     (== $different (AwRefusedV1 conflicting-job-result))))

; A model job end to end: the controller launches the native model worker
; with its own environment, the worker's call reaches the provider once, and
; the result it saved is collected under the job's identity.
!(import! &self ../provider_native_qualification.metta)
!(let* (($root (nt:required-env "TEST_REPOSITORY")) ($core (nt:required-env "NATIVE_TEST_CORE"))
        ($world (nq:world $root $core $core (nt:required-env "HOME") (nt:required-env "NATIVE_TEST_HTTP_FIXTURE") "activity-model"))
        ($_ (fs:write (nq:path $world "response.body") "{\"id\":\"r\",\"choices\":[{\"message\":{\"role\":\"assistant\",\"content\":\"inert reply\"},\"finish_reason\":\"stop\"}],\"usage\":{\"prompt_tokens\":10,\"completion_tokens\":2}}"))
        ($env (nq:guest-env $world "fixture-model" (("METTACLAW_RUNTIME_ROOT" $root))))
        ($forms (str:join "" (
          "(= (probe:collect $controller $runs $left) (if (or (== $runs ()) (<= $left 0)) $runs (let* (($next (actw:collect $controller $runs)) ($_ (actw:pause 50))) (probe:collect $controller $next (- $left 1)))))\n"
          "!(let* (($dir (path:join (system:getenv-or-default \"HOME\" \"\") \"model-jobs\")) ($_ (fs:make-directories $dir 448))\n"
          "        ($engine " (repr (path:join $core "cetta")) ")\n"
          "        ($options (AwOptionsV1 $engine \"/s\" $dir $dir (path:join $dir \"budget\") \"fixture-model\" 64 2 20 1 0 ()))\n"
          "        ($owner (actw:open $dir (actw:fingerprint $options) 0)) ($controller (AwControllerV1 $options $owner))\n"
          "        ($body (actw:packed (JsonObject ((JsonPair \"kind\" \"model\") (JsonPair \"lane\" \"interactive\") (JsonPair \"model\" \"fixture-model\") (JsonPair \"tokens\" 32) (JsonPair \"effort\" \"low\") (JsonPair \"prompt\" \"Say hello.\")))))\n"
          "        ($_ (actw:add $owner \"model-job\" $body \"interactive\"))\n"
          "        ($run (actw:launch $controller (car-atom (actw:rows $owner \"queued\"))))\n"
          "        ($left (probe:collect $controller ($run) 600))\n"
          "        ($row (car-atom (actw:rows $owner \"result\"))))\n"
          "   (println! (MODEL_JOB (actw:field $row \"result\" \"\"))))\n")))
        ($probe (nq:path $world "activity_model_probe.metta"))
        ($_ (fs:write $probe (str:join "" ("!(import! &self " (repr (path:join $root "src/activity_worker_cetta.metta")) ")\n" $forms))))
        ($ran (proc:run ((path:join $core "cetta") "--lang" "petta" "--import-mode" "ancestor-walk" "--quiet" $probe) $root $env 180000 4194304))
        ($out (awt:stdout $ran)) ($posts (nq:posts $world))
        ($_ (nq:close $world)))
   (nt:require a-model-job-runs-the-native-worker-and-its-saved-result-is-collected
     (and (and (nt:contains $out "\\\"status\\\":\\\"completed\\\"") (nt:contains $out "\\\"value\\\":\\\"inert reply\\\""))
          (and (nt:contains $out "\\\"call_id\\\":") (== $posts 1)))))

!(let $_ (nt:all-ran 17) (println! UNIT_ACTIVITY_WORKER_OK))
