; Run from outside the installation. Two projects named 'demo' get the
; same tool call. Neither a result in the wrong directory nor the other
; conversation can satisfy the test.
!(import! &self ../native_test_support.metta)
!(import! &self ../provider_native_qualification.metta)
!(import! &self (library list))

; Model discovery may also send GET /models. Only inference uses a turn.
(= (project:posts $dir)
   (filter-atom (sort-atom (fs:entries $dir)) $name
     (and (str:ends-with $name ".headers")
          (str:starts-with (fs:read-text (nt:join $dir $name)) "POST "))))
(= (project:trial $dir $side $mode $label $foreign)
   (let* (($repo (nt:required-env "TEST_REPOSITORY")) ($core (nt:required-env "NATIVE_TEST_CORE"))
          ($project (nt:join (nt:join $dir $side) "demo"))
          ($_ (fs:make-directories $project 448))
          ($_ (fs:write (nt:join $project "instructions") $label))
          ($_ (fs:write (nt:join $project "expected") $label))
          ($url (format-args "http://127.0.0.1:{}/v1" ((nq:read-number (nt:join $dir "port")))))
          ($environment (list:append
             (("CETTA_BIN" (nt:join $core "cetta")) ("XDG_RUNTIME_DIR" $dir)
              ("KIMI_API_KEY" "fixture") ("KIMI_BASE_URL" $url))
             (nt:environment $dir)))
          ($args (list:append ("bash" (nt:join $repo "run.sh"))
                  (list:append $mode ("--task" "instructions" "--until"
                                     "if test -f writing; then touch early; fi; cmp -s expected proof"
                                     "--model" "kimi:fixture" "--max-calls" "1"))))
          ($result (proc:run $args $project $environment 90000 65536))
          ($_ (nt:require ($mode $side committed-before-check) (not (fs:exists (nt:join $project "early")))))
          ($request (car-atom (list:reverse (project:posts $dir))))
          ($body (fs:read-text (nt:join $dir (str:concat (car-atom (str:split "." $request)) ".body")))))
     (nt:require ($mode $side project-task)
       (and (nt:contains (nt:exit-ok $result) "Task verified")
         (and (== (fs:read-text (nt:join $project "proof")) $label)
           (and (and (nt:contains $body $project) (nt:contains $body $label))
                (not (nt:contains $body $foreign))))))))

!(let* (($dir (nt:required-env "HOME"))
        ($_ (fs:write (nt:join $dir "status") "200"))
        ($_ (fs:write (nt:join $dir "delay-ms") "0"))
        ($_ (fs:write (nt:join $dir "response.body")
           "{\"id\":\"reply\",\"status\":\"completed\",\"output\":[{\"type\":\"function_call\",\"status\":\"completed\",\"id\":\"fc1\",\"call_id\":\"one\",\"name\":\"shell\",\"arguments\":\"{\\\"cmd\\\":\\\"cp expected proof\\\"}\"}],\"usage\":{\"input_tokens\":1,\"output_tokens\":1}}"))
        ($peer (proc:spawn ((nt:required-env "NATIVE_CORE_PEER_HTTP") $dir)
                 ((cwd $dir) (env (nt:environment $dir)) (lifetime owner) (max-bytes 4096))))
        ($_ (nq:wait-file $peer (nt:join $dir "port") 300))
        ($_ (project:trial $dir "a" ("--mode" "iter") "first-marker" "second-marker"))
        ($_ (project:trial $dir "b" ("--mode" "iter") "second-marker" "first-marker"))
        ; A correct but provisional file used to pass the external poll
        ; before the shell finished. Record any such overlapping check.
        ($_ (fs:write (nt:join $dir "response.body")
           "{\"id\":\"reply\",\"status\":\"completed\",\"output\":[{\"type\":\"function_call\",\"status\":\"completed\",\"id\":\"fc2\",\"call_id\":\"two\",\"name\":\"shell\",\"arguments\":\"{\\\"command\\\":\\\"touch writing; cp expected proof; sleep 2.2; rm writing\\\"}\"}],\"usage\":{\"input_tokens\":1,\"output_tokens\":1}}"))
        ($_ (project:trial $dir "c" () "third-marker" "first-marker"))
        ($_ (proc:cancel $peer)) ($_ (proc:await $peer)) ($_ (proc:close $peer)))
   (nt:require one-admission-per-project (== (size-atom (project:posts $dir)) 3)))
!(nt:all-ran 7)
!(println! UNIT_PROJECT_TASK_OK)
