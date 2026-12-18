; The pins context source answers as the Python reader it replaced
; (tests/fixtures/pins_context_reference.json.gz): the bounded newest-first
; view of every fixture (blank and whitespace-only lines, every line ending,
; Unicode, NUL, long lines clipped at 400 characters, the 12-line window,
; files of thousands of lines), 150 generated files, every Unicode scalar on
; a line of its own, malformed UTF-8 as an error, unreadable paths, and the
; file found from the history path when no pins path is set. Through the
; bundle's pins source, over 79 sequences, it carries one change-marker
; history (unchanged for n turns, changed, never marking "no pins") and
; leaves an unreadable file to its own loader: unavailable, then stale-known.
; A supplied body replaces the reader and shares its history; a blank, a
; non-text or an old-key body is ignored, and a broken native view costs
; only its own source.
!(import! &self ../recorded_context_form.metta)
!(import! &self ../native_test_support.metta)
!(import! &self ../../src/context_sources_cetta.metta)
!(import! &self ../../src/turn_additions.metta)
!(import! &self (library json))

(= (pc:get $object $key)
   (case $object
     (((JsonObject $pairs)
       (case (filter-atom $pairs $pair (let (JsonPair $name $_) $pair (== $name $key)))
         ((((JsonPair $_ $value)) $value) ($_ PcAbsent))))
      ($_ PcAbsent))))
(= (pc:items $array) (case $array (((JsonArray $items) $items) ($_ ()))))
(= (pc:get-pairs $object) (case $object (((JsonObject $pairs) $pairs) ($_ ()))))
(= (pc:append $items $item)
   (if (== $items ()) ($item) (cons-atom (car-atom $items) (pc:append (cdr-atom $items) $item))))
(= (pc:digest $text) (str:byte-slice (str:sha256 $text) 0 16))
(= (pc:lit $text) (json-stringify (JsonString $text)))
(= (pc:shell-env) (("PATH" (system:getenv-or-default "PATH" "/usr/bin:/bin"))))
(= (pc:sh $command $dir) (nt:exit-ok (proc:run ("sh" "-c" $command) $dir (pc:shell-env) 30000 65536)))

; The environment the reader sees, set per case.
!(bind! &pc-env (new-state ()))
(= (pc:lookup $rows $name)
   (if (== $rows ()) PcUnset
     (let (($key $value) $rest) (decons-atom $rows)
       (if (== $key $name) $value (pc:lookup $rest $name)))))
!(match &self (= (system:getenv-or-default $name $default) $body)
   (remove-atom &self (= (system:getenv-or-default $name $default) $body)))
(= (system:getenv-or-default $name $default)
   (let $set (pc:lookup (get-state &pc-env) $name)
     (if (== $set PcUnset) (__cetta_lib_system_getenv_or_default $name $default) $set)))
(= (pc:pins-at $path) (change-state! &pc-env (("METTACLAW_PINS_PATH" $path))))

; A stored file: text, base64 bytes (decoded by the shell), or none.
(= (pc:put $path $stored)
   (if (== (pc:get $stored "missing") True) (let $_ (fs:remove $path) True)
     (let $text (pc:get $stored "text")
       (if (!= $text PcAbsent) (fs:write $path $text)
         (let $_ (fs:write (str:concat $path ".b64") (pc:get $stored "b64"))
           (pc:sh (str:join "" ("base64 -d " (pc:lit (str:concat $path ".b64")) " > " (pc:lit $path)
                                " && rm " (pc:lit (str:concat $path ".b64")))) "/"))))))
(= (pc:view $error)
   (case (pinsctx:view) (((Error $where $why) $error) ($text $text))))

; The 150 generated files: the suite's rules, drawn from a Lehmer generator.
(= (pc:next $s) (% (* $s 16807) 2147483647))
(= (pc:draw $items $s) (let $n (pc:next $s) ((index-atom $items (% $n (size-atom $items))) $n)))
(= (pc:tokens $k $alphabet $s $text)
   (if (== $k 0) ($text $s)
     (let ($token $n) (pc:draw $alphabet $s) (pc:tokens (- $k 1) $alphabet $n (str:concat $text $token)))))
(= (pc:lines $count $rules $s $lines)
   (if (== $count 0) ($lines $s)
     (let* ((($alphabet $counts) $rules) (($k $n) (pc:draw $counts $s))
            (($line $m) (pc:tokens $k $alphabet $n "")))
       (pc:lines (- $count 1) $rules $m (pc:append $lines $line)))))
