; The runtime facts a turn is told (src/runtime_cetta.metta), on the scenarios
; Python's runtime_context once read beside them: each reading equals Python's
; and each rendering is Python's text (tests/fixtures/runtime_context_reference.metta);
; an oversized projection falls back as Python's did; and the prepared context
; appends one runtime packet, after the lifetime evidence and before the task.
!(import! &self ../task_context_fixture.metta)
!(import! &self (library lib_import))
!(import! &self (library list))
!(import! &self ../../src/runtime_cetta.metta)
!(import! &self ../../src/state_io.metta)
!(import! &self ../fixtures/runtime_context_reference.metta)

; While a scenario runs, its settings replace the process's: a METTACLAW_ or
; OMEGACLAW_ setting it does not name is unset, as for the retired test's
; subprocesses. Between scenarios (none) the process's own settings hold.
!(bind! &rc-env (new-state none))
(= (rc:lookup $rows $name) (if (== $rows ()) RcUnset (let (($key $value) $rest) (decons-atom $rows) (if (== $key $name) $value (rc:lookup $rest $name)))))
!(match &self (= (system:getenv-or-default $name $default) $body) (remove-atom &self (= (system:getenv-or-default $name $default) $body)))
(= (system:getenv-or-default $name $default)
   (let $scenario (get-state &rc-env)
     (if (== $scenario none) (__cetta_lib_system_getenv_or_default $name $default)
       (let $set (rc:lookup $scenario $name)
         (if (not (== $set RcUnset)) $set
           (if (or (str:starts-with $name "METTACLAW_") (str:starts-with $name "OMEGACLAW_")) $default
             (__cetta_lib_system_getenv_or_default $name $default)))))))

(= (rc:rstrip $text)
   (if (and (> (str:char-length $text) 0) (== (str:char-slice $text (- (str:char-length $text) 1) (str:char-length $text)) "\n"))
     (rc:rstrip (str:char-slice $text 0 (- (str:char-length $text) 1))) $text))
(= (rc:mentions $text $needle) (case (str:find $text $needle) (((TextNotFound $missing) False) ($found True))))
(= (rc:replace $text $old $new) (str:join $new (str:split $old $text)))
(= (rc:files $name) (collapse (match &self (rc:file $name $variable $text) ($variable $text))))
; The scenario's files written under HOME/runtime/NAME, and its settings.
(= (rc:configure $name $listening)
   (let* (($dir (path:join (nt:required-env "HOME") (str:concat "runtime/" $name)))
          ($_ (fs:make-directories (path:join $dir "modes") 448))
          ($settings (map-atom (rc:files $name) $entry
                       (let ($variable $text) $entry
                         (if (== $variable "control")
                           (let $_ (fs:write (path:join $dir "modes/control-status.json") $text) ("METTACLAW_MODE_STATE_ROOT" (path:join $dir "modes")))
                           (let* (($path (path:join $dir (str:concat $variable ".data")))
                                  ($_ (fs:write $path (rc:replace $text "LISTENING" $listening))))
                             ($variable $path)))))))
     (preq:append $settings
       (("SYNTHETIC_MODEL" "fixture-model") ("METTACLAW_MODEL_STATE_PATH" (path:join $dir "model-state"))
        ("METTACLAW_REASONING_EFFORT" "high") ("METTACLAW_CHROMA_DIR" (path:join $dir "chroma"))))))
(= (rc:process) (case (collapse (match &self (rc:process $began $up) ($began $up)))
                  (((($started $uptime)) (JsonObject ((JsonPair "startedAt" (JsonNumber (repr $started))) (JsonPair "uptimeSeconds" (JsonNumber (repr $uptime)))))))))
(= (rc:now) (case (collapse (match &self (rc:now $recorded-now) $recorded-now)) ((($now) $now))))
(= (rc:without-process $facts) (case $facts (((JsonObject $pairs) (JsonObject (state:json-without $pairs "process"))) ($other $other))))
(= (rc:with-process $facts) (case $facts (((JsonObject $pairs) (JsonObject (preq:append $pairs ((JsonPair "process" (rc:process)))))) ($other $other))))
; NAME's reading and rendering equal Python's; answers the names that differ.
(= (rc:replay $name $listening)
   (let* (($_ (change-state! &rc-env (rc:configure $name $listening)))
          ($facts (rc:without-process (runtime:read (rc:now))))
          ($want-facts (case (collapse (match &self (rc:facts $name $recorded-facts) $recorded-facts)) ((($found-facts) $found-facts))))
          ($want-text (case (collapse (match &self (rc:render $name $recorded-text) $recorded-text)) ((($found-text) $found-text))))
          ($text (runtime:render (rc:with-process $facts)))
          ($_ (change-state! &rc-env none)))
     (if (and (== (state:encoded $facts) $want-facts) (== $text $want-text)) ()
       (let $_ (println! (RC_DIFFERS $name (state:encoded $facts) $want-facts)) ($name)))))

