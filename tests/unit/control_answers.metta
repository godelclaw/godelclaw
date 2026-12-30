; What a person asks the command service is answered whatever else the service
; has on its hands, and is carried out once: the real program
; (channels/telegram_control_main.metta) against a scripted channel service that
; keeps a queue (tests/fixtures/native_task_peer.c) and a ledger that takes
; connections and never answers. No Python.
!(import! &self ../native_test_support.metta)
!(import! &self ../../src/utils_cetta.metta)

(= (ca:home) (nt:required-env "HOME"))
(= (ca:peer $name) (path:join (path:join (ca:home) "peer") $name))
(= (ca:text $path) (if (fs:exists $path) (fs:read-text $path) ""))
(= (ca:now) (/ (system:monotonic-ns) 1000000))
; A task appears whole, as the service publishes it.
(= (ca:put $folder $id $body)
   (let $_ (fs:write (ca:peer "next") $body)
     (fs:rename (ca:peer "next") (path:join (ca:peer $folder) $id))))
(= (ca:ask $id $name $arguments)
   (ca:put "controls" $id (json-stringify (JsonArray ((JsonString "command") (JsonString $id) (JsonString $name)
                                                      (JsonString $arguments) (JsonString "42.0"))))))
(= (ca:write-to-the-agent $id $text)
   (ca:put "inputs" $id (json-stringify (JsonArray ((JsonString "input") (JsonString "42.0") (JsonString "message") (JsonString "operator")
     (JsonObject ((JsonPair "update_id" (JsonNumber "7"))
                  (JsonPair "message" (JsonObject ((JsonPair "date" (JsonNumber "1790000000")) (JsonPair "text" (JsonString $text))))))))))))
(= (ca:answer $id) (ca:text (path:join (ca:peer "answered") $id)))
; Whether the file is there within so many milliseconds.
(= (ca:comes $path $milliseconds) (ca:comes-by $path (+ (ca:now) $milliseconds)))
(= (ca:comes-by $path $until)
   (if (fs:exists $path) True (if (>= (ca:now) $until) False (let $_ (sleep 0.01) (ca:comes-by $path $until)))))
(= (ca:answered $id $milliseconds) (ca:comes (path:join (ca:peer "answered") $id) $milliseconds))
(= (ca:asked-for-inputs $left)
   (if (nt:contains (ca:text (ca:peer "requests")) (str:from-codepoints (9 49 9))) True
     (if (== $left 0) False (let $_ (sleep 0.05) (ca:asked-for-inputs (- $left 1))))))
(= (ca:lines $path) (filter-atom (str:split "\n" (ca:text $path)) $line (not (== $line ""))))
(= (ca:passed $block) (let $_ (add-atom &self (ca:block-passed $block)) (println! $block)))

!(let* (($home (ca:home)) ($root (system:cwd)) ($env (nt:environment $home)) ($peer (path:join $home "native-task-peer"))
        ($_ (nt:exit-ok (proc:run ("cc" "-std=c11" "-O2" "-Wall" "-Wextra" "-Werror" "tests/fixtures/native_task_peer.c" "-o" $peer)
                                  $root $env 30000 65536)))
        ($_ (fs:make-directories (path:join $home "peer") 448))
        ; This home's own body, and a service manager that takes its time to start it.
        ($_ (fs:make-directories (path:join $home "bin") 448))
        ($body (path:join $home "pettaclaw-godel"))
        ($_ (nt:exit-ok (proc:run ("ln" "-s" $root $body) $root $env 5000 65536)))
        ($manager (path:join $home "bin/systemctl"))
        ($_ (fs:write $manager (str:join "\n" ("#!/bin/sh"
              "echo \"$2\" >> \"$HOME/managed\""
              "[ \"$2\" = start ] || { echo inactive; exit 3; }"
              "sleep \"$(cat \"$HOME/takes\")\"" ""))))
        ($_ (fs:write (path:join $home "takes") "4"))
        ($_ (fs:set-mode $manager 448))
        ($server (proc:spawn ($peer (path:join $home "s") (path:join $home "peer") (path:join $home "l")) ((cwd $root) (env $env) (max-bytes 65536))))
        ($_ (add-atom &self (ca:process $server)))
        ($_ (nt:require the-channel-service-is-there (ca:comes (ca:peer "ready") 10000)))
        ($_ (ca:write-to-the-agent "i01" "a question for the agent"))
        ($settings (("PATH" (str:join ":" ((path:join $home "bin") (system:getenv-or-default "PATH" "/usr/bin:/bin"))))
                    ("HOME" $home) ("LANG" "C.UTF-8") ("LC_ALL" "C.UTF-8") ("METTACLAW_SKIP_INITIALIZE" "1")
                    ("METTACLAW_ENGINE" "cetta") ("METTACLAW_ACTIVE_ENGINE" "cetta") ("METTACLAW_INSTANCE" "pettaclaw-godel")
                    ("METTACLAW_TELEGRAM_SERVICE_SOCKET" (path:join $home "s")) ("METTACLAW_INPUT_LEDGER_SOCKET" (path:join $home "l"))
                    ("METTACLAW_OBSERVED_STRATEGY" "1") ("METTACLAW_INPUT_ACK_SECONDS" "0.1") ("METTACLAW_TELEGRAM_CHAT_ID" "42")
                    ("METTACLAW_ENGINE_STATE_PATH" (path:join $home "state/engine")) ("METTACLAW_LIFECYCLE_PATH" (path:join $home "state/lifecycle.json"))
                    ("METTACLAW_LOOP_MODE_PATH" (path:join $home "state/loop_mode.json"))
                    ("METTACLAW_WAKE_REQUEST_PATH" (path:join $home "state/wake"))))
        ($service (proc:spawn ((path:join (nt:required-env "NATIVE_TEST_CORE") "cetta") "--lang" "petta" "--profile" "extended"
                               "--import-mode" "ancestor-walk" "--quiet" "channels/telegram_control_main.metta")
                              ((cwd $body) (env $settings) (stdout inherit) (stderr inherit))))
        ($_ (add-atom &self (ca:process $service)))
        ($_ (nt:require the-inputs-are-looked-at (ca:asked-for-inputs 400))))
   (ca:passed UNIT_CONTROL_ANSWERS_SETUP_OK))