(= (pc:generated $random $s)
   (let* (($alphabet (pc:items (pc:get $random "alphabet")))
          (($count $n) (pc:draw (pc:items (pc:get $random "line_counts")) $s))
          (($lines $m) (pc:lines $count ($alphabet (pc:items (pc:get $random "token_counts"))) $n ()))
          (($newline $o) (pc:draw (pc:items (pc:get $random "newlines")) $m))
          (($final $p) (pc:draw (0 1 2 3 4 5 6 7 8 9) $o)))
     ((str:concat (str:join $newline $lines) (if (and (< $final 8) (!= $lines ())) $newline "")) $p)))
(= (pc:random-answers $count $random $s $path $error)
   (if (== $count 0) ()
     (let* ((($text $n) (pc:generated $random $s))
            ($written (fs:write $path $text)))
       (cons-atom (pc:digest (pc:view $error)) (pc:random-answers (- $count 1) $random $n $path $error)))))

; Every scalar but the surrogates, \n and \r, 997 to a file, one per line.
(= (pc:scalar $i)
   (let* (($a (if (>= $i 10) (+ $i 1) $i)) ($b (if (>= $a 13) (+ $a 1) $a)))
     (if (>= $b 55296) (+ $b 2048) $b)))
(= (pc:points $i $first $acc)
   (if (< $i $first) $acc (pc:points (- $i 1) $first (cons-atom (pc:scalar $i) (cons-atom 10 $acc)))))
(= (pc:scalar-answers $k $total $size $path $error)
   (if (>= (* $k $size) $total) ()
     (let* (($first (* $k $size)) ($last (- (math:min (* (+ $k 1) $size) $total) 1))
            ($written (fs:write $path (str:from-codepoints (pc:points $last $first ()))))
            ($answer (pc:digest (pc:view $error))))
       (cons-atom $answer (pc:scalar-answers (+ $k 1) $total $size $path $error)))))

; The bundle's pins source on the turn's own path: the native view, when it
; answers, supplied as the pins body; otherwise the source's own reader.
(= (pc:observed) (ctx:project (CtxLoadersV1 (addition-pins-views-native) "") (("pins" 6000 True)) "unmanaged"))
; A file without pins was recorded as the text "(no pins)"; it is now absent.
(= (pc:recorded $observation)
   (case $observation
     (((CtxObservation "pins" "absent" "" $_ $epoch)
       (CtxObservation "pins" "known" "(no pins)" (ctx:revision "(no pins)") $epoch))
      ($known $known))))
(= (pc:bundle) (recorded:layout (map-atom (pc:observed) $observation (pc:recorded $observation))))
(= (pc:reset) (let* (($a (change-state! &context-marks ())) ($b (change-state! &ctx-known ())) ($c (change-state! &ctx-epoch ""))) True))
(= (pc:sequence-wrong $sequence $path)
   (let* (($reset (pc:reset))
          ($actual (map-atom (pc:items (pc:get $sequence "steps")) $step (let $put (pc:put $path $step) (pc:bundle)))))
     (if (== $actual (pc:items (pc:get $sequence "bundles"))) () ($actual))))

!(import! &self (library math))

!(let* (($repo (nt:required-env "TEST_REPOSITORY")) ($home (nt:required-env "HOME"))
        ($reference (case (proc:run ("gzip" "-dc" (path:join $repo "tests/fixtures/pins_context_reference.json.gz")) $repo (pc:shell-env) 60000 16777216)
                      (((proc:exited 0 $decoded $_) (json:parse $decoded)) ($failed (Failed $failed)))))
        ($error (pc:get $reference "error"))
        ($file (path:join $home "pins.txt"))
        ($set (pc:pins-at $file))
        ($fixtures (pc:items (pc:get $reference "fixtures")))
        ($fixture-wrong (filter-atom (map-atom $fixtures $fixture
                          (let $put (pc:put $file $fixture)
                            ((pc:get $fixture "name") (== (pc:digest (pc:view $error)) (pc:get $fixture "body")))))
                          $row (not (== (collapse (let ($name $same) $row (not $same))) (False)))))
        ($_ (map-atom $fixture-wrong $row (println! (FIXTURE-MISMATCH $row))))
        ($_ (nt:require every-fixture-shows-as-the-python-reader-showed-it
              (and (== $fixture-wrong ()) (== (size-atom $fixtures) 49))))
        ($random (pc:get $reference "random"))
        ($generated (pc:random-answers 150 $random (pc:get $random "seed") $file $error))
        ($_ (nt:require every-generated-file-shows-as-the-python-reader-showed-it
              (== $generated (pc:items (pc:get $random "answers")))))
        ($scalars (pc:get $reference "scalars"))
        ($slices (pc:scalar-answers 0 1112062 (pc:get $scalars "size") $file $error))
        ($_ (nt:require every-unicode-scalar-is-kept-or-dropped-as-python-did
              (and (== $slices (pc:items (pc:get $scalars "digests"))) (== (size-atom $slices) 1116)))))
   (println! (PINS_VIEWS_DONE (size-atom $slices))))

