; The input ledger service as deployed, natively. Its systemd unit
; (deploy/systemd/pettaclaw-input-ledger@.service) is a user template like the
; other pettaclaw units and serves the socket run.sh exports to the agent.
; The socket fits a Unix address for sample homes and instances. Run by hand
; as systemd would run it, the command serves a private socket, finds its
; worker, and stops cleanly on SIGTERM. The server refuses a missing store,
; socket or usable store, and a second server on a served socket. The native
; client reconnects after a restart or a kill, refuses a socket path longer
; than an address holds by its length, and answers an unreachable server and
; an unknown request with explicit errors.
!(import! &self ../native_ledger_support.metta)
!(import! &self ../../src/ledger_client.metta)
!(import! &self (library re))
!(import! &self (library list))

(= (ils:root) (nt:required-env "TEST_REPOSITORY"))
(= (ils:core) (nt:required-env "NATIVE_TEST_CORE"))
(= (ils:home) (nt:required-env "HOME"))
(= (ils:stop $label $seen) (let* (($_ (println! (ILS_STEP_FAILED $label $seen))) ($_ (ils:cleanup))) (system:exit 1)))
; Sockets live in a short private directory, as the agent's do, so that a
; deep checkout cannot push a path past what a Unix address holds; it is
; removed when the unit ends.
(= (ils:temporary)
   (case (proc:run ("mktemp" "-d" "/tmp/ils-XXXXXX") "/" (nt:environment (ils:home)) 10000 4096)
     (((proc:exited 0 $out $err) (str:trim $out))
      ($failed (let $_ (println! (ILS_STEP_FAILED mktemp $failed)) (system:exit 1))))))
!(bind! &ils-base (new-state (ils:temporary)))
(= (ils:cleanup) (proc:run ("rm" "-rf" "--" (get-state &ils-base)) "/" (nt:environment (ils:home)) 30000 4096))
(= (ils:all? $results) (== (unique-atom $results) (True)))
; A claim that does not hold removes the unit's private directory before
; nt:require reports it and ends the unit.
(= (ils:checked $ok) (if (== $ok True) True (let $_ (ils:cleanup) $ok)))
(= (ils:contains? $text $part) (case (str:find $text $part) (((TextNotFound $missing) False) ($found True))))
(= (ils:pause $ms) (let (io:pending $id) (io:submit (timer:after $ms)) (io:wait $id 30000)))
!(import! &self (library io))

;; ------------------------------------------------------------ the unit file

(= (ils:unit-path) (path:join (ils:root) "deploy/systemd/pettaclaw-input-ledger@.service"))
(= (ils:unit-text) (fs:read-text (ils:unit-path)))
; (IlsEntryV1 key value) for each assignment line, in order.
(= (ils:entry $line)
   (case (str:find $line "=")
     (((TextNotFound $missing) none)
      ($at (let* (($size (str:byte-length $line)) ($key (str:byte-slice $line 0 $at)) ($from (+ $at 1))
                  ($value (str:byte-slice $line $from $size)))
             (IlsEntryV1 $key $value))))))
(= (ils:entries)
   (let* (($lines (str:split "\n" (ils:unit-text)))
          ($assignments (filter-atom $lines $line
                          (and (ils:contains? $line "=") (not (or (str:starts-with $line "[") (str:starts-with $line "#")))))))
     (map-atom $assignments $line (ils:entry $line))))
(= (ils:values $key)
   (let $chosen (filter-atom (ils:entries) $entry (case $entry (((IlsEntryV1 $name $value) (== $name $key)) ($odd False))))
     (map-atom $chosen $entry (case $entry (((IlsEntryV1 $name $value) $value))))))
