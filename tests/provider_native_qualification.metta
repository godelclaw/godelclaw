; All orchestration and assertions execute in the Python-disabled CeTTa core.
; The SDK child is the actual transitional agent, not a substitute test model.
!(import! &self ./provider_request_contracts.metta)
!(import! &self ../src/provider_call_cetta.metta)
!(import! &self ../src/ledger_client.metta)
!(import! &self ../src/session_engine_cetta.metta)

(: nq:read-number (-> %Undefined% Number))
(= (nq:read-number $path) (json:parse (str:strip-python (fs:read-text $path))))
(: nq:wait-file (-> %Undefined% %Undefined% %Undefined% %Undefined%))
; A fixture's file appears, or its process ends first: then what the process
; said is the reason, reported at once.
(= (nq:wait-file $owner $file $left)
   (if (fs:exists $file) True
     (if (<= $left 0)
       (let $_ (println! (FIXTURE_NOT_READY $file (proc:poll $owner))) (system:exit 2))
       (case (proc:wait $owner 20)
         (((proc:exited $code $stdout $stderr) (nq:fixture-ended $file (proc:exited $code $stdout $stderr)))
          ((proc:result $status $kind $out $err $capture) (nq:fixture-ended $file (proc:result $status $kind $out $err $capture)))
          ($waiting (nq:wait-file $owner $file (- $left 1))))))))
(= (nq:fixture-ended $file $ended)
   (if (fs:exists $file) True
     (let $_ (println! (FIXTURE_ENDED_BEFORE_READY $file $ended)) (system:exit 2))))
(: nq:base-env (-> %Undefined% %Undefined% %Undefined%))
(= (nq:base-env $root $home)
   (nt:environment $home))
(: nq:world (-> %Undefined% %Undefined% %Undefined% %Undefined% %Undefined% %Undefined% %Undefined%))
(= (nq:world $root $sdk $core $artifacts $fixture $name)
   (nq:world-at $root $sdk $core $artifacts $fixture $name
     (nt:join $root "src/input_ledger_server.metta") "db-server:configuration"))
(: nq:world-at (-> %Undefined% %Undefined% %Undefined% %Undefined% %Undefined% %Undefined% %Undefined% %Undefined% %Undefined%))
(= (nq:world-at $root $sdk $core $artifacts $fixture $name $server-module $configuration)
   (let* (($id (system:uuid4-hex)) ($suffix (str:byte-slice $id 0 10))
          ($case-name (format-args "{}-{}" ($name $suffix)))
          ($directory (nt:join $artifacts $case-name))
          ($_ (println! (NATIVE_TEST_WORLD $case-name $directory)))
          ($_ (fs:make-directories $directory 448))
          ($socket (nt:join $directory "s.sock")) ($store (nt:join $directory "store"))
          ($core-worker (nt:join $core "cetta-value-worker"))
          ($env-base (nq:base-env $root $directory))
          ($server-env (preq:append $env-base (("CETTA_DB_SOURCE" $store) ("CETTA_DB_SOCKET" $socket))))
          ($server (proc:spawn ($core-worker "--value-bytes" "268435456" "--serve" "--lang" "petta"
                               $server-module $configuration)
                              ((cwd $root) (env $server-env) (max-bytes 65536) (lifetime owner))))
          ($_ (nq:wait-file $server $socket 500))
          ($_ (fs:write (nt:join $directory "delay-ms") "0"))
          ($_ (fs:write (nt:join $directory "status") "200"))
          ($_ (fs:write (nt:join $directory "response.body")
               "{\"id\":\"fixture\",\"choices\":[{\"message\":{\"role\":\"assistant\",\"content\":\"(nop)\"},\"finish_reason\":\"stop\"}],\"usage\":{\"prompt_tokens\":10,\"completion_tokens\":2}}"))
          ($peer (proc:spawn ($fixture $directory) ((cwd $root) (env $env-base) (max-bytes 65536))))
          ($_ (nq:wait-file $peer (nt:join $directory "port") 500))
          ($port (nq:read-number (nt:join $directory "port")))
          ($base (format-args "http://127.0.0.1:{}/v1" ($port))))
     (NativeProviderTestWorldV1 $root $sdk $core $directory $socket $base $peer $server $env-base $fixture)))
(: nq:guest-env (-> %Undefined% %Undefined% %Undefined% %Undefined%))
(: nq:has-env (-> %Undefined% %Undefined% %Undefined%))
(= (nq:has-env $key $pairs)
   (if (nt:equal $pairs ()) False
     (let ($name $value) (preq:head $pairs)
       (if (nt:equal $key $name) True (nq:has-env $key (preq:tail $pairs))))))
(: nq:overlay-env (-> %Undefined% %Undefined% %Undefined%))
(= (nq:overlay-env $base $extra)
   (if (nt:equal $base ()) $extra
     (let* ((($key $value) (preq:head $base)) ($tail (nq:overlay-env (preq:tail $base) $extra)))
       (if (nq:has-env $key $extra) $tail (preq:cons ($key $value) $tail)))))
(= (nq:guest-env
     (NativeProviderTestWorldV1 $root $sdk $core $directory $socket $base $peer $server $env-base $io_fixture) $model $extra)
   (let* (($manifest (preq:parse (fs:read-text (nt:join $sdk "build-manifest.json"))))
          ($prefix (pcall:fact $manifest "python_prefix"))
          ($engine (nt:join $directory "engine")) ($health (nt:join $directory "health.json"))
          ($model-state (nt:join $directory "model")) ($lifecycle (nt:join $directory "lifecycle.json"))
          ($recycle (nt:join $directory "recycle")) ($anthropic (nt:join $directory "anthropic-usage.json"))
          ($_ (fs:write $lifecycle "{\"schema\":1,\"state\":\"running\"}"))
          ($env (preq:append $env-base
            (("CETTA_ROOT" $sdk) ("CETTA_CHANNEL_ROOT" $sdk)
             ("CETTA_BIN" (nt:join $sdk "cetta"))
             ("CETTA_VALUE_WORKER_BIN" (nt:join $sdk "cetta-value-worker"))
             ("METTACLAW_ACTIVE_ENGINE" "cetta") ("METTACLAW_ENGINE" "cetta")
             ("METTACLAW_ENGINE_STATE_PATH" $engine)
             ("METTACLAW_INPUT_LEDGER_SOCKET" $socket) ("METTACLAW_COGNITIVE_HEALTH_PATH" $health)
             ("METTACLAW_MODEL_STATE_PATH" $model-state) ("METTACLAW_LIFECYCLE_PATH" $lifecycle)
             ("METTACLAW_RECYCLE_REQUEST_PATH" $recycle) ("METTACLAW_ANTHROPIC_USAGE_PATH" $anthropic)
             ("METTACLAW_LLM_SOFT_SECONDS" ".1") ("METTACLAW_LLM_HARD_SECONDS" "10")
             ("SYNTHETIC_MODEL" $model) ("SYNTHETIC_EMPTY_BACKOFF" "0")
             ("CETTA_IO_AUTH_LLM_SYNTHETIC_URL_PREFIX" (str:concat $base "/"))
             ("CETTA_IO_AUTH_LLM_SYNTHETIC_ENV" "SYNTHETIC_API_KEY")
             ("CETTA_IO_AUTH_LLM_SYNTHETIC_HEADER" "Authorization") ("CETTA_IO_AUTH_LLM_SYNTHETIC_PREFIX" "Bearer ")
             ("CETTA_IO_AUTH_LLM_KIMI_URL_PREFIX" (str:concat $base "/"))
             ("CETTA_IO_AUTH_LLM_KIMI_ENV" "KIMI_API_KEY")
             ("CETTA_IO_AUTH_LLM_KIMI_HEADER" "Authorization") ("CETTA_IO_AUTH_LLM_KIMI_PREFIX" "Bearer ")
             ("CETTA_IO_AUTH_LLM_OPENAI_URL_PREFIX" (str:concat $base "/"))
             ("CETTA_IO_AUTH_LLM_OPENAI_ENV" "OPENAI_API_KEY")
             ("CETTA_IO_AUTH_LLM_OPENAI_HEADER" "Authorization") ("CETTA_IO_AUTH_LLM_OPENAI_PREFIX" "Bearer ")
             ("CETTA_IO_AUTH_LLM_ANTHROPIC_URL_PREFIX" (str:concat $base "/"))
             ("CETTA_IO_AUTH_LLM_ANTHROPIC_ENV" "ANTHROPIC_API_KEY")
             ("CETTA_IO_AUTH_LLM_ANTHROPIC_HEADER" "x-api-key") ("CETTA_IO_AUTH_LLM_ANTHROPIC_PREFIX" "")
             ("SYNTHETIC_API_KEY" "fixture-secret") ("SYNTHETIC_BASE_URL" $base)
             ("KIMI_API_KEY" "fixture-secret") ("KIMI_BASE_URL" $base)
             ("OPENAI_API_KEY" "fixture-secret") ("OPENAI_BASE_URL" $base)
             ("ANTHROPIC_API_KEY" "fixture-secret") ("ANTHROPIC_BASE_URL" $base)))))
     (nq:overlay-env
       (if (== $prefix JsonNull) $env
         (nq:overlay-env $env (("PYTHONHOME" $prefix) ("LD_LIBRARY_PATH" (nt:join $prefix "lib"))
           ("PYTHONPATH" (format-args "{}/src:{}/modes:{}/modes/iter:{}/channels" ($root $root $root $root))))))
       $extra)))
(: nq:guest (-> %Undefined% %Undefined% %Undefined% %Undefined% %Undefined% %Undefined%))
(= (nq:guest $world $model $language $forms $extra)
   (let (NativeProviderTestWorldV1 $root $sdk $core $directory $socket $base $peer $server $env-base $io_fixture) $world
     (nq:guest-at $world $model $language $forms $extra $root)))
(: nq:guest-at (-> %Undefined% %Undefined% %Undefined% %Undefined% %Undefined% %Undefined% %Undefined%))
(= (nq:guest-at $world $model $language $forms $extra $cwd)
   (nq:guest-run $world $model $language $forms $extra $cwd ()))
; A guest whose engine takes flags, as a coding session's engine does.
(: nq:guest-run (-> %Undefined% %Undefined% %Undefined% %Undefined% %Undefined% %Undefined% %Undefined% %Undefined%))
(= (nq:guest-run $world $model $language $forms $extra $cwd $flags)
   (let (NativeProviderTestWorldV1 $root $sdk $core $directory $socket $base $peer $server $env-base $io_fixture) $world
     (nq:guest-module $world (nt:join $root "src/native_llm.metta") $model $language $forms $extra $cwd $flags)))
; A guest on a given provider module in place of src/native_llm.metta.
(= (nq:guest-module $world $module $model $language $forms $extra $cwd $flags)
   (nq:guest-module-for $world $module $model $language $forms $extra $cwd $flags 30000))
; A PeTTa guest of the provider module that may run up to $timeout ms.
(= (nq:guest-long $world $model $forms $extra $timeout)
   (let (NativeProviderTestWorldV1 $root $sdk $core $directory $socket $base $peer $server $env-base $io_fixture) $world
     (nq:guest-module-for $world (nt:join $root "src/native_llm.metta") $model "petta" $forms $extra $root () $timeout)))
(= (nq:guest-module-for $world $module $model $language $forms $extra $cwd $flags $timeout)
   (let* (((NativeProviderTestWorldV1 $root $sdk $core $directory $socket $base $peer $server $env-base $io_fixture) $world)
          ($entry (nt:join $directory "guest.metta"))
          ($literal (preq:repr $module))
          ($support (preq:repr (nt:join (system:cwd) "tests/native_test_support.metta")))
          ($source (format-args "!(import! &self {})\n!(import! &self {})\n{}\n" ($literal $support $forms)))
          ($_ (fs:write $entry $source)) ($engine (nt:join $sdk "cetta"))
          ($env (nq:guest-env $world $model $extra))
          ($memory (nt:join $directory "peak-rss-kib"))
          ($measurement (nt:join $directory "guest-measurement.json"))
          ($start (system:monotonic-ns))
          ($command (preq:append ($io_fixture "--measure" $measurement "--" $engine)
                      (preq:append $flags ("--lang" $language "--profile" "extended" "--import-mode" "ancestor-walk" "--quiet" $entry))))
          ($result (proc:run $command $cwd $env $timeout 16777216))
          ($outer (- (system:monotonic-ns) $start))
          ($measured (preq:parse (fs:read-text $measurement)))
          ($elapsed (pcall:fact $measured "elapsed_ns")) ($rss (pcall:fact $measured "peak_rss_kib"))
          ($_ (fs:write $memory (preq:repr $rss)))
          ($_ (fs:write (nt:join $directory "outer-wrapper-ns") (preq:repr $outer)))
          ($_ (fs:write (nt:join $directory "guest-result.metta") (preq:repr $result))))
     (NativeTestGuestResultV1 $elapsed $result)))
(: nq:bundle (-> %Undefined% %Undefined% %Undefined%))
(= (nq:bundle $bundle $core)
   (let* (($manifest (preq:parse (fs:read-text (nt:join $bundle "build-manifest.json"))))
          ($_ (nt:require manifest-schema (nt:equal (preq:field $manifest "schema") (JsonNumber "1"))))
          ($_ (if $core
            (nt:require coordinator-python-disabled (nt:equal (preq:field $manifest "python_enabled") (JsonBool False))) True))
          ($_ (nq:bundle-files $bundle $manifest ("cetta" "cetta-value-worker" "cetta-space-service" "cetta-telegram-service")))) True))
