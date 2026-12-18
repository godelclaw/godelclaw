; The coding estate's observation of what it finds on disk
; (src/coding_estate_cetta.metta, src/coding_estate_io_cetta.metta), each
; observation a fresh engine process run from the estate, as the agent's
; verbs observe it. A missing or misplaced memory/coding is missing; malformed
; JSON, non-object roots, duplicate keys, CR LF, invalid UTF-8 and hidden
; entries read as empty or last-key values and the sessions still list;
; unreadable directories count nothing, make the source unavailable, or make
; it missing. An engine path with an embedded NUL is never observed by its
; valid prefix. Paths keep their POSIX spelling, as an independent POSIX path
; library gives it; world facts refresh between views in one process; runs
; logs split at a line separator as Python's splitlines does, drop a torn
; tail, skip malformed and non-object lines, replace invalid
; UTF-8, fall back to the pin date for a non-numeric time, read a Boolean time
; as an epoch second, and read a directory as no runs. The LLM ledger's
; backend selection has six outcomes (none asked, native, legacy, importing,
; unsupported, timeout, unreachable), each asked once per observation. An
; engine reached through a symlink is hashed; a broken link or a directory is
; gone; a reservation dates from its own time or the session's; a negative
; time and a mtime a hair before midnight read as their calendar days; an
; out-of-range time, even in an unlisted done session, makes the source
; unavailable. Runtimes count their own blocks, a hard link once per name,
; never through a link below their root, unreadable entries as nothing, and a
; linked runtime root through its link; Unicode and quotes in session ids
; and labels, and a linked session, read as written. Observing creates, edits
; and touches nothing, and a tree the OS keeps read-only reads the same. Warm
; views equal the cold one and come faster, and a changed engine or runtime
; invalidates them. Blocks and dates need no external find, nor its locale.
!(import! &self ../native_test_support.metta)
!(import! &self ../../src/coding_estate_cetta.metta)
!(import! &self ../support/ledger_relay.metta)
!(import! &self (library json))
!(import! &self (library list))
!(import! &self (library re))

(= (cei:root) (nt:required-env "TEST_REPOSITORY"))
(= (cei:home) (nt:required-env "HOME"))
(= (cei:stop $label $seen) (let $_ (println! (CEI_STEP_FAILED $label $seen)) (system:exit 1)))
(= (cei:has? $text $part) (case (str:find $text $part) (((TextNotFound $missing) False) ($found True))))
(= (cei:all? $results) (== (unique-atom $results) (True)))
(= (cei:same? $a $b) (== (repr $a) (repr $b)))
(= (cei:sh $script $args)
   (let* (($env (nt:environment (cei:home))) ($argv (list:append ("/bin/sh" "-c" $script "sh") $args)))
     (case (proc:run $argv "/" $env 30000 1048576) (((proc:exited 0 $out $err) $out) ($failed (cei:stop sh ($script $failed)))))))
(= (cei:epoch $when) (str:trim (cei:sh "date -d \"$1\" +%s" ($when))))
(= (cei:touch $path $when) (cei:sh "touch -m -d \"$1\" \"$2\"" ($when $path)))
(= (cei:day-of $path) (str:trim (cei:sh "date -r \"$1\" +%Y-%m-%d" ($path))))
(= (cei:fixed) "2026-10-23 12:00:00")
(= (cei:pinned) "2026-10-22 09:00:00")
(= (cei:zeros) "00000000000000000000000000000000000000000000000000000000")
(= (cei:current-digest) (str:concat "aaaa1111" (cei:zeros)))
(= (cei:old-digest) (str:concat "8acffdbd" (cei:zeros)))
(= (cei:engine-text) "#!/bin/sh\necho fixture-engine\nexit 0\n")
(= (cei:engine-hash) (str:sha256 (cei:engine-text)))
(= (cei:write $path $text) (let* (($_ (fs:make-directories (path:dirname $path) 448)) ($_ (fs:write $path $text))) $path))
(= (cei:read $path) (if (fs:exists $path) (fs:read-text $path) none))
(= (cei:basename $path) (let $parts (str:split "/" $path) (index-atom $parts (- (size-atom $parts) 1))))
(= (cei:bytes $path $hex) (cei:sh "printf \"$1\" > \"$2\"" ($hex $path)))
(= (cei:not-root?) (not (== (str:trim (cei:sh "id -u" ())) "0")))
(= (cei:verbs) "verbs: (work-status \"id\") (work-resume \"id\" [\"current\"]) (work-hold \"id\" \"why\" [\"YYYY-MM-DD\"]) (work-archive \"id\" \"why\")")

;; ------------------------------------------------------------ the world

; A world NAME: an estate with memory/coding and memory/coding-runtimes (the
; current bundle with the native LLM ledger, an old one without it), and the
; fixture engine beside it: (CeiWorldV1 directory estate).
(= (cei:world $name)
   (let* (($d (path:join (cei:home) $name))
          ($estate (path:join $d "estate"))
          ($runtimes (path:join $estate "memory/coding-runtimes"))
          ($current (path:join $runtimes (cei:current-digest)))
          ($old (path:join $runtimes (cei:old-digest)))
          ($_ (cei:write (path:join $current "coding_main.metta") "; current\n"))
          ($_ (cei:write (path:join $current "src/llm_ledger.metta") "; native\n"))
          ($_ (cei:write (path:join $old "coding_main.metta") "; legacy sqlite\n"))
          ($_ (fs:make-directories (path:join $old "src") 448))
          ($_ (fs:make-directories (path:join $estate "memory/coding") 448))
          ($engine (cei:write (path:join $d "cetta-engine") (cei:engine-text)))
          ($_ (fs:set-mode $engine 493)))
     (CeiWorldV1 $d $estate)))
(= (cei:dir (CeiWorldV1 $d $estate)) $d)
(= (cei:estate (CeiWorldV1 $d $estate)) $estate)
(= (cei:coding (CeiWorldV1 $d $estate)) (path:join $estate "memory/coding"))
(= (cei:runtimes (CeiWorldV1 $d $estate)) (path:join $estate "memory/coding-runtimes"))
(= (cei:engine (CeiWorldV1 $d $estate)) (path:join $d "cetta-engine"))
(= (cei:option $options $key $default)
   (let $found (filter-atom $options $pair (== (index-atom $pair 0) $key))
     (if (== $found ()) $default (index-atom (car-atom $found) 1))))
