; The native execution gateway's contract with the agent, on real gateways
; and real tool processes: storage that runs out fails the request
; explicitly and keeps the partial output; tool discovery never shows a
; command or a credential, while the credential still reaches its tool; a
; gateway killed during a write is restarted with that write uncertain and
; never replayed; a running request past its deadline fails, one already past
; it expires, and one cancelled before it starts never runs; malformed wire
; frames are refused and the gateway serves on; a completion that cannot be
; recorded stops the gateway, and after restart its write is uncertain, not
; repeated; output that is not the JSON promised fails as such and is kept
; byte for byte; the read adapters refuse unknown tools, extra input and
; extra arguments; the agent's client returns bad input as data; a request
; outlives the process that made it; and the agent's named gateway skills
; reach a read tool through the deployed launcher while its turn goes on.
!(import! &self ../gateway_native_support.metta)
!(import! &self (library list))

(= (ngc:socket $root) (str:concat "unix://" (path:join $root "gateway.sock")))
(= (ngc:call $root $operation $fields)
   (let $request (str:concat (json:stringify-python (JsonObject (list:append
     ((JsonPair "agent" "test-agent") (JsonPair "version" 1) (JsonPair "operation" $operation)) $fields))) "\n")
     (case (rpc:line (ngc:socket $root) $request 3000 1048576)
       (((RpcReplyV1 $text) (json:parse-python $text)) ($bad $bad)))))
(= (ngc:raw $root $line)
   (case (rpc:line (ngc:socket $root) $line 3000 1048576) (((RpcReplyV1 $text) (json:parse-python $text)) ($bad $bad))))
(= (ngc:status $root $id) (sf:get (ngc:call $root "status" ((JsonPair "id" $id))) "value" JsonNull))
(= (ngc:submit $root $id $tool $input $deadline)
   (ngc:call $root "submit" ((JsonPair "request" (JsonObject ((JsonPair "id" $id) (JsonPair "tool" $tool)
     (JsonPair "arguments" (JsonArray ())) (JsonPair "input" $input) (JsonPair "deadline" $deadline)))))))
(= (ngc:soon) (+ (system:wall-time) 30))
(= (ngc:terminal? $value)
   (case (sf:get $value "state" "") (("queued" False) ("running" False) ("cancel-requested" False) ("" False) ($end True))))
(= (ngc:await $root $id $left)
   (let $value (ngc:status $root $id)
     (if (or (<= $left 0) (ngc:terminal? $value)) $value
       (progn (host:wait () 10) (ngc:await $root $id (- $left 1))))))
(= (ngc:await-running $root $id $left)
   (let $value (ngc:status $root $id)
     (if (or (<= $left 0) (== (sf:get $value "state" "") "running")) $value
       (progn (host:wait () 10) (ngc:await-running $root $id (- $left 1))))))
(= (ngc:await-file $path $left)
   (if (or (<= $left 0) (fs:exists $path)) (fs:exists $path) (progn (host:wait () 10) (ngc:await-file $path (- $left 1)))))
(= (ngc:ready $root $left)
   (let $reply (ngc:call $root "tools" ())
     (if (or (ng-fixture:object? (sf:get $reply "value" JsonNull)) (<= $left 0)) $reply
       (progn (host:wait () 10) (ngc:ready $root (- $left 1))))))
(= (ngc:tools $extra)
   (JsonObject (list:append ((JsonPair "echo" (gn:fixture-tool "echo" "read" "json"))
                             (JsonPair "delay" (gn:fixture-tool "delay" "read" "json"))
                             (JsonPair "write" (gn:fixture-tool "write" "write" "json"))
                             (JsonPair "large" (gn:fixture-tool "large" "read" "json")))
                            $extra)))