(: nq:bundle-files (-> %Undefined% %Undefined% %Undefined% %Undefined%))
(= (nq:bundle-files $bundle $manifest $files)
   (if (nt:equal $files ()) True
     (let* (($name (preq:head $files)) ($path (nt:join $bundle $name))
            ((fs:hashed-v1 $digest $coordinates) (fs:sha256-file $path))
            ($expected (preq:field (preq:field $manifest "files") $name))
            ($_ (nt:require executable-digest (nt:equal (preq:string $digest) $expected))))
       (nq:bundle-files $bundle $manifest (preq:tail $files)))))
(: nq:path (-> %Undefined% %Undefined% %Undefined%))
(= (nq:path (NativeProviderTestWorldV1 $root $sdk $core $directory $socket $base $peer $server $env-base $io_fixture) $name)
   (nt:join $directory $name))
(: nq:output (-> %Undefined% %Undefined%))
(= (nq:output (NativeTestGuestResultV1 $elapsed $result)) (nt:exit-ok $result))
(: nq:posts (-> %Undefined% Number))
(= (nq:posts (NativeProviderTestWorldV1 $root $sdk $core $directory $socket $base $peer $server $env-base $io_fixture))
   (nq:read-number (nt:join $directory "count")))
(: nq:rows (-> %Undefined% %Undefined% %Undefined%))
(= (nq:rows (NativeProviderTestWorldV1 $root $sdk $core $directory $socket $base $peer $server $env-base $io_fixture) $kind)
   (ledger-client:call $socket "llm-records" ($kind)))
(: nq:close (-> %Undefined% %Undefined%))
(= (nq:close (NativeProviderTestWorldV1 $root $sdk $core $directory $socket $base $peer $server $env-base $io_fixture))
   (let* (($_ (proc:cancel $peer)) ($_ (proc:await $peer)) ($_ (proc:close $peer))
          ($_ (proc:cancel $server)) ($_ (proc:await $server)) ($_ (proc:close $server))) True))
(: nq:restart-ledger (-> %Undefined% %Undefined%))
(= (nq:restart-ledger (NativeProviderTestWorldV1 $root $sdk $core $directory $socket $base $peer $server $env $fixture))
   (let* (($cancelled (proc:cancel $server)) ($joined (proc:await $server)) ($closed (proc:close $server))
          ($removed (if (fs:exists $socket) (fs:remove $socket) ()))
          ($worker (nt:join $core "cetta-value-worker"))
          ($module (nt:join $root "src/input_ledger_server.metta"))
          ($environment (preq:append $env (("CETTA_DB_SOURCE" (nt:join $directory "store")) ("CETTA_DB_SOCKET" $socket))))
          ($reopened (proc:spawn ($worker "--value-bytes" "268435456" "--serve" "--lang" "petta" $module "db-server:configuration")
                       ((cwd $root) (env $environment) (max-bytes 65536) (lifetime owner))))
          ($ready (nq:wait-file $reopened $socket 500)))
     (NativeProviderTestWorldV1 $root $sdk $core $directory $socket $base $peer $reopened $env $fixture)))
(: nq:one (-> %Undefined% %Undefined% %Undefined% %Undefined% %Undefined% %Undefined%))
(= (nq:one $root $sdk $core $artifacts $fixture)
   (let* (($world (nq:world $root $sdk $core $artifacts $fixture "basic"))
          ($run (nq:guest $world "fixture-model" "petta"
            "!(nt:require actual-provider-answer (nt:equal (llm:command \"fixture-model\" 42 \"low\" \"S_cache_boundary_U\") \"(nop)\"))\n!(println! NATIVE_CHILD_ANSWER_OK)" ()))
          ($output (nq:output $run))
          ($_ (nt:require provider-answer (nt:contains $output "NATIVE_CHILD_ANSWER_OK")))
          ($_ (nt:require exactly-one-provider-request (nt:equal (nq:posts $world) 1)))
          ($_ (nt:require exactly-one-admission (nt:equal (preq:size (nq:rows $world "requests")) 1)))
          ($_ (nt:require exactly-one-completion (nt:equal (preq:size (nq:rows $world "results")) 1)))
          ($_ (nq:close $world))) (println! NATIVE_PROVIDER_INTEGRATION_PASSED)))

(: nq:request-body (-> %Undefined% %Undefined%))
(= (nq:request-body $world) (preq:parse (fs:read-text (nq:path $world "request-1.body"))))
(: nq:reply (-> %Undefined% %Undefined% %Undefined%))
(= (nq:reply $world $protocol)
   (if (nt:equal $protocol "anthropic")
     (fs:write (nq:path $world "response.body")
       "{\"id\":\"fixture\",\"type\":\"message\",\"role\":\"assistant\",\"model\":\"claude-fixture\",\"content\":[{\"type\":\"text\",\"text\":\"(nop)\"}],\"stop_reason\":\"end_turn\",\"usage\":{\"input_tokens\":10,\"output_tokens\":2}}")
     (if (nt:equal $protocol "responses")
       (fs:write (nq:path $world "response.body")
         "{\"id\":\"fixture\",\"status\":\"completed\",\"output\":[{\"type\":\"message\",\"role\":\"assistant\",\"status\":\"completed\",\"content\":[{\"type\":\"output_text\",\"text\":\"(nop)\"}]}],\"usage\":{\"input_tokens\":10,\"output_tokens\":2,\"total_tokens\":12}}") True)))
(: nq:provider-case (-> %Undefined% %Undefined% %Undefined% %Undefined% %Undefined% %Undefined% %Undefined% %Undefined% %Undefined% %Undefined%))
(= (nq:provider-case $root $sdk $core $artifacts $fixture $name $model $protocol $language)
   (let* (($world (nq:world $root $sdk $core $artifacts $fixture $name))
          ($_ (nq:reply $world $protocol))
          ($quoted-model (preq:repr $model))
          ($forms (format-args "!(nt:require actual-provider-answer (nt:equal (llm:command {} 42 \"low\" \"S_cache_boundary_U\") \"(nop)\"))\n!(println! NATIVE_CHILD_ANSWER_OK)" ($quoted-model)))
          ($output (nq:output (nq:guest $world $model $language $forms ())))
          ($_ (nt:require provider-contract-answer (nt:contains $output "NATIVE_CHILD_ANSWER_OK")))
          ($_ (nt:require provider-contract-single-post (nt:equal (nq:posts $world) 1)))
          ($_ (nt:require provider-contract-single-completion (nt:equal (preq:size (nq:rows $world "results")) 1)))
          ($wire-model (preq:field (nq:request-body $world) "model"))
          ($_ (nt:require provider-model-captured
               (nt:equal $wire-model (preq:string (if (nt:equal $model "kimi:k3.1-pro") "k3.1-pro"
                         (if (nt:equal $model "openai:fixture") "fixture" $model))))))
          ; The completion's effects are recorded natively: its observation and
          ; usage line, the captured model's calibration, an Anthropic tally.
          ($observed (fs:read-text (nq:path $world "llm-completion.json")))
          ($_ (nt:require completion-observed (nt:contains $observed "\"transport\": \"native\"")))
          ($_ (nt:require usage-line-observed (fs:exists (nq:path $world "llm-usage.jsonl"))))
          ($calibration (preq:parse (fs:read-text (nq:path $world "context-token-calibration.json"))))
          ($_ (nt:require calibration-of-the-captured-model (preq:has $calibration $model)))
          ($tallied (fs:exists (nq:path $world "anthropic-usage.json")))
          ($_ (nt:require tally-only-for-anthropic (nt:equal $tallied (nt:equal $protocol "anthropic"))))
          ($_ (nq:close $world))) 8))
(: nq:refusal (-> %Undefined% %Undefined% %Undefined% %Undefined% %Undefined% %Undefined% %Undefined% %Undefined%))
(= (nq:refusal $root $sdk $core $artifacts $fixture $name $forms)
   (let* (($world (nq:world $root $sdk $core $artifacts $fixture $name))
          ($output (nq:output (nq:guest $world "fixture-model" "petta" $forms ())))
          ($_ (nt:require refusal-child-finished (nt:contains $output "NATIVE_REFUSAL_OK")))
          ($_ (nt:require refused-before-provider (nt:equal (nq:posts $world) 0)))
          ($_ (nt:require refused-before-admission (nt:equal (nq:rows $world "requests") ())))
          ($_ (nq:close $world))) 3))
(: nq:ownership (-> %Undefined% %Undefined% %Undefined% %Undefined% %Undefined% %Undefined%))
(= (nq:ownership $root $sdk $core $artifacts $fixture)
   (let* (($world (nq:world $root $sdk $core $artifacts $fixture "owner-replay"))
          ($forms "!(let* (($a (pcall:command-plan \"fixture-model\" 42 \"low\" \"input\")) ($b (pcall:command-plan \"fixture-model\" 42 \"low\" \"other\")) ((PreparedProviderCallV1 $owner $transport) $a) ((PreparedProviderCallV1 $other $other-transport) $b) ($mixed (llm:begin (PreparedProviderCallV1 $owner $other-transport))) ($_ (nt:require mixed-description-refused (nt:equal $mixed (llm:v1:rejected prepared-configuration-mismatch)))) ($first (llm:begin $a)) ($second (llm:begin $a)) ($_ (nt:require duplicate-before-submission (nt:equal $second (llm:v1:failed duplicate duplicate duplicate-plan not-started)))) ($answer (llm:after-submit $a $first)) ($_ (nt:require retained-answer (nt:equal $answer \"(nop)\")))) (println! NATIVE_OWNERSHIP_OK))")
          ($output (nq:output (nq:guest $world "fixture-model" "petta" $forms ())))
          ($_ (nt:require ownership-child-finished (nt:contains $output "NATIVE_OWNERSHIP_OK")))
          ($_ (nt:require replay-did-not-submit (nt:equal (nq:posts $world) 1)))
          ($_ (nt:require replay-did-not-admit (nt:equal (preq:size (nq:rows $world "requests")) 1)))
          ($_ (nq:close $world))) 6))
(: nq:owner-contracts (-> %Undefined% %Undefined% %Undefined% %Undefined% %Undefined% %Undefined%))
(= (nq:owner-contracts $root $sdk $core $artifacts $fixture)
   (let* (($world (nq:world $root $sdk $core $artifacts $fixture "owner-binding"))
          ($module (preq:repr (nt:join $root "tests/fixtures/provider_owner_contracts.metta")))
          ($forms (format-args "!(import! &self {})\n!(owner-test:run)" ($module)))
          ($output (nq:output (nq:guest $world "fixture-model" "petta" $forms ())))
          ($_ (nt:require owner-contract-finished (nt:contains $output "NATIVE_OWNER_CONTRACTS_OK")))
          ($_ (nt:require binding-is-not-dispatch (nt:equal (nq:posts $world) 0)))
          ($_ (nq:close $world))) 13))
; The reply comes 2 s after the request, so the 150 ms soft wait must return
; the call still pending. A wait that wakes after the reply has arrived returns
; the reply, so the delay bounds how long a loaded host may stall the guest
; between its submission and its wait without failing the check.
(: nq:soft-wait (-> %Undefined% %Undefined% %Undefined% %Undefined% %Undefined% %Undefined%))
(= (nq:soft-wait $root $sdk $core $artifacts $fixture)
   (let* (($world (nq:world $root $sdk $core $artifacts $fixture "soft-wait"))
          ($_ (fs:write (nq:path $world "delay-ms") "2000"))
          ($forms "!(let* (($plan (pcall:command-plan \"fixture-model\" 42 \"low\" \"input\")) ($first (llm:begin $plan)) ($soft (llm:wait-once $plan $first 150)) ($_ (nt:require soft-wait-preserves-owned-call (nt:equal $first $soft))) ($answer (llm:after-submit $plan $soft)) ($_ (nt:require final-after-soft-wait (nt:equal $answer \"(nop)\")))) (println! NATIVE_SOFT_WAIT_OK))")
          ($output (nq:output (nq:guest $world "fixture-model" "petta" $forms ())))
          ($_ (nt:require soft-wait-finished (nt:contains $output "NATIVE_SOFT_WAIT_OK")))
          ($_ (nt:require soft-wait-did-not-resubmit (nt:equal (nq:posts $world) 1)))
          ($_ (nq:close $world))) 4))
(: nq:model-change (-> %Undefined% %Undefined% %Undefined% %Undefined% %Undefined% %Undefined%))
(= (nq:model-change $root $sdk $core $artifacts $fixture)
   (let* (($world (nq:world $root $sdk $core $artifacts $fixture "model-change"))
          ($forms "!(let* (($plan (pcall:command-plan \"fixture-model\" 42 \"low\" \"λ input\")) ($path (system:getenv-or-default \"METTACLAW_MODEL_STATE_PATH\" \"\")) ($_ (fs:write $path \"(active-model changed-after-preparation)\\n\")) ($answer (llm:run $plan)) ($_ (nt:require retained-selected-model-answer (nt:equal $answer \"(nop)\"))) ($selected (model:current \"\")) ($_ (nt:require later-model-change-observable (nt:equal $selected \"changed-after-preparation\")))) (println! NATIVE_MODEL_CAPTURE_OK))")
          ($output (nq:output (nq:guest $world "fixture-model" "petta" $forms ())))
          ($_ (nt:require model-change-finished (nt:contains $output "NATIVE_MODEL_CAPTURE_OK")))
          ($_ (nt:require model-change-one-request (nt:equal (nq:posts $world) 1)))
          ($_ (nt:require original-wire-model (nt:equal (preq:field (nq:request-body $world) "model") (JsonString "fixture-model"))))
          ($calibration (preq:parse (fs:read-text (nq:path $world "context-token-calibration.json"))))
          ($_ (nt:require calibration-old-model (preq:has $calibration "fixture-model")))
          ($_ (nt:require calibration-not-new-model (not (preq:has $calibration "changed-after-preparation"))))
          ($_ (nq:close $world))) 7))