; A JSON string literal, as json.dumps writes one (control characters escaped).
(= (cei:js $text) (json:stringify (JsonString $text)))
(= (cei:field $key $value) (str:concat (cei:js $key) (str:concat ":" $value)))
(= (cei:object $fields) (str:concat "{" (str:concat (str:join "," $fields) "}")))
(= (cei:optional $key $value) (if (== $value none) () ((cei:field $key $value))))
(= (cei:optional-text $key $value) (if (== $value none) () ((cei:field $key (cei:js $value)))))
; A session NAME under ROOT's memory/coding (the world's estate unless
; (root PATH)): task, state and pin as the coding worker writes them, dated;
; options name what differs.
(= (cei:session $world $name $options)
   (let* (($base (cei:option $options root (cei:estate $world)))
          ($session (path:join $base (str:concat "memory/coding/" $name)))
          ($_ (fs:make-directories $session 448))
          ($fixed (str:concat (cei:epoch (cei:fixed)) ".0"))
          ($_ (if (cei:option $options write-task True)
                (let $task (cei:write (path:join $session "task.json") "{\"task\":\"fixture\"}\n") (cei:touch $task (cei:fixed))) True))
          ($updated (cei:option $options updated $fixed))
          ($_ (if (cei:option $options write-state True)
                (let $state (cei:write (path:join $session "state.json")
                              (cei:object (list:append ((cei:field "status" (cei:js (cei:option $options status "stopped"))) (cei:field "steps" "2"))
                                                       (cei:optional "updated" $updated))))
                  (cei:touch $state (cei:fixed)))
                True))
          ($_ (if (cei:option $options pin True) (cei:pin $world $session $options) True))
          ($_ (cei:touch $session (cei:fixed))))
     $session))
(= (cei:pin $world $session $options)
   (let* (($current (path:join (cei:runtimes $world) (cei:current-digest)))
          ($bundle (cei:option $options bundle $current))
          ($digest (cei:option $options digest (if (== $bundle none) none (cei:basename $bundle))))
          ($binary (cei:option $options binary (cei:engine $world)))
          ($sha (cei:option $options binary-sha256 (cei:engine-hash)))
          ($phase (cei:option $options phase "ended"))
          ($at (cei:option $options at (str:concat (cei:epoch (cei:pinned)) ".0")))
          ($fields (list:append (list:append (cei:optional-text "root" $bundle) (cei:optional-text "digest" $digest))
                     (list:append (list:append (cei:optional-text "binary" $binary) (cei:optional-text "binary_sha256" $sha))
                                  (list:append (cei:optional-text "phase" $phase) (cei:optional "at" $at)))))
          ($runtime (cei:write (path:join $session "runtime.json") (cei:object $fields))))
     (cei:touch $runtime (cei:pinned))))

;; ------------------------------------------------------------ observing

; FORMS in a fresh engine process run from CWD, with the ledger at SOCKET (or none).
(= (cei:run $forms $cwd $socket)
   (cei:run-env $forms $cwd (list:append (nt:environment (cei:home)) (if (== $socket none) () (("METTACLAW_INPUT_LEDGER_SOCKET" $socket))))))
; FORMS with exactly the environment ENV.
(= (cei:run-env $forms $cwd $env)
   (let* (($probe (path:join (cei:home) "estate_io_probe.metta"))
          ($module (path:join (cei:root) "src/coding_estate_cetta.metta"))
          ($_ (fs:write $probe (str:join "" ("!(import! &self " (repr $module) ")\n" $forms))))
          ($cetta (path:join (nt:required-env "NATIVE_TEST_CORE") "cetta")))
     (case (proc:run ($cetta "--lang" "petta" "--import-mode" "ancestor-walk" $probe) $cwd $env 60000 4194304)
       (((proc:exited 0 $out $err) $out)
        ($failed (cei:stop run ($forms $failed)))))))
!(bind! &cei-seq (new-state 0))
; The snapshot, the context view (none when absent) and the source load of
; ROOT on TODAY: (CeiObservedV1 snapshot view load).
(= (cei:observe $root $today $socket)
   (let* (($n (+ (get-state &cei-seq) 1)) ($_ (change-state! &cei-seq $n))
          ($snap (path:join (cei:home) (str:concat "snap-" (repr $n))))
          ($view (path:join (cei:home) (str:concat "view-" (repr $n))))
          ($load (path:join (cei:home) (str:concat "load-" (repr $n))))
          ($forms (str:join "" ("!(fs:write " (repr $snap) " (json:stringify-python-with (estate:snapshot " (repr $root) " " (repr $today)
                                ") ((separators \",\" \":\"))))\n"
                                "!(let $v (estate:context-view-root " (repr $root) " " (repr $today) ")\n   (fs:write " (repr $view)
                                " (if (== $v EstateMissing) \"__MISSING__\" $v)))\n"
                                "!(fs:write " (repr $load) " (repr (estate:load)))\n")))
          ($_ (cei:run $forms $root $socket))
          ($viewed (fs:read-text $view)))
     (CeiObservedV1 (json:parse-python (fs:read-text $snap)) (if (== $viewed "__MISSING__") none $viewed) (str:trim (fs:read-text $load)))))
(= (cei:get $value $key)
   (case $value (((JsonObject $pairs) (cei:pair $pairs $key)) ($other JsonMissing))))
(= (cei:pair $pairs $key)
   (if (== $pairs ()) JsonMissing
     (case (car-atom $pairs) (((JsonPair $name $value) (if (== $name $key) $value (cei:pair (cdr-atom $pairs) $key))) ($odd JsonMissing)))))
(= (cei:items $value) (case $value (((JsonArray $items) $items) ($other ()))))
(= (cei:by-id $snapshot $id)
   (let $found (filter-atom (cei:items (cei:get $snapshot "sessions")) $s (== (cei:get $s "id") $id))
     (if (== (size-atom $found) 1) (car-atom $found) (Error cei:by-id $id))))
(= (cei:empty-object? $value) (cei:same? $value (JsonObject ())))

;; ------------------------------------------------------------ malformed, corrupt and unreadable estates

(= (cei:missing-roots)
   (let* (($d (path:join (cei:home) "roots"))
          ($empty (path:join $d "no_coding_root")) ($_ (fs:make-directories $empty 448))
          ($file (path:join $d "file_coding_root")) ($_ (cei:write (path:join $file "memory/coding") "not a dir\n"))
          ($each (map-atom ($empty $file) $root
                   (case (cei:observe $root "2026-10-25" none)
                     (((CeiObservedV1 $snapshot $view $load)
                       (and (and (== (cei:get $snapshot "available") False) (== (cei:items (cei:get $snapshot "sessions")) ()))
                            (and (== $view none) (== $load "(\"missing\")")))))))))
     (cei:all? $each)))
