; The coding-session verbs of the agent (src/coding_work.metta) over an
; estate of sessions pinned to fixture bundles, with a real ledger server
; behind a relay that counts the LLM ledger's backend selections. A refused
; resume names its reason and the way forward, launches nothing and leaves
; the session's files as they were; work-status asks the ledger once however
; many sessions it lists, and once for a line and its detail; the context
; view through the ledger shows every branch, the same twice, and its summary
; and off settings; hold and archive record their labels and refusals, and a
; resume moves the hold aside and launches.
!(import! &self ../task_context_fixture.metta)
!(import! &self ../support/ledger_relay.metta)
!(import! &self (library json))
!(import! &self (library list))
!(import! &self (library re))

(= (cev:root) (nt:required-env "TEST_REPOSITORY"))
(= (cev:home) (nt:required-env "HOME"))
(= (cev:stop $label $seen) (let* (($_ (println! (CEV_STEP_FAILED $label $seen))) ($_ (tcf:stop))) (system:exit 1)))
(= (cev:has? $text $part) (case (str:find $text $part) (((TextNotFound $missing) False) ($found True))))
(= (cev:all? $results) (== (unique-atom $results) (True)))
(= (cev:matches? $pattern $text) (== (re:is-match (re:compile $pattern) $text) True))
(= (cev:sh $script $args)
   (let* (($env (nt:environment (cev:home))) ($argv (list:append ("/bin/sh" "-c" $script "sh") $args)))
     (case (proc:run $argv "/" $env 30000 1048576) (((proc:exited 0 $out $err) $out) ($failed (cev:stop sh ($script $failed)))))))
(= (cev:epoch $when) (str:trim (cev:sh "date -d \"$1\" +%s" ($when))))
(= (cev:touch $path $when) (cev:sh "touch -m -d \"$1\" \"$2\"" ($when $path)))
(= (cev:fixed) "2026-10-23 12:00:00")
(= (cev:pinned) "2026-10-22 09:00:00")
(= (cev:zeros) "00000000000000000000000000000000000000000000000000000000")
(= (cev:current-digest) (str:concat "aaaa1111" (cev:zeros)))
(= (cev:old-digest) (str:concat "8acffdbd" (cev:zeros)))
(= (cev:unused-digest) (str:concat "cccc3333" (cev:zeros)))
(= (cev:engine-text) "#!/bin/sh\nexit 0\n")
(= (cev:engine-hash) (str:sha256 (cev:engine-text)))
(= (cev:write $path $text) (let* (($_ (fs:make-directories (path:dirname $path) 448)) ($_ (fs:write $path $text))) $path))
(= (cev:read $path) (if (fs:exists $path) (fs:read-text $path) none))

;; ------------------------------------------------------------ the estate

; An estate NAME: memory/coding-runtimes with the current bundle (it has
; src/llm_ledger.metta), an old one from before the native LLM ledger and an
; unused one; memory/coding; the fixture engine; the agent's lifecycle file;
; and fake systemctl and systemd-run that record launches.
(= (cev:estate $name)
   (let* (($d (path:join (cev:home) $name))
          ($runtimes (path:join $d "memory/coding-runtimes"))
          ($current (path:join $runtimes (cev:current-digest)))
          ($old (path:join $runtimes (cev:old-digest)))
          ($unused (path:join $runtimes (cev:unused-digest)))
          ($_ (cev:write (path:join $current "coding_main.metta") "; main\n"))
          ($_ (cev:write (path:join $current "src/llm_ledger.metta") "; native ledger\n"))
          ($_ (cev:write (path:join $old "coding_main.metta") "; old main\n"))
          ($_ (fs:make-directories (path:join $old "src") 448))
          ($_ (cev:write (path:join $unused "coding_main.metta") "; unused\n"))
          ($_ (fs:make-directories (path:join $unused "src") 448))
          ($_ (fs:make-directories (path:join $d "memory/coding") 448))
          ($engine (cev:write (path:join $d "cetta-engine") (cev:engine-text)))
          ($_ (fs:set-mode $engine 493))
          ($_ (cev:write (path:join $d "lifecycle.json") "{\"schema\":1,\"state\":\"running\"}"))
          ($ctl (cev:write (path:join $d "fixture_bin/systemctl")
                  "#!/bin/sh\nif [ \"$1 $2 $3\" = \"--user is-active --quiet\" ]; then\n  case \"$*\" in *-work-running-target.scope) exit 0;; esac\n  [ -e \"$FIXTURE_SCOPE_ACTIVE\" ] && exit 0\n  exit 3\nfi\nexit 0\n"))
          ($run (cev:write (path:join $d "fixture_bin/systemd-run")
                  "#!/bin/sh\nset -C\n( : > \"$FIXTURE_SCOPE_ACTIVE\" ) 2>/dev/null || exit 1\nprintf '%s\\n' \"$*\" >> \"$FIXTURE_SCOPE_LAUNCHES\"\n"))
          ($_ (fs:set-mode $ctl 493)) ($_ (fs:set-mode $run 493)))
     $d))