; A gateway for one case: its own state directory, configuration and
; environment; ready when it lists its tools.
(= (ngc:start $root $tools $env)
   (let* (($made (fs:make-directories $root 448))
          ($path (path:join $root "gateway.json"))
          ($_ (sf:replace $path (json:stringify-python (JsonObject ((JsonPair "agent" "test-agent")
                 (JsonPair "state_directory" $root) (JsonPair "tools" $tools)))) 384 True))
          ($job (proc:spawn ((system:executable) "--no-results" "--lang" "petta" "--profile" "extended" "--import-mode" "ancestor-walk"
                    (path:join (nt:required-env "TEST_REPOSITORY") "scripts/execution_gateway_cetta.metta") "--config" $path)
                  ((lifetime owner) (max-bytes 65536) (timeout-ms 120000) (env (list:append $env (nt:environment $root))))))
          ($ready (ng-fixture:object? (sf:get (ngc:ready $root 300) "value" JsonNull))))
     (if $ready $job (Failed (gateway-not-ready $root)))))
(= (ngc:kill $job) (let* (($_ (proc:cancel $job)) ($_ (proc:await $job))) (proc:close $job)))
(= (ngc:repeat $n) (if (<= $n 0) "" (let $half (ngc:repeat (math:floor (/ $n 2)))
     (str:join "" ($half $half (if (== (% $n 2) 0) "" "x"))))))

!(import! &self (library math))

!(let* (($home (nt:required-env "HOME")) ($root (path:join $home "full"))
        ($job (ngc:start $root (ngc:tools ()) (("METTACLAW_TOOL_STORAGE_RESERVE_BYTES" "9223372036854775807"))))
        ($_ (ngc:submit $root "capture" "large" (JsonObject ((JsonPair "bytes" 200000))) (ngc:soon)))
        ($receipt (ngc:await $root "capture" 1000))
        ($stdout (sf:get (sf:get $receipt "outputs" (JsonObject ())) "stdout" (JsonObject ())))
        ($_ (ngc:kill $job)))
   (nt:require running-out-of-storage-fails-explicitly-and-keeps-the-partial-output
     (and (and (== (sf:get $receipt "state" "") "failed") (== (sf:get $receipt "error" "") "storage-exhausted"))
          (and (== (sf:get $stdout "complete" True) False) (fs:exists (sf:get $stdout "path" ""))))))

!(let* (($home (nt:required-env "HOME")) ($root (path:join $home "credentials"))
        ($made (fs:make-directories $root 448))
        ($token (path:join $root "test-token"))
        ($_ (fs:write $token "synthetic-token-alpha"))
        ($identity (sf:put (gn:fixture-tool "identity" "read" "json") "credential_files"
                     (JsonObject ((JsonPair "TEST_AGENT_TOKEN" $token)))))
        ($job (ngc:start $root (ngc:tools ((JsonPair "identity" $identity))) ()))
        ($listing (json:stringify-python (ngc:call $root "tools" ())))
        ($_ (ngc:submit $root "same-id" "identity" (JsonObject ()) (ngc:soon)))
        ($receipt (ngc:await $root "same-id" 1000))
        ($stored (case (proc:run ("grep" "-rl" "--exclude=test-token" "synthetic-token-alpha" $root) $root
                         (("PATH" "/usr/bin:/bin")) 30000 65536)
                   (((proc:exited 1 $_ $_) none) ($found $found))))
        ($_ (ngc:kill $job)))
   (nt:require discovery-shows-no-command-or-credential-yet-the-credential-reaches-its-tool
     (and (and (not (nt:contains $listing "credential_files")) (not (nt:contains $listing "synthetic-token")))
          (and (not (nt:contains $listing "gateway_tool_native"))
               (and (== (sf:get (sf:get $receipt "result" (JsonObject ())) "digest" "") (str:sha256 "synthetic-token-alpha"))
                    (== $stored none))))))

