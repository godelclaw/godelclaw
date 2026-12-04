; A scripted turn of upstream Omega (modes/omega/port/upstream) on the port: staged,
; booted and answered by tests/omega_turn's mocks, with a live memory.  The log must
; be the one the real Omega wrote for the same script, under PeTTa, CPython and
; Chroma (omega_port_turn_oracle.metta): sending, files, shell, MeTTa evaluation,
; malformed calls, remembering and recalling.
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
          ($_ (opu:run ("cp" "tests/omega_turn/mocks.metta" (path:join $staged "port/mocks.metta")) "." inherit))
          ($library (path:join $staged "lib_omega.metta"))
          ($_ (fs:write $library (str:concat (fs:read-text $library) "\n!(import! &self port/mocks)\n"))))
     (opu:run ("cp" "tests/omega_turn/plugins.yaml" (path:join $staged "config/plugins.yaml")) "." inherit)))

; ---------------------------------------------------------------- the log
(= (opu:normal $line $staged)
   (let* (($pathless (str:join "{omega}" (str:split $staged $line)))
          ($timeless (re:replace-literal (re:compile "[0-9]{4}-[0-9]{2}-[0-9]{2} [0-9]{2}:[0-9]{2}:[0-9]{2}") $pathless "{time}"))
          ($parts (str:split "tools=[LLMTool[" $timeless)))
     (if (== (cdr-atom $parts) ()) $timeless
       (let* (($tools (map-atom (str:split ", LLMTool[" (car-atom (cdr-atom $parts))) $tool (str:strip-python $tool ")]")))
              ($sorted (list:sort-by opu:text-before $tools)))
         (str:join "" ((car-atom $parts) "tools=[LLMTool[" (str:join ", " $sorted)))))))
(= (opu:text-before $a $b) (<= (str:compare $a $b) 0))
(= (opu:check $lines $staged $number)
   (if (== $lines ()) ()
     (let* (($text (opu:normal (car-atom $lines) $staged))
            ($digest (str:byte-slice (py.sha256-hex $text) 0 16))
            ($wanted (collapse (match &self (OracleTurn $number $start $length $hash) ($start $length $hash))))
            ($rest (opu:check (cdr-atom $lines) $staged (+ $number 1))))
       (if (== $wanted (((str:char-slice $text 0 (if (< (str:char-length $text) 100) (str:char-length $text) 100))
                         (str:char-length $text) $digest)))
           (cons-atom ok $rest)
           (cons-atom (line $number $wanted (str:char-slice $text 0 (if (< (str:char-length $text) 300) (str:char-length $text) 300))) $rest)))))

!(let* (($home (nt:required-env "HOME"))
        ($root (path:join $home "root"))
        ; as upstream runs: in PeTTa's root, with Omega under repos
        ($staged (path:join $root "repos/Omega"))
        ($work (path:join $staged "work"))
        ($socket (opm:socket))
        ($_ (opm:serve $home $socket 8))
        ($endpoint (opu:peer (path:join $home "embedder")))
        ($_ (opu:stage $staged))
        ($_ (fs:make-directories $work 493))
        ($script (path:join (system:cwd) "tests/omega_turn/script.json"))
        ($out (opu:run (opu:engine "repos/Omega/boot.metta" ("provider=Test" "commchannel=test" "embeddingprovider=OpenAI" "securityPolicyPath=" "sleepInterval=0.1"))
                       $root
                       (inherit (("TURN_DIR" $work) ("TURN_SCRIPT" $script) ("TURN_USER" "user: hello") ("OMEGA_DIR" $staged)
                                 ("OMEGA_PORT_MISSING" "continue") ("METTACLAW_EMBED_ENDPOINT" $endpoint)
                                 ("METTACLAW_EMBED_PROTOCOL" "fixture-v1")))))
        ($_ (fs:remove $socket))
        ($lines (filter-atom (str:split "\n" $out) $line (if (== $line "") False (!= $line "true"))))
        ($expected (size-atom (collapse (match &self (OracleTurn $n $s $l $h) $n))))
        ($verdicts (opu:check $lines $staged 0))
        ($_ (nt:require turn-matches-upstream (ops:all-ok $verdicts $expected))))
   (println! "UNIT_OMEGA_PORT_TURN_OK"))
