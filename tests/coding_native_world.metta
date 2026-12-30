; A coding session against the native HTTP peer: the session folder's task,
; the run reservation its worker consumes, coding_main.metta as the worker,
; and the requests the peer recorded. Replies are chat completions, scripted
; per request number (response-N.body) or the default "Nothing more to do.".
!(import! &self ./provider_native_qualification.metta)
!(import! &self (library fs))
!(import! &self (library path))
!(import! &self (library str))
!(import! &self (library json))
!(import! &self (library proc))
!(import! &self (library list))

(= (cw:root) (nt:required-env "TEST_REPOSITORY"))
(= (cw:core) (nt:required-env "NATIVE_TEST_CORE"))
(= (cw:text $value) (json:stringify (JsonString $value)))
; A reply that calls no tool, and one that calls tools: (ID NAME ARGUMENTS-JSON) each.
(= (cw:reply $content)
   (str:join "" ("{\"id\":\"r\",\"choices\":[{\"message\":{\"role\":\"assistant\",\"content\":" (cw:text $content)
                 "},\"finish_reason\":\"stop\"}],\"usage\":{\"prompt_tokens\":10,\"completion_tokens\":2}}")))
(= (cw:call-json $call)
   (let ($id $name $arguments) $call
     (str:join "" ("{\"id\":" (cw:text $id) ",\"type\":\"function\",\"function\":{\"name\":" (cw:text $name)
                   ",\"arguments\":" (cw:text $arguments) "}}"))))
(= (cw:tool-reply $content $calls)
   (let $listed (str:join "," (map-atom $calls $call (cw:call-json $call)))
     (str:join "" ("{\"id\":\"r\",\"choices\":[{\"message\":{\"role\":\"assistant\",\"content\":" (cw:text $content)
                   ",\"tool_calls\":[" $listed "]},\"finish_reason\":\"tool_calls\"}],\"usage\":{\"prompt_tokens\":10,\"completion_tokens\":2}}"))))
; A coding world lives outside any repository, so a session's guidance walk
; finds only what its test supplies, wherever the checkout lives.
(= (cw:world $name) (cw:world-in (cw:outside) $name))
(= (cw:world-in $base $name)
   (let* (($world (nq:world (cw:root) (cw:core) (cw:core) $base (nt:required-env "NATIVE_TEST_HTTP_FIXTURE") $name))
          ($_ (fs:write (nq:path $world "response.body") (cw:reply "Nothing more to do."))))
     $world))
; Replies for requests 1..N, in order; later requests get the default.
(= (cw:script $world $replies) (cw:script-from $world $replies 1))
(= (cw:script-from $world $replies $n)
   (if (== $replies ()) True
     (let* (($name (format-args "response-{}.body" ($n)))
            ($_ (fs:write (nq:path $world $name) (car-atom $replies))))
       (cw:script-from $world (cdr-atom $replies) (+ $n 1)))))
