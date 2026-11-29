; The effect-receipt writer's recorded behaviour, replayed: value
; conversions, projection, publication, append, view and the bounded suffix,
; receipt IO, worklog transactions and the state file's boundaries, hook
; crossings and post-commit failures, bounds, epochs and strict encodings,
; writes under injected POSIX faults, lossless JSON and text primitives, and
; eager emission. Each family in tests/fixtures/effect_receipt_replay/ was
; recorded from checks whose assertions accepted it. Its runs go in order, in
; one directory of the family's own, each in a fresh engine process; each run
; is given the files recorded before it and must print the recorded Wire rows
; and leave the recorded files, once both sides are normalized by the
; family's rules (times of day, process ids, random ids). Long repeats in the
; fixtures are written OPEN unit MID count CLOSE (U+E000..U+E002). A run that
; differs prints what it observed.
!(import! &self ../native_test_support.metta)
!(import! &self (library list))
!(import! &self (library re))

(= (erp:root) (nt:required-env "TEST_REPOSITORY"))
(= (erp:home) (nt:required-env "HOME"))
(= (erp:engine) (path:join (nt:required-env "NATIVE_TEST_CORE") "cetta"))
(= (erp:document $family)
   (json:parse-python (fs:read-text (path:join (erp:root)
     (str:concat "tests/fixtures/effect_receipt_replay/" (str:concat $family ".json"))))))

; JSON fields.
(= (erp:pick $pairs $key $default)
   (if (== $pairs ()) $default
     (case (car-atom $pairs)
       (((JsonPair $name $found) (if (== $name $key) $found (erp:pick (cdr-atom $pairs) $key $default)))
        ($odd (erp:pick (cdr-atom $pairs) $key $default))))))
(= (erp:get $object $key $default)
   (case $object (((JsonObject $pairs) (erp:pick $pairs $key $default)) ($other $default))))
(= (erp:pairs $object) (case $object (((JsonObject $pairs) $pairs) ($other ()))))
(= (erp:items $array) (case $array (((JsonArray $items) $items) ($other ()))))
(= (erp:member? $item $list)
   (if (== $list ()) False (if (== (car-atom $list) $item) True (erp:member? $item (cdr-atom $list)))))

; Squeezed text: OPEN unit MID count CLOSE stands for unit repeated count times.
(= (erp:open) (json:parse "\"\\ue000\""))
(= (erp:mid) (json:parse "\"\\ue001\""))
(= (erp:close) (json:parse "\"\\ue002\""))
(= (erp:repeat $unit $count)
   (if (<= $count 0) ""
     (if (== $count 1) $unit
       (case (math:integer-divmod $count 2)
         (((IntegerDivmodV1 $half $odd)
           (let* (($part (erp:repeat $unit $half)) ($twice (str:concat $part $part)))
             (if (== $odd 1) (str:concat $twice $unit) $twice))))))))
(= (erp:expand-piece $piece)
   (let* (($around (str:split (erp:mid) $piece))
          ($tail (str:split (erp:close) (index-atom $around 1))))
     (str:concat (erp:repeat (car-atom $around) (str:string->number (car-atom $tail))) (index-atom $tail 1))))
(= (erp:expand $text)
   (let $pieces (str:split (erp:open) $text)
     (if (== (size-atom $pieces) 1) $text
       (str:join "" (cons-atom (car-atom $pieces) (map-atom (cdr-atom $pieces) $piece (erp:expand-piece $piece)))))))

; Templates: {dir} the family's directory, {root} the repository.
(= (erp:replace $text $mark $value) (str:join $value (str:split $mark $text)))
(= (erp:fill $text $dir) (erp:replace (erp:replace (erp:expand $text) "{dir}" $dir) "{root}" (erp:root)))
(= (erp:unmark $text $dir) (erp:replace (erp:replace $text $dir "{dir}") (erp:root) "{root}"))

; Normalization: (compiled-pattern template) rules, applied in order.
(= (erp:compile $rules)
   (map-atom (erp:items $rules) $rule
     (let $parts (erp:items $rule) ((re:compile (index-atom $parts 0)) (index-atom $parts 1)))))
; re:replace-template takes its pattern and template unevaluated: bind them first.
(= (erp:normalize $rules $text)
   (if (== $rules ()) $text
     (let* (($rule (car-atom $rules)) ($pattern (index-atom $rule 0)) ($template (index-atom $rule 1)))
       (erp:normalize (cdr-atom $rules) (re:replace-template $pattern $text $template)))))

; Small processes: directories, modes, the fault fixture, binary files.
(= (erp:sh $script $arguments)
   (proc:run (list:append ("/bin/sh" "-c" $script "erp") $arguments) (erp:home)
             (nt:environment (erp:home)) 60000 1048576))
(= (erp:sh-ok $script $arguments)
   (case (erp:sh $script $arguments)
     (((proc:exited 0 $out $err) True)
      ((proc:result (proc:exited 0) proc:normal $out $err $capture) True)
      ($other (let $_ (println! (ERP_SETUP_FAILED $script $arguments $other)) False)))))