(: nq:stream-case (-> %Undefined% %Undefined% %Undefined% %Undefined% %Undefined% %Undefined%))
(= (nq:stream-case $root $sdk $core $artifacts $fixture)
   (let* (($world (nq:world $root $sdk $core $artifacts $fixture "stream"))
          ($_ (fs:write (nq:path $world "response.body")
             "data: {\"id\":\"fixture\",\"choices\":[{\"index\":0,\"delta\":{\"content\":\"(nop)\"},\"finish_reason\":\"stop\"}],\"usage\":{\"prompt_tokens\":10,\"completion_tokens\":2}}\n\ndata: [DONE]\n\n"))
          ($forms "!(nt:require streamed-provider-answer (nt:equal (llm:command \"fixture-model\" 42 \"low\" \"input\") \"(nop)\"))\n!(println! NATIVE_STREAM_OK)")
          ($output (nq:output (nq:guest $world "fixture-model" "petta" $forms
                     (("METTACLAW_LLM_STREAM" "1") ("METTACLAW_STREAM_DIR" (nq:path $world "display"))))))
          ($_ (nt:require stream-finished (nt:contains $output "NATIVE_STREAM_OK")))
          ($_ (nt:require stream-one-request (nt:equal (nq:posts $world) 1)))
          ($_ (nt:require streaming-request-flag (nt:equal (preq:field (nq:request-body $world) "stream") (JsonBool True))))
          ; A streamed call on the wire shows its model; its end is completed.
          ($_ (nt:require stream-shows-its-model (nt:contains (nq:display $world) "\"model\":\"fixture-model\"")))
          ($_ (nt:require stream-shown-completed (nt:contains (nq:display $world) "\"status\":\"completed\"")))
          ($_ (nq:close $world))) 6))
; A command output the commentary contract rejects (here unfinished: cut at
; its length, without the tool call) ends its shown attempt as rejected.
(: nq:rejected-output (-> %Undefined% %Undefined% %Undefined% %Undefined% %Undefined% %Undefined%))
(= (nq:rejected-output $root $sdk $core $artifacts $fixture)
   (let* (($world (nq:world $root $sdk $core $artifacts $fixture "rejected-output"))
          ($_ (fs:write (nq:path $world "response.body")
             "{\"id\":\"fixture\",\"choices\":[{\"message\":{\"role\":\"assistant\",\"content\":\"(nop)\"},\"finish_reason\":\"length\"}],\"usage\":{\"prompt_tokens\":10,\"completion_tokens\":2}}"))
          ($forms "!(let $answer (llm:command \"fixture-model\" 42 \"low\" \"input\") (println! NATIVE_REJECTED_OUTPUT_OK))")
          ($output (nq:output (nq:guest $world "fixture-model" "petta" $forms
                     (("METTACLAW_MODEL_COMMENTARY" "1") ("METTACLAW_STREAM_DIR" (nq:path $world "display"))))))
          ($_ (nt:require rejected-output-finished (nt:contains $output "NATIVE_REJECTED_OUTPUT_OK")))
          ($_ (nt:require rejected-output-one-request (nt:equal (nq:posts $world) 1)))
          ($_ (nt:require rejected-output-shown-rejected (nt:contains (nq:display $world) "\"reason\":\"rejected\"")))
          ($_ (nq:close $world))) 3))
(: nq:failed-response (-> %Undefined% %Undefined% %Undefined% %Undefined% %Undefined% %Undefined% %Undefined% %Undefined%))
(= (nq:failed-response $root $sdk $core $artifacts $fixture $name $disconnect)
   (let* (($world (nq:world $root $sdk $core $artifacts $fixture $name))
          ($_ (if $disconnect (fs:write (nq:path $world "status") "0")
            (fs:write (nq:path $world "response.body")
              "{\"id\":\"unfinished\",\"choices\":[{\"message\":{\"role\":\"assistant\",\"content\":\"(nop)\"},\"finish_reason\":\"unknown\"}],\"usage\":{\"prompt_tokens\":10,\"completion_tokens\":2}}")))
          ($forms "!(nt:require failure-is-not-an-answer (nt:equal (llm:command \"fixture-model\" 42 \"low\" \"input\") \"()\"))\n!(println! NATIVE_REMOTE_FAILURE_OK)")
          ($output (nq:output (nq:guest $world "fixture-model" "petta" $forms ())))
          ($_ (nt:require remote-failure-returned (nt:contains $output "NATIVE_REMOTE_FAILURE_OK")))
          ($_ (nt:require remote-failure-not-resubmitted (nt:equal (nq:posts $world) 1)))
          ($_ (nt:require no-completed-result-on-remote-failure (nt:equal (nq:rows $world "results") ())))
          ($_ (nq:close $world))) 4))
; A reply cut at the output limit before anything usable (at high effort the
; thinking can take the whole limit) fails as output-limit, not as an empty
; reply, and is no answer.
(: nq:output-limit (-> %Undefined% %Undefined% %Undefined% %Undefined% %Undefined% %Undefined%))
(= (nq:output-limit $root $sdk $core $artifacts $fixture)
   (let* (($world (nq:world $root $sdk $core $artifacts $fixture "output-limit"))
          ($_ (fs:write (nq:path $world "response.body")
                "{\"id\":\"fixture\",\"type\":\"message\",\"role\":\"assistant\",\"model\":\"claude-fixture\",\"content\":[{\"type\":\"thinking\",\"thinking\":\"\",\"signature\":\"sig\"}],\"stop_reason\":\"max_tokens\",\"usage\":{\"input_tokens\":10,\"output_tokens\":42,\"output_tokens_details\":{\"thinking_tokens\":42}}}"))
          ($forms "!(nt:require cut-reply-is-not-an-answer (nt:equal (llm:command \"claude-fixture\" 42 \"max\" \"input\") \"()\"))\n!(println! NATIVE_OUTPUT_LIMIT_OK)")
          ($result (nq:guest $world "claude-fixture" "petta" $forms ()))
          ($_ (nt:require output-limit-returned (nt:contains (nq:output $result) "NATIVE_OUTPUT_LIMIT_OK")))
          ($_ (nt:require output-limit-named (nt:contains (nq:stderr $result) "output-limit")))
          ($_ (nq:close $world))) 2))
; The loop's policy names a reasoning effort as a symbol. The request carries
; it as text and is answered; an effort no protocol knows is refused before
; any request, and the failure line names the refusal.
(: nq:reasoning-effort (-> %Undefined% %Undefined% %Undefined% %Undefined% %Undefined% %Undefined%))
(= (nq:reasoning-effort $root $sdk $core $artifacts $fixture)
   (let* (($world (nq:world $root $sdk $core $artifacts $fixture "effort"))
          ($_ (nq:reply $world "anthropic"))
          ($forms "!(nt:require symbol-effort-answered (nt:equal (llm:command \"claude-fixture\" 42 high \"S_cache_boundary_U\") \"(nop)\"))\n!(nt:require unknown-effort-is-not-an-answer (nt:equal (llm:command \"claude-fixture\" 42 \"extreme\" \"S_cache_boundary_U\") \"()\"))\n!(println! NATIVE_EFFORT_OK)")
          ($result (nq:guest $world "claude-fixture" "petta" $forms ()))
          ($_ (nt:require effort-finished (nt:contains (nq:output $result) "NATIVE_EFFORT_OK")))
          ($_ (nt:require refused-effort-sent-nothing (nt:equal (nq:posts $world) 1)))
          ($_ (nt:require symbol-effort-on-the-wire
                (nt:equal (preq:field (preq:field (nq:request-body $world) "output_config") "effort") (JsonString "high"))))
          ($_ (nt:require refusal-named
                (nt:contains (nq:stderr $result) "; preparation=unsupported-reasoning-effort")))
          ($_ (nq:close $world))) 5))
;  The configured effort is a ceiling: through the whole call path, each model
; is sent the strongest level it accepts up to it, and the call's usage line
; names the level sent ("default" when the model takes none).
(= (nq:wire-effort $body $protocol)
   (let* (($holder (if (nt:equal $protocol "anthropic") (preq:get $body "output_config" JsonNull)
                     (if (nt:equal $protocol "responses") (preq:get $body "reasoning" JsonNull) $body)))
          ($key (if (nt:equal $protocol "chat-completions") "reasoning_effort" "effort")))
     (case (preq:get $holder $key JsonNull) (((JsonString $level) $level) ($other "default")))))
(: nq:effort-ceiling (-> %Undefined% %Undefined% %Undefined% %Undefined% %Undefined% %Undefined% %Undefined% %Undefined% %Undefined% %Undefined% %Undefined%))
(= (nq:effort-ceiling $root $sdk $core $artifacts $fixture $name $model $protocol $requested $expected)
   (let* (($world (nq:world $root $sdk $core $artifacts $fixture $name))
          ($_ (nq:reply $world $protocol))
          ($forms (format-args "!(nt:require ceiling-answered (nt:equal (llm:command {} 42 {} \"S_cache_boundary_U\") \"(nop)\"))\n!(println! NATIVE_CEILING_OK)"
                               ((preq:repr $model) (preq:repr $requested))))
          ($_ (nt:require ceiling-finished (nt:contains (nq:output (nq:guest $world $model "petta" $forms ())) "NATIVE_CEILING_OK")))
          ($_ (nt:require effort-held-to-the-model (nt:equal (nq:wire-effort (nq:request-body $world) $protocol) $expected)))
          ($_ (nt:require usage-line-names-the-effort-sent
                (nt:contains (fs:read-text (nq:path $world "llm-usage.jsonl")) (str:join "" ("\"effort\": \"" $expected "\"")))))
          ($_ (nq:close $world))) 3))
; An answer past the call's response bound is refused by the engine and named
; as such, with the bound; it was once reported as a transport error with no
; status. The turn fails and is not resubmitted.
(= (nq:stderr (NativeTestGuestResultV1 $elapsed (proc:exited $code $out $err))) $err)
(: nq:oversized-response (-> %Undefined% %Undefined% %Undefined% %Undefined% %Undefined% %Undefined%))
(= (nq:oversized-response $root $sdk $core $artifacts $fixture)
   (let* (($world (nq:world $root $sdk $core $artifacts $fixture "oversized"))
          ($content (str:join "" (nq:copies "an answer far longer than any bound allows. " 25000 ())))
          ($_ (fs:write (nq:path $world "response.body")
                (str:join "" ("{\"id\":\"big\",\"choices\":[{\"message\":{\"role\":\"assistant\",\"content\":\""
                              $content "\"},\"finish_reason\":\"stop\"}],\"usage\":{\"prompt_tokens\":10,\"completion_tokens\":2}}"))))
          ($_ (nt:require oversized-past-the-bound (> (str:byte-length $content) 1048576)))
          ($forms "!(nt:require oversized-is-not-an-answer (nt:equal (llm:command \"fixture-model\" 42 \"low\" \"input\") \"()\"))\n!(nt:require oversized-turn-failed (nt:equal (health:turn-succeeded) 0))\n!(println! NATIVE_OVERSIZED_OK)")
          ($result (nq:guest $world "fixture-model" "petta" $forms (("METTACLAW_LLM_RESPONSE_BYTES" "1048576"))))
          ($_ (nt:require oversized-returned (nt:contains (nq:output $result) "NATIVE_OVERSIZED_OK")))
          ($err (nq:stderr $result))
          ($_ (nt:require oversized-named (nt:contains $err "failed request: response-too-large; provider=synthetic; status=0; sent=true")))
          ($_ (nt:require oversized-bound-reported (nt:contains $err "; response_bound=1048576")))
          ($_ (nt:require oversized-not-transport-error (not (nt:contains $err "transport-error"))))
          ($_ (nt:require oversized-paced (nt:contains $err "failed provider turn: response-too-large; retry in")))
          ($_ (nt:require oversized-not-resubmitted (nt:equal (nq:posts $world) 1)))
          ($_ (nq:close $world))) 6))
; Every display record the world's calls wrote, as one text; none without a display.
(= (nq:display $world)
   (let $directory (nq:path $world "display")
     (if (fs:exists $directory) (nq:display-of $directory (fs:entries $directory) "") "")))
(= (nq:display-of $directory $names $text)
   (if (nt:equal $names ()) $text
     (nq:display-of $directory (preq:tail $names)
       (str:concat $text (fs:read-text (nt:join $directory (preq:head $names)))))))
