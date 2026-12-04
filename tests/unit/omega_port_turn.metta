; Upstream Omega (modes/omega/port/upstream) on the port: staged, booted and answered by
; tests/omega_turn's mocks, with a live memory.  Each scenario's log must be the one the
; real Omega wrote for it under PeTTa, CPython and Chroma (omega_port_turn_oracle.metta):
; sending, files, shell, MeTTa evaluation, malformed calls, remembering and recalling;
; when the loop asks the model again, rests and wakes; a provider that fails; histories
; and results cut to their limits; skills, prompts and listeners added at start; and a
; restart with what the last run left; a lookup that fails; and a workflow loaded, used and unloaded.
!(import! &self ../omega_port_store.metta)
!(import! &self (library re))
!(import! &self (library json))
!(import! &self omega_port_turn_oracle.metta)

(= (opu:run $argv $cwd $env)
   (let $run (proc:run $argv $cwd $env 120000 0 "merged")
     (case $run (((proc:exited $code $out $err) $out) ($failed (repr $failed))))))
(= (opu:engine $program $arguments)
   (list:append ((system:executable) "--lang" "petta" "--profile" "extended" "--import-mode" "ancestor-walk" "--quiet" $program)
                $arguments))

; ---------------------------------------------------------------- the embedder
; The memory embeds the two remembered texts, then the question, in that order.
(= (opu:texts) ("The user drinks jasmine tea." "The user's cat is called \"Mňau\"." "beverage"))
(= (opu:answers $directory $texts $number)
   (if (== $texts ()) ok
     (let* (($numbers (map-atom (opm:numbers (car-atom $texts) 8) $n (str:number->string $n)))
            ($body (str:join "" ("{\"protocol\":\"fixture-v1\",\"dim\":8,\"embeddings\":[[" (str:join "," $numbers) "]]}")))
            ($_ (fs:write (path:join $directory (str:join "" ("response-" (str:number->string $number) ".body"))) $body)))
       (opu:answers $directory (cdr-atom $texts) (+ $number 1)))))
(= (opu:peer $directory)
   (let* (($_ (fs:make-directories $directory 448))
          ($_ (fs:write (path:join $directory "delay-ms") "0"))
          ($_ (fs:write (path:join $directory "status") "200"))
          ($_ (fs:write (path:join $directory "response.body") "{}"))
          ($_ (opu:answers $directory (opu:texts) 1))
          ($_ (proc:spawn ((nt:required-env "NATIVE_TEST_HTTP_FIXTURE") $directory) ((max-bytes 65536) (lifetime owner))))
          ($_ (nt:require embedder-ready (opm:wait-file (path:join $directory "port") 200))))
     (str:concat "http://127.0.0.1:" (str:trim (fs:read-text (path:join $directory "port"))))))

; ---------------------------------------------------------------- the staged tree
(= (opu:stage $staged)
   (let* (($_ (fs:make-directories (path:dirname $staged) 493))
          ($_ (opu:run (opu:engine "modes/omega/port/stage.metta" ("modes/omega/port/upstream" $staged)) "." inherit))
          ($library (path:join $staged "lib_omega.metta"))
          ($mocks (str:join "" ("\n!(import! &self " (system:cwd) "/tests/omega_turn/mocks)\n")))
          ($_ (fs:write $library (str:concat (fs:read-text $library) $mocks))))
     (opu:run ("cp" "tests/omega_turn/plugins.yaml" (path:join $staged "config/plugins.yaml")) "." inherit)))

; ---------------------------------------------------------------- the log
; An exception is reduced to its class: upstream shows its objects' addresses, the port its
; message.  A quote is written _quote_ in the history.
(= (opu:raised $before $after)
   (re:compile (str:join "" ("\\(" $before (str:join "(?:\\\\*\"|_quote_)" ("\\(PyExc " "([A-Za-z]+)" " " ".*?" "\\)")) $after "\\)"))))
!(bind! &raised (new-state ((opu:raised "Error " " raise") (opu:raised "raise " ""))))
(= (opu:exceptions $line)
   (let* ((($error $pair) (get-state &raised)) ($shown "(Error {$1})") ($paired "({$1})") ($once (re:replace-template $error $line $shown)))
     (re:replace-template $pair $once $paired)))