(= (cei:malformed)
   (let* (($world (cei:world "malformed"))
          ($estate (cei:estate $world)) ($coding (cei:coding $world)) ($runtimes (cei:runtimes $world))
          ($_ (cei:bytes (path:join $estate "memory/coding-settings.json") "\\377\\376{\"context\":\"off\"}"))
          ($_ (fs:make-directories (path:join $coding ".hidden-session") 448))
          ($_ (fs:make-directories (path:join $runtimes ".hidden-runtime") 448))
          ($bad (cei:session $world "work-01-bad-json" ()))
          ($_ (fs:write (path:join $bad "state.json") "{corrupt"))
          ($_ (fs:write (path:join $bad "lifecycle.json") "[1, 2, 3]"))
          ($odd (cei:session $world "work-02-non-dict" ()))
          ($_ (fs:write (path:join $odd "state.json") "\"just-a-string\"\r\n"))
          ($_ (fs:write (path:join $odd "runtime.json") "42"))
          ($_ (cei:bytes (path:join $odd "lifecycle.json") "{\"hold\":{\"why\":\"\\377bad-utf8\"}}"))
          ($dup (cei:session $world "work-03-dup-keys" ((status "running"))))
          ($fixed (str:concat (cei:epoch (cei:fixed)) ".0"))
          ($_ (fs:write (path:join $dup "state.json") (str:join "" ("{\"status\":\"running\",\"status\":\"failed\",\"updated\":" $fixed "}\r\n"))))
          ($_ (fs:write (path:join $dup "lifecycle.json") "{\"hold\":{\"why\":\"first\",\"review\":\"2026-10-20\"},\"hold\":{\"why\":\"second\",\"review\":\"2026-10-21\"}}"))
          ($none (cei:session $world "work-04-nostate-notask" ((write-state False) (write-task False) (pin False))))
          ($_ (cei:touch $none (cei:fixed)))
          ((CeiObservedV1 $snapshot $view $load) (cei:observe $estate "2026-10-25" none))
          ($ids (list:sort (map-atom (cei:items (cei:get $snapshot "sessions")) $s (cei:get $s "id"))))
          ($runtime-ids (map-atom (cei:items (cei:get $snapshot "runtimes")) $r (cei:get $r "id")))
          ($s1 (cei:by-id $snapshot "work-01-bad-json")) ($s2 (cei:by-id $snapshot "work-02-non-dict")) ($s3 (cei:by-id $snapshot "work-03-dup-keys"))
          ($bad-day (cei:day-of (path:join $bad "state.json"))) ($odd-day (cei:day-of (path:join $odd "state.json")))
          ($pin-day (cei:day-of (path:join $odd "runtime.json")))
          ($lines ((str:join "" ("work-01-bad-json unknown " $bad-day " · pin aaaa1111 2026-10-22 · resumable"))
                   (str:join "" ("work-02-non-dict unknown " $odd-day " · pin  " $pin-day " · needs-current: its frozen runtime is gone"))
                   "work-03-dup-keys failed 2026-10-23 · pin aaaa1111 2026-10-22 · resumable · held until 2026-10-21: second"
                   "work-04-nostate-notask unknown 2026-10-23 · unpinned: a resume pins the current runtime"
                   (cei:verbs)))
          ($head (cei:head "2 (0 MB; 1 used by no open session)"))
          ($full (str:join "\n" (cons-atom $head $lines)))
          ($ok (and (and (and (== (cei:get $snapshot "mode") "open") (cei:same? $ids ("work-01-bad-json" "work-02-non-dict" "work-03-dup-keys" "work-04-nostate-notask")))
                         (and (cei:same? $runtime-ids ((cei:old-digest) (cei:current-digest)))
                              (and (cei:empty-object? (cei:get $s1 "state")) (cei:empty-object? (cei:get $s1 "lifecycle")))))
                    (and (and (and (cei:empty-object? (cei:get $s2 "state")) (cei:empty-object? (cei:get $s2 "runtime")))
                              (and (== (cei:get $s2 "runtime_exists") True) (== (cei:get (cei:get $s3 "state") "status") "failed")))
                         (and (cei:same? (cei:get $s3 "lifecycle") (json:parse-python "{\"hold\":{\"why\":\"second\",\"review\":\"2026-10-21\"}}"))
                              (and (== $view $full) (str:starts-with $load "(\"value\" ")))))))
     (if $ok (if (cei:not-root?) (cei:unreadable $world $lines) True) (cei:stop malformed ($snapshot $view $full $load)))))
(= (cei:head $runtimes)
   (str:concat "CODING_SESSIONS 4: 3 unknown · 1 held · needs-current 1 · resumable 2 · unpinned 1 · runtimes " $runtimes))
; Unreadable directories: runtimes searchable but not listable count no
; runtimes; runtimes not searchable make the source unavailable; an
; unlistable memory/coding is missing.
(= (cei:unreadable $world $lines)
   (let* (($estate (cei:estate $world)) ($runtimes (cei:runtimes $world)) ($coding (cei:coding $world))
          ($_ (fs:set-mode $runtimes 73))
          ((CeiObservedV1 $snapshot $view $load) (cei:observe $estate "2026-10-25" none))
          ($listed (and (== (cei:items (cei:get $snapshot "runtimes")) ())
                        (== $view (str:join "\n" (cons-atom (cei:head "0 (0 MB; 0 used by no open session)") $lines)))))
          ($_ (fs:set-mode $runtimes 0))
          ($unavailable (cei:has? (cei:run "!(println! (estate:load))\n" $estate none) "(\"unavailable\")"))
          ($_ (fs:set-mode $runtimes 493))
          ($_ (fs:set-mode $coding 0))
          ((CeiObservedV1 $snapshot2 $view2 $load2) (cei:observe $estate "2026-10-25" none))
          ($_ (fs:set-mode $coding 493))
          ($missing (and (== (cei:get $snapshot2 "available") False) (and (== $view2 none) (== $load2 "(\"missing\")")))))
     (if (and (and $listed $unavailable) $missing) True (cei:stop unreadable ($listed $unavailable $missing $view)))))

; An engine path with an embedded NUL is never hashed by its valid prefix:
; the view is unavailable.
(= (cei:nul-path)
   (let* (($world (cei:world "nul"))
          ($nul (str:from-codepoints (0)))
          ($binary (str:join "" ((cei:engine $world) $nul "suffix")))
          ($_ (cei:session $world "work-nul-engine" ((binary $binary))))
          ($bad-file (str:join "" ("(str:concat " (repr (cei:engine $world)) " (str:concat (str:from-codepoints (0)) \"suffix\"))")))
          ($bad-dir (str:join "" ("(str:concat " (repr (cei:dir $world)) " (str:concat (str:from-codepoints (0)) \"suffix\"))")))
          ($out (cei:run (str:join "" ("!(let $p " $bad-file " (println! (if (or (eio:os-exists? $p) (eio:is-file? $p)) \"NUL_PREFIX_BAD\" \"NUL_FILE_REFUSED\")))\n"
                                       "!(println! (if (eio:is-dir? " $bad-dir ") \"NUL_PREFIX_BAD\" \"NUL_DIR_REFUSED\"))\n"
                                       "!(println! (estate:load))\n"))
                         (cei:estate $world) none)))
     (if (and (and (cei:has? $out "NUL_FILE_REFUSED") (cei:has? $out "NUL_DIR_REFUSED"))
              (and (not (cei:has? $out "NUL_PREFIX_BAD")) (cei:has? $out "(\"unavailable\")")))
       True (cei:stop nul-path $out))))

;; ------------------------------------------------------------ paths, world facts, runs logs