; Scope commands recorded instead of run: systemctl --user is-active answers
; whether the scope's file exists; systemd-run takes it exclusively, records
; its environment and arguments (env lines, then "ARGV ..."), and with DELAY
; seconds left over removes it later, as a scope that ends on its own.
; Answers the settings that put them on the path.
; A stub service manager on PATH that records each launch. The session
; tests' scope starts at launch (its active file is made exclusively, so a
; second launch fails) and, given a delay, ends after it; any other systemctl
; command fails. The verb tests' scope never starts by itself, and their other
; systemctl commands succeed.
(= (cw:fake-scope $world $delay) (cw:fake-scope-as $world $delay True 3))
(= (cw:fake-verb-scope $world) (cw:fake-scope-as $world 0 False 0))
(= (cw:fake-scope-as $world $delay $starts $others)
   (let* (($bin (nq:path $world "fixture_bin")) ($_ (fs:make-directories $bin 448))
          ($_ (fs:write (path:join $bin "systemctl")
                (str:join "" ("#!/bin/sh\nif [ \"$1\" = \"--user\" ] && [ \"$2\" = \"is-active\" ]; then\n"
                              "  if [ -f \"$FIXTURE_SCOPE_ACTIVE\" ]; then exit 0; fi\n  exit 3\nfi\nexit " (repr $others) "\n"))))
          ; Whoever sees the scope active finds the launch recorded.
          ($start (if $starts "exec 9> \"$FIXTURE_SCOPE_ACTIVE.lock\"\nflock 9\n[ ! -e \"$FIXTURE_SCOPE_ACTIVE\" ] || exit 1\n" ""))
          ($begun (if $starts ": > \"$FIXTURE_SCOPE_ACTIVE\"\nexec 9>&-\n" ""))
          ($finish (if (> $delay 0) (str:join "" ("sleep " (repr $delay) "\nrm -f \"$FIXTURE_SCOPE_ACTIVE\"\n")) ""))
          ($_ (fs:write (path:join $bin "systemd-run")
                (str:join "" ("#!/bin/sh\n" $start
                              "printf '%s' \"${METTACLAW_INPUT_LEDGER_SOCKET:-}\" > \"$FIXTURE_SCOPE_LAUNCHES.socket\"\n"
                              "{ if [ -f \"$FIXTURE_SCOPE_LAUNCHES\" ]; then cat \"$FIXTURE_SCOPE_LAUNCHES\"; fi; printf 'LAUNCH\\n'; env; for argument in \"$@\"; do printf 'ARG %s\\n' \"$argument\"; done; } > \"$FIXTURE_SCOPE_LAUNCHES.partial\" && mv -f \"$FIXTURE_SCOPE_LAUNCHES.partial\" \"$FIXTURE_SCOPE_LAUNCHES\"\n"
                              $begun $finish "exit 0\n"))))
          ($env (nt:environment (nt:required-env "HOME")))
          ($_ (proc:run ("chmod" "755" (path:join $bin "systemctl") (path:join $bin "systemd-run")) "/" $env 10000 4096))
          ($path (str:concat $bin (str:concat ":" (system:getenv-or-default "PATH" "/usr/bin:/bin")))))
     (("PATH" $path) ("METTACLAW_INSTANCE" "fixture")
      ("FIXTURE_SCOPE_ACTIVE" (nq:path $world "scope-active")) ("FIXTURE_SCOPE_LAUNCHES" (nq:path $world "scope-launches")))))
; Each launch's record: a LAUNCH line, its environment, then an ARG line per argument.
(= (cw:launches $world) (let $path (nq:path $world "scope-launches") (if (fs:exists $path) (fs:read-text $path) "")))
(= (cw:launch-count $world) (size-atom (filter-atom (str:split "\n" (cw:launches $world)) $line (== $line "LAUNCH"))))
; Waits up to LEFT ticks of TICK milliseconds for PATH's existence to be WANT.
(= (cw:wait-exists $path $want $tick $left)
   (if (== (fs:exists $path) $want) True
     (if (<= $left 0) False
       (let (io:pending $id) (io:submit (timer:after $tick))
         (let $_ (io:wait $id 30000) (cw:wait-exists $path $want $tick (- $left 1)))))))
; A shell script the peer runs, and waits for, before it replies to request N.
(= (cw:before $world $n $script)
   (fs:write (nq:path $world (format-args "before-{}.sh" ($n))) $script))
; Python's fixture server answered POSTs with its replies in order and any
; other method 501: hooks on the first MAX requests give the peer that
; behaviour, and cw:post-numbers names the requests that were POSTs.
(= (cw:post-script $world $replies $max)
   (let $_ (cw:post-bodies $world $replies 1) (cw:post-hooks $world 1 $max)))
(= (cw:post-bodies $world $replies $k)
   (if (== $replies ()) True
     (let $_ (fs:write (nq:path $world (str:join "" ("post-" (repr $k) ".body"))) (car-atom $replies))
       (cw:post-bodies $world (cdr-atom $replies) (+ $k 1)))))
(= (cw:post-hooks $world $n $max)
   (if (> $n $max) True
     (let $_ (cw:before $world $n
               (str:join "" ("n=" (repr $n) "\n"
                             "if head -n 1 request-$n.headers | grep -q '^POST '; then\n"
                             "  k=$(( $(cat post-count 2>/dev/null || echo 0) + 1 )); echo $k > post-count\n"
                             "  if [ -f post-$k.body ]; then cp post-$k.body response-$n.body; fi\n"
                             "else\n  printf 501 > status-$n; printf '{\"error\":{\"message\":\"Unsupported method\"}}' > response-$n.body\nfi\n")))
       (cw:post-hooks $world (+ $n 1) $max))))
(= (cw:post-numbers $world)
   (filter-atom (list:range 1 (+ (nq:posts $world) 1)) $n
     (str:starts-with (fs:read-text (nq:path $world (str:join "" ("request-" (repr $n) ".headers")))) "POST ")))