(= (cev:bundle $d $which)
   (case $which ((current (path:join $d (str:concat "memory/coding-runtimes/" (cev:current-digest))))
                 (old (path:join $d (str:concat "memory/coding-runtimes/" (cev:old-digest))))
                 ($path $path))))
(= (cev:option $options $key $default)
   (let $found (filter-atom $options $pair (== (index-atom $pair 0) $key))
     (if (== $found ()) $default (index-atom (car-atom $found) 1))))
(= (cev:field $key $value) (str:concat (repr $key) (str:concat ":" $value)))
(= (cev:object $fields) (str:concat "{" (str:concat (str:join "," $fields) "}")))
; A session NAME, as the coding worker leaves one: its task, its state (unless
; (write-state False)) and its pin (unless (pin False)), each dated.
(= (cev:session $d $name $options)
   (let* (($session (path:join $d (str:concat "memory/coding/" $name)))
          ($fixed (cev:epoch (cev:fixed)))
          ($task (cev:write (path:join $session "task.json")
                   (cev:object ((cev:field "task" (repr (str:concat "Task for " $name))) (cev:field "workdir" (repr $d))
                                (cev:field "model" "\"fixture-model\"") (cev:field "effort" "\"high\"")))))
          ($_ (cev:touch $task (cev:fixed)))
          ($status (cev:option $options status "stopped"))
          ($_ (if (cev:option $options write-state True)
                (let $state (cev:write (path:join $session "state.json")
                              (cev:object ((cev:field "status" (repr $status)) (cev:field "steps" "3") (cev:field "progress" "\"step 3\"")
                                           (cev:field "inbox" "0") (cev:field "updated" (str:concat $fixed ".0")))))
                  (cev:touch $state (cev:fixed)))
                True))
          ($_ (if (cev:option $options pin True) (cev:pin $d $session $options) True)))
     $session))
(= (cev:pin $d $session $options)
   (let* (($which (cev:option $options bundle current))
          ($root (cev:bundle $d $which))
          ($digest (case $which ((current (cev:current-digest)) (old (cev:old-digest)) ($other "deadbeefdeadbeefdeadbeefdeadbeefdeadbeefdeadbeefdeadbeefdeadbeef"))))
          ($binary (cev:option $options binary (path:join $d "cetta-engine")))
          ($sha (cev:option $options binary-sha256 (cev:engine-hash)))
          ($phase (cev:option $options phase "ended"))
          ($fields (list:append ((cev:field "root" (repr $root)) (cev:field "digest" (repr $digest)) (cev:field "binary" (repr $binary)))
                     (list:append (if (== $sha none) () ((cev:field "binary_sha256" (repr $sha))))
                                  (if (== $phase none) () ((cev:field "phase" (repr $phase)))))))
          ($runtime (cev:write (path:join $session "runtime.json") (cev:object $fields))))
     (cev:touch $runtime (cev:pinned))))
; A hold (with a review day, or none) or an archive, as work-hold and work-archive record it.
(= (cev:label $session $kind $why $review)
   (let* (($at (str:concat (str:trim (cev:sh "date +%s" ())) ".0"))
          ($inner (if (== $kind "hold")
                    (cev:object ((cev:field "at" $at) (cev:field "review" (if (== $review none) "null" (repr $review))) (cev:field "why" (repr $why))))
                    (cev:object ((cev:field "at" $at) (cev:field "why" (repr $why)))))))
     (cev:write (path:join $session "lifecycle.json") (str:concat (cev:object ((cev:field $kind $inner))) "\n"))))