(= (erp:restrictive? $mode) (case (math:integer-divmod $mode 64) (((IntegerDivmodV1 $owner $rest) (< $owner 7)))))
(= (erp:octal $mode)
   (case (math:integer-divmod $mode 8)
     (((IntegerDivmodV1 $high $low) (if (== $high 0) (repr $low) (str:concat (erp:octal $high) (repr $low)))))))
(= (erp:chmod $path $mode) (erp:sh-ok "chmod \"$1\" \"$2\"" ((erp:octal $mode) $path)))
(= (erp:write $path $text)
   (let $_ (erp:sh-ok "mkdir -p \"$(dirname \"$1\")\"" ($path)) (== (fs:write $path $text) True)))
(= (erp:write-hex $path $hex)
   (let* (($source (str:concat $path ".hex"))
          ($_ (erp:write $source (erp:expand $hex))))
     (erp:sh-ok "xxd -r -p \"$1\" > \"$2\" && rm -f \"$1\"" ($source $path))))

; What the checker changed between runs, made again.
(= (erp:give $dir $rel $content)
   (let $path (path:join $dir $rel)
     (if (== (get-type $content) String) (erp:write $path (erp:fill $content $dir))
       (if (== $content JsonNull) (erp:sh-ok "rm -rf \"$1\"" ($path))
         (let* (($mode (erp:get $content "mode" 448))
                ($made (if (not (== (erp:get $content "dir" JsonNull) JsonNull))
                         (let $_ (erp:sh-ok "mkdir -p \"$1\"" ($path)) (erp:get $content "dir" 448))
                         (if (not (== (erp:get $content "compile" JsonNull) JsonNull))
                           (let $_ (erp:sh-ok "cc -shared -fPIC -O2 \"$1\" -ldl -o \"$2\""
                                              ((path:join (erp:root) (erp:get $content "compile" "")) $path)) 448)
                           (let $_ (if (not (== (erp:get $content "hex" JsonNull) JsonNull))
                                     (erp:write-hex $path (erp:get $content "hex" ""))
                                     (erp:write $path (erp:fill (erp:get $content "text" "") $dir)))
                             $mode)))))
           (if (erp:restrictive? $made) (erp:chmod $path $made) True))))))
(= (erp:give-all $dir $entries)
   (if (== $entries ()) True
     (case (car-atom $entries)
       (((JsonPair $rel $content) (let $_ (erp:give $dir $rel $content) (erp:give-all $dir (cdr-atom $entries))))))))

; The run's settings: the family's, the run's own over them, and PATH.
(= (erp:env $document $run $dir)
   (let* (($own (erp:pairs (erp:get $run "env" (JsonObject ()))))
          ($owned (map-atom $own $pair (case $pair (((JsonPair $key $value) $key)))))
          ($shared (filter-atom (erp:pairs (erp:get $document "env" (JsonObject ()))) $pair
                     (case $pair (((JsonPair $key $value) (not (erp:member? $key $owned)))))))
          ($all (list:append $shared $own)))
     (cons-atom ("PATH" (system:getenv-or-default "PATH" "/usr/bin:/bin"))
       (map-atom $all $pair (case $pair (((JsonPair $key $value) ($key (erp:fill $value $dir)))))))))

; Where a recorded path is now: names holding a placeholder are matched by
; their normalized form in the parent directory.
(= (erp:last-slash $text $at $found)
   (case (str:find (str:byte-slice $text $at (str:byte-length $text)) "/")
     (((TextNotFound $missing) $found)
      ($index (erp:last-slash $text (+ $at (+ $index 1)) (+ $at $index))))))
(= (erp:locate $rules $dir $rel)
   (if (not (nt:contains $rel "{")) (path:join $dir $rel)
     (let* (($slash (erp:last-slash $rel 0 -1))
            ($parent (if (< $slash 0) $dir (path:join $dir (str:byte-slice $rel 0 $slash))))
            ($name (if (< $slash 0) $rel (str:byte-slice $rel (+ $slash 1) (str:byte-length $rel))))
            ($names (if (fs:exists $parent) (fs:entries $parent) ()))
            ($hits (filter-atom $names $entry (== (erp:normalize $rules $entry) $name))))
       (if (== $hits ()) (path:join $parent $name) (path:join $parent (car-atom $hits))))))
(= (erp:kind $path) (case (fs:metadata-v2 $path no-follow) (((fs:info-v2 $kind $size $id $m $c $p $b) $kind) ($other missing))))
(= (erp:left-ok $rules $dir $rel $want)
   (let $path (erp:locate $rules $dir $rel)
     (if (== $want JsonNull) (not (fs:exists $path))
       (if (== (get-type $want) String)
         (case (fs:read-text-result $path 0 "raw")
           ((("ok" $text) (== (erp:normalize $rules (erp:unmark $text $dir)) (erp:expand $want)))
            ($failed False)))
         (if (== (erp:get $want "dir" JsonNull) True) (== (erp:kind $path) directory)
           (case (fs:sha256-file $path)
             (((fs:hashed-v1 $hex $info) (== $hex (erp:get $want "sha256" "")))
              ($failed False))))))))