; The ledger is asked about the message that waits, and is silent. A command that
; comes now is answered all the same.
!(let* (($_ (sleep 0.5))
        ($_ (ca:ask "c01" "/stop" ""))
        ($_ (nt:require stop-is-answered-while-the-ledger-is-silent (ca:answered "c01" 1500)))
        ($_ (nt:require it-has-stopped (nt:contains (ca:answer "c01") "Stopped.")))
        ($_ (nt:require its-latch-is-written (nt:contains (ca:text (path:join (ca:home) "state/lifecycle.json")) "stopped"))))
   (ca:passed UNIT_CONTROL_ANSWERS_SILENT_LEDGER_OK))

; A command that takes long holds up no other, and is begun once, though the
; service shows it until it is answered. A stop asked after a start holds.
(= (ca:starts) (size-atom (filter-atom (ca:lines (path:join (ca:home) "managed")) $word (== $word "start"))))
(= (ca:latch) (ca:text (path:join (ca:home) "state/lifecycle.json")))
!(let* (($_ (ca:ask "c02" "/start" ""))
        ($_ (nt:require the-start-has-begun (ca:comes (path:join (ca:home) "managed") 3000)))
        ($_ (ca:ask "c03" "/activity" ""))
        ($_ (nt:require a-look-does-not-wait-for-it (and (ca:answered "c03" 1500) (== (ca:answer "c02") ""))))
        ($_ (ca:ask "c04" "/stop" ""))
        ($_ (nt:require a-stop-does-not-wait-for-it (and (ca:answered "c04" 2500) (== (ca:answer "c02") ""))))
        ($_ (nt:require the-start-is-answered-in-its-time (ca:answered "c02" 8000)))
        ($_ (nt:require and-says-what-holds (nt:contains (ca:answer "c02") "still disabled")))
        ($_ (nt:require the-start-was-made-once (nt:equal (ca:starts) 1)))
        ($_ (nt:require the-stop-holds (nt:contains (ca:latch) "stopped")))
        ($_ (fs:write (path:join (ca:home) "takes") "0"))
        ($_ (ca:ask "c05" "/start" ""))
        ($_ (nt:require started (and (ca:answered "c05" 3000) (nt:contains (ca:answer "c05") "Started.")))))
   (ca:passed UNIT_CONTROL_ANSWERS_BESIDE_OK))

; An answer the service cannot take is given again; the command is not carried
; out again, and the next one does not wait. This one turns a flag over.
!(let* (($_ (fs:write (ca:peer "refuse") "1"))
        ($_ (ca:ask "c06" "/claude_code_authorization" ""))
        ($_ (ca:ask "c07" "/energy" ""))
        ($_ (nt:require the-next-does-not-wait (and (ca:answered "c07" 800) (== (ca:answer "c06") ""))))
        ($_ (nt:require the-answer-comes-later (ca:answered "c06" 8000)))
        ($_ (nt:require the-first-answer-was-refused (nt:equal (str:trim (ca:text (ca:peer "refuse"))) "0")))
        ($_ (nt:require turned-over-once (nt:equal (ca:text (path:join (ca:home) ".config/pettaclaw/claude_code_authorized")) "1")))
        ($_ (nt:require and-said-so (nt:contains (ca:answer "c06") "ON"))))
   (ca:passed UNIT_CONTROL_ANSWERS_ONCE_OK))