; Unreadable paths, made as the suite made them.
!(let* (($home (nt:required-env "HOME")) ($repo (nt:required-env "TEST_REPOSITORY"))
        ($reference (case (proc:run ("gzip" "-dc" (path:join $repo "tests/fixtures/pins_context_reference.json.gz")) $repo (pc:shell-env) 60000 16777216)
                      (((proc:exited 0 $decoded $_) (json:parse $decoded)) ($failed (Failed $failed)))))
        ($dir (path:join $home "unreadable"))
        ($made (pc:sh (str:join "" ("mkdir -p " (pc:lit $dir) " && cd " (pc:lit $dir)
                 " && mkdir a-directory && printf '[x] secret\\n' > denied && chmod 0 denied && printf x > plain"
                 " && ln -s loop loop && ln -s \"$PWD/nowhere\" dangling && printf '[x] through a link\\n' > linked"
                 " && ln -s \"$PWD/linked\" link")) "/"))
        ($wrong (filter-atom (map-atom (pc:items (pc:get $reference "unreadable")) $case
                  (let* (($relative (pc:get $case "path"))
                         ($set (pc:pins-at (if (== $relative "") "" (path:join $dir $relative))))
                         ($seen (pc:view (pc:get $reference "error"))))
                    ((pc:get $case "kind") (== $seen (pc:get $case "body")) $seen)))
                 $row (not (== (collapse (let ($kind $same $seen) $row (not $same))) (False)))))
        ($_ (map-atom $wrong $row (println! (UNREADABLE-MISMATCH $row))))
        ($restored (pc:sh (str:join "" ("chmod 600 " (pc:lit (path:join $dir "denied")))) "/")))
   (nt:require an-unreadable-path-is-named-or-is-no-pins-as-python-said (== $wrong ())))

; The file found from the history path, with each case's own working
; directory: a guest per case.
!(let* (($home (nt:required-env "HOME")) ($repo (nt:required-env "TEST_REPOSITORY"))
        ($reference (case (proc:run ("gzip" "-dc" (path:join $repo "tests/fixtures/pins_context_reference.json.gz")) $repo (pc:shell-env) 60000 16777216)
                      (((proc:exited 0 $decoded $_) (json:parse $decoded)) ($failed (Failed $failed)))))
        ($dir (path:join $home "paths"))
        ($made (pc:sh (str:join "" ("mkdir -p " (pc:lit $dir) " && cd " (pc:lit $dir)
                 " && mkdir sub memory other && printf '[x] in sub\\n' > sub/pins.txt && printf '[x] beside\\n' > pins.txt"
                 " && printf '[x] default memory\\n' > memory/pins.txt && printf '[x] other\\n' > other/pins.txt")) "/"))
        ($program (path:join $home "path-view.metta"))
        ($out (path:join $home "path-view.out"))
        ($written (fs:write $program (str:join "" (
                    "!(import! &self " (path:join $repo "src/pins_context_cetta.metta") ")\n"
                    "!(fs:write " (pc:lit $out) " (case (pinsctx:view) (((Error $w $y) " (pc:lit (pc:get $reference "error")) ") ($t $t))))\n"))))
        ($wrong (filter-atom (map-atom (pc:items (pc:get $reference "paths")) $case
                  (let* (($settings (filter-atom (map-atom (pc:get-pairs (pc:get $case "settings")) $pair
                                       (let (JsonPair $name $value) $pair
                                         (if (== $value JsonNull) () ($name (str:join $dir (str:split "{dir}" $value))))))
                                     $setting (!= $setting ())))
                         ($environment (union-atom $settings (filter-atom (nt:environment $home) $row
                                         (let ($name $_) $row (and (!= $name "METTACLAW_PINS_PATH") (!= $name "METTACLAW_HISTORY_PATH"))))))
                         ($ran (nt:exit-ok (proc:run ((system:executable) "--lang" "petta" "--import-mode" "ancestor-walk" $program)
                                                     $dir $environment 60000 65536)))
                         ($seen (fs:read-text $out))
                         ($want (str:join $dir (str:split "{dir}" (pc:get $case "body")))))
                    ((pc:get $case "settings") (== $seen $want) $seen)))
                 $row (not (== (collapse (let ($settings $same $seen) $row (not $same))) (False)))))
        ($_ (map-atom $wrong $row (println! (PATH-MISMATCH $row)))))
   (nt:require the-pins-file-is-found-as-python-found-it (and (== $wrong ()) (== (size-atom (pc:items (pc:get $reference "paths"))) 15))))