; Normalized path, last name and child, as Python's PurePosixPath gives them.
(= (cei:path-cases) ("" "." ".." "/" "//" "///" "./a" "a//b/./c/" "/a/../b" "//a/./b/" "café/λ" "a/.hidden" "a/..hidden"))
(= (cei:path-golden)
   (("." "" "state.json") ("." "" "state.json") (".." ".." "../state.json") ("/" "" "/state.json") ("//" "" "//state.json")
    ("/" "" "/state.json") ("a" "a" "a/state.json") ("a/b/c" "c" "a/b/c/state.json") ("/a/../b" "b" "/a/../b/state.json")
    ("//a/b" "b" "//a/b/state.json") ("café/λ" "λ" "café/λ/state.json") ("a/.hidden" ".hidden" "a/.hidden/state.json")
    ("a/..hidden" "..hidden" "a/..hidden/state.json")))
(= (cei:paths)
   (let $rows (map-atom (cei:path-cases) $p
                (let* (($normal (eio:path $p)) ($name (eio:basename $p)) ($child (eio:child $normal "state.json"))) ($normal $name $child)))
     (if (cei:same? $rows (cei:path-golden)) True (cei:stop paths $rows))))
(= (cei:engine-hashes $snapshot) (map-atom (cei:items (cei:get $snapshot "sessions")) $s (cei:get $s "engine_hash")))
(= (cei:world-refresh)
   (let* (($world (cei:world "refresh"))
          ($_ (map-atom (0 1 2) $n (cei:session $world (str:concat "work-shared-" (repr $n)) ())))
          ($first (eio:snapshot (cei:estate $world) "2026-10-25"))
          ($changed "changed engine bytes with a different size\n")
          ($_ (fs:write (cei:engine $world) $changed))
          ($second (eio:snapshot (cei:estate $world) "2026-10-25"))
          ($old (cei:engine-hash)) ($new (str:sha256 $changed)))
     (if (and (cei:same? (cei:engine-hashes $first) ($old $old $old)) (cei:same? (cei:engine-hashes $second) ($new $new $new)))
       True (cei:stop world-refresh ((cei:engine-hashes $first) (cei:engine-hashes $second))))))
(= (cei:runs-logs)
   (let* (($world (cei:world "runs"))
          ($pin (str:concat (cei:epoch (cei:pinned)) ".0"))
          ($repin (str:concat (cei:epoch "2026-10-24 16:30:00") ".0"))
          ($torn (cei:session $world "work-runs-torn" ()))
          ($_ (fs:write (path:join $torn "runs.jsonl")
                (str:join "" ("\n{\"run\": 1, \"at\": " $pin "}\r\n[1, 2, 3]\n{malformed middle line}\nnull\n123\n{\"run\": 2, \"at\": " $repin "}"
                              (str:from-codepoints (8232)) "{\"run\": 3, \"torn_tail\": "))))
          ($utf8 (cei:session $world "work-runs-utf8-fallback" ()))
          ($_ (cei:bytes (path:join $utf8 "runs.jsonl") "{\"note\": \"bad\\377byte\", \"at\": \"not-a-number\"}\n"))
          ($boolean (cei:session $world "work-runs-bool-at" ()))
          ($_ (fs:write (path:join $boolean "runs.jsonl") "{\"at\": true}\n"))
          ($directory (cei:session $world "work-runs-dir" ()))
          ($_ (fs:make-directories (path:join $directory "runs.jsonl") 448))
          ((CeiObservedV1 $snapshot $view $load) (cei:observe (cei:estate $world) "2026-10-25" none))
          ($epoch-day (str:trim (cei:sh "date -d @1 +%Y-%m-%d" ())))
          ($runs (map-atom ("work-runs-torn" "work-runs-utf8-fallback" "work-runs-bool-at" "work-runs-dir") $id
                   (let* (($s (cei:by-id $snapshot $id)) ($n (cei:get $s "runs_count")) ($day (cei:get $s "repin_date"))) ($n $day))))
          ($expected ((2 "2026-10-24") (1 "2026-10-22") (1 $epoch-day) (0 JsonNull)))
          ($text (str:join "\n" ("CODING_SESSIONS 4: 4 stopped · resumable 4 · runtimes 2 (0 MB; 1 used by no open session)"
                                 (str:join "" ("work-runs-bool-at stopped 2026-10-23 · pin aaaa1111 2026-10-22 · run 2 · re-pinned " $epoch-day " · resumable"))
                                 "work-runs-dir stopped 2026-10-23 · pin aaaa1111 2026-10-22 · resumable"
                                 "work-runs-torn stopped 2026-10-23 · pin aaaa1111 2026-10-22 · run 3 · re-pinned 2026-10-24 · resumable"
                                 "work-runs-utf8-fallback stopped 2026-10-23 · pin aaaa1111 2026-10-22 · run 2 · re-pinned 2026-10-22 · resumable"
                                 (cei:verbs)))))
     (if (and (cei:same? $runs $expected) (== $view $text)) True (cei:stop runs-logs ($runs $view)))))

;; ------------------------------------------------------------ the ledger's backend selection

; A server of MODULE's ENTRY on a store of its own: (CeiServerV1 handle socket).
(= (cei:serve $name $module $entry)
   (let* (($d (path:join (cei:home) $name)) ($_ (fs:make-directories $d 448))
          ($socket (path:join $d "s.sock"))
          ($worker (path:join (nt:required-env "NATIVE_TEST_CORE") "cetta-value-worker"))
          ($env (list:append (nt:environment (cei:home)) (("CETTA_DB_SOURCE" (path:join $d "store")) ("CETTA_DB_SOCKET" $socket))))
          ($options ((cwd $d) (env $env) (stdout null) (stderr null) (lifetime owner)))
          ($handle (proc:spawn ($worker "--value-bytes" "8388608" "--serve" "--lang" "petta" $module $entry) $options)))
     (if (lrl:wait-path $socket $handle 1500) (CeiServerV1 $handle $socket) (cei:stop server-not-listening $name))))
(= (cei:socket (CeiServerV1 $handle $socket)) $socket)
(= (cei:end-server (CeiServerV1 $handle $socket)) (let* (($_ (proc:cancel $handle)) ($_ (proc:wait $handle 5000))) True))
; A ledger server whose every ledger call answers ANSWER (MeTTa text), on the
; production server's configuration.
(= (cei:custom $name $answer)
   (let* (($module (path:join (cei:home) (str:concat $name ".metta")))
          ($server (path:join (cei:root) "src/input_ledger_server.metta"))
          ($_ (fs:write $module (str:join "" ("!(import! &self " (repr $server) ")\n"
                                              "(= (custom-srv:call (ServiceCallV1 $cfg $peer $state $req))\n   (LedgerAnswersV1 (" $answer ")))\n"
                                              "(= (custom-srv:configuration)\n"
                                              "   (let (ValueServiceV2 $sock $data $routes $limits $maint) (db-server:configuration)\n"
                                              "     (ValueServiceV2 $sock $data\n"
                                              "       (cons-atom (ServiceRouteV1 LedgerCall Write custom-srv:call)\n"
                                              "         (filter-atom $routes $r (let (ServiceRouteV1 $n $m $f) $r (not (== $n LedgerCall)))))\n"
                                              "       $limits $maint)))\n")))))
     (cei:serve $name $module "custom-srv:configuration")))