(: nq:commentary (-> %Undefined% %Undefined% %Undefined% %Undefined% %Undefined% %Undefined% %Undefined% %Undefined%))
(= (nq:commentary $root $sdk $core $artifacts $fixture $model $protocol)
   (let* (($name (str:concat "tool-" $protocol))
          ($world (nq:world $root $sdk $core $artifacts $fixture $name))
          ($body (if (nt:equal $protocol "anthropic")
            "{\"id\":\"fixture\",\"type\":\"message\",\"role\":\"assistant\",\"content\":[{\"type\":\"tool_use\",\"id\":\"t1\",\"name\":\"metta\",\"input\":{\"program\":\"((nop))\"}}],\"stop_reason\":\"tool_use\",\"usage\":{\"input_tokens\":10,\"output_tokens\":2}}"
            (if (nt:equal $protocol "responses")
              "{\"id\":\"fixture\",\"status\":\"completed\",\"output\":[{\"type\":\"function_call\",\"id\":\"f1\",\"call_id\":\"t1\",\"name\":\"metta\",\"arguments\":\"{\\\"program\\\":\\\"((nop))\\\"}\",\"status\":\"completed\"}],\"usage\":{\"input_tokens\":10,\"output_tokens\":2}}"
              "{\"id\":\"fixture\",\"choices\":[{\"message\":{\"role\":\"assistant\",\"content\":null,\"tool_calls\":[{\"id\":\"t1\",\"type\":\"function\",\"function\":{\"name\":\"metta\",\"arguments\":\"{\\\"program\\\":\\\"((nop))\\\"}\"}}]},\"finish_reason\":\"tool_calls\"}],\"usage\":{\"prompt_tokens\":10,\"completion_tokens\":2}}")))
          ($_ (fs:write (nq:path $world "response.body") $body))
          ($quoted-model (preq:repr $model))
          ($forms (format-args "!(let $answer (llm:command {} 42 \"low\" \"S_cache_boundary_U\") (let $_ (nt:require native-tool-program (nt:equal $answer \"((nop))\")) (println! NATIVE_TOOL_OK)))" ($quoted-model)))
          ($output (nq:output (nq:guest $world $model "petta" $forms (("METTACLAW_MODEL_COMMENTARY" "1")))))
          ($_ (nt:require tool-contract-finished (nt:contains $output "NATIVE_TOOL_OK")))
          ($_ (nt:require tool-one-request (nt:equal (nq:posts $world) 1)))
          ($_ (nt:require advertised-one-tool (nt:equal (preq:size (preq:items (nq:request-body $world) "tools")) 1)))
          ($_ (nq:close $world))) 4))
; Compaction uses the same native preparation as a command turn, without the
; command tool or a visible attempt; the ledger records its own purpose.
(: nq:compaction (-> %Undefined% %Undefined% %Undefined% %Undefined% %Undefined% %Undefined%))
(= (nq:compaction $root $sdk $core $artifacts $fixture)
   (let* (($world (nq:world $root $sdk $core $artifacts $fixture "compaction"))
          ($reply (nq:path $world "compaction-reply.json"))
          ($forms (format-args "!(let* (($prepared (pcall:command-plan-purpose \"fixture-model\" 42 \"low\" \"S_cache_boundary_U\" \"compaction\")) ($native (case $prepared (((PreparedProviderCallV1 $owner $transport) True) ($other False)))) ($_ (nt:require compaction-prepared-natively $native)) ($answer (llm:run $prepared)) ($_ (nt:require compaction-native-reply (case $answer (((ProviderReplyV1 $value) True) ($other False))))) ($_ (llm:reply-file $answer {}))) (println! NATIVE_COMPACTION_OK))" ((repr $reply))))
          ($output (nq:output (nq:guest $world "fixture-model" "petta" $forms
                     (("METTACLAW_MODEL_COMMENTARY" "1") ("METTACLAW_STREAM_DIR" (nq:path $world "display"))))))
          ($_ (nt:require compaction-finished (nt:contains $output "NATIVE_COMPACTION_OK")))
          ($_ (nt:require compaction-one-request (nt:equal (nq:posts $world) 1)))
          ($_ (nt:require compaction-advertises-no-tool (not (preq:has (nq:request-body $world) "tools"))))
          ($_ (nt:require compaction-reply-delivered (nt:contains (fs:read-text $reply) "(nop)")))
          ($_ (nt:require compaction-ledger-purpose (nt:contains (repr (nq:rows $world "calls")) "compaction")))
          ; The claim opens the display's maintenance line: its only host effect.
          ($_ (nt:require compaction-shown-as-maintenance
                (nt:contains (nq:display $world) "Compacting task history")))
          ($_ (nq:close $world))) 6))

; Structured (coding and iter) calls take the native owner: one request, the
; ledger's purpose, and the reply as a native value its caller writes.
(= (nq:structured-request)
   "{\"model\":\"session\",\"max_tokens\":64,\"messages\":[{\"role\":\"system\",\"content\":\"S\"},{\"role\":\"user\",\"content\":\"U\"}],\"cache_messages\":true,\"tools\":[{\"type\":\"function\",\"function\":{\"name\":\"nop\",\"description\":\"Nothing.\",\"parameters\":{\"type\":\"object\",\"properties\":{}}}}],\"extra_body\":{\"enable_thinking\":true}}")
(: nq:structured (-> %Undefined% %Undefined% %Undefined% %Undefined% %Undefined% %Undefined% %Undefined% %Undefined% %Undefined%))
(= (nq:structured $root $sdk $core $artifacts $fixture $model $protocol $purpose)
   (let* (($world (nq:world $root $sdk $core $artifacts $fixture (str:concat "structured-" $protocol)))
          ($_ (nq:reply $world $protocol))
          ($reply (nq:path $world "structured-reply.json"))
          ($forms (format-args "!(let* (($plan (llm:structured-plan (json-parse {}) {})) ($_ (nt:require structured-prepared-natively (case $plan (((PreparedProviderCallV1 $owner $transport) True) ($other False))))) ($answer (llm:run $plan)) ($_ (nt:require structured-native-reply (case $answer (((ProviderReplyV1 $value) True) ($other False))))) ($_ (llm:reply-file $answer {}))) (println! NATIVE_STRUCTURED_OK))"
                     ((repr (nq:structured-request)) (repr $purpose) (repr $reply))))
          ($output (nq:output (nq:guest $world $model "petta" $forms ())))
          ($_ (nt:require structured-finished (nt:contains $output "NATIVE_STRUCTURED_OK")))
          ($_ (nt:require structured-one-request (nt:equal (nq:posts $world) 1)))
          ($_ (nt:require structured-one-completion (nt:equal (preq:size (nq:rows $world "results")) 1)))
          ($written (preq:parse (fs:read-text $reply)))
          ($_ (nt:require structured-reply-message (nt:contains (preq:render (preq:field $written "message")) "(nop)")))
          ($_ (nt:require structured-reply-finish (nt:equal (preq:field $written "finish") (JsonString "stop"))))
          ($body (nq:request-body $world))
          ($_ (nt:require structured-extra-body-consumed (not (preq:has $body "extra_body"))))
          ($_ (nt:require structured-advertises-tool (nt:equal (preq:size (preq:items $body "tools")) 1)))
          ($_ (nt:require structured-ledger-purpose (nt:contains (repr (nq:rows $world "calls")) $purpose)))
          ($_ (nq:close $world))) 9))
; A structured (coding) request's effort is held the same way, before its
; preparation: xhigh on the Synthetic route is sent as high.
(= (nq:structured-effort-request)
   "{\"model\":\"session\",\"max_tokens\":64,\"messages\":[{\"role\":\"user\",\"content\":\"U\"}],\"reasoning\":{\"effort\":\"xhigh\"}}")
(: nq:structured-effort (-> %Undefined% %Undefined% %Undefined% %Undefined% %Undefined% %Undefined%))
(= (nq:structured-effort $root $sdk $core $artifacts $fixture)
   (let* (($world (nq:world $root $sdk $core $artifacts $fixture "structured-ceiling"))
          ($_ (nq:reply $world "chat-completions"))
          ($reply (nq:path $world "structured-reply.json"))
          ($forms (format-args "!(let* (($plan (llm:structured-plan (json-parse {}) {})) ($answer (llm:run $plan)) ($_ (nt:require structured-effort-reply (case $answer (((ProviderReplyV1 $value) True) ($other False))))) ($_ (llm:reply-file $answer {}))) (println! NATIVE_STRUCTURED_EFFORT_OK))"
                     ((repr (nq:structured-effort-request)) (repr "coding") (repr $reply))))
          ($_ (nt:require structured-effort-finished
                (nt:contains (nq:output (nq:guest $world "fixture-model" "petta" $forms ())) "NATIVE_STRUCTURED_EFFORT_OK")))
          ($_ (nt:require structured-effort-held
                (nt:equal (nq:wire-effort (nq:request-body $world) "chat-completions") "high")))
          ($_ (nt:require structured-usage-names-the-effort-sent
                (nt:contains (fs:read-text (nq:path $world "llm-usage.jsonl")) "\"effort\": \"high\"")))
          ($_ (nq:close $world))) 3))
; A replayed assistant message keeps its phase. A Responses model marks an
; update written while working as commentary; the structured call's reply keeps
; it, and a follow-up that replays the message sends it back, so the model can
; tell the update from the end of its turn.
(= (nq:phase-reply)
   "{\"id\":\"r1\",\"status\":\"completed\",\"output\":[{\"type\":\"message\",\"id\":\"m1\",\"role\":\"assistant\",\"status\":\"completed\",\"phase\":\"commentary\",\"content\":[{\"type\":\"output_text\",\"text\":\"Checking.\"}]},{\"type\":\"function_call\",\"id\":\"f1\",\"call_id\":\"c1\",\"name\":\"nop\",\"arguments\":\"{}\",\"status\":\"completed\"}],\"usage\":{\"input_tokens\":10,\"output_tokens\":5}}")
(= (nq:structured-forms $request $reply $marker)
   (format-args "!(let* (($plan (llm:structured-plan (json-parse {}) {})) ($answer (llm:run $plan)) ($_ (llm:reply-file $answer {}))) (println! {}))"
     ((repr $request) (repr "coding") (repr $reply) $marker)))
(= (nq:assistant-phases $body)
   (map-atom (filter-atom (preq:items $body "input") $item (nt:equal (preq:field $item "role") (JsonString "assistant")))
     $item (preq:field $item "phase")))
(: nq:structured-phase (-> %Undefined% %Undefined% %Undefined% %Undefined% %Undefined% %Undefined%))
(= (nq:structured-phase $root $sdk $core $artifacts $fixture)
   (let* (($world (nq:world $root $sdk $core $artifacts $fixture "structured-phase"))
          ($_ (fs:write (nq:path $world "response-1.body") (nq:phase-reply)))
          ($_ (nq:reply $world "responses"))
          ($first (nq:path $world "phase-reply-1.json"))
          ($second (nq:path $world "phase-reply-2.json"))
          ($_ (nt:require phase-first-call
                (nt:contains (nq:output (nq:guest $world "openai:fixture" "petta"
                  (nq:structured-forms (nq:structured-request) $first "NATIVE_PHASE_FIRST_OK") ())) "NATIVE_PHASE_FIRST_OK")))
          ($message (preq:field (preq:parse (fs:read-text $first)) "message"))
          ($_ (nt:require reply-keeps-the-phase (nt:equal (preq:field $message "phase") (JsonString "commentary"))))
          ($base (preq:parse (nq:structured-request)))
          ($user (preq:parse "{\"role\":\"user\",\"content\":\"U\"}"))
          ($tool (preq:parse "{\"role\":\"tool\",\"tool_call_id\":\"c1\",\"content\":\"done\"}"))
          ($follow (preq:render (preq:put $base "messages" (preq:array ($user $message $tool)))))
          ($_ (nt:require phase-second-call
                (nt:contains (nq:output (nq:guest $world "openai:fixture" "petta"
                  (nq:structured-forms $follow $second "NATIVE_PHASE_SECOND_OK") ())) "NATIVE_PHASE_SECOND_OK")))
          ($sent (preq:parse (fs:read-text (nq:path $world "request-2.body"))))
          ($_ (nt:require replay-sends-the-phase-back (== (nq:assistant-phases $sent) ((JsonString "commentary")))))
          ($_ (nq:close $world))) 4))
; A call the display shows streams for every protocol, and a stream carries
; each delta's event framing: a long reasoning summary is thousands of events,
; past a megabyte, though its answer is small. A coding session's call on
; Kimi (Responses) or Anthropic streams more than 1 MiB here and must end in
; its answer, not in a transport error at the response bound.
(= (nq:sse-event $kind $data)
   (str:concat "event: " (str:concat $kind (str:concat "\ndata: " (str:concat $data "\n\n")))))
(= (nq:copies $text $n $out) (if (== $n 0) $out (nq:copies $text (- $n 1) (cons-atom $text $out))))
(= (nq:long-thought) "weighing the fixture's long thought, one careful step after another ")
(= (nq:long-sse "responses")
   (let* (($delta (nq:sse-event "response.reasoning_summary_text.delta"
             (format-args "{\"type\":\"response.reasoning_summary_text.delta\",\"item_id\":\"rs_fixture\",\"output_index\":0,\"summary_index\":0,\"delta\":\"{}\"}" ((nq:long-thought)))))
          ($deltas (str:join "" (nq:copies $delta 6000 ())))
          ($done (nq:sse-event "response.completed"
             "{\"type\":\"response.completed\",\"response\":{\"id\":\"fixture\",\"status\":\"completed\",\"output\":[{\"type\":\"message\",\"role\":\"assistant\",\"status\":\"completed\",\"content\":[{\"type\":\"output_text\",\"text\":\"(nop)\"}]}],\"usage\":{\"input_tokens\":10,\"output_tokens\":2}}}")))
     (str:concat $deltas $done)))
