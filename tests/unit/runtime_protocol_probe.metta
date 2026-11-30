!(import! &self ../native_test_support.metta)
!(import! &self (library list))

(= (rpt:home) (nt:required-env "HOME"))
(= (rpt:file $name) (path:join (rpt:home) $name))
(= (rpt:source $name) (path:join (nt:required-env "TEST_REPOSITORY") $name))
(= (rpt:env) (cons-atom ("TMPDIR" (rpt:home)) (nt:environment (rpt:home))))
(= (rpt:process $argv $env) (proc:run $argv (rpt:home) $env 30000 65536))
(= (rpt:compile $source $output)
   (nt:exit-ok (rpt:process ("cc" "-std=c11" "-Wall" "-Wextra" "-Werror" "-O2"
                              (rpt:source $source) "-o" $output) (rpt:env))))
(= (rpt:command $args $helper)
   (let* (($engine (path:join (nt:required-env "NATIVE_TEST_CORE") "cetta"))
          ($argv (list:append ($engine "--no-results" "--lang" "petta" "--profile" "extended"
                      "--import-mode" "ancestor-walk" (rpt:source "scripts/runtime_protocol_probe_cetta.metta")) $args))
          ($env (if (== $helper "") (rpt:env) (cons-atom ("GODELCLAW_NATIVE_PROBE_IO" $helper) (rpt:env)))))
     (rpt:process $argv $env)))
(= (rpt:error? $result $exit $text)
   (case $result
     (((proc:exited $exit "" $error) (nt:contains $error $text))
      ($bad False))))
(= (rpt:wait-contents $file $text $remaining)
   (if (== (fs:read-text $file) $text) True
     (if (<= $remaining 0) False
       (progn (host:wait () 20) (rpt:wait-contents $file $text (- $remaining 1))))))
(= (rpt:wait-file $file $remaining)
   (if (fs:exists $file) True
     (if (<= $remaining 0) False
       (progn (host:wait () 20) (rpt:wait-file $file (- $remaining 1))))))
(= (rpt:record $body) (fs:write (rpt:file "telegram/raw-reply") $body))
(= (rpt:telegram $helper) (rpt:command ("--telegram" (rpt:file "peer.sock")) $helper))

!(let* (($helper (rpt:file "native-probe-io"))
        ($peer (rpt:file "native-cwp-peer"))
        ($_ (rpt:compile "scripts/native_probe_io.c" $helper))
        ($_ (rpt:compile "tests/fixtures/native_cwp_peer.c" $peer))
        ($_ (fs:make-directories (rpt:file "telegram") 448))
        ($cwp (proc:spawn ($peer (rpt:file "peer.sock") (rpt:file "telegram") "raw")
                       ((env (rpt:env)) (lifetime owner))))
        ($_ (nt:require telegram-fixture-started (rpt:wait-file (rpt:file "telegram/ready") 100)))
        ($_ (rpt:record "CWP1@\u0000"))
        ($idle (nt:exit-ok (rpt:telegram "")))
        ($_ (nt:require valid-idle-response (== $idle "{\"telegram\": [{\"ready\": true, \"pending\": false}], \"gateways\": []}\n")))
        ($block (str:join "" (list:repeat 1024 "x")))
        ($_ (rpt:record (str:concat "CWP1A\u0000" (str:join "" (list:repeat 128 $block)))))
        ($pending (nt:exit-ok (rpt:telegram $helper)))
        ($_ (nt:require pending-observation-with-more-than-128-kib
              (== $pending "{\"telegram\": [{\"ready\": true, \"pending\": true}], \"gateways\": []}\n")))
        ($_ (nt:require quiet-close-without-cwp-ack
              (rpt:wait-contents (rpt:file "telegram/observations") "6\tclosed\n131078\tclosed\n" 100)))
        ($_ (rpt:record "CWP1G\u0000"))
        ($_ (nt:require unavailable-code-is-refused (rpt:error? (rpt:telegram $helper) 1 "invalid task or idle")))
        ($_ (rpt:record "CWP1A\u0005"))
        ($_ (nt:require truncated-task-name-is-refused (rpt:error? (rpt:telegram $helper) 1 "invalid task or idle")))
        ($_ (rpt:record "invalid"))
        ($_ (nt:require invalid-magic-is-refused (rpt:error? (rpt:telegram $helper) 1 "invalid task or idle")))
        ($_ (rpt:record "BAD1@\u0000"))
        ($_ (nt:require plausible-kind-without-cwp-magic-is-refused
              (rpt:error? (rpt:telegram $helper) 1 "invalid task or idle")))
        ($_ (nt:require sends-only-one-empty-next-request-per-observation
              (== (fs:read-text (rpt:file "telegram/requests"))
                  "1\t\t\n1\t\t\n1\t\t\n1\t\t\n1\t\t\n1\t\t\n")))
        ($_ (proc:cancel $cwp)) ($_ (proc:await $cwp)) ($_ (proc:close $cwp))
        ($_ (nt:require disconnected-peer-is-not-readiness
              (rpt:error? (rpt:command ("--telegram" (rpt:file "missing.sock")) $helper) 1 "could not read a complete reply")))
        ($_ (fs:make-directories (rpt:file "gateway") 448))
        ($_ (fs:write (rpt:file "gateway/reply") "{\"agent\":\"probe\",\"value\":{\"read\":{},\"status\":{}}}\n"))
        ($gateway (proc:spawn ((nt:required-env "NATIVE_CORE_PEER") "unix" (rpt:file "gateway"))
                           ((env (rpt:env)) (lifetime owner))))
        ($socket (rpt:file "gateway/socket"))
        ($_ (nt:require stream-fixture-started (rpt:wait-file $socket 100)))
        ($ok (nt:exit-ok (rpt:command ("--gateway" $socket "probe" "--gateway" $socket "probe") $helper)))
        ($_ (nt:require repeated-discovery-keeps-tool-counts
              (== $ok "{\"telegram\": [], \"gateways\": [{\"ready\": true, \"tools\": 2}, {\"ready\": true, \"tools\": 2}]}\n")))
        ($_ (fs:write (rpt:file "gateway/reply") "{\"agent\":\"probe\",\"value\":[]}\n"))
        ($_ (nt:require discovery-requires-object
              (rpt:error? (rpt:command ("--gateway" $socket "probe") $helper) 1 "did not return an object")))
        ($_ (fs:write (rpt:file "gateway/reply") "{\"agent\":\"other\",\"value\":{}}\n"))
        ($_ (nt:require discovery-keeps-agent-scope
              (rpt:error? (rpt:command ("--gateway" $socket "probe") $helper) 1 "another agent")))
        ($_ (proc:cancel $gateway)) ($_ (proc:await $gateway)) ($_ (proc:close $gateway))
        ($_ (nt:require empty-probe-needs-no-compiler-or-peer
              (== (nt:exit-ok (rpt:command () "")) "{\"telegram\": [], \"gateways\": []}\n")))
        ($_ (nt:require missing-gateway-agent-is-usage-error
              (rpt:error? (rpt:command ("--gateway" $socket) $helper) 2 "--gateway SOCKET AGENT")))
        ($_ (nt:all-ran 16)))
   (println! UNIT_RUNTIME_PROTOCOL_PROBE_OK))