; What changes a setting goes in the order it was asked, and so do its answers:
; the last word holds.
(= (ca:name $n) (str:concat "m" (str:concat (if (< $n 10) "0" "") (repr $n))))
(= (ca:modes $n)
   (if (== $n 0) ()
     (let $_ (ca:modes (- $n 1)) (ca:ask (ca:name $n) "/mode" (if (== (% $n 2) 0) "iter" "default")))))
; The commands whose answers the service was given, in that order.
(= (ca:answers-given)
   (filter-atom (map-atom (ca:lines (ca:peer "requests")) $line (ca:given (str:split (str:from-codepoints (9)) $line)))
     $id (str:starts-with $id "m")))
(= (ca:given $fields) (case $fields ((($at "2" $id $body) $id) ($other ""))))
!(let* (($_ (ca:modes 12))
        ($_ (nt:require all-are-answered (and (ca:answered "m12" 10000) (ca:answered "m11" 100))))
        ($_ (nt:require each-by-its-own-word (and (nt:contains (ca:answer "m11") "alias 'default'") (nt:contains (ca:answer "m12") "'iter'"))))
        ($_ (nt:require in-the-order-asked (nt:equal (ca:answers-given) (map-atom (1 2 3 4 5 6 7 8 9 10 11 12) $n (ca:name $n)))))
        ($_ (ca:ask "m13" "/mode" ""))
        ($_ (nt:require the-last-word-holds (and (ca:answered "m13" 3000) (nt:contains (ca:answer "m13") "iter")))))
   (ca:passed UNIT_CONTROL_ANSWERS_ORDER_OK))

; What is not asked of this service stays for the agent.
!(let* (($_ (ca:ask "c08" "/delete" "42 7"))
        ($_ (ca:ask "c09" "/activity" ""))
        ($_ (nt:require answered-past-it (ca:answered "c09" 1500)))
        ($_ (sleep 0.3))
        ($_ (nt:require the-agent-s-own-command-waits (and (== (ca:answer "c08") "") (fs:exists (path:join (ca:peer "controls") "c08")))))
        ($_ (nt:require the-message-waits (and (== (ca:answer "i01") "") (fs:exists (path:join (ca:peer "inputs") "i01"))))))
   (ca:passed UNIT_CONTROL_ANSWERS_AGENT_S_OWN_OK))

; What is in hand is forgotten once the service no longer shows it, and only
; then: not when the service does not answer.
(= (ca:in-hand-after-a-look $socket)
   (let* (($root (system:cwd)) ($program (path:join (ca:home) "look.metta"))
          ($_ (fs:write $program (str:join "\n" ((str:concat "!(import! &self \"" (str:concat (path:join $root "channels/telegram_control.metta") "\")"))
                "!(add-atom &asked (InHand \"c08\"))" "!(add-atom &asked (InHand \"c10\"))" "!(add-atom &asked (InHand \"c01\"))"
                "!(println! (Looked (tc:look) (sort (collapse (match &asked (InHand $task) $task)))))"))))
          ($env (cons-atom ("METTACLAW_TELEGRAM_SERVICE_SOCKET" $socket) (nt:environment (ca:home)))))
     (str:trim (nt:exit-ok (proc:run ((system:executable) "--lang" "petta" "--profile" "extended" "--import-mode" "ancestor-walk" "--quiet" $program)
                                     $root $env 30000 65536)))))
!(let* (($_ (ca:ask "c10" "/delete" "42 8"))
        ($seen (ca:in-hand-after-a-look (path:join (ca:home) "s"))) ($unseen (ca:in-hand-after-a-look (path:join (ca:home) "none")))
        ($_ (nt:require what-is-gone-is-forgotten (nt:contains $seen "(Looked true (\"c08\" \"c10\"))")))
        ($_ (nt:require silence-forgets-nothing (nt:contains $unseen "(Looked false (\"c01\" \"c08\" \"c10\"))"))))
   (ca:passed UNIT_CONTROL_ANSWERS_FORGETS_OK))

!(collapse (let $process (superpose (collapse (match &self (ca:process $p) $p)))
   (let* (($_ (proc:cancel $process)) ($_ (proc:await $process))) (proc:close $process))))
!(let $blocks (collapse (match &self (ca:block-passed $block) $block))
   (if (== (size-atom $blocks) 7) (println! UNIT_CONTROL_ANSWERS_OK) (println! (UNIT_CONTROL_ANSWERS_INCOMPLETE $blocks))))