(= (nq:long-sse "anthropic")
   (let* (($start (str:concat
             (nq:sse-event "message_start" "{\"type\":\"message_start\",\"message\":{\"id\":\"fixture\",\"type\":\"message\",\"role\":\"assistant\",\"model\":\"claude-fixture\",\"content\":[],\"stop_reason\":null,\"usage\":{\"input_tokens\":10,\"output_tokens\":0}}}")
             (nq:sse-event "content_block_start" "{\"type\":\"content_block_start\",\"index\":0,\"content_block\":{\"type\":\"thinking\",\"thinking\":\"\",\"signature\":\"\"}}")))
          ($delta (nq:sse-event "content_block_delta"
             (format-args "{\"type\":\"content_block_delta\",\"index\":0,\"delta\":{\"type\":\"thinking_delta\",\"thinking\":\"{}\"}}" ((nq:long-thought)))))
          ; Pings keep a long thought's connection busy; they carry no content,
          ; so the stream passes 1 MiB while the stored answer stays small.
          ($pings (str:join "" (nq:copies (nq:sse-event "ping" "{\"type\": \"ping\"}") 20000 ())))
          ($deltas (str:concat $pings (str:join "" (nq:copies $delta 2000 ()))))
          ($end (str:join "" (
             (nq:sse-event "content_block_delta" "{\"type\":\"content_block_delta\",\"index\":0,\"delta\":{\"type\":\"signature_delta\",\"signature\":\"fixture-signature\"}}")
             (nq:sse-event "content_block_stop" "{\"type\":\"content_block_stop\",\"index\":0}")
             (nq:sse-event "content_block_start" "{\"type\":\"content_block_start\",\"index\":1,\"content_block\":{\"type\":\"text\",\"text\":\"\"}}")
             (nq:sse-event "content_block_delta" "{\"type\":\"content_block_delta\",\"index\":1,\"delta\":{\"type\":\"text_delta\",\"text\":\"(nop)\"}}")
             (nq:sse-event "content_block_stop" "{\"type\":\"content_block_stop\",\"index\":1}")
             (nq:sse-event "message_delta" "{\"type\":\"message_delta\",\"delta\":{\"stop_reason\":\"end_turn\",\"stop_sequence\":null},\"usage\":{\"output_tokens\":2}}")
             (nq:sse-event "message_stop" "{\"type\":\"message_stop\"}")))))
     (str:concat $start (str:concat $deltas $end))))
(: nq:long-stream (-> %Undefined% %Undefined% %Undefined% %Undefined% %Undefined% %Undefined% %Undefined% %Undefined%))
(= (nq:long-stream $root $sdk $core $artifacts $fixture $model $protocol)
   (let* (($world (nq:world $root $sdk $core $artifacts $fixture (str:concat "long-stream-" $protocol)))
          ($sse (nq:long-sse $protocol))
          ($_ (nt:require long-stream-exceeds-a-mebibyte (> (str:byte-length $sse) 1048576)))
          ($_ (fs:write (nq:path $world "response.body") $sse))
          ($reply (nq:path $world "structured-reply.json"))
          ($forms (format-args "!(let* (($plan (llm:structured-plan (json-parse {}) {})) ($_ (nt:require structured-prepared-natively (case $plan (((PreparedProviderCallV1 $owner $transport) True) ($other False))))) ($answer (llm:run $plan)) ($_ (nt:require structured-native-reply (case $answer (((ProviderReplyV1 $value) True) ($other False))))) ($_ (llm:reply-file $answer {}))) (println! NATIVE_STRUCTURED_OK))"
                     ((repr (nq:structured-request)) (repr "coding") (repr $reply))))
          ($output (nq:output (nq:guest $world $model "petta" $forms
                     (("METTACLAW_STREAM_DIR" (nq:path $world "display"))))))
          ($_ (nt:require long-stream-answered (nt:contains $output "NATIVE_STRUCTURED_OK")))
          ($_ (nt:require long-stream-one-request (nt:equal (nq:posts $world) 1)))
          ; The claim opens the attempt once with both purpose and wire model.
          ($shown (nq:display $world))
          ($_ (nt:require long-stream-attempt-shown (nt:contains $shown "\"purpose\":\"coding\"")))
          ($_ (nt:require long-stream-attempt-opened-once
                (nt:equal (preq:size (str:split "\"kind\":\"attempt.open\"" $shown)) 2)))
          ($_ (nt:require long-stream-attempt-has-model (nt:contains $shown "\"model\":\"")))
          ($_ (nt:require long-stream-reply (nt:contains (preq:render (preq:field (preq:parse (fs:read-text $reply)) "message")) "(nop)")))
          ($body (nq:request-body $world))
          ($_ (nt:require long-stream-requested (nt:equal (preq:field $body "stream") (JsonBool True))))
          ($_ (nt:require long-stream-display-settings
                (if (nt:equal $protocol "responses")
                  (nt:equal (preq:field (preq:field $body "reasoning") "summary") (JsonString "auto"))
                  (nt:equal (preq:field (preq:field $body "thinking") "display") (JsonString "summarized")))))
          ($_ (nq:close $world))) 7))
; A coding session's engine runs with the session engine flags, the value
; allowance the agent and its ledger have. A long thought is a large answer:
; 6,000 thinking deltas, about 420 KB of thinking, one stored value well
; past the engine's 1 MiB default once rendered. With the session's flags
; the coding call is answered and its completion stored; without them its
; answer would wait in local storage for good.
(= (nq:thinking-sse)
   (let* (($start (str:concat
             (nq:sse-event "message_start" "{\"type\":\"message_start\",\"message\":{\"id\":\"fixture\",\"type\":\"message\",\"role\":\"assistant\",\"model\":\"claude-fixture\",\"content\":[],\"stop_reason\":null,\"usage\":{\"input_tokens\":10,\"output_tokens\":0}}}")
             (nq:sse-event "content_block_start" "{\"type\":\"content_block_start\",\"index\":0,\"content_block\":{\"type\":\"thinking\",\"thinking\":\"\",\"signature\":\"\"}}")))
          ($delta (nq:sse-event "content_block_delta"
             (format-args "{\"type\":\"content_block_delta\",\"index\":0,\"delta\":{\"type\":\"thinking_delta\",\"thinking\":\"{}\"}}" ((nq:long-thought)))))
          ($deltas (str:join "" (nq:copies $delta 6000 ())))
          ($end (str:join "" (
             (nq:sse-event "content_block_delta" "{\"type\":\"content_block_delta\",\"index\":0,\"delta\":{\"type\":\"signature_delta\",\"signature\":\"fixture-signature\"}}")
             (nq:sse-event "content_block_stop" "{\"type\":\"content_block_stop\",\"index\":0}")
             (nq:sse-event "content_block_start" "{\"type\":\"content_block_start\",\"index\":1,\"content_block\":{\"type\":\"text\",\"text\":\"\"}}")
             (nq:sse-event "content_block_delta" "{\"type\":\"content_block_delta\",\"index\":1,\"delta\":{\"type\":\"text_delta\",\"text\":\"(nop)\"}}")
             (nq:sse-event "content_block_stop" "{\"type\":\"content_block_stop\",\"index\":1}")
             (nq:sse-event "message_delta" "{\"type\":\"message_delta\",\"delta\":{\"stop_reason\":\"end_turn\",\"stop_sequence\":null},\"usage\":{\"output_tokens\":2}}")
             (nq:sse-event "message_stop" "{\"type\":\"message_stop\"}")))))
     (str:concat $start (str:concat $deltas $end))))
(: nq:large-thinking (-> %Undefined% %Undefined% %Undefined% %Undefined% %Undefined% %Undefined%))
(= (nq:large-thinking $root $sdk $core $artifacts $fixture)
   (let* (($world (nq:world $root $sdk $core $artifacts $fixture "large-thinking"))
          ($_ (fs:write (nq:path $world "response.body") (nq:thinking-sse)))
          ($reply (nq:path $world "structured-reply.json"))
          ($forms (format-args "!(let* (($plan (llm:structured-plan (json-parse {}) {})) ($_ (nt:require structured-prepared-natively (case $plan (((PreparedProviderCallV1 $owner $transport) True) ($other False))))) ($answer (llm:run $plan)) ($_ (nt:require structured-native-reply (case $answer (((ProviderReplyV1 $value) True) ($other False))))) ($_ (llm:reply-file $answer {}))) (println! NATIVE_STRUCTURED_OK))"
                     ((repr (nq:structured-request)) (repr "coding") (repr $reply))))
          ($output (nq:output (nq:guest-run $world "claude-fixture" "petta" $forms
                     (("METTACLAW_STREAM_DIR" (nq:path $world "display"))) $root (session:engine-flags))))
          ($_ (nt:require large-thinking-answered (nt:contains $output "NATIVE_STRUCTURED_OK")))
          ($_ (nt:require large-thinking-one-request (nt:equal (nq:posts $world) 1)))
          ; The answer is published only once its completion is stored; the
          ; driver's own allowance cannot read the stored row back.
          ($health (preq:parse (fs:read-text (nq:path $world "health.json"))))
          ($_ (nt:require large-thinking-stored
                (and (nt:equal (preq:field $health "local_commit_pending") (JsonBool False))
                     (nt:equal (preq:field $health "last_outcome") (JsonString "completed")))))
          ($_ (nq:close $world))) 3))
; A checkpoint check (METTACLAW_CODING_CHECK=1) never calls a provider for a
; coding session or a compaction: native_call_seed refuses before any plan,
; claim or request exists. A turn's call is still prepared.
(: nq:coding-check (-> %Undefined% %Undefined% %Undefined% %Undefined% %Undefined% %Undefined%))
(= (nq:coding-check $root $sdk $core $artifacts $fixture)
   (let* (($world (nq:world $root $sdk $core $artifacts $fixture "coding-check"))
          ($_ (nq:reply $world "chat-completions"))
          ($request (repr (nq:structured-request)))
          ($forms (format-args "(= (cc:prepared $plans) (if (== $plans ()) False (case (car-atom $plans) (((PreparedProviderCallV1 $owner $transport) True) ($other (cc:prepared (cdr-atom $plans)))))))\n!(let* (($coding (collapse (catch (llm:structured-plan (json-parse {}) \"coding\")))) ($_ (nt:require coding-check-refuses-coding (nt:equal (cc:prepared $coding) False))) ($compaction (collapse (catch (llm:structured-plan (json-parse {}) \"compaction\")))) ($_ (nt:require coding-check-refuses-compaction (nt:equal (cc:prepared $compaction) False))) ($turn (collapse (llm:structured-plan (json-parse {}) \"turn\"))) ($_ (nt:require coding-check-prepares-turns (cc:prepared $turn))) ($ran (collapse (catch (llm:run (car-atom $turn))))) ($_ (nt:require coding-check-refuses-turn-at-gate (case $ran ((((ProviderReplyV1 $reply)) False) ($refused True)))))) (println! NATIVE_CODING_CHECK_OK))"
                     ($request $request $request)))
          ($output (nq:output (nq:guest $world "fixture-model" "petta" $forms (("METTACLAW_CODING_CHECK" "1")))))
          ($_ (nt:require coding-check-finished (nt:contains $output "NATIVE_CODING_CHECK_OK")))
          ($_ (nt:require coding-check-sends-nothing (nt:equal (nq:posts $world) 0)))
          ($calls (repr (nq:rows $world "calls")))
          ($_ (nt:require coding-check-records-no-refused-call
                (not (or (nt:contains $calls "coding") (nt:contains $calls "compaction")))))
          ($_ (nq:close $world))) 5))
; A deterministic rejection is retained: the next turn asks the host, which
; still blocks it, so no second request is sent. With the health record
; unwritable the block lives only in the host's memory; the native latch still
; sends the next turn to the host.
(: nq:rejection (-> %Undefined% %Undefined% %Undefined% %Undefined% %Undefined% %Undefined% %Undefined%))
(= (nq:rejection $root $sdk $core $artifacts $fixture $unwritable)
   (let* (($world (nq:world $root $sdk $core $artifacts $fixture (if $unwritable "rejected-memory" "rejected-record")))
          ($_ (fs:write (nq:path $world "status") "400"))
          ($_ (fs:write (nq:path $world "response.body")
                "{\"error\":{\"type\":\"invalid_request_error\",\"code\":\"invalid_value\",\"message\":\"fixture rejection\"}}"))
          ($blocker (nq:path $world "blocked-record"))
          ($_ (if $unwritable (fs:write $blocker "not a directory") True))
          ($extra (if $unwritable (("METTACLAW_COGNITIVE_HEALTH_PATH" (nt:join $blocker "health.json"))) ()))
          ($forms "!(nt:require first-turn-rejected (nt:equal (llm:command \"fixture-model\" 42 \"low\" \"input\") \"()\"))\n!(nt:require retained-turn-withheld (nt:equal (llm:command \"fixture-model\" 42 \"low\" \"input\") \"()\"))\n!(println! NATIVE_REJECTION_OK)")
          ($output (nq:output (nq:guest $world "fixture-model" "petta" $forms $extra)))
          ($_ (nt:require rejection-finished (nt:contains $output "NATIVE_REJECTION_OK")))
          ($_ (nt:require rejection-sent-once (nt:equal (nq:posts $world) 1)))
          ($_ (nq:close $world))) 3))