!(let* (($_ (tcf:start "memory-listener"))
        ($names (collapse (match &self (rc:facts $scenario $scenario-facts) $scenario)))
        ($differing (foldl-atom $names () $seen $name (preq:append $seen (rc:replay $name (tcf:socket))))))
   (nt:require every-scenario-reads-and-renders-as-python-did
     (and (== (size-atom $names) 20) (== $differing ()))))

!(let* (($pair (collapse (match &self (rc:oversized $oversized-json $oversized-text) ($oversized-json $oversized-text))))
        ((($json $text)) $pair)
        ($rendered (runtime:render (json-parse $json))))
   (nt:require an-oversized-projection-falls-back-as-python-did
     (and (== $rendered $text) (rc:mentions $rendered "\"unavailable\":[\"projection-overflow\"]"))))

; The prepared context: the prompt's head and the lifetime evidence, one
; runtime packet whose revision is its body's digest and whose facts are a
; full reading, then the task context.
!(let* (($owner (case (collapse (match &self (rc:evidence $who $said) $who)) ((($found-owner) $found-owner))))
        ($evidence (case (collapse (match &self (rc:evidence $holder $told) $told)) ((($found-evidence) $found-evidence))))
        ($_ (tcf:fresh-owned "context-path" $owner))
        ($_ (tcf:call-turn (("read-file" "source")) ("inspected evidence")))
        ($home (nt:required-env "HOME")) ($root (nt:required-env "TEST_REPOSITORY"))
        ; A process of its own, as the agent's turn prepares it.
        ($settings (preq:append (rc:configure "waiting" (tcf:socket))
              (("METTACLAW_STRATEGY_PATH" (path:join $home "state")) ("METTACLAW_INPUT_LEDGER_SOCKET" (tcf:socket))
               ("METTACLAW_ENGINE_STATE_PATH" (path:join $home "engine")) ("METTACLAW_ACTIVE_ENGINE" "cetta")
               ("METTACLAW_ENGINE" "cetta") ("METTACLAW_OBSERVED_STRATEGY" "1"))))
        ($program (path:join $home "prepare.metta")) ($prepared (path:join $home "prepared.txt"))
        ($_ (fs:write $program (str:join "" ("!(import! &self (library lib_import))\n!(import! &self (library fs))\n!(import! &self "
              (preq:repr (path:join $root "src/state_io.metta")) ")\n!(fs:write " (preq:repr $prepared) " (state:prepare-context \"PROMPT-HEAD\" 32768))\n"))))
        ($ran (proc:run ((path:join (nt:required-env "NATIVE_TEST_CORE") "cetta") "--lang" "petta" "--import-mode" "ancestor-walk" $program)
                        $root (preq:append (nt:environment $home) $settings) 120000 4194304))
        ($text (if (fs:exists $prepared) (fs:read-text $prepared) (let $_ (println! (RC_PREPARE_FAILED $ran)) "")))
        ($parts (str:split "SOURCE[runtime-state] revision=sha256:" $text))
        ($after (if (== (size-atom $parts) 2) (index-atom $parts 1) ""))
        ($revision (str:char-slice $after 0 (min 64 (str:char-length $after))))
        ($body-lines (filter-atom (str:split "\n" $after) $line (str:starts-with $line "RUNTIME_STATE ")))
        ($body (if (== $body-lines ()) "" (str:char-slice (car-atom $body-lines) 14 (str:char-length (car-atom $body-lines)))))
        ($keys (case (json-parse $body) (((JsonObject $fields) (map-atom $fields $field (let (JsonPair $key $value) $field $key))) ($not-facts ()))))
        ($want-keys (case (collapse (match &self (rc:fact-keys $k1 $k2 $k3 $k4 $k5 $k6 $k7 $k8 $k9 $k10 $k11 $k12 $k13) ($k1 $k2 $k3 $k4 $k5 $k6 $k7 $k8 $k9 $k10 $k11 $k12 $k13))) ((($row) $row)))))
   (nt:require the-context-path-appends-one-runtime-packet-after-the-evidence
     (and (and (== (size-atom $parts) 2) (== (rc:rstrip (car-atom $parts)) (rc:rstrip (str:concat "PROMPT-HEAD" $evidence))))
          (and (and (== (- (size-atom (str:split "RUNTIME_STATE " $text)) 1) 1) (== (str:sha256 $body) $revision))
               (and (and (== (size-atom $keys) (size-atom $want-keys)) (== (filter-atom $keys $key (not (preq:member? $key $want-keys))) ()))
                    (rc:mentions (str:concat "" (index-atom (str:split $body $text) 1)) "TASK_CONTEXT"))))))

!(let* (($_ (tcf:stop)) ($_ (nt:all-ran 3))) (println! UNIT_RUNTIME_CONTEXT_REPLAY_OK))