;; ------------------------------------------------------------ the agent's verbs

(= (cev:env $d $socket)
   (let* (($path (str:concat (path:join $d "fixture_bin") (str:concat ":" (system:getenv-or-default "PATH" "/usr/bin:/bin"))))
          ($base (("PATH" $path) ("HOME" (cev:home)) ("LANG" "C.UTF-8") ("LC_ALL" "C.UTF-8")
                  ("METTACLAW_ACTIVE_ENGINE" "cetta") ("METTACLAW_ENGINE" "cetta")))
          ($paths (map-atom (("METTACLAW_ENGINE_STATE_PATH" "engine") ("METTACLAW_LLM_LEDGER_PATH" "ledger.db")
                             ("METTACLAW_COGNITIVE_HEALTH_PATH" "health.json") ("METTACLAW_LLM_COMPLETION_PATH" "completion.json")
                             ("METTACLAW_PROVIDER_OBSERVATION_PATH" "providers.json") ("METTACLAW_RECYCLE_REQUEST_PATH" "recycle")
                             ("METTACLAW_WAKE_REQUEST_PATH" "wake") ("METTACLAW_LIFECYCLE_PATH" "lifecycle.json")
                             ("METTACLAW_MODEL_STATE_PATH" "model") ("FIXTURE_SCOPE_ACTIVE" "scope.active")
                             ("FIXTURE_SCOPE_LAUNCHES" "scope.launches"))
                    $pair (let* (($name (index-atom $pair 0)) ($file (path:join $d (index-atom $pair 1)))) ($name $file))))
          ($fixture (("SYNTHETIC_MODEL" "fixture-model") ("METTACLAW_INSTANCE" "fixture")))
          ($ledger (if (== $socket none) () (("METTACLAW_INPUT_LEDGER_SOCKET" $socket)))))
     (list:append (list:append $base $paths) (list:append $fixture $ledger))))
; FORMS run by the agent's coding verbs, from the estate, with the ledger at SOCKET (or none).
(= (cev:probe $d $forms $socket)
   (let* (($probe (path:join $d "estate_probe.metta"))
          ($work (path:join (cev:root) "src/coding_work.metta"))
          ($estate (path:join (cev:root) "src/coding_estate_cetta.metta"))
          ($_ (fs:write $probe (str:join "" ("!(import! &self (library lib_import))\n!(import! &self " (repr $work) ")\n!(import! &self " (repr $estate) ")\n" $forms))))
          ($env (cev:env $d $socket))
          ($cetta (path:join (nt:required-env "NATIVE_TEST_CORE") "cetta")))
     (case (proc:run ($cetta "--lang" "petta" "--import-mode" "ancestor-walk" $probe) $d $env 60000 4194304)
       (((proc:exited 0 $out $err) $out)
        ($failed (cev:stop probe ($forms $failed)))))))
; The context view of the estate on TODAY, its LLM-ledger selections counted:
; (CevViewV1 view selections), through a relay to the ledger, or with a
; regular file where the socket would be (unreachable).
(= (cev:view $d $name $outcome)
   (let* (($out (path:join $d (str:concat $name ".view")))
          ($forms (str:join "" ("!(let $v (estate:context-view-root " (repr $d) " \"2026-10-25\") (fs:write " (repr $out)
                                " (if (== $v EstateMissing) \"__MISSING__\" $v)))\n"))))
     (case $outcome
       ((unreachable
         (let* (($dead (cev:write (path:join $d (str:concat $name ".dead.sock")) "")) ($_ (cev:probe $d $forms $dead)))
           (CevViewV1 (cev:read $out) 0)))
        (native
         (let* (($relay (lrl:marking $name (tcf:socket) "llm-selection"))
                ($_ (cev:probe $d $forms (lrl:socket $relay)))
                ($events (lrl:end $relay)))
           (CevViewV1 (cev:read $out) (size-atom (filter-atom $events $e (== $e "marked"))))))))))
(= (cev:lines $text) (filter-atom (str:split "\n" $text) $line (not (== $line ""))))

;; ------------------------------------------------------------ a refused resume