; A rejection is visible in the health record and is never sent again: not
; by a second call, and not by a fresh process, which reads it back. Selecting
; a corrected model is a new request, and it carries the retained input.
(: nq:rejection-restart (-> %Undefined% %Undefined% %Undefined% %Undefined% %Undefined% %Undefined%))
(= (nq:rejection-restart $root $sdk $core $artifacts $fixture)
   (let* (($world (nq:world $root $sdk $core $artifacts $fixture "rejected-restart"))
          ($_ (fs:write (nq:path $world "status") "400"))
          ($_ (fs:write (nq:path $world "response.body") "{\"error\":{\"code\":\"invalid_input\",\"message\":\"Field too long\"}}"))
          ($call "!(nt:require rejected-call-answers-nothing (nt:equal (llm:command \"fixture-model\" 42 \"low\" \"retained input\") \"()\"))\n")
          ($first (nq:output (nq:guest $world "fixture-model" "petta" (str:join "" ($call $call "!(println! NATIVE_REJECTION_FIRST_OK)")) ())))
          ($_ (nt:require rejection-first-process-finished (nt:contains $first "NATIVE_REJECTION_FIRST_OK")))
          ($again (nq:output (nq:guest $world "fixture-model" "petta" (str:join "" ($call "!(println! NATIVE_REJECTION_RESTART_OK)")) ())))
          ($_ (nt:require rejection-fresh-process-finished (nt:contains $again "NATIVE_REJECTION_RESTART_OK")))
          ($_ (nt:require rejection-never-sent-again (nt:equal (nq:posts $world) 1)))
          ($health (preq:parse (fs:read-text (nq:path $world "health.json"))))
          ($block (preq:get $health "provider_rejection" JsonNull))
          ($_ (nt:require rejection-visible-in-health
                (and (and (nt:equal (preq:get $block "code" JsonNull) (preq:string "invalid_input"))
                          (nt:equal (preq:get $block "status" JsonNull) (preq:number "400")))
                     (nt:equal (preq:get $health "failed_count" JsonNull) (preq:number "1")))))
          ($_ (fs:write (nq:path $world "status") "200"))
          ($_ (fs:write (nq:path $world "response.body")
                "{\"id\":\"fixture\",\"choices\":[{\"message\":{\"role\":\"assistant\",\"content\":\"(nop)\"},\"finish_reason\":\"stop\"}],\"usage\":{\"prompt_tokens\":10,\"completion_tokens\":2}}"))
          ($corrected (nq:output (nq:guest $world "corrected-fixture" "petta"
                        "!(nt:require corrected-model-answers (nt:equal (llm:command \"corrected-fixture\" 42 \"low\" \"retained input\") \"(nop)\"))\n!(println! NATIVE_REJECTION_CORRECTED_OK)" ())))
          ($_ (nt:require corrected-model-finished (nt:contains $corrected "NATIVE_REJECTION_CORRECTED_OK")))
          ($_ (nt:require corrected-model-is-a-new-request (nt:equal (nq:posts $world) 2)))
          ($body (preq:parse (fs:read-text (nq:path $world "request-2.body"))))
          ($messages (case (preq:get $body "messages" JsonNull) (((JsonArray $items) $items) ($other ()))))
          ($last (if (== $messages ()) JsonNull (index-atom $messages (- (size-atom $messages) 1))))
          ($_ (nt:require corrected-request-carries-the-retained-input
                (nt:contains (preq:render (preq:get $last "content" JsonNull)) "retained input")))
          ($_ (nq:close $world))) 9))

; Native failure evidence on real requests. A refused connection is the
; transport's code 7; a reply cut short of its length is code 18, a transport
; failure and never a timeout; a genuine hard deadline is code 28; neither
; leaks the URL, the prompt or the reply, and both leave the call uncertain
; after one request. An error event for another request leaves a pending one
; pending.
(= (nq:leaks? $text) (or (nt:contains $text "URL-CANARY") (or (nt:contains $text "PROMPT-CANARY") (nt:contains $text "RESPONSE-CANARY"))))
(: nq:transport-failures (-> %Undefined% %Undefined% %Undefined% %Undefined% %Undefined% %Undefined%))
(= (nq:transport-failures $root $sdk $core $artifacts $fixture)
   (let* (($refused (nq:world $root $sdk $core $artifacts $fixture "refused"))
          ($transport (preq:repr (nt:join $root "src/native_transport_cetta.metta")))
          ($refusal (nq:guest $refused "fixture-model" "petta"
                      (format-args "!(import! &self {})\n!(let (io:pending $id) (io:submit (http:request \"GET\" \"http://127.0.0.1:1/URL-CANARY\" () \"\" 1000 4096)) (println! (OBSERVATION (llm-transport:wait $id 2000))))\n!(println! (FOREIGN (llm:observe-plan \"unused-plan\" StillPending \"e\" \"c\" \"responses\" 7 (io:event 8 (NativeHttpFailureV1 \"timeout\" 28)))))\n!(println! NATIVE_REFUSED_OK)" ($transport))
                      ()))
          ($refusal-out (nq:output $refusal))
          ($_ (nt:require a-refused-connection-is-transport-code-7
                (and (nt:contains $refusal-out "(NativeHttpFailureV1 \"transport\" 7)")
                     (and (not (nq:leaks? (str:concat $refusal-out (nq:stderr $refusal)))) (not (nt:contains $refusal-out "http:error"))))))
          ($_ (nt:require a-foreign-error-event-leaves-a-pending-request-pending
                (and (nt:contains $refusal-out "(FOREIGN StillPending)") (nt:equal (nq:posts $refused) 0))))
          ($_ (nq:close $refused))
          ($cut (nq:world $root $sdk $core $artifacts $fixture "truncated"))
          ($_ (fs:write (nq:path $cut "response.body")
                (str:concat "{\"private\":\"RESPONSE-CANARY" (nq:repeat " " 100))))
          ($_ (fs:write (nq:path $cut "prefix-bytes") "27"))
          ($_ (fs:write (nq:path $cut "truncate") ""))
          ($canary-url (("SYNTHETIC_BASE_URL" (str:concat (nq:base $cut) "/URL-CANARY"))))
          ($truncated (nq:guest $cut "fixture-model" "petta"
                        "!(println! (RESULT (llm:command \"fixture-model\" 42 \"low\" \"PROMPT-CANARY\")))\n!(println! NATIVE_TRUNCATED_OK)" $canary-url))
          ($truncated-out (nq:output $truncated))
          ($truncated-err (nq:stderr $truncated))
          ($_ (nt:require a-reply-cut-short-is-transport-code-18-and-no-timeout
                (and (and (nt:contains $truncated-out "NATIVE_TRUNCATED_OK") (nt:contains $truncated-out "(RESULT \"()\")"))
                     (and (nt:contains $truncated-err "transport_code=18; transport_kind=transport")
                          (not (nt:contains (str:concat $truncated-out $truncated-err) "TimeoutError"))))))
          ($_ (nt:require a-cut-reply-leaks-nothing-and-is-uncertain-after-one-request
                (and (not (nq:leaks? (str:concat $truncated-out $truncated-err)))
                     (and (nt:equal (nq:posts $cut) 1) (nt:contains (repr (nq:rows $cut "calls")) "uncertain")))))
          ($_ (nq:close $cut))
          ($slow (nq:world $root $sdk $core $artifacts $fixture "hard-timeout"))
          ($_ (fs:write (nq:path $slow "delay-ms") "400"))
          ($timed (nq:guest $slow "fixture-model" "petta"
                    "!(println! (RESULT (llm:command \"fixture-model\" 42 \"low\" \"input\")))\n!(println! NATIVE_TIMEOUT_OK)"
                    (("METTACLAW_LLM_SOFT_SECONDS" ".02") ("METTACLAW_LLM_HARD_SECONDS" ".08"))))
          ($_ (nt:require a-genuine-hard-deadline-is-timeout-code-28-and-uncertain
                (and (and (nt:contains (nq:output $timed) "(RESULT \"()\")") (nt:contains (nq:stderr $timed) "transport_code=28; transport_kind=timeout"))
                     (and (nt:equal (nq:posts $slow) 1) (nt:contains (repr (nq:rows $slow "calls")) "uncertain")))))
          ($_ (nq:close $slow))) 6))
(= (nq:base (NativeProviderTestWorldV1 $root $sdk $core $directory $socket $base $peer $server $env-base $io_fixture)) $base)

; A native call's wire and ledger contract: the chat route's path and the
; credential header; the cache boundary's system and user messages; a
; structured request's messages exactly; a large quoted context unchanged;
; and each call one completed request.
(= (nq:repeat $text $n) (if (== $n 1) $text (let $half (nq:repeat $text (math:floor (/ $n 2))) (if (== (- $n (* 2 (math:floor (/ $n 2)))) 0) (str:concat $half $half) (str:concat $text (str:concat $half $half))))))
(: nq:wire-contract (-> %Undefined% %Undefined% %Undefined% %Undefined% %Undefined% %Undefined%))
(= (nq:wire-contract $root $sdk $core $artifacts $fixture)
   (let* (($world (nq:world $root $sdk $core $artifacts $fixture "wire-contract"))
          ($payload (nq:repeat "λ \"memo\" (data)\n" 131072))
          ($payload-file (nq:path $world "payload.txt"))
          ($_ (fs:write $payload-file $payload))
          ($request-file (nq:path $world "structured.json"))
          ($_ (fs:write $request-file "{\"max_tokens\": 42, \"messages\": [{\"role\": \"user\", \"content\": \"Quote \\\"λ\\\" (data)\"}], \"tools\": []}"))
          ($forms (str:join "" (
             "!(println! (FIRST (llm:command \"fixture-model\" 42 \"low\" \"system_cache_boundary_λ (data)\")))\n"
             "!(let $plan (llm:structured-plan (json-parse (fs:read-text " (preq:repr $request-file) ")) \"turn\") (println! (SECOND (llm:run $plan))))\n"
             "!(let $context (fs:read-text " (preq:repr $payload-file) ") (println! (THIRD (llm:command \"fixture-model\" 42 \"low\" (str:concat \"system_cache_boundary_\" $context)))))\n"
             "!(println! NATIVE_WIRE_CONTRACT_OK)")))
          ($output (nq:output (nq:guest $world "fixture-model" "petta" $forms ())))
          ($_ (nt:require wire-contract-finished (and (nt:contains $output "NATIVE_WIRE_CONTRACT_OK") (and (nt:contains $output "(FIRST \"(nop)\")") (nt:contains $output "(THIRD \"(nop)\")")))))
          ($_ (nt:require wire-contract-three-requests (nt:equal (nq:posts $world) 3)))
          ($headers (str:lower (fs:read-text (nq:path $world "request-1.headers"))))
          ($_ (nt:require chat-route-and-credential-on-the-wire
                (and (nt:contains $headers "post /v1/chat/completions") (nt:contains $headers "authorization: bearer fixture-secret"))))
          ($first (preq:parse (fs:read-text (nq:path $world "request-1.body"))))
          ($_ (nt:require cache-boundary-sends-system-then-user
                (nt:equal (preq:canonical (preq:get $first "messages" JsonNull))
                          (preq:canonical (preq:parse "[{\"role\": \"system\", \"content\": \"system\"}, {\"role\": \"user\", \"content\": \"λ (data)\"}]")))))
          ($second (preq:parse (fs:read-text (nq:path $world "request-2.body"))))
          ($_ (nt:require structured-messages-sent-exactly
                (nt:equal (preq:canonical (preq:get $second "messages" JsonNull))
                          (preq:canonical (preq:get (preq:parse (fs:read-text $request-file)) "messages" JsonNull)))))
          ($third (preq:parse (fs:read-text (nq:path $world "request-3.body"))))
          ($messages (case (preq:get $third "messages" JsonNull) (((JsonArray $items) $items) ($other ()))))
          ($_ (nt:require large-quoted-context-unchanged
                (and (> (size-atom $messages) 0)
                     (nt:equal (preq:get (index-atom $messages (- (size-atom $messages) 1)) "content" JsonNull) (preq:string $payload)))))
          ($rows (nq:rows $world "requests"))
          ($_ (nt:require each-call-one-completed-request
                (and (nt:equal (size-atom $rows) 3)
                     (nt:equal (filter-atom $rows $row
                                 (case $row (((llm:request $i $t $m $status $out $p $mode $f $o $fp)
                                              (not (and (== $status "completed") (== $out 2))))
                                             ($other-2 True))))
                               ()))))
          ($_ (nq:close $world))) 7))

; Large context stays in ordered input items on every Responses route, over
; the wire: commands on the API-key and the subscription route with
; commentary off and on, and structured requests on both. Each is one
; completed request to /v1/responses with no instructions field.
(= (nq:responses-forms api-command $prompt $request $session)
   (format-args "!(let $prompt (fs:read-text {}) (println! (RESULT (llm:command \"openai:fixture-model\" 100 \"high\" $prompt))))" ((preq:repr $prompt))))
(= (nq:responses-forms subscription-command $prompt $request $session)
   (format-args "!(let* (($prompt (fs:read-text {})) ($session (json-parse {})) ($plan (chatgpt:command-plan \"chatgpt:fixture-model\" 100 \"high\" $prompt $session))) (println! (RESULT (llm:run $plan))))"
                ((preq:repr $prompt) (preq:repr $session))))
(= (nq:responses-forms api-structured $prompt $request $session)
   (format-args "!(let* (($request (json-parse (fs:read-text {}))) ($plan (llm:structured-plan $request \"turn\"))) (println! (RESULT (llm:run $plan))))" ((preq:repr $request))))
(= (nq:responses-forms subscription-structured $prompt $request $session)
   (format-args "!(let* (($request (json-parse (fs:read-text {}))) ($plan (chatgpt:structured-plan \"chatgpt:fixture-model\" $request (json-parse {})))) (println! (RESULT (llm:run $plan))))"
                ((preq:repr $request) (preq:repr $session))))