; The specifiers the unit uses, expanded for a user manager: the instance's
; code root is this checkout.
!(bind! &ils-code (new-state (re:compile "%h/pettaclaw-%i")))
!(bind! &ils-state (new-state (re:compile "%S")))
!(bind! &ils-h (new-state (re:compile "%h")))
!(bind! &ils-i (new-state (re:compile "%i")))
!(bind! &ils-percent (new-state (re:compile "%%")))
(= (ils:expand $text $state $home $instance)
   (let* (($a (re:replace-literal (get-state &ils-code) $text (ils:root)))
          ($b (re:replace-literal (get-state &ils-state) $a $state))
          ($c (re:replace-literal (get-state &ils-h) $b $home))
          ($d (re:replace-literal (get-state &ils-i) $c $instance)))
     (re:replace-literal (get-state &ils-percent) $d "%")))
(= (ils:environment $state $home)
   (map-atom (ils:values "Environment") $assignment
     (let* (($expanded (ils:expand $assignment $state $home "t")) ($at (case (str:find $expanded "=") (($index $index))))
            ($size (str:byte-length $expanded)) ($name (str:byte-slice $expanded 0 $at)) ($from (+ $at 1))
            ($value (str:byte-slice $expanded $from $size)))
       ($name $value))))
(= (ils:setting $pairs $name)
   (if (== $pairs ()) (ils:stop missing-setting $name)
     (let $pair (car-atom $pairs) (if (== (index-atom $pair 0) $name) (index-atom $pair 1) (ils:setting (cdr-atom $pairs) $name)))))
; The script ExecStart runs: the text between "/bin/sh -c '" and the last quote.
(= (ils:script $state $home)
   (let* (($exec (car-atom (ils:values "ExecStart"))) ($text (ils:expand $exec $state $home "t"))
          ($prefix "/bin/sh -c '") ($start (str:byte-length $prefix)) ($end (- (str:byte-length $text) 1)))
     (if (and (str:starts-with $text $prefix) (str:ends-with $text "'")) (str:byte-slice $text $start $end) (ils:stop exec-start $text))))

(= (ils:template)
   (let* (($text (ils:unit-text))
          ($checks ((IlsKeyV1 "Type" ("exec")) (IlsKeyV1 "Restart" ("always")) (IlsKeyV1 "KillMode" ("control-group"))
                    (IlsKeyV1 "WantedBy" ("default.target")) (IlsKeyV1 "EnvironmentFile" ("%h/.config/godelclaw/runtime.env"))
                    (IlsKeyV1 "WorkingDirectory" ("%S/%i/input-ledger")) (IlsKeyV1 "Description" ("Native input ledger server for %i"))))
          ($keys (map-atom $checks $check (case $check (((IlsKeyV1 $key $wanted) (== (ils:values $key) $wanted))))))
          ($exec (car-atom (ils:values "ExecStart")))
          ($server (path:join (ils:root) "src/input_ledger_server.metta"))
          ($sections (map-atom ("[Unit]" "[Service]" "[Install]") $section (ils:contains? $text $section)))
          ($server-text (fs:read-text $server))
          ($agentless (map-atom ($text $server-text) $source (ils:agentless? $source))))
     (and (and (ils:all? $keys) (and (str:starts-with $exec "/bin/sh -c '") (ils:contains? $exec "\"$LEDGER_CODE/src/input_ledger_server.metta\"")))
          (and (and (fs:is-file $server) (ils:all? $sections)) (ils:all? $agentless)))))
; Nothing in the unit or the server names one agent; the project's own name
; is not an agent's.
!(bind! &ils-project (new-state (re:compile "godelclaw")))
(= (ils:agentless? $source)
   (let* (($lower (str:lower $source)) ($without (re:replace-literal (get-state &ils-project) $lower "")))
     (not (ils:contains? $without "godel"))))