; Through the bundle's pins source: one marker history per sequence.
!(let* (($home (nt:required-env "HOME")) ($repo (nt:required-env "TEST_REPOSITORY"))
        ($reference (case (proc:run ("gzip" "-dc" (path:join $repo "tests/fixtures/pins_context_reference.json.gz")) $repo (pc:shell-env) 60000 16777216)
                      (((proc:exited 0 $decoded $_) (json:parse $decoded)) ($failed (Failed $failed)))))
        ($file (path:join $home "sequence-pins.txt"))
        ($set (pc:pins-at $file))
        ($sequences (pc:items (pc:get $reference "sequences")))
        ($wrong (collapse (let $sequence (superpose $sequences) (let ($actual) (pc:sequence-wrong $sequence $file) $actual))))
        ($_ (map-atom $wrong $actual (println! (SEQUENCE-MISMATCH $actual)))))
   (nt:require every-turn-marks-and-admits-the-pins-as-python-did
     (and (== $wrong ()) (== (size-atom $sequences) 79))))

; Supplied bodies, as the turn supplies the native view.
!(let* (($home (nt:required-env "HOME"))
        ($file (path:join $home "supplied-pins.txt"))
        ($set (pc:pins-at $file))
        ($put (fs:write $file "[01-01 00:00] on file\n"))
        ($reset (pc:reset))
        ($body "PINNED newest 1 of 1; (pins) reads the full retained list\n[01-01 00:00] supplied")
        ($on-file "PINNED newest 1 of 1; (pins) reads the full retained list\n[01-01 00:00] on file")
        ($a (ctx:pins (("pins-body" $body))))
        ($b (ctx:pins (("pins-body" $body))))
        ($c (ctx:pins (("pins-body" "(no pins)"))))
        ($d (ctx:pins (("pins-body" $body))))
        ($e (ctx:pins (("pins-body" "  \n "))))
        ($f (ctx:pins (("pins" "PINNED lie"))))
        ($g (ctx:pins (("pins-body" 42) ("pins-body" $body))))
        ($h (ctx:pins (("pins-body" $body) ("pins-body" 42)))))
   (nt:require a-supplied-body-is-used-marked-and-shares-one-history
     (and (and (== $a (str:concat " " $body)) (== $b (str:concat " (unchanged for 1 turn) " $body)))
          (and (and (== $c "") (== $d (str:concat " (unchanged for 2 turns) " $body)))
               (and (and (== $e (str:concat " (changed) " $on-file)) (== $f (str:concat " (unchanged for 1 turn) " $on-file)))
                    (and (== $g (str:concat " (changed) " $body)) (== $h (str:concat " (unchanged for 1 turn) " $body))))))))

; A broken native view is no view: the source reads the file itself.
!(let* (($home (nt:required-env "HOME"))
        ($file (path:join $home "broken-pins.txt"))
        ($set (pc:pins-at $file))
        ($put (fs:write $file "[10-24 09:00] real pin\n"))
        ($saved (collapse (match &self (= (pinsctx:context-views) $body) $body)))
        ($removed (map-atom $saved $body (remove-atom &self (= (pinsctx:context-views) $body))))
        ($added (add-atom &self (= (pinsctx:context-views) (Error pinsctx:context-views "simulated"))))
        ($views (addition-pins-views-native))
        ($reset (pc:reset))
        ($bundle (ctx:layout (pc:observed)))
        ($back (remove-atom &self (= (pinsctx:context-views) (Error pinsctx:context-views "simulated"))))
        ($restored (map-atom $saved $body (add-atom &self (= (pinsctx:context-views) $body)))))
   (nt:require a-broken-native-view-costs-only-its-own-source
     (and (== $views ()) (and (nt:contains $bundle "SOURCE[pins]\n") (nt:contains $bundle "real pin")))))

!(println! UNIT_PINS_CONTEXT_OK)