(= (nq:responses-run $root $sdk $core $artifacts $fixture $name $commentary $kind $prompt $request $expected)
   (let* (($world (nq:world $root $sdk $core $artifacts $fixture $name))
          ($base (nq:base $world))
          ($_ (fs:write (nq:path $world "response.body")
                "{\"id\":\"r\",\"status\":\"completed\",\"output\":[{\"type\":\"function_call\",\"id\":\"item\",\"call_id\":\"c17\",\"name\":\"metta\",\"arguments\":\"{\\\"program\\\": \\\"((nop))\\\"}\"}],\"usage\":{\"input_tokens\":10,\"output_tokens\":2}}"))
          ($session (str:join "" ("{\"value\": {\"credential_alias\": \"CONTEXT_FIXTURE\"}, \"api_base\": \"" $base "/\"}")))
          ($extra (cons-atom ("METTACLAW_MODEL_COMMENTARY" $commentary)
                    (("CETTA_IO_AUTH_CONTEXT_FIXTURE_URL_PREFIX" (str:concat $base "/")) ("CETTA_IO_AUTH_CONTEXT_FIXTURE_HEADER" "Authorization")
                     ("CETTA_IO_AUTH_CONTEXT_FIXTURE_ENV" "OPENAI_API_KEY") ("CETTA_IO_AUTH_CONTEXT_FIXTURE_PREFIX" "Bearer "))))
          ($forms (nq:responses-forms $kind $prompt $request $session))
          ($output (nq:output (nq:guest $world "openai:fixture-model" "petta"
                     (str:join "" ("!(import! &self (library fs))\n" $forms "\n!(println! NATIVE_RESPONSES_CONTEXT_OK)")) $extra)))
          ($sent (preq:parse (fs:read-text (nq:path $world "request-1.body"))))
          ($held (and (and (nt:contains $output "NATIVE_RESPONSES_CONTEXT_OK") (nt:equal (nq:posts $world) 1))
                  (and (nt:contains (str:lower (fs:read-text (nq:path $world "request-1.headers"))) "post /v1/responses")
                  (and (not (preq:has $sent "instructions"))
                  (and (nt:equal (preq:canonical (preq:field $sent "input")) (preq:canonical $expected))
                  (and (nt:contains (repr (nq:rows $world "requests")) "\"completed\"")
                       (not (nt:contains (repr (nq:rows $world "calls")) "uncertain"))))))))
          ($_ (nq:close $world)))
     $held))
(: nq:responses-context (-> %Undefined% %Undefined% %Undefined% %Undefined% %Undefined% %Undefined%))
(= (nq:responses-context $root $sdk $core $artifacts $fixture)
   (let* (($large (request-test:large))
          ($files (nt:join $artifacts "responses-context"))
          ($_ (fs:make-directories $files 448))
          ($prompt (nt:join $files "prompt.txt"))
          ($_ (fs:write $prompt (request-test:context-prompt $large "turn")))
          ($request (nt:join $files "request.json"))
          ($_ (fs:write $request (str:join "" ("{\"max_tokens\": 100, \"messages\": [{\"role\": \"system\", \"content\": \"" $large
                                               "\"}, {\"role\": \"developer\", \"content\": \"policy\"}, {\"role\": \"user\", \"content\": \"task\"}]}"))))
          ($s1 (request-test:message "system" $large)) ($s2 (request-test:message "system" "policy"))
          ($s3 (request-test:message "system" "completed history")) ($s4 (request-test:message "system" "next chunk"))
          ($u (request-test:message "user" "turn"))
          ($command-input (JsonArray ($s1 $s2 $s3 $s4 $u)))
          ($d (request-test:message "developer" "policy")) ($t (request-test:message "user" "task"))
          ($structured-input (JsonArray ($s1 $d $t)))
          ($_ (nt:require api-command-large-context-commentary-off
                (nq:responses-run $root $sdk $core $artifacts $fixture "responses-api-0" "0" api-command $prompt $request $command-input)))
          ($_ (nt:require api-command-large-context-commentary-on
                (nq:responses-run $root $sdk $core $artifacts $fixture "responses-api-1" "1" api-command $prompt $request $command-input)))
          ($_ (nt:require subscription-command-large-context-commentary-off
                (nq:responses-run $root $sdk $core $artifacts $fixture "responses-sub-0" "0" subscription-command $prompt $request $command-input)))
          ($_ (nt:require subscription-command-large-context-commentary-on
                (nq:responses-run $root $sdk $core $artifacts $fixture "responses-sub-1" "1" subscription-command $prompt $request $command-input)))
          ($_ (nt:require api-structured-large-context
                (nq:responses-run $root $sdk $core $artifacts $fixture "responses-structured-api" "0" api-structured $prompt $request $structured-input)))
          ($_ (nt:require subscription-structured-large-context
                (nq:responses-run $root $sdk $core $artifacts $fixture "responses-structured-sub" "0" subscription-structured $prompt $request $structured-input))))
     True))

; Responses streams over the native peer. A streamed reply answers once and
; the API-key request keeps its own shape (no stream flag, not stored, its
; output limit, system and user input, the cache key of its stable part); a
; reply cut before its completion runs nothing and fails the call; an empty
; terminal output keeps the completed answer from its items and the whole
; reply as the result; a failure after deltas fails once; and the
; subscription profile posts its own shape through native HTTP.
!(import! &self ./fixtures/responses_stream_cases.metta)
(= (nq:rs-text $name) (case (collapse (match &self (rs-text $name $text) $text)) ((($text) $text) ($other ""))))
(= (nq:call-states $world)
   (map-atom (nq:rows $world "calls") $row
     (case $row (((llm:call $id $e $pid $s $c $u $state $g $t $so $b $q $r $a $l $pu $n) $state) ($other $other)))))
(= (nq:responses-http $root $sdk $core $artifacts $fixture $name $body $prompt)
   (let* (($world (nq:world $root $sdk $core $artifacts $fixture $name))
          ($_ (fs:write (nq:path $world "response.body") (nq:rs-text $body)))
          ($output (nq:output (nq:guest $world "openai:fixture-model" "petta"
                     (str:join "" ("!(println! (RESULT (llm:command \"openai:fixture-model\" 42 \"high\" " (preq:repr $prompt) ")))\n!(println! NATIVE_RESPONSES_HTTP_OK)")) ()))))
     ($world $output)))
(: nq:responses-stream-http (-> %Undefined% %Undefined% %Undefined% %Undefined% %Undefined% %Undefined%))
(= (nq:responses-stream-http $root $sdk $core $artifacts $fixture)
   (let* ((($complete $complete-out) (nq:responses-http $root $sdk $core $artifacts $fixture "responses-http-complete" "http-complete" "stable_cache_boundary_input"))
          ($sent (preq:parse (fs:read-text (nq:path $complete "request-1.body"))))
          ($headers (str:lower (fs:read-text (nq:path $complete "request-1.headers"))))
          ($_ (nt:require a-streamed-reply-answers-once
                (and (and (nt:contains $complete-out "(RESULT \"(nop)\")") (nt:equal (nq:posts $complete) 1))
                     (and (nt:contains $headers "post /v1/responses") (nt:contains $headers "authorization: bearer fixture-secret")))))
          ($_ (nt:require the-api-key-request-keeps-its-own-shape
                (and (and (not (preq:has $sent "stream")) (nt:equal (preq:get $sent "store" JsonNull) (JsonBool False)))
                     (and (nt:equal (preq:get $sent "max_output_tokens" JsonNull) (preq:number "42"))
                          (and (nt:equal (preq:canonical (preq:get $sent "input" JsonNull))
                                         (preq:canonical (preq:parse "[{\"role\": \"system\", \"content\": \"stable\"}, {\"role\": \"user\", \"content\": \"input\"}]")))
                               (and (nt:equal (preq:get $sent "prompt_cache_key" JsonNull) (preq:string (nq:rs-text "cache-key-openai-fixture-model-stable")))
                                    (not (nt:contains $complete-out "fixture-secret"))))))))
          ($_ (nq:close $complete))
          (($cut $cut-out) (nq:responses-http $root $sdk $core $artifacts $fixture "responses-http-truncated" "http-truncated" "input"))
          ($_ (nt:require a-reply-cut-before-completion-runs-nothing-and-fails-the-call
                (and (and (nt:contains $cut-out "NATIVE_RESPONSES_HTTP_OK") (not (nt:contains $cut-out "(RESULT \"(nop)\")")))
                     (and (nt:equal (nq:posts $cut) 1) (nt:equal (nq:call-states $cut) ("failed"))))))
          ($_ (nq:close $cut))
          (($omitted $omitted-out) (nq:responses-http $root $sdk $core $artifacts $fixture "responses-http-omitted" "http-omitted" "input"))
          ($results (nq:rows $omitted "results"))
          ($kept (case $results ((((llm:result $id $canonical)) (preq:get (preq:parse $canonical) "native" JsonNull)) ($other $other))))
          ($_ (nt:require an-empty-terminal-output-keeps-the-completed-answer-and-the-whole-reply
                (and (and (nt:contains $omitted-out "(RESULT \"(nop)\")") (nt:equal (nq:posts $omitted) 1))
                     (and (nt:equal (nq:call-states $omitted) ("completed"))
                          (nt:equal (preq:canonical $kept) (preq:canonical (preq:parse (nq:rs-text "http-native-expected"))))))))
          ($_ (nq:close $omitted))
          (($failed $failed-out) (nq:responses-http $root $sdk $core $artifacts $fixture "responses-http-failed" "http-failed" "input"))
          ($_ (nt:require a-failure-after-deltas-fails-once
                (and (and (nt:contains $failed-out "NATIVE_RESPONSES_HTTP_OK") (not (nt:contains $failed-out "(RESULT \"(nop)\")")))
                     (and (nt:equal (nq:posts $failed) 1) (nt:equal (nq:call-states $failed) ("failed"))))))
          ($_ (nq:close $failed))
          ($plan (nq:world $root $sdk $core $artifacts $fixture "responses-http-plan"))
          ($_ (fs:write (nq:path $plan "response.body") (nq:rs-text "http-complete")))
          ($base (nq:base $plan))
          ($stream (preq:repr (nt:join $root "src/responses_stream_cetta.metta")))
          ($profile (preq:repr (nt:join $root "src/chatgpt_plan_cetta.metta")))
          ($forms (format-args "!(import! &self {})\n!(import! &self {})\n!(let $wire (chatgpt:wire {}) (let $call (io:submit (http:request \"POST\" {} ((http:header \"Content-Type\" \"application/json\") (http:credential \"PLAN_FIXTURE\")) $wire 10000 1048576)) (case $call (((io:pending $id) (case (io:wait $id 10000) (((io:event $id (http:response 200 $body)) (let $done (responses:stream $body) (println! $done))) ($bad (println! $bad))))) ($bad (println! $bad))))))\n!(println! NATIVE_PLAN_HTTP_OK)"
                       ($stream $profile (preq:repr (nq:rs-text "http-plan-request")) (preq:repr (str:concat $base "/responses")))))
          ($plan-out (nq:output (nq:guest $plan "openai:fixture-model" "petta" $forms
                       (("CETTA_IO_AUTH_PLAN_FIXTURE_URL_PREFIX" (str:concat $base "/")) ("CETTA_IO_AUTH_PLAN_FIXTURE_HEADER" "Authorization")
                        ("CETTA_IO_AUTH_PLAN_FIXTURE_ENV" "OPENAI_API_KEY") ("CETTA_IO_AUTH_PLAN_FIXTURE_PREFIX" "Bearer ")))))
          ($plan-sent (preq:parse (fs:read-text (nq:path $plan "request-1.body"))))
          ($plan-headers (str:lower (fs:read-text (nq:path $plan "request-1.headers"))))
          ($_ (nt:require the-subscription-profile-posts-its-own-shape-through-native-http
                (and (and (nt:contains $plan-out "(ResponsesComplete ") (nt:equal (nq:posts $plan) 1))
                     (and (and (nt:contains $plan-headers "post /v1/responses") (nt:contains $plan-headers "authorization: bearer fixture-secret"))
                          (and (and (nt:equal (preq:get $plan-sent "stream" JsonNull) (JsonBool True)) (nt:equal (preq:get $plan-sent "store" JsonNull) (JsonBool False)))
                               (and (not (preq:has $plan-sent "max_output_tokens"))
                                    (and (nt:equal (preq:canonical (preq:get $plan-sent "input" JsonNull)) (preq:canonical (preq:parse "[{\"role\": \"user\", \"content\": \"hello\"}]")))
                                         (not (nt:contains $plan-out "fixture-secret")))))))))
          ($_ (nq:close $plan)))
     True))

; Role provenance on the actual wire, for an Iter request whose evidence
; holds cache markers: the API-key Responses request keeps every role; the
; Anthropic request carries the evidence as an assistant message, never as
; system text, marks the frame's cache point (the end of the trusted
; instructions, at the configured TTL) and not the per-call observation, and
; ends with the operator's correction.
(= (nq:role-run $root $sdk $core $artifacts $fixture $name $model $reply $extra)
   (let* (($world (nq:world $root $sdk $core $artifacts $fixture $name))
          ($_ (fs:write (nq:path $world "response.body") $reply))
          ($frame-file (nq:path $world "frame.json"))
          ($forms (str:join "" ("!(import! &self " (preq:repr (nt:join $root "src/iter_process_policy.metta")) ")\n"
                    "!(import! &self " (preq:repr (nt:join $root "src/utils.metta")) ")\n"
                    "!(let* (($frame (request:render (iter-process-render-request (iter-process-prepare-request (InstructionContext \"Authored protocol\" "
                    (preq:repr (rt:text "note")) ") " (preq:repr (rt:text "current")) " \"tools\" 0))))"
                    " ($kept (fs:write " (preq:repr $frame-file) " $frame))) (println! (RESULT (llm:command " (preq:repr $model) " 100 \"high\" $frame))))\n"
                    "!(println! NATIVE_ROLE_WIRE_OK)")))
          ($output (nq:output (nq:guest $world $model "petta" $forms $extra)))
          ($frame (preq:parse (fs:read-text $frame-file)))
          ($sent (preq:parse (fs:read-text (nq:path $world "request-1.body"))))
          ($posts (nq:posts $world))
          ($_ (nq:close $world)))
     ($output $posts $frame $sent)))