; The unit serves what run.sh exports to the agent: its state directory's
; input-ledger/ledger.sock, run.sh evaluated as the agent's launcher runs it.
(= (ils:run-sh-socket $state)
   (let* (($lines (str:split "\n" (fs:read-text (path:join (ils:root) "run.sh"))))
          ($found (ils:from $lines "if [ \"${METTACLAW_NATIVE_LEDGER:-0}\" = 1 ] && [ -z \"${METTACLAW_INPUT_LEDGER_SOCKET:-}\" ]; then"))
          ($_ (if (>= (size-atom $found) 3) True (ils:stop run-sh-block $found)))
          ($block (str:join "\n" ((index-atom $found 0) (index-atom $found 1) (index-atom $found 2))))
          ($_ (if (== (str:trim (index-atom $found 2)) "fi") True (ils:stop run-sh-block $block)))
          ($script (str:concat $block "\nprintf %s \"$METTACLAW_INPUT_LEDGER_SOCKET\""))
          ($engine-state (path:join (path:join $state "t") "engine"))
          ($env (("PATH" "/usr/bin:/bin") ("METTACLAW_NATIVE_LEDGER" "1") ("METTACLAW_ENGINE_STATE_PATH" $engine-state)))
          ($ran (proc:run ("/bin/sh" "-c" $script) "/" $env 10000 65536)))
     (case $ran (((proc:exited 0 $out $err) $out) ($failed (ils:stop run-sh $failed))))))
(= (ils:from $lines $first)
   (if (== $lines ()) () (if (== (car-atom $lines) $first) $lines (ils:from (cdr-atom $lines) $first))))
(= (ils:paths)
   (let* (($state (path:join (ils:home) "state")) ($home (ils:home))
          ($pairs (ils:environment $state $home))
          ($names (map-atom $pairs $pair (index-atom $pair 0)))
          ($socket (ils:setting $pairs "CETTA_DB_SOCKET")) ($source (ils:setting $pairs "CETTA_DB_SOURCE"))
          ($code (ils:setting $pairs "LEDGER_CODE"))
          ($directory (path:join (path:join $state "t") "input-ledger"))
          ($exported (ils:run-sh-socket $state))
          ($text (ils:unit-text)))
     (and (and (and (== (list:sort $names) (list:sort ("CETTA_DB_SOURCE" "CETTA_DB_SOCKET" "LEDGER_CODE"))) (== $socket $exported))
               (and (== $source (path:join $directory "store")) (== $code (ils:root))))
          (and (and (== (ils:values "StateDirectory") ("%i/input-ledger")) (== (path:dirname $socket) $directory))
               (and (and (== (ils:values "StateDirectoryMode") ("0770")) (== (ils:values "UMask") ("0007")))
                    (not (ils:contains? $text "cetta-telegram")))))))

(= (ils:sample-fits $home $instance)
   (let $socket (str:join "" ($home "/.local/state/" $instance "/input-ledger/ledger.sock")) (<= (str:byte-length $socket) 107)))
(= (ils:samples)
   (let* (($long (str:join "" (list:repeat 20 "x")))
          ($results (map-atom ("/srv/users/agent" "/srv/users/a-rather-long-user-name") $home
                      (ils:all? (map-atom ("godel" "research" $long) $instance (ils:sample-fits $home $instance))))))
     (ils:all? $results)))

;; ------------------------------------------------------------ the command by hand

; A spawned service whose PID is in PIDFILE, through the exec chain.
(= (ils:spawn $argv $env $cwd $pidfile)
   (let* (($wrapped (list:append ("/bin/sh" "-c" "echo $$ > \"$0\"; exec \"$@\"" $pidfile) $argv)))
     (proc:spawn $wrapped ((cwd $cwd) (env $env) (stdout null) (stderr null) (lifetime owner)))))
(= (ils:listening? $socket $handle $left)
   (if (fs:exists $socket) True
     (if (or (<= $left 0) (not (== (proc:status $handle) proc:pending))) False
       (let $_ (ils:pause 20) (ils:listening? $socket $handle (- $left 1))))))
(= (ils:signal $pidfile $signal)
   (let $env (nt:environment (ils:home))
     (proc:run ("/bin/sh" "-c" "kill -s \"$1\" \"$(cat \"$0\")\"" $pidfile $signal) "/" $env 10000 4096)))