!(let* (($home (nt:required-env "HOME")) ($root (path:join $home "killed"))
        ($effect (path:join $root "uncertain.txt"))
        ($input (JsonObject ((JsonPair "path" $effect) (JsonPair "delay" 2))))
        ($job (ngc:start $root (ngc:tools ()) ()))
        ($_ (ngc:submit $root "lost-receipt" "write" $input (ngc:soon)))
        ($written (ngc:await-file $effect 500))
        ($_ (ngc:kill $job))
        ($again (ngc:start $root (ngc:tools ()) ()))
        ($reply (sf:get (ngc:submit $root "lost-receipt" "write" $input (ngc:soon)) "value" JsonNull))
        ($_ (ngc:submit $root "after-restart" "echo" "healthy" (ngc:soon)))
        ($healthy (ngc:await $root "after-restart" 1000))
        ($_ (ngc:kill $again)))
   (nt:require a-gateway-killed-during-a-write-leaves-it-uncertain-and-never-replays-it
     (and (and $written (and (== (sf:get $reply "state" "") "uncertain") (== (sf:get $reply "error" "") "gateway-restarted")))
          (and (== (fs:read-text $effect) "effect\n") (== (sf:get $healthy "state" "") "succeeded")))))

!(let* (($home (nt:required-env "HOME")) ($root (path:join $home "deadlines"))
        ($never (path:join $root "not-written.txt"))
        ($job (ngc:start $root (ngc:tools ()) ()))
        ($_ (ngc:submit $root "timeout" "delay" (JsonObject ((JsonPair "seconds" 3))) (+ (system:wall-time) 0.5)))
        ($timed-out (ngc:await $root "timeout" 1000))
        ($_ (ngc:submit $root "blocking" "delay" (JsonObject ((JsonPair "seconds" 1))) (ngc:soon)))
        ($blocking (ngc:await-running $root "blocking" 500))
        ($_ (ngc:submit $root "cancel-before-start" "write" (JsonObject ((JsonPair "path" $never))) (ngc:soon)))
        ($cancel (sf:get (ngc:call $root "cancel" ((JsonPair "id" "cancel-before-start"))) "value" JsonNull))
        ($_ (ngc:submit $root "already-expired" "write" (JsonObject ((JsonPair "path" $never))) (- (system:wall-time) 1)))
        ($expired (ngc:await $root "already-expired" 1000))
        ($finished (ngc:await $root "blocking" 1000))
        ($_ (ngc:kill $job)))
   (nt:require deadlines-and-cancellation-before-start-are-kept
     (and (and (== (sf:get $timed-out "state" "") "failed") (== (sf:get $timed-out "error" "") "deadline"))
          (and (and (== (sf:get $cancel "state" "") "cancelled") (== (sf:get $expired "state" "") "expired"))
               (and (not (fs:exists $never)) (== (sf:get $finished "state" "") "succeeded"))))))

!(let* (($home (nt:required-env "HOME")) ($root (path:join $home "wire"))
        ($job (ngc:start $root (ngc:tools ()) ()))
        ($codes (map-atom ("[]\n" "{}\n" "not-json\n") $line
                  (sf:get (sf:get (ngc:raw $root $line) "error" (JsonObject ())) "code" "")))
        ($_ (ngc:submit $root "after-wire-error" "echo" "fine" (ngc:soon)))
        ($after (ngc:await $root "after-wire-error" 1000))
        ($_ (ngc:kill $job)))
   (nt:require malformed-frames-are-refused-and-the-gateway-serves-on
     (and (== $codes ("invalid-request" "invalid-request" "invalid-request")) (== (sf:get $after "state" "") "succeeded"))))