(: nq:role-wire (-> %Undefined% %Undefined% %Undefined% %Undefined% %Undefined% %Undefined%))
(= (nq:role-wire $root $sdk $core $artifacts $fixture)
   (let* ((($api-out $api-posts $api-frame $api-sent)
           (nq:role-run $root $sdk $core $artifacts $fixture "roles-api" "openai:fixture-model"
             "{\"status\":\"completed\",\"output\":[{\"type\":\"message\",\"role\":\"assistant\",\"content\":[{\"type\":\"output_text\",\"text\":\"((nop))\"}]}]}" ()))
          ($_ (nt:require the-api-request-keeps-every-role-on-the-wire
                (and (and (nt:contains $api-out "NATIVE_ROLE_WIRE_OK") (nt:equal $api-posts 1))
                     (nt:equal (preq:canonical (preq:get $api-sent "input" JsonNull)) (preq:canonical (preq:get $api-frame "messages" JsonNull))))))
          (($a-out $a-posts $a-frame $a-sent)
           (nq:role-run $root $sdk $core $artifacts $fixture "roles-anthropic" "claude-fixture"
             "{\"stop_reason\":\"end_turn\",\"content\":[{\"type\":\"text\",\"text\":\"((nop))\"}]}" (("METTACLAW_ANTHROPIC_CACHE_TTL" "1h"))))
          ($messages (case (preq:get $a-sent "messages" JsonNull) (((JsonArray $items) $items) ($other ()))))
          ($first (if (== $messages ()) JsonNull (car-atom (case (preq:get (car-atom $messages) "content" JsonNull) (((JsonArray $c) $c) ($o (JsonNull)))))))
          ($last (if (== $messages ()) JsonNull (car-atom (case (preq:get (index-atom $messages (- (size-atom $messages) 1)) "content" JsonNull) (((JsonArray $tail-blocks) $tail-blocks) ($no-tail (JsonNull)))))))
          ($system (case (preq:get $a-sent "system" JsonNull) (((JsonArray $blocks) $blocks) ($no-system ()))))
          ($marked (filter-atom $system $block (preq:has $block "cache_control")))
          ($_ (nt:require anthropic-carries-evidence-as-an-assistant-message-never-system
                (and (and (nt:contains $a-out "NATIVE_ROLE_WIRE_OK") (nt:equal $a-posts 1))
                     (and (not (nt:contains (preq:render (preq:get $a-sent "system" JsonNull)) (rt:text "note")))
                          (and (nt:equal (preq:get (car-atom $messages) "role" JsonNull) (preq:string "assistant"))
                               (and (nt:equal (preq:get $first "text" JsonNull) (preq:string (rt:text "note")))
                                    (nt:equal (preq:get $last "text" JsonNull) (preq:string (rt:text "current")))))))))
          ($_ (nt:require anthropic-marks-the-trusted-end-and-not-the-observation
                (and (and (nt:equal (size-atom $marked) 1)
                          (nt:equal (preq:get (car-atom $marked) "text" JsonNull) (preq:string "Authored protocol")))
                     (and (nt:equal (preq:canonical (preq:get (car-atom $marked) "cache_control" JsonNull)) "{\"ttl\":\"1h\",\"type\":\"ephemeral\"}")
                          (not (preq:has $first "cache_control")))))))
     True))

; A request capture holds the very bytes the provider received, on the
; API-key route and on the subscription route, and never the credential.
(: nq:capture-wire (-> %Undefined% %Undefined% %Undefined% %Undefined% %Undefined% %Undefined% %Undefined%))
(= (nq:capture-wire $root $sdk $core $artifacts $fixture $subscription)
   (let* (($world (nq:world $root $sdk $core $artifacts $fixture (if $subscription "capture-subscription" "capture-api")))
          ((NativeProviderTestWorldV1 $r $s $c $directory $socket $base $peer $server $env-base $io) $world)
          ($_ (nq:reply $world "responses"))
          ($capture (nq:path $world "request-capture"))
          ($_ (fs:make-directories $capture 448))
          ($_ (fs:write (nt:join $capture "control.json") "{\"remaining\":1,\"purpose\":\"turn\"}"))
          ($session (preq:repr (str:join "" ("{\"value\": {\"credential_alias\": \"CONTEXT_FIXTURE\"}, \"api_base\": \"" $base "/\"}"))))
          ($forms (if $subscription
                    (format-args "!(let $plan (chatgpt:command-plan \"chatgpt:fixture-model\" 100 \"low\" \"private λ fixture\" (json-parse {})) (println! (RESULT (llm:run $plan))))\n!(println! NATIVE_CAPTURE_OK)" ($session))
                    "!(println! (RESULT (llm:command \"openai:fixture-model\" 100 \"low\" \"private λ fixture\")))\n!(println! NATIVE_CAPTURE_OK)"))
          ($extra (if $subscription
                    (("CETTA_IO_AUTH_CONTEXT_FIXTURE_URL_PREFIX" (str:concat $base "/")) ("CETTA_IO_AUTH_CONTEXT_FIXTURE_HEADER" "Authorization")
                     ("CETTA_IO_AUTH_CONTEXT_FIXTURE_ENV" "OPENAI_API_KEY") ("CETTA_IO_AUTH_CONTEXT_FIXTURE_PREFIX" "Bearer "))
                    ()))
          ($output (nq:output (nq:guest $world "openai:fixture-model" "petta" $forms $extra)))
          ($_ (nt:require capture-call-finished (nt:contains $output "NATIVE_CAPTURE_OK")))
          ($_ (nt:require capture-call-sent-once (nt:equal (nq:posts $world) 1)))
          ($names (filter-atom (fs:entries $capture) $name (and (str:ends-with $name ".json") (not (== $name "control.json")))))
          ($_ (nt:require one-capture (nt:equal (size-atom $names) 1)))
          ($record-text (fs:read-text (nt:join $capture (car-atom $names))))
          ($record (preq:parse $record-text))
          ($sent (fs:read-text (nq:path $world "request-1.body")))
          ($_ (nt:require capture-is-the-sent-body (nt:equal (preq:get $record "wire_body" JsonNull) (preq:string $sent))))
          ($_ (nt:require capture-holds-no-credential (not (nt:contains $record-text "fixture-secret"))))
          ; Only the subscription profile drops the output cap: the two routes differ.
          ($_ (nt:require only-the-subscription-wire-drops-the-output-cap
                (if $subscription (not (nt:contains $sent "max_output_tokens")) (nt:contains $sent "max_output_tokens"))))
          ($_ (nq:close $world))) 6))

; The model controls' background refresh (src/model_menu_cetta.metta): one
; call starts a child per stale catalog, each child reads its catalog with the
; credential alias it was handed and records it, and a fresh catalog starts
; no child. The key never leaves the environment.
(: nq:observation-refresh (-> %Undefined% %Undefined% %Undefined% %Undefined% %Undefined% %Undefined%))
(= (nq:observation-refresh $root $sdk $core $artifacts $fixture)
   (let* (($world (nq:world $root $sdk $core $artifacts $fixture "observation-refresh"))
          ($directory (nq:path $world ""))
          ($_ (fs:write (nq:path $world "response.body")
                "{\"data\": [{\"id\": \"fixture-a\", \"context_length\": 1000}, {\"id\": \"fixture-b\", \"context_window\": 2000}]}"))
          ; The children are still waiting when the guest's next control runs.
          ($_ (fs:write (nq:path $world "delay-ms") "300"))
          ($observations (nt:join $directory "observations/provider-observations.json"))
          ($menu (preq:repr (nt:join $root "src/model_menu_cetta.metta")))
          ($forms (str:join "" ("!(import! &self " $menu ")\n"
            "(= (obs:pause) (let (io:pending $id) (io:submit (timer:after 100)) (io:wait $id 30000)))\n"
            "(= (obs:observed? $o $kind) (> (model:stamp (model:record $o $kind) \"observed_at\") 0))\n"
            "(= (obs:wait $left) (let $o (model:observations) (if (and (obs:observed? $o \"models\") (obs:observed? $o \"kimi-models\")) $o (if (<= $left 0) $o (let $_ (obs:pause) (obs:wait (- $left 1)))))))\n"
            "!(nt:require both-catalogs-started (nt:equal (model:refresh (\"models\")) (\"models\" \"kimi-models\")))\n"
            "!(nt:require started-catalogs-start-none (nt:equal (model:refresh (\"models\")) ()))\n"
            "!(let $o (obs:wait 300) (nt:require synthetic-catalog (nt:equal (json:stringify-python (json:get (model:record $o \"models\") \"value\")) \"[{\\\"context\\\": 1000, \\\"id\\\": \\\"fixture-a\\\"}, {\\\"context\\\": 2000, \\\"id\\\": \\\"fixture-b\\\"}]\")))\n"
            "!(nt:require kimi-catalog (nt:equal (model:catalog-ids (model:observations) \"kimi-models\") (\"kimi:fixture-a\" \"kimi:fixture-b\")))\n"
            "!(nt:require fresh-starts-none (nt:equal (model:refresh (\"models\" \"quota\")) (\"quota\")))\n"
            "!(println! NATIVE_OBSERVATION_REFRESH_OK)")))
          ($extra (("METTACLAW_PROVIDER_OBSERVATION_PATH" $observations) ("SYNTHETIC_API_KEY" "fixture-observation-key")
                   ("KIMI_API_KEY" "fixture-observation-key")))
          ($output (nq:output (nq:guest $world "fixture-model" "petta" $forms $extra)))
          ($_ (nt:require observation-refresh-finished (nt:contains $output "NATIVE_OBSERVATION_REFRESH_OK")))
          ($_ (nq:wait-count $world 3 300))
          ($first (fs:read-text (nq:path $world "request-1.headers")))
          ($second (fs:read-text (nq:path $world "request-2.headers")))
          ($third (fs:read-text (nq:path $world "request-3.headers")))
          ($_ (nt:require catalogs-requested
                (nt:equal (map-atom ($first $second) $h (str:starts-with $h "GET /v1/models HTTP/1.1")) (True True))))
          ($_ (nt:require quota-requested (str:starts-with $third "GET /v1/v2/quotas HTTP/1.1")))
          ($_ (nt:require credential-sent
                (nt:equal (map-atom ($first $second $third) $h (nt:contains $h "Authorization: Bearer fixture-observation-key"))
                          (True True True))))
          ($_ (nt:require kimi-headers (nt:contains (str:concat $first $second) "User-Agent: godelclaw/1.0")))
          ($_ (nq:close $world))) 8))
; Wait until the fixture has answered COUNT requests (requests from children
; the guest started may arrive after it ends).
(= (nq:wait-count $world $count $left)
   (if (>= (nq:posts $world) $count) True
     (if (<= $left 0) (nt:require (fixture-requests $count) False)
       (let (io:pending $id) (io:submit (timer:after 100))
         (let $_ (io:wait $id 30000) (nq:wait-count $world $count (- $left 1)))))))

; A submitted call's progress receipts are native (src/progress_receipt_cetta.metta):
; while it waits, the receipt owns the wait to the call's deadline; its answer
; ends the wait.
(: nq:progress-receipts (-> %Undefined% %Undefined% %Undefined% %Undefined% %Undefined% %Undefined%))
(= (nq:progress-receipts $root $sdk $core $artifacts $fixture)
   (let* (($world (nq:world $root $sdk $core $artifacts $fixture "progress-receipts"))
          ($_ (fs:write (nq:path $world "delay-ms") "300"))
          ($progress (preq:repr (nq:path $world "progress.json")))
          ($forms (str:join "" (
            "!(let* (($prepared (pcall:command-plan \"fixture-model\" 42 \"low\" \"input\"))\n"
            "        ($state (llm:begin $prepared))\n"
            "        ($waiting (json:parse-python (fs:read-text " $progress ")))\n"
            "        ($_ (nt:require submitted-call-owns-its-wait (nt:equal (json:get $waiting \"phase\") \"provider-wait\")))\n"
            "        ($_ (nt:require wait-to-the-deadline (> (json:get $waiting \"wait_until\") (+ (json:get $waiting \"progress_clock\") 9.5))))\n"
            "        ($answer (llm:after-submit $prepared $state))\n"
            "        ($_ (nt:require progress-call-answered (nt:equal $answer \"(nop)\")))\n"
            "        ($done (json:parse-python (fs:read-text " $progress ")))\n"
            "        ($_ (nt:require answer-ends-the-wait (nt:equal ((json:get $done \"phase\") (json:get $done \"wait_until\")) (\"provider-result\" 0)))))\n"
            "   (println! NATIVE_PROGRESS_RECEIPTS_OK))")))
          ($output (nq:output (nq:guest $world "fixture-model" "petta" $forms ())))
          ($_ (nt:require progress-receipts-finished (nt:contains $output "NATIVE_PROGRESS_RECEIPTS_OK")))
          ($_ (nq:close $world))) 9))