(= (cei:marked $events) (size-atom (filter-atom $events $e (== $e "marked"))))
; One observation through a relay counting the selections asked:
; (CeiAskedV1 observed asked).
(= (cei:asked $world $name $upstream)
   (let* (($relay (lrl:marking $name $upstream "llm-selection"))
          ($observed (cei:observe (cei:estate $world) "2026-10-25" (lrl:socket $relay)))
          ($events (lrl:end $relay)))
     (CeiAskedV1 $observed (cei:marked $events))))
(= (cei:selection (CeiObservedV1 $snapshot $view $load)) (cei:get $snapshot "selection"))
(= (cei:view-of (CeiObservedV1 $snapshot $view $load)) $view)
(= (cei:shows? $observed $text) (case (cei:view-of $observed) ((none False) ($view (cei:has? $view $text)))))
(= (cei:unknown $why) (json:parse-python (str:join "" ("{\"llm-ledger-sqlite\": [\"unknown\", \"" $why "\"]}"))))
(= (cei:unverified $why) (str:join "" ("unverified: the LLM ledger's backend selection is unavailable (" $why ")")))
(= (cei:selections)
   (let* (($world (cei:world "selection"))
          ($_ (cei:session $world "work-current-only" ()))
          ($native (cei:serve "ledger-native" (path:join (cei:root) "src/input_ledger_server.metta") "db-server:configuration"))
          ; A. No session on a pre-ledger runtime: no question, even with a socket.
          ((CeiAskedV1 $a $a-asked) (cei:asked $world "sel-a" (cei:socket $native)))
          ($a-ok (and (and (cei:same? (cei:selection $a) (JsonObject ())) (== $a-asked 0))
                      (cei:shows? $a "work-current-only stopped 2026-10-23 · pin aaaa1111 2026-10-22 · resumable")))
          ; B. Five sessions on a pre-ledger runtime and a native ledger: one question per evaluation.
          ($old (path:join (cei:runtimes $world) (cei:old-digest)))
          ($_ (map-atom (0 1 2 3 4) $n (cei:session $world (str:concat "work-old-" (repr $n)) ((bundle $old)))))
          ($single-out (path:join (cei:home) "single-view.txt"))
          ($single-relay (lrl:marking "sel-b1" (cei:socket $native) "llm-selection"))
          ($_ (cei:run (str:join "" ("!(fs:write " (repr $single-out) " (estate:context-view-root " (repr (cei:estate $world)) " \"2026-10-25\"))\n"))
                       (cei:estate $world) (lrl:socket $single-relay)))
          ($single-asked (cei:marked (lrl:end $single-relay)))
          ((CeiAskedV1 $b $b-asked) (cei:asked $world "sel-b2" (cei:socket $native)))
          ($b-ok (and (and (== $single-asked 1) (cei:same? (cei:selection $b) (json:parse-python "{\"llm-ledger-sqlite\": \"native\"}")))
                      (and (and (== $b-asked 3) (== (fs:read-text $single-out) (cei:view-of $b)))
                           (cei:shows? $b "work-old-0 stopped 2026-10-23 · pin 8acffdbd 2026-10-22 · needs-current: it uses the retired SQLite LLM ledger"))))
          ($_ (cei:end-server $native))
          ; C. legacy: resumable.
          ($legacy (cei:custom "ledger-legacy" "legacy"))
          ((CeiAskedV1 $c $c-asked) (cei:asked $world "sel-c" (cei:socket $legacy)))
          ($_ (cei:end-server $legacy))
          ($c-ok (and (and (cei:same? (cei:selection $c) (json:parse-python "{\"llm-ledger-sqlite\": \"legacy\"}")) (== $c-asked 3))
                      (cei:shows? $c "work-old-0 stopped 2026-10-23 · pin 8acffdbd 2026-10-22 · resumable")))
          ; D. importing and E. an unrecognized state: unknown, unverified.
          ($importing (cei:custom "ledger-importing" "(Error llm-ledger:selection (unsupported ((llm-ledger-importing 1762000000))))"))
          ((CeiAskedV1 $d $d-asked) (cei:asked $world "sel-d" (cei:socket $importing)))
          ($_ (cei:end-server $importing))
          ($bogus (cei:custom "ledger-bogus" "(Error llm-ledger:selection (unsupported ((bogus-state))))"))
          ((CeiAskedV1 $e $e-asked) (cei:asked $world "sel-e" (cei:socket $bogus)))
          ($_ (cei:end-server $bogus))
          ($de-ok (and (and (and (cei:same? (cei:selection $d) (cei:unknown "importing")) (== $d-asked 3)) (cei:shows? $d (cei:unverified "importing")))
                       (and (and (cei:same? (cei:selection $e) (cei:unknown "unsupported")) (== $e-asked 3)) (cei:shows? $e (cei:unverified "unsupported")))))
          ; F. A listener that never answers: unknown, timeout.
          ($f (cei:stalled-observation $world))
          ; G. Unreachable: an absent socket, a regular file, a dropped connection, a path too long for a socket.
          ($file (cei:write (path:join (cei:home) "not-a-socket.sock") ""))
          ($overlong (cei:write (path:join (cei:home) (str:concat (str:join "" (list:repeat 120 "x")) ".sock")) ""))
          ($closing (lrl:relay-with "sel-g" "/nonexistent" True "close" ()))
          ($unreachable (map-atom ((path:join (cei:home) "missing.sock") $file (lrl:socket $closing) $overlong) $socket
                          (let $o (cei:observe (cei:estate $world) "2026-10-25" $socket)
                            (and (cei:same? (cei:selection $o) (cei:unknown "unreachable")) (cei:shows? $o (cei:unverified "unreachable"))))))
          ($_ (lrl:end $closing)))
     (if (and (and (and $a-ok $b-ok) (and $c-ok $de-ok)) (and $f (cei:all? $unreachable))) True
       (cei:stop selections ($a-ok $b-ok $c-ok $de-ok $f $unreachable)))))
(= (cei:stalled-observation $world)
   (let* (($peer (path:join (cei:home) "stalled-peer")) ($root (cei:root)) ($env (nt:environment (cei:home)))
          ($built (proc:run ("cc" "-std=c11" "-O2" "-Wall" "-Wextra" "-Werror" (path:join $root "tests/fixtures/stalled_unix_peer.c") "-o" $peer)
                            $root $env 60000 65536))
          ($socket (path:join (cei:home) "stalled.sock")) ($count (path:join (cei:home) "stalled.count"))
          ($handle (proc:spawn ($peer $socket $count "60") ((cwd (cei:home)) (env $env) (stdout null) (stderr null) (lifetime owner))))
          ($_ (lrl:wait-path $socket $handle 500))
          ($o (cei:observe (cei:estate $world) "2026-10-25" $socket))
          ($connections (size-atom (lrl:lines $count)))
          ($_ (proc:cancel $handle)) ($_ (proc:wait $handle 5000)))
     (and (and (cei:same? (cei:selection $o) (cei:unknown "timeout")) (>= $connections 1)) (cei:shows? $o (cei:unverified "timeout")))))

;; ------------------------------------------------------------ engines and times

