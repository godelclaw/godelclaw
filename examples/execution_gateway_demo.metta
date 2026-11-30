; Measure two private local gateways using the deployed wire protocol.
!(import! &self ../src/line_rpc_cetta.metta)
!(import! &self ../src/state_file_cetta.metta)
!(import! &self (library host_io))
!(import! &self (library proc))

(= (gd:root) (path:dirname (system:entry-directory)))
(= (gd:env $home) (("HOME" $home) ("PATH" "/usr/bin:/bin") ("LANG" "C.UTF-8")))
(= (gd:argv $entry)
   ((system:executable) "--no-results" "--lang" "petta" "--profile" "extended"
    "--import-mode" "ancestor-walk" (path:join (gd:root) $entry)))

(= (gd:tool $argv)
   (JsonObject ((JsonPair "command" (JsonArray $argv))
                (JsonPair "effect" "read") (JsonPair "result_format" "json"))))

(= (gd:start $home $agent)
   (let* (($dir (path:join $home $agent))
          ($_ (fs:make-directories $dir 448))
          ($tool (gd:argv "tests/fixtures/gateway_tool_native.metta"))
          ($config (JsonObject ((JsonPair "agent" $agent) (JsonPair "state_directory" $dir)
            (JsonPair "tools" (JsonObject
              ((JsonPair "echo" (gd:tool (list:append $tool ("echo"))))
               (JsonPair "delay" (gd:tool (list:append $tool ("delay"))))
               (JsonPair "crash" (gd:tool ("/bin/sh" "-c" "kill -KILL \"$$\"")))))))))
          ($file (path:join $dir "gateway.json"))
          (True (sf:replace $file (sf:python-json $config) 384 True))
          ($entry (gd:argv "scripts/execution_gateway_cetta.metta"))
          ($argv (list:append $entry ("--config" $file)))
          ($env (gd:env $dir))
          ($job (proc:spawn $argv ((env $env) (cwd $dir) (lifetime owner) (max-bytes 65536)))))
     (GdGateway $agent $dir $job)))

(= (gd:stop (GdGateway $_ $_ $job))
   (let* (($_ (proc:cancel $job)) ($_ (proc:await $job))) (proc:close $job)))

(= (gd:call (GdGateway $agent $dir $_) $op $fields)
   (let* (($endpoint (str:concat "unix://" (path:join $dir "gateway.sock")))
          ($msg (JsonObject (list:append
                    ((JsonPair "version" 1) (JsonPair "agent" $agent) (JsonPair "operation" $op)) $fields)))
          ($wire (str:concat (json:stringify-python $msg) "\n")))
     (case (rpc:line $endpoint $wire 1000 1048576)
       (((RpcReplyV1 $text)
         (let $reply (json:parse $text)
           (if (== (sf:get $reply "agent" "") $agent) (sf:get $reply "value" JsonNull) JsonNull)))
        ($bad JsonNull)))))

(= (gd:ready $gateway $until)
   (case (gd:call $gateway "tools" ())
     (((JsonObject $_) True)
      ($other (if (>= (system:monotonic-ns) $until) False
                (progn (host:wait () 10) (gd:ready $gateway $until)))))))

(= (gd:submit $gateway $id $tool $input)
   (gd:call $gateway "submit" ((JsonPair "request" (JsonObject
      ((JsonPair "id" $id) (JsonPair "tool" $tool) (JsonPair "arguments" (JsonArray ()))
       (JsonPair "input" $input) (JsonPair "deadline" (+ (system:wall-time) 10))))))))
(= (gd:status $gateway $id)
   (sf:get (gd:call $gateway "status" ((JsonPair "id" $id))) "state" "unavailable"))
(= (gd:busy? $state)
   (or (== $state "queued") (== $state "running")))
(: gd:checked (-> %Undefined% %Undefined% Atom %Undefined%))
(= (gd:checked $condition $message $next)
   (if $condition (eval $next) (GdFailed $message)))
(= (gd:await $gateway $id $until)
   (let $state (gd:status $gateway $id)
     (if (and (gd:busy? $state) (< (system:monotonic-ns) $until))
       (progn (host:wait () 5) (gd:await $gateway $id $until))
       $state)))
(= (gd:deadline) (+ (system:monotonic-ns) 5000000000))

(= (gd:poll $alpha $remaining $times)
   (if (== $remaining 0) (GdSamples (list:sort-numbers $times))
     (let* (($before (system:monotonic-ns))
            ($state (gd:status $alpha "slow"))
            ($elapsed (- (system:monotonic-ns) $before)))
       (gd:checked (gd:busy? $state) "The slow job settled during the status samples."
         (gd:poll $alpha (- $remaining 1) (cons-atom $elapsed $times))))))