(= (erp:after-ok $name $rules $dir $entries)
   (if (== $entries ()) True
     (case (car-atom $entries)
       (((JsonPair $rel $want)
         (if (erp:left-ok $rules $dir $rel $want) (erp:after-ok $name $rules $dir (cdr-atom $entries))
           (let $_ (println! (ERP_FILE_DIFFERS $name $rel)) False)))))))

; One run: its files, its program in a fresh engine, its rows and files.
(= (erp:wire $out $rules $dir)
   (map-atom (filter-atom (str:split "\n" $out) $line (str:starts-with $line "(Wire "))
             $line (erp:normalize $rules (erp:unmark $line $dir))))
(= (erp:observed $ran)
   (case $ran
     (((proc:exited $code $out $err) ($code $out $err))
      ((proc:result (proc:exited $code) proc:normal $out $err $capture) ($code $out $err))
      ($other (-1 "" (repr $other))))))
(= (erp:run-ok $document $base $dir $run)
   (let* (($name (erp:get $run "name" "run"))
          ($rules (list:append $base (erp:compile (erp:get $run "normalize" (JsonArray ())))))
          ($_ (erp:give-all $dir (erp:pairs (erp:get $run "before" (JsonObject ())))))
          ($program (path:join $dir (str:concat $name ".metta")))
          ($_ (fs:write $program (erp:fill (erp:get $run "program" "") $dir)))
          ($argv (list:append (cons-atom (erp:engine) (erp:items (erp:get $document "argv" (JsonArray ())))) ($program)))
          ($ran (proc:run $argv (erp:fill (erp:get $document "cwd" "{root}") $dir) (erp:env $document $run $dir)
                          300000 67108864))
          ($_ (fs:remove $program))
          ($seen (erp:observed $ran))
          ($rows (erp:wire (index-atom $seen 1) $rules $dir))
          ($want (map-atom (erp:items (erp:get $run "wire" (JsonArray ()))) $row (erp:expand $row))))
     (if (not (== (index-atom $seen 0) (erp:get $run "exit" 0)))
       (let $_ (println! (ERP_EXIT_DIFFERS $name $seen)) False)
       (if (not (== $rows $want))
         (let $_ (println! (ERP_ROWS_DIFFER $name $rows $want)) False)
         (erp:after-ok $name $rules $dir (erp:pairs (erp:get $run "after" (JsonObject ()))))))))

!(bind! &erp-ran (new-state 0))
(= (erp:runs-ok $document $base $dir $runs)
   (if (== $runs ()) True
     (let $_ (change-state! &erp-ran (+ (get-state &erp-ran) 1))
       (if (erp:run-ok $document $base $dir (car-atom $runs)) (erp:runs-ok $document $base $dir (cdr-atom $runs))
         False))))
; Every run of FAMILY, in order, in a directory of its own (left removable).
(= (erp:family-ok $family)
   (let* (($document (erp:document $family))
          ($dir (path:join (erp:home) $family))
          ($_ (erp:sh-ok "mkdir -p \"$1\"" ($dir)))
          ($runs (erp:items (erp:get $document "runs" (JsonArray ()))))
          ($ok (erp:runs-ok $document (erp:compile (erp:get $document "normalize" (JsonArray ()))) $dir $runs))
          ($_ (erp:sh-ok "chmod -R u+rwx \"$1\"" ($dir))))
     (and $ok (not (== $runs ())))))
(= (erp:recorded)
   (foldl-atom (map-atom ("values" "native" "io" "worklog" "outcomes" "edges" "faults" "primitives2"
                          "emission_checkpoint")
                         $family (size-atom (erp:items (erp:get (erp:document $family) "runs" (JsonArray ())))))
               0 $sum $n (+ $sum $n)))

!(nt:require receipt-values-convert-as-recorded (erp:family-ok "values"))
!(nt:require receipts-project-publish-append-view-and-bound-as-recorded (erp:family-ok "native"))
!(nt:require receipt-paths-times-and-locks-behave-as-recorded (erp:family-ok "io"))
!(nt:require worklog-transactions-and-state-boundaries-hold-as-recorded (erp:family-ok "worklog"))
!(nt:require hook-crossings-and-postcommit-failures-order-as-recorded (erp:family-ok "outcomes"))
!(nt:require receipt-bounds-epochs-and-encodings-hold-as-recorded (erp:family-ok "edges"))
!(nt:require writes-under-injected-faults-fail-as-recorded (erp:family-ok "faults"))
!(nt:require json-and-text-primitives-stay-lossless-as-recorded (erp:family-ok "primitives2"))
!(nt:require eager-emission-matches-as-recorded (erp:family-ok "emission_checkpoint"))
!(nt:require every-recorded-run-ran (== (get-state &erp-ran) (erp:recorded)))

!(let $_ (nt:all-ran 10) (println! UNIT_EFFECT_RECEIPT_REPLAY_OK))