(= (cei:engines-and-times)
   (let* (($world (cei:world "times")) ($d (cei:dir $world))
          ($link (path:join $d "engine-symlink")) ($broken (path:join $d "engine-broken")) ($folder (path:join $d "engine-is-dir"))
          ($_ (cei:sh "ln -s \"$1\" \"$2\" && ln -s \"$3\" \"$4\"" ((cei:engine $world) $link (path:join $d "does-not-exist") $broken)))
          ($_ (fs:make-directories $folder 448))
          ($_ (cei:session $world "work-01-symlink-engine" ((binary $link))))
          ($_ (cei:session $world "work-02-broken-engine" ((binary $broken))))
          ($_ (cei:session $world "work-03-dir-engine" ((binary $folder))))
          ($_ (cei:session $world "work-04-launching-at" ((phase "reserved") (at (str:concat (cei:epoch "2026-10-21 08:00:00") ".0")))))
          ($_ (cei:session $world "work-05-launching-fallback" ((phase "reserved") (at none))))
          ($_ (cei:session $world "work-06-neg-ts" ((updated "-0.25"))))
          ($midnight (cei:session $world "work-07-ns-midnight" ((updated none))))
          ($_ (cei:touch (path:join $midnight "state.json") "2026-10-23 23:59:59.999999900"))
          ((CeiObservedV1 $snapshot $view $load) (cei:observe (cei:estate $world) "2026-10-25" none))
          ($hashes (map-atom ("work-01-symlink-engine" "work-02-broken-engine" "work-03-dir-engine") $id (cei:get (cei:by-id $snapshot $id) "engine_hash")))
          ($negative-day (str:trim (cei:sh "date -d @-0.25 +%Y-%m-%d" ())))
          ($text (str:join "\n" ("CODING_SESSIONS 7: 5 stopped · 2 launching · needs-current 2 · resumable 5 · runtimes 2 (0 MB; 1 used by no open session)"
                                 "work-01-symlink-engine stopped 2026-10-23 · pin aaaa1111 2026-10-22 · resumable"
                                 "work-02-broken-engine stopped 2026-10-23 · pin aaaa1111 2026-10-22 · needs-current: its engine binary is gone"
                                 "work-03-dir-engine stopped 2026-10-23 · pin aaaa1111 2026-10-22 · needs-current: its engine binary is gone"
                                 "work-04-launching-at launching since 2026-10-21 · pin aaaa1111 2026-10-22 · resumable"
                                 "work-05-launching-fallback launching since 2026-10-23 · pin aaaa1111 2026-10-22 · resumable"
                                 (str:join "" ("work-06-neg-ts stopped " $negative-day " · pin aaaa1111 2026-10-22 · resumable"))
                                 "work-07-ns-midnight stopped 2026-10-24 · pin aaaa1111 2026-10-22 · resumable"
                                 (cei:verbs))))
          ($bad (path:join $d "bad_ts_estate"))
          ($_ (cei:session $world "work-bad-ts" ((root $bad) (status "done") (updated "100000000000000000000") (pin False))))
          ($guarded (cei:has? (cei:run "!(println! (estate:load))\n" $bad none) "(\"unavailable\")")))
     (if (and (and (cei:same? $hashes ((cei:engine-hash) JsonNull JsonNull)) (== $view $text))
              (and (== (cei:day-of (path:join $midnight "state.json")) "2026-10-24") $guarded))
       True (cei:stop engines-and-times ($hashes $view $guarded)))))

;; ------------------------------------------------------------ names, links and blocks

; The 512-byte blocks under PATH, counted independently: the root's own and
; each entry's below it, never through a link below the root.
(= (cei:oracle $path)
   (parse (str:trim (cei:sh "t=$(stat -c %b -- \"$1\" 2>/dev/null) || { echo 0; exit 0; }\nf=$(find \"$1/\" -mindepth 1 -printf '%b\\n' 2>/dev/null | awk '{s+=$1} END {print s+0}')\necho $((t + f))" ($path)))))
(= (cei:fill $path $byte $kib) (cei:sh "head -c \"$1\" /dev/zero | tr '\\000' \"$2\" > \"$3\"" ((repr (* $kib 1024)) $byte $path)))
; Python's round, half to even.
(= (cei:round-half-even $x)
   (let* (($down (floor-math $x)) ($fraction (- $x $down)))
     (if (> $fraction 0.5) (+ $down 1) (if (< $fraction 0.5) $down (if (== (% $down 2) 0) $down (+ $down 1))))))
(= (cei:label $session $kind $why $review)
   (let* (($at (str:concat (cei:epoch (cei:fixed)) ".0"))
          ($fields (if (== $kind "hold") ((cei:field "at" $at) (cei:field "review" (cei:js $review)) (cei:field "why" (cei:js $why)))
                     ((cei:field "at" $at) (cei:field "why" (cei:js $why))))))
     (cei:write (path:join $session "lifecycle.json") (str:concat (cei:object ((cei:field $kind (cei:object $fields)))) "\n"))))