(= (ils:exit-code $handle)
   (case (proc:await $handle) (((proc:result (proc:exited $code) $a $b $c $d) $code) ($other $other))))
(= (ils:workdir $name)
   (let* (($directory (path:join (get-state &ils-base) $name)) ($_ (fs:make-directories $directory 448))) $directory))
; The unit's command in DIRECTORY with the unit's environment and EXTRA:
; (IlsServedV1 handle socket store pidfile), once its socket listens.
(= (ils:serve $directory $extra)
   (let* (($state (path:join $directory "state"))
          ($pairs (ils:environment $state $directory))
          ($base (("PATH" "/usr/bin:/bin") ("HOME" $directory)))
          ($env (list:append (list:append $base $pairs) $extra))
          ($_ (fs:make-directories (path:join (path:join $state "t") "input-ledger") 448))
          ($script (ils:script $state $directory))
          ($pidfile (path:join $directory "server.pid"))
          ($handle (ils:spawn ("/bin/sh" "-c" $script) $env $directory $pidfile))
          ($socket (ils:setting $pairs "CETTA_DB_SOCKET")) ($store (ils:setting $pairs "CETTA_DB_SOURCE")))
     (if (ils:listening? $socket $handle 1500) (IlsServedV1 $handle $socket $store $pidfile) (ils:stop not-listening $directory))))
(= (ils:processed $socket $ids)
   (let $now (system:wall-time) (ledger-client:call $socket "mark-processed" ($now $ids))))
(= (ils:committed $socket $ids) (ledger-client:call $socket "committed" ($ids)))
; Answers as the agent's own readers take them (activity-source:processed,
; activity-source:committed?): anything but a Boolean is a failure.
(= (ils:yes? $answer) (case $answer ((True True) (true True) ($other False))))
(= (ils:no? $answer) (case $answer ((False True) (false True) ($other False))))
(= (ils:private? $path)
   (case (fs:metadata $path no-follow-permissions)
     (((fs:info $kind $size $identity (fs:permissions $bits)) (== (% $bits 64) 0)) ($odd False))))

(= (ils:by-hand $name $extra)
   (let* (($directory (ils:workdir $name))
          ((IlsServedV1 $handle $socket $store $pidfile) (ils:serve $directory $extra))
          ($marked (ils:processed $socket ("via-unit")))
          ($committed (ils:committed $socket ("via-unit")))
          ($stored (fs:is-file (path:join $store "root.csl")))
          ($private (ils:private? $socket))
          ($_ (ils:signal $pidfile "TERM"))
          ($code (ils:exit-code $handle)))
     (if (and (and (ils:yes? $marked) (ils:yes? $committed)) (and (and $stored $private) (== $code 0))) True
       (ils:stop (IlsByHandV1 $name) ($marked $committed $stored $private $code)))))
(= (ils:command-by-hand)
   (let* (($engine (path:join (ils:core) "cetta")) ($worker (path:join (ils:core) "cetta-value-worker"))
          ($beside (ils:by-hand "beside-cetta" (("CETTA_BIN" $engine))))
          ($preferred (ils:by-hand "preferred-worker" (("CETTA_BIN" "/nonexistent/cetta") ("CETTA_VALUE_WORKER_BIN" $worker))))
          ($directory (ils:workdir "no-engine"))
          ($state (path:join $directory "state"))
          ($script (ils:script $state $directory))
          ($bare (proc:run ("/bin/sh" "-c" $script) $directory (("PATH" "/usr/bin:/bin") ("CETTA_DB_SOURCE" "x") ("CETTA_DB_SOCKET" "y")) 30000 65536))
          ($failed (case $bare (((proc:exited $code $out $err) (not (== $code 0))) ($other False)))))
     (and (and $beside $preferred) $failed)))