!(let* (($home (nt:required-env "HOME")) ($root (path:join $home "unrecordable"))
        ($effect (path:join $root "recording-failure.txt"))
        ($input (JsonObject ((JsonPair "path" $effect) (JsonPair "delay" 1))))
        ($job (ngc:start $root (ngc:tools ()) ()))
        ($_ (ngc:submit $root "unrecordable" "write" $input (ngc:soon)))
        ($written (ngc:await-file $effect 500))
        ($queue (path:join $root "queue.db"))
        ($locked (nt:exit-ok (proc:run ("sh" "-c" "find \"$0\" -type f -exec chmod 400 {} + && chmod 500 \"$0\"" $queue) $root
                                       (("PATH" "/usr/bin:/bin")) 30000 4096)))
        ($ended (proc:await $job))
        ($unlocked (nt:exit-ok (proc:run ("sh" "-c" "chmod 700 \"$0\" && find \"$0\" -type f -exec chmod 600 {} +" $queue) $root
                                         (("PATH" "/usr/bin:/bin")) 30000 4096)))
        ($closed (proc:close $job))
        ($again (ngc:start $root (ngc:tools ()) ()))
        ($reply (sf:get (ngc:submit $root "unrecordable" "write" $input (ngc:soon)) "value" JsonNull))
        ($_ (ngc:kill $again)))
   (nt:require an-unrecordable-completion-stops-the-gateway-and-its-write-stays-uncertain
     (and (and $written (case $ended (((proc:result (proc:exited 0) $_ $_ $_ $_) False) ($other True))))
          (and (== (sf:get $reply "state" "") "uncertain") (== (fs:read-text $effect) "effect\n")))))

!(let* (($home (nt:required-env "HOME")) ($root (path:join $home "not-json"))
        ($job (ngc:start $root (ngc:tools ()) ()))
        ($_ (ngc:submit $root "large" "large" (JsonObject ((JsonPair "bytes" 200000))) (ngc:soon)))
        ($receipt (ngc:await $root "large" 1000))
        ($stdout (sf:get (sf:get $receipt "outputs" (JsonObject ())) "stdout" (JsonObject ())))
        ($_ (ngc:kill $job)))
   (nt:require output-that-is-not-the-json-promised-fails-and-is-kept-byte-for-byte
     (and (and (== (sf:get $receipt "state" "") "failed") (== (sf:get $receipt "error" "") "JSONDecodeError"))
          (== (sf:get $stdout "sha256" "") (str:sha256 (ngc:repeat 200000))))))

(= (ngc:read-adapter $repo $home $tool $input $extra)
   (let* (($path (path:join $home (str:concat $tool "-input.json"))) ($_ (fs:write $path $input)))
     (case (proc:run (list:append ((system:executable) "--no-results" "--lang" "petta" "--profile" "extended" "--import-mode" "ancestor-walk"
                                   (path:join $repo "scripts/gateway_read_cetta.metta") $tool $path) $extra)
                     $repo (cons-atom ("METTACLAW_GATEWAY_AGENT" "test-agent") (nt:environment $home)) 60000 65536)
       (((proc:exited $code $out $err) $code) ($other -1)))))
!(let* (($repo (nt:required-env "TEST_REPOSITORY")) ($home (nt:required-env "HOME")))
   (nt:require the-read-adapters-refuse-unknown-tools-extra-input-and-extra-arguments
     (and (and (== (ngc:read-adapter $repo $home "shell" "{\"command\": \"echo forbidden\"}" ()) 2)
               (== (ngc:read-adapter $repo $home "read-lines" "{\"path\": \"run.metta\", \"command\": \"ignored\"}" ()) 2))
          (and (== (ngc:read-adapter $repo $home "vitals" "{}" ("extra")) 2)
               (== (ngc:read-adapter $repo $home "read-lines" "{\"path\": \"run.metta\", \"count\": 2}" ()) 0)))))

; The agent's client, and a client process that exits before its request
; ends: guests importing the client with the gateway's socket and agent.
(= (ngc:client $repo $root $forms)
   (let* (($program (path:join $root "client.metta"))
          ($_ (fs:write $program (str:join "" (cons-atom
                (str:join "" ("!(import! &self " (path:join $repo "src/gateway_client_cetta.metta") ")\n"))
                (map-atom $forms $form (str:join "" ("!(println! (OUT " $form "))\n"))))))))
     (case (proc:run ((system:executable) "--lang" "petta" "--import-mode" "ancestor-walk" $program) $repo
                     (list:append (("METTACLAW_GATEWAY_SOCKET" (path:join $root "gateway.sock")) ("METTACLAW_GATEWAY_AGENT" "test-agent"))
                                  (nt:environment $root)) 60000 1048576)
       (((proc:exited 0 $out $err) (filter-atom (str:split "\n" $out) $line (str:starts-with $line "(OUT ")))
        ($bad (($bad)))))))