(= (cei:names-links-and-blocks)
   (let* (($world (cei:world "names")) ($d (cei:dir $world)) ($runtimes (cei:runtimes $world))
          ($current (path:join $runtimes (cei:current-digest))) ($old (path:join $runtimes (cei:old-digest)))
          ($external (path:join $d "external_target_dir")) ($_ (fs:make-directories $external 448))
          ($_ (cei:fill (path:join $external "big_external.bin") "E" 512))
          ($payload (path:join $current "payload.bin")) ($_ (cei:fill $payload "P" 1600))
          ($_ (cei:sh "ln -- \"$1\" \"$2\" && ln -s -- \"$1\" \"$3\" && ln -s -- \"$4\" \"$5\""
                      ($payload (path:join $current "payload-hardlink.bin") (path:join $current "internal-link.bin")
                       $external (path:join $current "external-dir-link"))))
          ($_ (cei:write (path:join $current "-leading-dash-(dir)/-dash-file.txt") "dash\n"))
          ($locked (path:join $current "locked-sub")) ($_ (fs:make-directories $locked 448)) ($_ (cei:fill (path:join $locked "secret.bin") "S" 64))
          ($real (path:join $d "real_symlinked_runtime"))
          ($_ (cei:write (path:join $real "src/llm_ledger.metta") "; native\n"))
          ($_ (cei:fill (path:join $real "blob.bin") "B" 700))
          ($linked (path:join $runtimes (str:concat "dddd4444" (cei:zeros))))
          ($_ (cei:sh "ln -s -- \"$1\" \"$2\"" ($real $linked)))
          ($unicode (cei:session $world "work-café-λ-\"quoted\"" ((bundle $linked))))
          ($_ (cei:label $unicode "hold" "čekání na \"překlad\" · αβγ" "2026-10-20"))
          ($archived (cei:session $world "work-archived-émoji-✨" ((status "failed"))))
          ($_ (cei:label $archived "archive" "archived \"reason\" — Ω" none))
          ($outside (path:join $d "external_session_target"))
          ($_ (cei:write (path:join $outside "task.json") "{\"task\":\"sym\"}\n"))
          ($fixed (str:concat (cei:epoch (cei:fixed)) ".0"))
          ($_ (cei:write (path:join $outside "state.json") (str:join "" ("{\"status\": \"running\", \"updated\": " $fixed "}"))))
          ($_ (cei:touch $outside (cei:fixed)))
          ($_ (cei:sh "ln -s -- \"$1\" \"$2\"" ($outside (path:join (cei:coding $world) "work-symlinked-session"))))
          ($locking (cei:not-root?))
          ($_ (if $locking (fs:set-mode $locked 0) True))
          ((CeiObservedV1 $snapshot $view $load) (cei:observe (cei:estate $world) "2026-10-25" none))
          ($blocks (map-atom ($old $current $linked) $r (let* (($id (cei:basename $r)) ($n (cei:oracle $r))) ($id $n))))
          ($_ (if $locking (fs:set-mode $locked 493) True))
          ($seen (list:sort (map-atom (cei:items (cei:get $snapshot "runtimes")) $r (let* (($id (cei:get $r "id")) ($n (cei:get $r "blocks"))) ($id $n)))))
          ($total (foldl-atom (map-atom $blocks $b (index-atom $b 1)) 0 $sum $n (+ $sum $n)))
          ($megabytes (cei:round-half-even (/ (* $total 512) 1048576.0)))
          ($text (str:join "\n" ((str:join "" ("CODING_SESSIONS 3: 1 running · 1 held · 1 archived · resumable 2 · unpinned 1 · runtimes 3 ("
                                                (repr $megabytes) " MB; 2 used by no open session)"))
                                 "work-café-λ-\"quoted\" stopped 2026-10-23 · pin dddd4444 2026-10-22 · resumable · held until 2026-10-20: čekání na \"překlad\" · αβγ"
                                 "work-symlinked-session running 2026-10-23 · unpinned: a resume pins the current runtime"
                                 (cei:verbs))))
          ($archive-label (cei:get (cei:by-id $snapshot "work-archived-émoji-✨") "lifecycle"))
          ; The keys in the order the label was written (at, why).
          ($wanted-label (json:parse-python (str:join "" ("{\"archive\": {\"at\": " $fixed ", \"why\": \"archived \\\"reason\\\" — Ω\"}}")))))
     (if (and (and (cei:same? $seen (list:sort $blocks)) (== $view $text)) (cei:same? $archive-label $wanted-label))
       True (cei:stop names-links-and-blocks ($seen $blocks $view $archive-label)))))

;; ------------------------------------------------------------ observing changes nothing

; Every entry under ROOT, never through a link: kind, mode, inode, size,
; modification time in nanoseconds and link target, then each file's digest.
(= (cei:manifest $root)
   (cei:sh "cd \"$1\" && find . -printf '%p|%y|%m|%i|%s|%T@|%l\\n' | LC_ALL=C sort && find . -type f -exec sha256sum {} + 2>/dev/null | LC_ALL=C sort" ($root)))
(= (cei:observe-forms $estate $snap $view)
   (str:join "" ("!(fs:write " (repr $snap) " (json:stringify-python-with (estate:snapshot " (repr $estate) " \"2026-10-25\") ((separators \",\" \":\"))))\n"
                 "!(fs:write " (repr $view) " (estate:context-view-root " (repr $estate) " \"2026-10-25\"))\n"
                 "!(println! (estate:load))\n")))
(= (cei:zero-mutations)
   (let* (($world (cei:world "readonly")) ($estate (cei:estate $world))
          ($fixed (str:concat (cei:epoch (cei:fixed)) ".0"))
          ($open (cei:session $world "work-ro-1-open" ()))
          ($_ (fs:write (path:join $open "runs.jsonl") (str:join "" ("{\"run\":1,\"at\":" $fixed "}\n"))))
          ($held (cei:session $world "work-ro-2-held" ()))
          ($_ (cei:label $held "hold" "do not mutate" "2026-10-20"))
          ($archived (cei:session $world "work-ro-3-arch" ()))
          ($_ (cei:label $archived "archive" "frozen" none))
          ($_ (map-atom ($open $held $archived) $session (cei:touch $session (cei:fixed))))
          ($expected (str:join "\n" ("CODING_SESSIONS 3: 1 stopped · 1 held · 1 archived · resumable 3 · runtimes 2 (0 MB; 1 used by no open session)"
                                     "work-ro-1-open stopped 2026-10-23 · pin aaaa1111 2026-10-22 · run 2 · re-pinned 2026-10-23 · resumable"
                                     "work-ro-2-held stopped 2026-10-23 · pin aaaa1111 2026-10-22 · resumable · held until 2026-10-20: do not mutate"
                                     (cei:verbs))))
          ($before (cei:manifest $estate))
          ($snap (path:join (cei:home) "ro-snap.json")) ($view (path:join (cei:home) "ro-view.txt"))
          ($_ (cei:run (cei:observe-forms $estate $snap $view) $estate none))
          ($untouched (== (cei:manifest $estate) $before))
          ($writable (json:parse-python (fs:read-text $snap)))
          ($view-ok (== (fs:read-text $view) $expected)))
     (if (and $untouched $view-ok)
       (if (cei:not-root?) (cei:read-only-tree $estate $expected $writable) True)
       (cei:stop zero-mutations ($untouched (fs:read-text $view))))))
; The estate chmodded as the OS keeps a read-only tree (files 0444,
; directories 0555), observed, then given its own modes back.
(= (cei:read-only-tree $estate $expected $writable)
   (let* (($modes (path:join (cei:home) "ro-modes.txt"))
          ($_ (cei:sh "cd \"$1\" && find . ! -type l -printf '%m %p\\n' > \"$2\" && find . -type f -exec chmod 0444 {} + && find . -type d -exec chmod 0555 {} +" ($estate $modes)))
          ($snap (path:join (cei:home) "ro-enforced-snap.json")) ($view (path:join (cei:home) "ro-enforced-view.txt"))
          ($out (cei:run (cei:observe-forms $estate $snap $view) $estate none))
          ($_ (cei:sh "cd \"$1\" && while read -r mode path; do chmod \"$mode\" \"$path\"; done < \"$2\"" ($estate $modes)))
          ($same (and (== (fs:read-text $view) $expected) (cei:same? (json:parse-python (fs:read-text $snap)) $writable))))
     (if (and $same (cei:has? $out "(\"value\" ")) True (cei:stop read-only-tree ($same $out)))))

;; ------------------------------------------------------------ caches, and blocks without find