(= (cw:write $path $text) (let $_ (fs:make-directories (path:dirname $path) 448) (let $_ (fs:write $path $text) $path)))
; A repository ROOT/NAME with a .git directory (or a worktree's .git file) and
; its workspace ROOT/NAME/NESTED: (root workspace).
(= (cw:repo $world $name $nested $marker-file)
   (let* (($root (nq:path $world $name)) ($workspace (path:join $root $nested))
          ($_ (fs:make-directories $workspace 448))
          ($_ (if $marker-file (fs:write (path:join $root ".git") "gitdir: external-worktree-marker\n")
                (fs:make-directories (path:join $root ".git") 448))))
     ($root $workspace)))
(= (cw:session $world $task $workspace $name)
   (let* (($session (nq:path $world $name)) ($_ (fs:make-directories $session 448))
          ($task-json (str:join "" ("{\"task\":" (cw:text $task) ",\"workdir\":" (cw:text $workspace) ",\"effort\":\"default\"}")))
          ($_ (fs:write (path:join $session "task.json") $task-json)))
     $session))
; The coding session's own settings beside the provider world's.
(= (cw:coding-env $world)
   (let* (($dir (nq:path $world "")))
     (("METTACLAW_LLM_POLICY" "managed") ("METTACLAW_LLM_POLICY_PATH" "")
      ("METTACLAW_STRATEGY_PATH" (path:join $dir "strategy"))
      ("METTACLAW_LLM_COMPLETION_PATH" (path:join $dir "completion.json"))
      ("METTACLAW_PROVIDER_OBSERVATION_PATH" (path:join $dir "providers.json"))
      ("METTACLAW_WAKE_REQUEST_PATH" (path:join $dir "wake"))
      ("METTACLAW_CODING_SESSION" "1")
      ("METTACLAW_CODING_GUIDANCE_DIR" (path:join $dir "identity"))
      ("METTACLAW_CONTEXT_WINDOW_TOKENS" "100000")
      ("METTACLAW_RUNTIME_ROOT" (cw:root)))))
; A setting the caller gives replaces the coding default of the same name,
; and a later one an earlier, as a dictionary update does; one given as the
; symbol unset is left out altogether.
(= (cw:env $world $extra)
   (let* (($latest (cw:latest $extra))
          ($names (map-atom $latest $pair (car-atom $pair)))
          ($kept (filter-atom (cw:coding-env $world) $pair (not (preq:member? (car-atom $pair) $names))))
          ($given (filter-atom $latest $pair (not (== (index-atom $pair 1) unset)))))
     (nq:guest-env $world "fixture-model" (list:append $kept $given))))
(= (cw:latest $pairs)
   (if (== $pairs ()) ()
     (let* (($rest (cw:latest (cdr-atom $pairs))) ($later (map-atom $rest $pair (car-atom $pair))))
       (if (preq:member? (car-atom (car-atom $pairs)) $later) $rest (cons-atom (car-atom $pairs) $rest)))))
; The reservation the worker consumes: kept while still reserved, else renewed.
(= (cw:reserve $session)
   (let* (($path (path:join $session "runtime.json"))
          ($old (if (fs:exists $path) (preq:parse (fs:read-text $path)) (JsonObject ())))
          ($phase (preq:get $old "phase" JsonNull)) ($run (preq:get $old "run" JsonNull)))
     (if (and (== $phase (JsonString "reserved")) (not (== $run JsonNull)))
       (case $run (((JsonString $token) $token) ($other (repr $other))))
       (let* (($token (system:uuid4-hex))
              ($cetta (path:join (cw:core) "cetta"))
              ($manifest (str:join "" ("{\"root\":" (cw:text (cw:root)) ",\"digest\":\"fixture\",\"binary\":" (cw:text $cetta)
                                       ",\"binary_sha256\":null,\"run\":" (cw:text $token) ",\"phase\":\"reserved\",\"at\":"
                                       (json:stringify-python (system:wall-time)) "}")))
              ($_ (fs:write $path $manifest)))
         $token))))
; The worker runs from the bundle its reservation names (a launch freezes
; one), as a launcher starts it; the checkout when it names none.
(= (cw:bundle $session)
   (let* (($manifest (preq:parse (fs:read-text (path:join $session "runtime.json"))))
          ($named (cw:plain (preq:get $manifest "root" JsonNull))))
     (if (and (== (get-type $named) String) (fs:exists (path:join $named "coding_main.metta"))) $named (cw:root))))
(= (cw:run $world $session $extra)
   (let* (($token (cw:reserve $session))
          ($env (cw:env $world (cons-atom ("METTACLAW_CODING_RUN_TOKEN" $token) $extra)))
          ($bundle (cw:bundle $session))
          ($cetta (path:join (cw:core) "cetta")) ($main (path:join $bundle "coding_main.metta")))
     (proc:run ($cetta "--lang" "petta" "--import-mode" "ancestor-walk" $main $session) $bundle $env 120000 4194304)))
; A probe importing src/MODULE, run from CWD.
(= (cw:probe $world $forms $module $cwd $extra)
   (let* (($probe (nq:path $world "coding_probe.metta"))
          ($source (str:join "" ("!(import! &self (library lib_import))\n!(import! &self " (repr (path:join (path:join (cw:root) "src") $module)) ")\n" $forms)))
          ($_ (fs:write $probe $source))
          ($env (cw:env $world $extra)) ($cetta (path:join (cw:core) "cetta")))
     (proc:run ($cetta "--lang" "petta" "--import-mode" "ancestor-walk" $probe) $cwd $env 60000 4194304)))
(= (cw:stdout $ran) (case $ran (((proc:exited $code $out $err) $out) ($other (repr $other)))))
(= (cw:exit $ran) (case $ran (((proc:exited $code $out $err) $code) ($other -1))))
; The peer's requests, parsed, in order.
(= (cw:request $world $n) (preq:parse (fs:read-text (nq:path $world (format-args "request-{}.body" ($n))))))
(= (cw:requests $world) (cw:requests-from $world 1 (nq:posts $world)))
(= (cw:requests-from $world $n $count)
   (if (> $n $count) () (let $first (cw:request $world $n) (cons-atom $first (cw:requests-from $world (+ $n 1) $count)))))
(= (cw:items $array) (case $array (((JsonArray $items) $items) ($other ()))))
(= (cw:plain $value) (case $value (((JsonString $text) $text) ((JsonNumber $digits) (str:string->number $digits)) ($other $other))))
(= (cw:messages $request) (cw:items (preq:get $request "messages" (JsonArray ()))))
(= (cw:content $message) (cw:plain (preq:get $message "content" (JsonString ""))))
(= (cw:guidance-message $request)
   (let $found (filter-atom (cw:messages $request) $message (str:starts-with (cw:content $message) "# AGENTS.md instructions for "))
     (if (== $found ()) "" (cw:content (car-atom $found)))))
(= (cw:snapshot $session) (preq:get (preq:parse (fs:read-text (path:join $session "guidance.json"))) "payload" (JsonObject ())))
; The snapshot's sources as (path text).
(= (cw:sources $session)
   (map-atom (cw:items (preq:get (cw:snapshot $session) "sources" (JsonArray ()))) $row
     (let* (($path (cw:plain (preq:get $row "path" JsonNull))) ($text (cw:plain (preq:get $row "text" JsonNull)))) ($path $text))))
(= (cw:state $session) (cw:plain (preq:get (preq:parse (fs:read-text (path:join $session "state.json"))) "status" JsonNull)))
(= (cw:report $session) (let $path (path:join $session "report.txt") (if (fs:exists $path) (fs:read-text $path) "")))
(= (cw:count-in $items $needle) (size-atom (filter-atom $items $item (nt:contains $item $needle))))
; A fresh folder under /tmp, outside every repository (the home folder is one),
; made once per process and removed by cw:remove-outside.
!(bind! &cw-outside (new-state none))
(= (cw:outside)
   (case (get-state &cw-outside)
     ((none (let* (($env (nt:environment (nt:required-env "HOME")))
                   ; A failed claim ends its process before cleanup: an hour-old folder is a crashed run's.
                   ($_ (proc:run ("find" "/tmp" "-maxdepth" "1" "-name" "godelclaw-coding-*" "-mmin" "+60" "-exec" "rm" "-rf" "--" "{}" "+") "/" $env 30000 4096))
                   ($made (str:trim (cw:stdout (proc:run ("mktemp" "-d" "/tmp/godelclaw-coding-XXXXXX") "/" $env 10000 4096))))
                   ($_ (change-state! &cw-outside $made)))
              $made))
      ($made $made))))
(= (cw:remove-outside)
   (let $made (get-state &cw-outside)
     (if (and (== (get-type $made) String) (str:starts-with $made "/tmp/godelclaw-coding-"))
       (proc:run ("rm" "-rf" "--" $made) "/" (nt:environment (nt:required-env "HOME")) 30000 4096)
       True)))