(= (cev:refused-resume)
   (let* (($d (cev:estate "refused"))
          ($changed (cev:session $d "work-changed" ((binary-sha256 "0000000000000000000000000000000000000000000000000000000000000000"))))
          ($_ (cev:write (path:join $changed "run.log") "original run log\n"))
          ($_ (cev:write (path:join $changed "inbox.jsonl") "\"prior guidance\"\n"))
          ($unavailable (cev:session $d "work-unavailable" ((bundle old))))
          ($_ (cev:write (path:join $unavailable "run.log") "unavailable run log\n"))
          ($_ (cev:write (path:join $unavailable "inbox.jsonl") "\"prior unavailable\"\n"))
          ($files (map-atom ("state.json" "inbox.jsonl" "run.log") $f
                    (let* (($a (cev:read (path:join $changed $f))) ($b (cev:read (path:join $unavailable $f)))) ($f $a $b))))
          ($out (cev:probe $d "!(println! (work-resume \"work-changed\"))\n!(println! (work-resume \"work-unavailable\"))\n!(println! (work-status))\n" none))
          ($after (map-atom ("state.json" "inbox.jsonl" "run.log") $f
                    (let* (($a (cev:read (path:join $changed $f))) ($b (cev:read (path:join $unavailable $f)))) ($f $a $b))))
          ($changed-text (str:join "" ("work-resume: its engine binary has changed; this session cannot resume on its pin. "
                                       "Move it to the current runtime with (work-resume \\\"work-changed\\\" \\\"current\\\"), "
                                       "start a new session with (work \\\"...\\\"), or set it aside with (work-archive \\\"work-changed\\\" \\\"why\\\")."))))
     (if (and (and (cev:has? $out $changed-text)
                   (cev:has? $out "work-resume: the LLM ledger's backend selection is unavailable (unreachable); its pin cannot be checked now. Try again later."))
              (and (and (cev:has? $out "unverified: the LLM ledger's backend selection is unavailable (unreachable)")
                        (not (fs:exists (path:join $d "scope.launches"))))
                   (== $files $after)))
       True (cev:stop refused-resume ($out $files $after)))))

;; ------------------------------------------------------------ one ledger question per listing

(= (cev:first-field $line) (car-atom (str:split " · " $line)))
(= (cev:status-once)
   (let* (($d (cev:estate "status"))
          ($_ (map-atom (0 1 2 3 4) $n (cev:session $d (str:concat "work-matched-" (repr $n)) ((bundle old)))))
          ($_ (cev:session $d "work-unpinned" ((status "failed") (pin False))))
          ($relay (lrl:marking "status-all" (tcf:socket) "llm-selection"))
          ($out (cev:probe $d "!(println! (work-status))\n" (lrl:socket $relay)))
          ($asked (size-atom (filter-atom (lrl:end $relay) $e (== $e "marked"))))
          ($lines (filter-atom (str:split "\n" $out) $line (str:starts-with $line "work-")))
          ($names (map-atom $lines $line (cev:first-field $line)))
          ($matched (map-atom (0 1 2 3 4) $n
                      (cev:has? $out (str:join "" ("work-matched-" (repr $n) " · stopped · 3 steps · fixture-model high · report= · pin 8acffdbd 2026-10-22 · "
                                                   "needs-current: it uses the retired SQLite LLM ledger")))))
          ($single-relay (lrl:marking "status-one" (tcf:socket) "llm-selection"))
          ($single (cev:probe $d "!(println! (work-status \"work-matched-0\"))\n" (lrl:socket $single-relay)))
          ($asked-single (size-atom (filter-atom (lrl:end $single-relay) $e (== $e "marked"))))
          ($detail (str:join "" ("pin: bundle " (cev:old-digest) " · engine cetta-engine (recorded " (cev:engine-hash) ", current "
                                 (cev:engine-hash) ") · needs-current: it uses the retired SQLite LLM ledger"))))
     (if (and (and (== $names ("work-matched-0" "work-matched-1" "work-matched-2" "work-matched-3" "work-matched-4" "work-unpinned"))
                   (and (cev:all? $matched) (cev:has? $out "work-unpinned · failed · 3 steps · fixture-model high · report= · unpinned · Task for work-unpinned")))
              (and (== $asked 1) (and (cev:has? $single $detail) (== $asked-single 1))))
       True (cev:stop status-once ($out $asked $single $asked-single)))))

