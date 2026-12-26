; The first start, as a new person goes through it: a fresh copy, the engine
; where build_cetta.sh puts it, and run.sh --chat or --task. What is missing is
; said in one sentence; a model named once is the agent's from then on; a task
; whose end has come leaves nothing running; and a checkout has one agent, which
; a second start joins or leaves alone.
!(import! &self ../native_test_support.metta)
!(import! &self (library list))

(= (fs1:root) (path:join (nt:required-env "HOME") "godelclaw"))
(= (fs1:shell $script $arguments) (nt:exit-ok (proc:run (list:append ("sh" "-c" $script "sh") $arguments) "/" inherit 60000 65536)))
(= (fs1:environment $more)
   (let* (($home (nt:required-env "HOME")) ($state (path:join $home "s")))
     (list:append (("HOME" $home) ("PATH" "/usr/bin:/bin") ("LANG" "C.UTF-8") ("USER" "somebody") ("XDG_STATE_HOME" $state)) $more)))
; Everything a line of shell says in the fresh copy.
(= (fs1:run-shell $script)
   (case (proc:run ("bash" "-c" (str:concat "exec 2>&1; " $script)) (fs1:root) (fs1:environment (("DEEPSEEK_API_KEY" "none") ("DEEPSEEK_BASE_URL" "http://127.0.0.1:9") ("TERM" "xterm-256color"))) 60000 65536)
     (((proc:exited $code $out $err) $out) ($other (repr $other)))))
; What run.sh answers: (exit code, what it printed, what it complained of).
(= (fs1:run $arguments $environment)
   (case (proc:run (list:append ("bash" "./run.sh") $arguments) (fs1:root) (fs1:environment $environment) 90000 65536)
     (((proc:exited $code $out $err) ($code $out $err)) ($other (let $_ (println! (FIRST_START $other)) (-1 "" ""))))))
(= (fs1:says? ($code $out $err) $expected $words) (if (and (== $code $expected) (nt:contains $err $words)) True (let $_ (println! (SAID $code $out $err)) False)))

!(let* (($root (fs1:root)) ($repository (nt:required-env "TEST_REPOSITORY")) ($engine (nt:required-env "NATIVE_TEST_CORE"))
        ($_ (fs1:shell "mkdir -p \"$2\" && tar -C \"$1\" --exclude=./.git --exclude=./.runtime --exclude=./.build --exclude=./tests --exclude=./memory --exclude=./.env --exclude=./config/local.toml --exclude=./config/secrets.env -cf - . | tar -C \"$2\" -xf -" ($repository $root)))
        ($_ (fs:write (path:join $root "task.md") "Say hello.\n"))
        ($_ (nt:require without-a-task-the-usage-is-shown (fs1:says? (fs1:run ("--task") ()) 2 "usage: run.sh --chat | --task FILE")))
        ($_ (nt:require help-needs-neither-an-engine-nor-a-model
              (and (case (fs1:run ("--help") ()) (((0 $usage "") (nt:contains $usage "--until")) ($error False)))
                   (case (fs1:run ("--mode" "default" "--help") ()) (((0 $modes "") (nt:contains $modes "--task")) ($bad False))))))
        ($_ (nt:require without-an-engine-it-says-how-to-build-one (fs1:says? (fs1:run ("--chat") ()) 1 "build it with ./scripts/build_cetta.sh")))
        ($_ (fs1:shell "mkdir -p \"$2/.runtime\" && ln -s \"$1\" \"$2/.runtime/cetta\"" ($engine $root)))
        ($_ (nt:require without-a-key-it-names-the-key
              (and (fs1:says? (fs1:run ("--task" "task.md" "--model" "kimi:k3.1-pro") ()) 1 "The model kimi:k3.1-pro needs KIMI_API_KEY")
                   (fs1:says? (fs1:run ("--chat" "--model" "deepseek:deepseek-flash") ()) 1 "The model deepseek:deepseek-flash needs DEEPSEEK_API_KEY"))))
        ($_ (nt:require the-model-named-last-stays-the-agents
              (and (fs1:says? (fs1:run ("--chat") ()) 1 "The model deepseek:deepseek-flash needs DEEPSEEK_API_KEY")
                   (== (size-atom (filter-atom (str:split "\n" (fs:read-text (path:join $root "memory/persistent.metta"))) $line (str:starts-with $line "(active-model"))) 1))))
        (($code $out $err) (fs1:run ("--task" "task.md" "--until" "true") (("DEEPSEEK_API_KEY" "none") ("DEEPSEEK_BASE_URL" "http://127.0.0.1:9"))))
        ($left (nt:leaked-processes-under $root))
        ($_ (nt:require a-task-that-is-done-ends-everything
              (if (and (and (== $code 0) (== $left ())) (nt:contains $out "The agent is at work with deepseek:deepseek-flash")) True (let $_ (println! (TASK $code $out $err $left)) False))))
        ($_ (fs:write (path:join $root "config/secrets.env") "DEEPSEEK_API_KEY=none\n"))
        ($_ (nt:require the-key-in-the-private-file-is-enough
              (case (fs1:run ("--task" "task.md" "--until" "true") (("DEEPSEEK_BASE_URL" "http://127.0.0.1:9"))) (((0 $said $complaint) True) ($answer (let $_ (println! (KEY_IN_FILE $answer)) False))))))
        ; A task is at work; another is turned away, and a chat joins it and leaves it working.
        ($together (fs1:run-shell "./run.sh --task task.md --until 'test -e end' & sleep 3; ./run.sh --task task.md; echo another: $?; (sleep 4; printf '\\004') | script -qec './run.sh --chat' /dev/null; kill -0 $! && echo still at work; touch end; wait $!; echo ended: $?"))
        ($_ (nt:require a-checkout-has-one-agent
              (if (and (nt:contains $together "already at work in this checkout") (nt:contains $together "another: 1")) True (let $_ (println! (TOGETHER $together)) False))))
        ($_ (nt:require a-chat-joins-the-agent-at-work
              (if (and (nt:contains $together "The agent goes on working.") (and (nt:contains $together "still at work") (nt:contains $together "ended: 0"))) True (let $_ (println! (JOINED $together)) False))))
        ; An engine that is itself started by a script: what the script started ends as well.
        ($_ (fs1:shell "rm \"$2/.runtime/cetta\" && mkdir \"$2/.runtime/cetta\" && ln -s \"$1\"/* \"$2/.runtime/cetta/\" && rm \"$2/.runtime/cetta/cetta\" && printf '#!/bin/sh\\n\"%s/cetta\" \"$@\"\\nexit $?\\n' \"$1\" > \"$2/.runtime/cetta/cetta\" && chmod 755 \"$2/.runtime/cetta/cetta\"" ($engine $root)))
        ($_ (fs1:run ("--task" "task.md" "--until" "sleep 3") (("DEEPSEEK_API_KEY" "none") ("DEEPSEEK_BASE_URL" "http://127.0.0.1:9"))))
        ($started (nt:leaked-processes-under $root))
        ($_ (nt:require what-the-agent-started-ends-with-it (if (== $started ()) True (let $_ (println! (STILL_RUNNING $started)) False))))
        ($_ (nt:all-ran 10)))
   (println! UNIT_FIRST_START_OK))