(= (cei:caches)
   (let* (($world (cei:world "caches")) ($estate (cei:estate $world)) ($engine (cei:engine $world)) ($runtimes (cei:runtimes $world))
          ($_ (cei:sh "head -c 4194304 /dev/urandom > \"$1\"" ($engine)))
          ($hash (car-atom (str:split " " (cei:sh "sha256sum -- \"$1\"" ($engine)))))
          ($current (path:join $runtimes (cei:current-digest))) ($old (path:join $runtimes (cei:old-digest)))
          ($extra (path:join $runtimes (str:concat "eeee5555" (cei:zeros))))
          ($_ (cei:write (path:join $extra "src/llm_ledger.metta") "; native\n"))
          ($_ (map-atom ((0 $current) (1 $old) (2 $extra)) $pair
                (let* (($i (index-atom $pair 0)) ($runtime (index-atom $pair 1)))
                  (cei:sh "mkdir -p \"$1/pkg\" && for f in $(seq 0 39); do head -c 16384 /dev/zero | tr '\\000' X > \"$1/pkg/mod_$2_$f.dat\"; done" ($runtime (repr $i))))))
          ($_ (map-atom (0 1 2 3 4 5 6 7 8 9 10 11) $n
                (let* (($name (str:concat "work-bench-" (if (< $n 10) (str:concat "0" (repr $n)) (repr $n))))
                       ($status (if (== (% $n 2) 0) "stopped" "running")))
                  (cei:session $world $name ((status $status) (binary-sha256 $hash))))))
          ($bench (path:join (cei:home) "bench.json"))
          ($mutate "printf CHANGED >> \"$1\" && head -c 2097152 /dev/zero | tr '\\000' Z > \"$2/added_2mb.bin\" && touch -d \"@$(( $(date +%s) + 5 ))\" \"$1\" \"$2\"")
          ($root (repr $estate))
          ($view (str:join "" ("(estate:context-view-root " $root " \"2026-10-25\")")))
          ($forms (str:join "" ("!(import! &self (library proc))\n"
                                "!(let* (($_ (eio:clear-caches!)) ($t0 (system:monotonic-ns)) ($cold " $view ") ($t1 (system:monotonic-ns))\n"
                                "        ($w1 " $view ") ($t2 (system:monotonic-ns)) ($w2 " $view ") ($t3 (system:monotonic-ns))\n"
                                "        ($w3 " $view ") ($t4 (system:monotonic-ns))\n"
                                "        ($mutation (proc:run (\"sh\" \"-c\" " (repr $mutate) " \"sh\" " (repr $engine) " " (repr $current) ") \"/\" inherit 60000 4096))\n"
                                "        ($after " $view "))\n"
                                "   (fs:write " (repr $bench) " (json:stringify-python (JsonObject (\n"
                                "     (JsonPair \"cold_ms\" (/ (- $t1 $t0) 1000000.0)) (JsonPair \"warm1_ms\" (/ (- $t2 $t1) 1000000.0))\n"
                                "     (JsonPair \"warm2_ms\" (/ (- $t3 $t2) 1000000.0)) (JsonPair \"warm3_ms\" (/ (- $t4 $t3) 1000000.0))\n"
                                "     (JsonPair \"cold_view\" $cold) (JsonPair \"mutated\" (case $mutation (((proc:exited 0 $o $e) True) ($other False))))\n"
                                "     (JsonPair \"warm_equal\" (and (== $cold $w1) (and (== $cold $w2) (== $cold $w3)))) (JsonPair \"after_view\" $after))))))\n")))
          ($_ (cei:run $forms $estate none))
          ($receipt (json:parse-python (fs:read-text $bench)))
          ($cold (cei:get $receipt "cold_view")) ($after (cei:get $receipt "after_view"))
          ($warm (list:sort (map-atom ("warm1_ms" "warm2_ms" "warm3_ms") $k (cei:get $receipt $k)))))
     (if (and (and (and (== (cei:get $receipt "warm_equal") True) (cei:has? $cold "resumable 12"))
                   (and (== (cei:get $receipt "mutated") True) (cei:has? $after "needs-current 12")))
              (and (and (cei:has? $after "its engine binary has changed") (not (== $cold $after)))
                   (< (index-atom $warm 1) (cei:get $receipt "cold_ms"))))
       True (cei:stop caches $receipt))))
(= (cei:blocks-without-find)
   (let* (($world (cei:world "nofind")) ($d (cei:dir $world)) ($estate (cei:estate $world))
          ($_ (cei:sh "head -c 2097152 /dev/zero | tr '\\000' M > \"$1/two_mb.bin\"" ((path:join (cei:runtimes $world) (cei:current-digest)))))
          ($_ (cei:session $world "work-native-blocks" ()))
          ($marker (path:join $d "find-was-executed"))
          ($forbidden (cei:write (path:join $d "find") (str:join "" ("#!/bin/sh\n: > " (repr $marker) "\nexit 99\n"))))
          ($_ (fs:set-mode $forbidden 493))
          ; The fake find works when run: a negative control for the marker.
          ($control (case (proc:run ($forbidden) "/" (nt:environment (cei:home)) 10000 4096) (((proc:exited 99 $o $e) (fs:exists $marker)) ($other False))))
          ($_ (fs:remove $marker))
          ($path (str:concat $d (str:concat ":" (system:getenv-or-default "PATH" "/usr/bin:/bin"))))
          ($runs (map-atom ((path:join $d "missing-find") $forbidden) $override
                   (let* (($env (("PATH" $path) ("HOME" (cei:home)) ("LANG" "de_DE.UTF-8") ("LC_MESSAGES" "fr_FR.UTF-8") ("TZ" "UTC")
                                 ("METTACLAW_ESTATE_FIND_BIN" $override) ("METTACLAW_ESTATE_FIND_TIMEOUT_MS" "1")))
                          ($out (cei:run-env (str:join "" ("!(println! (estate:load-answers ((estate:context-view-root " (repr $estate) " \"\"))))\n!(println! (eio:local-date 0))\n")) $estate $env)))
                     (and (and (cei:has? $out "(\"value\" ") (cei:has? $out "runtimes 2 (2 MB;"))
                          (and (cei:has? $out "\"1970-01-01\"") (not (fs:exists $marker))))))))
     (if (and $control (cei:all? $runs)) True (cei:stop blocks-without-find ($control $runs)))))

!(nt:require a-missing-or-misplaced-coding-directory-is-missing (cei:missing-roots))
!(nt:require malformed-corrupt-and-unreadable-estates-read-as-empty-values-and-still-list (cei:malformed))
!(nt:require an-engine-path-with-an-embedded-nul-is-never-observed-by-its-prefix (cei:nul-path))
!(nt:require paths-keep-their-posix-spelling (cei:paths))
!(nt:require world-facts-refresh-between-views-in-one-process (cei:world-refresh))
!(nt:require runs-logs-drop-torn-tails-and-read-odd-lines-and-times (cei:runs-logs))
!(nt:require each-ledger-selection-outcome-is-asked-once-per-observation (cei:selections))
!(nt:require engines-through-links-and-times-at-their-edges-read-as-they-should (cei:engines-and-times))
!(nt:require runtimes-count-their-blocks-and-names-and-links-read-as-written (cei:names-links-and-blocks))
!(nt:require observing-changes-nothing-and-a-read-only-tree-reads-the-same (cei:zero-mutations))
!(nt:require warm-views-equal-the-cold-one-come-faster-and-a-change-invalidates-them (cei:caches))
!(nt:require blocks-and-dates-need-no-external-find-nor-its-locale (cei:blocks-without-find))

!(let $_ (nt:all-ran 12) (println! UNIT_CODING_ESTATE_IO_OK))