!(let* (($repo (nt:required-env "TEST_REPOSITORY")) ($home (nt:required-env "HOME")) ($root (path:join $home "client"))
        ($job (ngc:start $root (ngc:tools ()) ()))
        (($bad-input $bad-seconds $detached)
          (ngc:client $repo $root ("(gateway:start \"bad-args\" \"echo\" \"not json\")"
                                   "(gateway:start \"bad-seconds\" \"echo\" \"{}\" \"soon\")"
                                   "(gateway:start \"detached\" \"delay\" \"{\\\"seconds\\\": 0.3}\")")))
        ($queued (ngc:status $root "bad-args"))
        ($done (ngc:await $root "detached" 1000))
        ($_ (ngc:kill $job)))
   (nt:require the-client-returns-bad-input-as-data-and-a-request-outlives-its-client
     (and (and (nt:contains $bad-input "invalid-request") (nt:contains $bad-seconds "invalid-request"))
          (and (== $queued JsonNull) (and (nt:contains $detached "true") (== (sf:get $done "state" "") "succeeded"))))))

; The named skills through run.sh: the read-lines descriptor the instances
; carry (a legacy Python command line) is bound by the gateway to its native
; read handler, never executed.
!(let* (($repo (nt:required-env "TEST_REPOSITORY")) ($home (nt:required-env "HOME")) ($root (path:join $home "skills"))
        ($read (JsonObject ((JsonPair "command" (JsonArray ("/usr/bin/python3" "-m" "execution_gateway.read_tools" "read-lines")))
                 (JsonPair "cwd" $repo) (JsonPair "effect" "read") (JsonPair "result_format" "json")
                 (JsonPair "environment" (JsonObject ((JsonPair "METTACLAW_GATEWAY_AGENT" "test-agent")))))))
        ($job (ngc:start $root (ngc:tools ((JsonPair "read-lines" $read))) ()))
        ($env (list:append (("CETTA_BIN" (path:join (nt:required-env "NATIVE_TEST_CORE") "cetta"))
                            ("METTACLAW_SKIP_INITIALIZE" "1") ("METTACLAW_SKIP_CONFIG" "1") ("METTACLAW_ENGINE" "cetta")
                            ("METTACLAW_ENGINE_STATE_PATH" (path:join $root "engine")) ("METTACLAW_MODEL_STATE_PATH" (path:join $root "model-state"))
                            ("METTACLAW_GATEWAY_SOCKET" (path:join $root "gateway.sock")) ("METTACLAW_GATEWAY_AGENT" "test-agent"))
                           (nt:environment $root)))
        ($out (case (proc:run ("bash" "./run.sh" "tests/fixtures/gateway_skills_probe.metta") $repo $env 60000 4194304)
                (((proc:exited 0 $o $e) $o) ($bad (repr $bad)))))
        ($receipt (ngc:await $root "skill-read" 1000))
        ($result (sf:get $receipt "result" (JsonObject ())))
        ($_ (ngc:kill $job)))
   (nt:require the-named-gateway-skills-reach-a-read-tool-while-the-turn-goes-on
     (and (and (nt:contains $out "GATEWAY_SKILL_CONTINUES") (not (nt:contains $out "usage: (gateway-start")))
          (and (== (sf:get $receipt "state" "") "succeeded")
               (and (== (sf:get $result "agent" "") "test-agent") (nt:contains (sf:get $result "value" "") "import!"))))))

!(println! UNIT_NATIVE_GATEWAY_CONTRACT_OK)