(= (opu:normal $line $staged)
   (let* (($pathless (str:join "{omega}" (str:split $staged (opu:exceptions $line))))
          ($dateless (re:replace-literal (re:compile "[0-9]{4}-[0-9]{2}-[0-9]{2} [0-9]{2}:[0-9]{2}:[0-9]{2}") $pathless "{time}"))
          ; a history cut short may start at a time of day
          ($timeless (re:replace-literal (re:compile "HISTORY: [0-9]{2}:[0-9]{2}:[0-9]{2}") $dateless "HISTORY: {time}"))
          ($parts (str:split "tools=[LLMTool[" $timeless)))
     (if (== (cdr-atom $parts) ()) $timeless
       (let* (($tools (map-atom (str:split ", LLMTool[" (car-atom (cdr-atom $parts))) $tool (str:strip-python $tool ")]")))
              ($sorted (list:sort-by opu:text-before $tools)))
         (str:join "" ((car-atom $parts) "tools=[LLMTool[" (str:join ", " $sorted)))))))
(= (opu:text-before $a $b) (<= (str:compare $a $b) 0))
(= (opu:check $scenario $lines $staged $number)
   (if (== $lines ()) ()
     (let* (($text (opu:normal (car-atom $lines) $staged))
            ($digest (str:byte-slice (py.sha256-hex $text) 0 16))
            ($wanted (collapse (match &self (OracleTurn $scenario $number $start $length $hash) ($start $length $hash))))
            ($rest (opu:check $scenario (cdr-atom $lines) $staged (+ $number 1))))
       (if (== $wanted (((str:char-slice $text 0 (if (< (str:char-length $text) 100) (str:char-length $text) 100))
                         (str:char-length $text) $digest)))
           (cons-atom ok $rest)
           (cons-atom (line $number $wanted (str:char-slice $text 0 (if (< (str:char-length $text) 300) (str:char-length $text) 300))) $rest)))))

; ---------------------------------------------------------------- the scenarios
; One scenario's log on the staged tree, in PeTTa's root as upstream runs.  One that comes
; after another keeps its memory.
(= (opu:log $root $staged $environment $name $scenario)
   (let* (($start (py.dict-get $scenario "history" (fs:read-text "modes/omega/port/upstream/memory/history.metta")))
          ($_ (if (== (py.dict-get $scenario "after" "") "") (fs:write (path:join $staged "memory/history.metta") $start) True))
          ((Dict $files) (py.dict-get $scenario "files" (Dict ())))
          ($_ (map-atom $files $file (let* ((($path $text) $file) ($made (fs:make-directories (path:dirname (path:join $staged $path)) 493)))
                (fs:write (path:join $staged $path) $text))))
          ($_ (fs:write (path:join $staged "boot.metta")
                (str:join "" ("!(import! &self lib_omega)\n" (py.dict-get $scenario "setup" "") "!(omega)\n"))))
          ($settings (list:append (py.dict-get $scenario "settings" ())
                       ("provider=Test" "commchannel=test" "embeddingprovider=OpenAI" "securityPolicyPath=" "sleepInterval=0.1")))
          ($out (opu:run (opu:engine "repos/Omega/boot.metta" $settings) $root (inherit (cons-atom ("TURN_SCENARIO" $name) $environment)))))
     (filter-atom (str:split "\n" $out) $line (if (== $line "") False (!= $line "true")))))
(= (opu:scenarios $root $staged $environment $left)
   (if (== $left ()) ()
     (let* ((($name $scenario) (car-atom $left))
            ($lines (opu:log $root $staged $environment $name $scenario))
            ($expected (size-atom (collapse (match &self (OracleTurn $name $n $s $l $h) $n))))
            ($verdict (if (ops:all-ok (opu:check $name $lines $staged 0) $expected) ok (scenario $name)))
            ($rest (opu:scenarios $root $staged $environment (cdr-atom $left))))
       (cons-atom $verdict $rest))))

!(let* (($home (nt:required-env "HOME"))
        ($root (path:join $home "root"))
        ($staged (path:join $root "repos/Omega"))
        ($work (path:join $staged "work"))
        ($socket (opm:socket))
        ($_ (opm:serve $home $socket 8))
        ($endpoint (opu:peer (path:join $home "embedder")))
        ($_ (opu:stage $staged))
        ($_ (fs:make-directories $work 493))
        ($script (path:join (system:cwd) "tests/omega_turn/scenarios.json"))
        ((Dict $scenarios) (py.json-loads (fs:read-text $script)))
        ($environment (("TURN_DIR" $work) ("TURN_SCRIPT" $script) ("OMEGA_DIR" $staged) ("OMEGA_PORT_MISSING" "continue")
                       ("METTACLAW_EMBED_ENDPOINT" $endpoint) ("METTACLAW_EMBED_PROTOCOL" "fixture-v1")))
        ($verdicts (opu:scenarios $root $staged $environment $scenarios))
        ($_ (fs:remove $socket))
        ($_ (nt:require scenarios-match-upstream (ops:all-ok $verdicts 10))))
   (println! "UNIT_OMEGA_PORT_TURN_OK"))