;; ------------------------------------------------------------ the server's refusals

(= (ils:server-argv)
   (let* (($worker (path:join (ils:core) "cetta-value-worker")) ($server (path:join (ils:root) "src/input_ledger_server.metta")))
     ($worker "--value-bytes" "268435456" "--serve" "--lang" "petta" $server "db-server:configuration")))
; A refusal says why on the service's output, then exits 1 with the engine's
; "invalid configuration".
(= (ils:refused-start? $source $socket $directory $reason)
   (let* (($env (("PATH" "/usr/bin:/bin") ("HOME" $directory) ("CETTA_DB_SOURCE" $source) ("CETTA_DB_SOCKET" $socket)))
          ($ran (proc:run (ils:server-argv) $directory $env 30000 1048576)))
     (case $ran
       (((proc:exited 1 $out $err)
         (if (and (ils:contains? $err "invalid configuration") (ils:contains? $out (str:concat "(InputLedgerRefusedV1 " $reason))) True
           (ils:stop (IlsStartV1 $source $socket $reason) ($out $err))))
        ($other (ils:stop (IlsStartV1 $source $socket) $other))))))
(= (ils:startup-refusals)
   (let* (($directory (ils:workdir "refusals"))
          ($file (path:join $directory "file")) ($_ (fs:write $file ""))
          ($store (path:join $directory "store"))
          ($unusable (str:join "" ("(unusable-store \"" $file "\" (Error ")))
          ($results ((ils:refused-start? "" (path:join $directory "a.sock") $directory "(missing CETTA_DB_SOURCE))")
                     (ils:refused-start? $store "" $directory "(missing CETTA_DB_SOCKET))")
                     (ils:refused-start? $file (path:join $directory "b.sock") $directory $unusable))))
     (and (ils:all? $results) (not (fs:exists $store)))))

(= (ils:second-server)
   (let* (($directory (ils:workdir "second"))
          ($engine (path:join (ils:core) "cetta"))
          ((IlsServedV1 $handle $socket $store $pidfile) (ils:serve $directory (("CETTA_BIN" $engine))))
          ($other (path:join $directory "other-store"))
          ($env (("PATH" "/usr/bin:/bin") ("HOME" $directory) ("CETTA_DB_SOURCE" $other) ("CETTA_DB_SOCKET" $socket)))
          ($second (proc:run (ils:server-argv) $directory $env 30000 1048576))
          ($refused (case $second (((proc:exited $code $out $err) (not (== $code 0))) ($timed-out False))))
          ($first-alive (== (proc:status $handle) proc:pending))
          ($answer (ils:committed $socket ("x")))
          ($_ (ils:signal $pidfile "TERM")) ($_ (ils:exit-code $handle)))
     (and (and $refused $first-alive) (ils:no? $answer))))

;; ------------------------------------------------------------ the client

; A server on STORE and SOCKET: (IlsServedV1 handle socket store pidfile).
(= (ils:server $directory $store $socket)
   (let* (($env (("PATH" "/usr/bin:/bin") ("HOME" $directory) ("CETTA_DB_SOURCE" $store) ("CETTA_DB_SOCKET" $socket)))
          ($pidfile (path:join $directory "server.pid"))
          ($handle (ils:spawn (ils:server-argv) $env $directory $pidfile)))
     (if (ils:listening? $socket $handle 1500) (IlsServedV1 $handle $socket $store $pidfile) (ils:stop server-not-listening $socket))))
(= (ils:end (IlsServedV1 $handle $socket $store $pidfile) $signal)
   (let* (($_ (ils:signal $pidfile $signal)) ($_ (ils:exit-code $handle)))
     (if (fs:exists $socket) (fs:remove $socket) True)))