(= (gd:ms $ns) (/ (math:round (/ $ns 10000.0)) 100.0))
(= (gd:active-pid (GdGateway $agent $dir $job))
   (let $ready (sf:native-object (path:join $dir "gateway-native-ready.json"))
     (if (and (== (proc:status $job) proc:pending) (== (sf:get $ready "agent" "") $agent))
       (sf:get $ready "pid" 0) 0)))

(= (gd:recovery $alpha $submission $latencies $other)
   (let $_ (gd:submit $alpha "crash" "crash" JsonNull)
     (gd:checked (== (gd:await $alpha "crash" (gd:deadline)) "failed") "The tool crash produced no failed receipt."
       (let $_ (gd:submit $alpha "after-crash" "echo" "still usable")
         (gd:checked (== (gd:await $alpha "after-crash" (gd:deadline)) "succeeded")
           "The first gateway did not recover after the crash."
           (JsonObject ((JsonPair "slow_tool_seconds" 1)
             (JsonPair "submission_ms" (gd:ms $submission))
             (JsonPair "status_median_ms" (gd:ms (index-atom $latencies 12)))
             (JsonPair "status_max_ms" (gd:ms (index-atom $latencies 24)))
             (JsonPair "other_agent_completion_ms" (gd:ms $other))
             (JsonPair "tool_crash_contained" True))))))))

(= (gd:independent $alpha $beta $submission $latencies)
   (let* (($other-before (system:monotonic-ns))
          ($_ (gd:submit $beta "independent" "echo" "not blocked")))
     (gd:checked (== (gd:await $beta "independent" (gd:deadline)) "succeeded")
       "The second gateway did not finish the request."
       (let $other (- (system:monotonic-ns) $other-before)
         (gd:checked (gd:busy? (gd:status $alpha "slow")) "The second gateway completed after the slow job."
           (gd:checked (== (gd:await $alpha "slow" (gd:deadline)) "succeeded")
             "The slow job did not succeed." (gd:recovery $alpha $submission $latencies $other)))))))

(= (gd:measure $alpha $beta)
   (gd:checked (gd:ready $alpha (gd:deadline)) "The first gateway failed to start."
     (gd:checked (gd:ready $beta (gd:deadline)) "The second gateway failed to start."
       (let* (($first (gd:active-pid $alpha)) ($second (gd:active-pid $beta)))
         (gd:checked (and (> $first 0) (and (> $second 0) (!= $first $second)))
           "The two endpoints must have separate live owners."
           (let* (($submit-before (system:monotonic-ns))
                  ($_ (gd:submit $alpha "slow" "delay" (JsonObject ((JsonPair "seconds" 1)))))
                  ($submission (- (system:monotonic-ns) $submit-before)))
             (case (gd:poll $alpha 25 ())
               (((GdSamples $latencies) (gd:independent $alpha $beta $submission $latencies))
                ($failed $failed)))))))))

(= (gd:experiment $home)
   (let* (($alpha (gd:start $home "alpha"))
          ($result (collapse (catch (let* (($beta (gd:start $home "beta"))
                     ($measured (collapse (catch (gd:measure $alpha $beta))))
                     ($_ (gd:stop $beta))) (superpose $measured)))))
          ($_ (gd:stop $alpha)))
     (superpose $result)))

(= (gd:main)
   (case (proc:run ("mktemp" "-d" "-t" "gateway-demo.XXXXXX") (gd:root)
                   inherit 3000 4096)
     (((proc:exited 0 $out $_)
       (let* (($home (str:trim $out))
              ($answers (collapse (catch (gd:experiment $home))))
              ($removed (proc:run ("rm" "-rf" "--" $home) (gd:root) (gd:env (gd:root)) 3000 4096)))
         (case ($answers $removed)
           (((((JsonObject $pairs)) (proc:exited 0 $_out $_err))
             (let $_ (system:write stdout (sf:python-json (JsonObject $pairs))) 0))
            ((((GdFailed $message)) (proc:exited 0 $_out $_err))
             (let $_ (system:write stderr (str:concat $message "\n")) 1))
            ($failed (let $_ (system:write stderr "Gateway demo did not complete.\n") 1))))))
      ($bad (let $_ (system:write stderr "Could not create an isolated gateway directory.\n") 1)))))

!(system:exit (gd:main))
