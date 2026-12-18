; The first start, as a new person goes through it: a fresh copy, the engine
; where build_cetta.sh puts it, and run.sh --chat or --task. What is missing is
; said in one sentence; a model named once is the agent's from then on; and a
; task whose end has come leaves nothing running.
!(import! &self ../native_test_support.metta)
!(import! &self (library list))

(= (fs1:root) (path:join (nt:required-env "HOME") "godelclaw"))
(= (fs1:shell $script $arguments) (nt:exit-ok (proc:run (list:append ("sh" "-c" $script "sh") $arguments) "/" inherit 60000 65536)))
(= (fs1:environment $more)
   (let* (($home (nt:required-env "HOME")) ($state (path:join $home "s")))
     (list:append (("HOME" $home) ("PATH" "/usr/bin:/bin") ("LANG" "C.UTF-8") ("USER" "somebody") ("XDG_STATE_HOME" $state)) $more)))
; What run.sh answers: (exit code, what it printed, what it complained of).
(= (fs1:run $arguments $environment)
   (case (proc:run (list:append ("bash" "./run.sh") $arguments) (fs1:root) (fs1:environment $environment) 90000 65536)
     (((proc:exited $code $out $err) ($code $out $err)) ($other (let $_ (println! (FIRST_START $other)) (-1 "" ""))))))
(= (fs1:says? ($code $out $err) $expected $words) (if (and (== $code $expected) (nt:contains $err $words)) True (let $_ (println! (SAID $code $out $err)) False)))

!(let* (($root (fs1:root)) ($repository (nt:required-env "TEST_REPOSITORY")) ($engine (nt:required-env "NATIVE_TEST_CORE"))
        ($_ (fs1:shell "mkdir -p \"$2\" && tar -C \"$1\" --exclude=./.git --exclude=./.runtime --exclude=./.build --exclude=./tests --exclude=./memory --exclude=./.env --exclude=./config/local.toml --exclude=./config/secrets.env -cf - . | tar -C \"$2\" -xf -" ($repository $root)))
        ($_ (fs:write (path:join $root "task.md") "Say hello.\n"))
        ($_ (nt:require without-a-task-the-usage-is-shown (fs1:says? (fs1:run ("--task") ()) 2 "usage: run.sh --chat | --task FILE")))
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
        ($_ (nt:all-ran 5)))
   (println! UNIT_FIRST_START_OK))