(= (ils:reconnects)
   (let* (($directory (ils:workdir "reconnect"))
          ($store (path:join $directory "store")) ($socket (path:join $directory "l.sock"))
          ($first (ils:server $directory $store $socket))
          ($marked (ils:processed $socket ("before")))
          ($_ (ils:end $first "TERM"))
          ($second (ils:server $directory $store $socket))
          ($after-restart (ils:committed $socket ("before")))
          ($_ (ils:end $second "KILL"))
          ($third (ils:server $directory $store $socket))
          ($after-kill (ils:committed $socket ("before")))
          ($_ (ils:end $third "TERM")))
     (and (ils:yes? $marked) (and (ils:yes? $after-restart) (ils:yes? $after-kill)))))

; The engine's limit: 107 bytes are served and reached; 108 cannot listen,
; and the client refuses that path by its length without connecting.
(= (ils:path-of $base $size) (let $fill (str:join "" (list:repeat (- $size (str:byte-length $base)) "s")) (str:concat $base $fill)))
(= (ils:socket-limit)
   (let* (($directory (ils:workdir "limit"))
          ($base (str:concat $directory "/"))
          ($fits (ils:path-of $base 107)) ($over (ils:path-of $base 108))
          ($served (ils:server $directory (path:join $directory "long-store") $fits))
          ($marked (ils:processed $fits ("x")))
          ($_ (ils:end $served "TERM"))
          ($env (("PATH" "/usr/bin:/bin") ("HOME" $directory) ("CETTA_DB_SOURCE" (path:join $directory "long-store-2")) ("CETTA_DB_SOCKET" $over)))
          ($cannot (proc:run (ils:server-argv) $directory $env 30000 1048576))
          ($server-refused (case $cannot (((proc:exited 1 $out $err) (and (ils:contains? $err "listener unavailable") (ils:contains? $err "108 bytes"))) ($other False))))
          ($client (ils:committed $over ("x"))))
     (if (and (and (== (str:byte-length $fits) 107) (ils:yes? $marked))
              (and $server-refused (== $client (Error db:connect (socket-path-too-long 108 107)))))
       True (ils:stop socket-limit ($marked $cannot $client)))))

(= (ils:unreachable)
   (let* (($missing (path:join (ils:workdir "unreachable") "missing.sock"))
          ($answers ((ils:committed $missing ("x")) (ils:processed $missing ("x")))))
     (== (unique-atom $answers) ((Error db:connect (SpaceConnectionRefused connect))))))

(= (ils:unknown-request)
   (let* (($up (nls:start))
          ($answer (ledger-client:call (nls:socket) "no-such-verb" ()))
          ($_ (nls:stop $up)))
     (== $answer (Error input-ledger:run (unknown-request ("no-such-verb" ()))))))

!(nt:require the-unit-is-a-user-template-like-the-other-pettaclaw-units (ils:checked (ils:template)))
!(nt:require the-unit-serves-the-socket-run-sh-exports-to-the-agent (ils:checked (ils:paths)))
!(nt:require socket-paths-of-sample-instances-fit-a-unix-socket (ils:checked (ils:samples)))
!(nt:require the-command-by-hand-serves-privately-finds-its-worker-and-stops-cleanly (ils:checked (ils:command-by-hand)))
!(nt:require the-server-refuses-to-start-without-a-store-a-socket-or-a-usable-store (ils:checked (ils:startup-refusals)))
!(nt:require a-second-server-on-a-served-socket-is-refused (ils:checked (ils:second-server)))
!(nt:require the-client-reconnects-after-a-restart-and-after-a-kill (ils:checked (ils:reconnects)))
!(nt:require a-socket-path-longer-than-an-address-holds-is-refused-by-its-length (ils:checked (ils:socket-limit)))
!(nt:require an-unreachable-server-answers-explicit-errors (ils:checked (ils:unreachable)))
!(nt:require an-unknown-request-answers-an-error (ils:checked (ils:unknown-request)))

!(let* (($_ (nt:all-ran 10)) ($_ (ils:cleanup))) (println! UNIT_INPUT_LEDGER_SERVICE_OK))