;; ------------------------------------------------------------ every branch of the view

(= (cev:every-branch)
   (let* (($d (cev:estate "branches"))
          ($_ (cev:session $d "work-01-done" ((status "done"))))
          ($_ (cev:session $d "work-02-unpinned" ((status "failed") (pin False))))
          ($_ (cev:session $d "work-03-retired" ((bundle old))))
          ($_ (cev:session $d "work-04-no-hash" ((status "interrupted") (binary-sha256 none))))
          ($_ (cev:session $d "work-05-resumable" ((status "running"))))
          ($_ (cev:session $d "work-06-changed" ((binary-sha256 "ffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffff"))))
          ($_ (cev:session $d "work-07-engine-gone" ((binary (path:join $d "absent-engine")))))
          ($_ (cev:session $d "work-08-pretoken" ((phase none))))
          ($_ (cev:label (cev:session $d "work-09-held-future" ()) "hold" "waiting on upstream" "2026-11-10"))
          ($_ (cev:label (cev:session $d "work-10-held-past" ()) "hold" "check after release" "2026-10-20"))
          ($_ (cev:label (cev:session $d "work-11-held-indef" ((status "failed"))) "hold" "parked indefinitely" none))
          ($_ (cev:label (cev:session $d "work-12-archived" ()) "archive" "superseded" none))
          ($_ (cev:session $d "work-13-launching" ((phase "reserved"))))
          ($_ (cev:session $d "work-14-nostate" ((write-state False))))
          ((CevViewV1 $first $asked) (cev:view $d "first" native))
          ((CevViewV1 $second $asked-again) (cev:view $d "second" native))
          ($lines (cev:lines $first))
          ($head (str:join "" ("CODING_SESSIONS 14: 1 done · 1 failed · 4 stopped · 1 interrupted · 1 running · 1 launching · 1 unknown · "
                               "3 held · 1 archived · needs-current 4 · unverified 1 · resumable 8 · unpinned 1 · runtimes 3 (0 MB; 1 used by no open session)")))
          ($shown (map-atom ("work-03-retired stopped 2026-10-23 · pin 8acffdbd 2026-10-22 · needs-current: it uses the retired SQLite LLM ledger"
                             "work-04-no-hash interrupted 2026-10-23 · pin aaaa1111 2026-10-22 · unverified: engine not recorded"
                             "work-06-changed stopped 2026-10-23 · pin aaaa1111 2026-10-22 · needs-current: its engine binary has changed"
                             "work-07-engine-gone stopped 2026-10-23 · pin aaaa1111 2026-10-22 · needs-current: its engine binary is gone"
                             "work-08-pretoken stopped 2026-10-23 · pin aaaa1111 2026-10-22 · needs-current: its runtime predates run tokens"
                             "work-10-held-past stopped 2026-10-23 · pin aaaa1111 2026-10-22 · resumable · held until 2026-10-20: check after release")
                    $line (not (== (filter-atom $lines $l (== $l $line)) ()))))
          ($hidden (map-atom ("work-01-done" "work-09-held-future" "work-11-held-indef" "work-12-archived") $name
                     (not (cev:has? $first (str:concat "\n" (str:concat $name " "))))))
          ($_ (cev:write (path:join $d "memory/coding-settings.json") "{\"context\": \"summary\"}"))
          ((CevViewV1 $summary $asked-summary) (cev:view $d "summary" native))
          ($_ (cev:write (path:join $d "memory/coding-settings.json") "{\"context\": \"off\"}"))
          ($off (cev:probe $d "!(println! (estate:load))\n" none)))
     (if (and (and (and (== $first $second) (== $asked 1)) (and (== (car-atom $lines) $head) (cev:all? $shown)))
              (and (and (cev:has? $first "work-13-launching launching since") (cev:all? $hidden))
                   (and (== $summary (str:join "\n" ((car-atom $lines) (index-atom $lines (- (size-atom $lines) 1)))))
                        (cev:has? $off "(\"missing\")"))))
       True (cev:stop every-branch ($first $asked $summary $off)))))

;; ------------------------------------------------------------ hold, archive, resume

(= (cev:lifecycle)
   (let* (($d (cev:estate "lifecycle"))
          ($hold (cev:session $d "work-hold-target" ()))
          ($_ (cev:session $d "work-archive-target" ((status "failed"))))
          ($_ (cev:session $d "work-running-target" ((status "running"))))
          ($out (cev:probe $d (str:join "" ("!(println! (work-hold \"work-hold-target\" \"waiting for review\" \"2026-11-15\"))\n"
                                            "!(println! (work-archive \"work-archive-target\" \"obsolete experiment\"))\n"
                                            "!(println! (work-hold \"work-running-target\" \"note on running\"))\n"
                                            "!(println! (work-hold \"work-hold-target\" \"bad\" \"not-a-date\"))\n"
                                            "!(println! (work-hold \"missing-id\" \"why\"))\n"
                                            "!(println! (work-archive \"missing-id\" \"why\"))\n"
                                            "!(println! (work-status \"work-hold-target\"))\n"
                                            "!(println! (setting \"work\" \"context\"))\n"
                                            "!(println! (setting \"work\" \"context\" \"summary\"))\n")) none))
          ($expected ("WORK_HELD_UNTIL 2026-11-15 work-hold-target" "WORK_ARCHIVED work-archive-target" "WORK_HELD work-running-target"
                      "work-hold: invalid review date \\\"not-a-date\\\"; use YYYY-MM-DD" "work-hold: no session missing-id"
                      "work-archive: no session missing-id" "lifecycle: hold until 2026-11-15: waiting for review"))
          ($said (map-atom $expected $text (cev:has? $out $text)))
          ($pinned (and (cev:has? $out (str:concat "pin: bundle " (cev:current-digest)))
                        (cev:has? $out (str:concat "engine cetta-engine (recorded " (cev:engine-hash)))))
          ($settings (json:parse-python (fs:read-text (path:join $d "memory/coding-settings.json"))))
          ($label (json:parse-python (fs:read-text (path:join $hold "lifecycle.json"))))
          ($_ (cev:write (path:join $d "memory/coding-settings.json") "{\"context\": \"open\"}"))
          ((CevViewV1 $before $none-asked) (cev:view $d "before" unreachable))
          ($resumed (cev:probe $d "!(println! (work-resume \"work-hold-target\"))\n" none))
          ($previous (json:parse-python (fs:read-text (path:join $hold "lifecycle.previous.json"))))
          ((CevViewV1 $after $none-asked-again) (cev:view $d "after" unreachable)))
     (if (and (and (and (cev:all? $said) $pinned)
                   (and (== (repr $settings) (repr (json:parse-python "{\"context\": \"summary\"}")))
                        (cev:has? (repr $label) "\"review\" \"2026-11-15\"")))
              (and (and (and (not (cev:has? $before "\nwork-hold-target ")) (not (cev:has? $before "\nwork-archive-target ")))
                        (cev:has? $before "work-running-target running 2026-10-23 · pin aaaa1111 2026-10-22 · resumable · held: note on running"))
                   (and (and (cev:has? $resumed "WORK_RESUMING work-hold-target") (not (fs:exists (path:join $hold "lifecycle.json"))))
                        (and (and (cev:has? (repr $previous) "\"why\" \"waiting for review\"") (cev:has? (repr $previous) "\"review\" \"2026-11-15\""))
                             (cev:matches? "\nwork-hold-target launching since [0-9]{4}-[0-9]{2}-[0-9]{2} · pin aaaa1111 [0-9]{4}-[0-9]{2}-[0-9]{2} · resumable\n" $after)))))
       True (cev:stop lifecycle ($out $settings $label $before $resumed $previous $after)))))

!(let $_ (tcf:start "estate-ledger") True)
!(nt:require a-refused-resume-names-its-reason-launches-nothing-and-keeps-its-files (cev:refused-resume))
!(nt:require work-status-asks-the-ledger-once-across-its-sessions (cev:status-once))
!(nt:require the-view-through-a-real-ledger-shows-every-branch (cev:every-branch))
!(nt:require hold-and-archive-record-their-labels-and-a-resume-moves-the-hold-aside (cev:lifecycle))

!(let* (($_ (tcf:stop)) ($_ (nt:all-ran 4))) (println! UNIT_CODING_ESTATE_VERBS_OK))
