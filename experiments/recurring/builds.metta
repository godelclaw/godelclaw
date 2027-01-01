; A recurring build on a private set of generated feature headers.
; Only the harness sees the expected answers. Each attempt starts the
; system compiler. A failed feature test can teach a necessary condition.
!(import! &self ./recall.metta)
!(import! &self ../../src/cli_values_cetta.metta)
!(import! &self (library proc))

(= (bench:fail $why)
   (let $_ (println! (ExperimentFailed $why)) (system:exit 1)))
(= (bench:check $condition $why) (if $condition True (bench:fail $why)))

; Visit, goal, native feature, cache, unrelated revision, expected answer.
; A negative observation code stands for a value we cannot establish.
(= (bench:cases)
  ((1 Build   1  0 "a" (Pass Direct))
   (2 Build   1  0 "b" (Pass Direct))
   (3 Build   1  0 "b" (Pass Direct))
   (4 Build   1  1 "b" (Pass Cached))
   (5 Build   0  1 "c" (Pass Portable))
   (6 Build   0  1 "d" (Pass Portable))
   (7 Inspect 0  1 "d" (Pass Cached))
   (8 Build   1 -1 "e" (Unknown Cached))
   (9 Build   1  1 "e" (Pass Cached))
   (10 Build  1  0 "e" (Pass Direct))
   (11 Inspect 1 0 "f" (Pass Direct))
   (12 Build  0  0 "f" (Pass Portable))
   (13 Build  1  1 "g" (Pass Cached))))

(= (bench:define $key $value)
   (str:join "" ("#define " (repr $key) " " (repr $value) "\n")))
(= (bench:put $dir $name $data)
   (bench:check (not (sf:failed? (fs:write (path:join $dir $name) $data))) (WriteFailed $name)))
(= (bench:prepare $dir $native $cache $revision)
   (let* (($_ (bench:put $dir "native.h" (bench:define Native $native)))
          ($_ (bench:put $dir "cache.h" (bench:define Cache $cache)))
          ($_ (bench:put $dir "note.txt" $revision)))
     True))
(= (bench:has $text $part) (> (size-atom (str:split $part $text)) 1))
(= (bench:compile $dir $goal $route)
   (let* (($file (path:join (system:entry-directory) "build.c"))
          ($argv ("cc" "-std=c11" "-fsyntax-only" "-I."
                  (str:concat "-D" (repr $goal))
                  (str:concat "-D" (repr $route)) $file))
          ($result (proc:run $argv $dir (("PATH" "/usr/bin:/bin") ("LC_ALL" "C")) 15000 8192)))
     (case $result
       (((proc:exited 0 $_ $_) (Pass $route))
        ((proc:exited 1 $_ $err)
         (if (bench:has $err "Missing_native") (Blocked Native)
           (if (bench:has $err "Missing_cache") (Blocked Cache)
             (if (bench:has $err "Missing_observation") (Unknown $route)
               (bench:fail $result)))))
        ($bad (bench:fail $bad))))))

; A visit's choices are fixed before it starts. Only the blockers
; returned by checks we actually ran will be available next time.
(= (bench:try $dir $goal $routes $budget $checked $learned)
   (if (== $routes ()) (Visit NoRoute $checked $learned)
     (if (== $budget 0) (Visit Spent $checked $learned)
       (let $route (car-atom $routes)
         (case (bench:compile $dir $goal $route)
           (((Blocked $key)
             (bench:try $dir $goal (cdr-atom $routes) (- $budget 1) (+ $checked 1)
               (cons-atom ($route $key) $learned)))
            ($done (Visit $done (+ $checked 1) $learned))))))))

(= (bench:current $dir $mode $memory)
   (case $mode
     ((Whole (rec:observations $dir (Native Cache Note)))
      (Reason (rec:observations $dir (map-atom $memory $row (car-atom $row))))
      (InspectAll (rec:observations $dir (Native Cache)))
      ($_ ()))))
(= (bench:disabled $key)
   ($key (Seen (str:concat "sha256:" (str:sha256 (bench:define $key 0))))))

; InspectAll has access to a complete description of each feature flag.
; Reason knows only that a particular version once failed a check.
(= (bench:exclude $mode $memory $now $goal $route)
   (case $mode
     ((Fresh False)
      (Never (is-alpha-member ($goal $route) $memory))
      (Whole (and (== (filter-atom $now $row (== (index-atom $row 1) Unknown)) ())
                  (is-alpha-member ($goal $route $now) $memory)))
      (Reason (rec:ruled-out $memory $now $goal $route))
      (InspectAll (rec:ruled-out (map-atom (Native Cache) $k (bench:disabled $k))
                    $now $goal $route)))))
(= (bench:store $dir $mode $memory $now $goal $learned)
   (case $mode
     ((Never (unique-atom (append $memory (map-atom $learned $row ($goal (car-atom $row))))))
      (Whole (unique-atom (append $memory (map-atom $learned $row ($goal (car-atom $row) $now)))))
      (Reason
        (let $fresh (rec:observations $dir (map-atom $learned $row (index-atom $row 1)))
          (rec:retain $memory (filter-atom $fresh $row (!= (index-atom $row 1) Unknown)))))
      ($_ ()))))
(= (bench:visit $dir $mode $budget $memory $goal)
   (let* (($now (bench:current $dir $mode $memory))
          ($routes (filter-atom (Cached Direct Portable) $route
                     (not (bench:exclude $mode $memory $now $goal $route))))
          ((Visit $answer $checked $learned) (bench:try $dir $goal $routes $budget 0 ()))
          ($next (bench:store $dir $mode $memory $now $goal $learned)))
     (Result $answer $checked $next)))

(= (bench:step $dir $mode $budget (Summary $checks $solved $right $ns $memory)
                ($n $goal $native $cache $revision $want))
   (let* (($_ (bench:prepare $dir $native $cache $revision))
          ($start (system:monotonic-ns))
          ((Result $answer $count $next) (bench:visit $dir $mode $budget $memory $goal))
          ($elapsed (- (system:monotonic-ns) $start))
          ($ok (== $answer $want))
          ($pass (case $answer (((Pass $_) True) ($_ False))))
          ($_ (println! (Row $mode $budget $n $goal $answer $count $elapsed)))
          ($_ (bench:check (or (== $mode Never) (or $ok (== $answer Spent)))
                (Unexpected $mode $n $want $answer))))
     (Summary (+ $checks $count) (+ $solved (if (and $pass $ok) 1 0))
              (+ $right (if $ok 1 0)) (+ $ns $elapsed) $next)))

; Counts of compiler invocations, first valid routes and correct
; dispositions (including the unavailable case) for this trace.
(= (bench:expected Fresh 1) (13 4 5))
(= (bench:expected Never 1) (13 5 5))
(= (bench:expected Whole 1) (13 5 6))
(= (bench:expected Reason 1) (13 10 11))
(= (bench:expected InspectAll 1) (13 12 13))
(= (bench:expected Fresh 3) (24 12 13))
(= (bench:expected Never 3) (16 8 8))
(= (bench:expected Whole 3) (23 12 13))
(= (bench:expected Reason 3) (16 12 13))
(= (bench:expected InspectAll 3) (13 12 13))

(= (bench:run $dir $mode $budget)
   (let (Summary $checks $solved $right $ns $_)
        (foldl-atom (bench:cases) (Summary 0 0 0 0 ()) $acc $row
          (bench:step $dir $mode $budget $acc $row))
     (let $_ (bench:check (== ($checks $solved $right) (bench:expected $mode $budget))
                (UnexpectedTotals $mode $budget $checks $solved $right))
       (println! (Totals $mode $budget $checks $solved $right $ns)))))
(= (bench:main $dir $budget)
   (map-atom (Fresh Never Whole Reason InspectAll) $mode (bench:run $dir $mode $budget)))
!(let* (($dir (system:getenv-or-default "RECURRENT_DIR" ""))
        ($_ (bench:check (!= $dir "") use-run))
        ($args (cli:strings (system:args)))
        ($budget (case $args ((() 1) (("1") 1) (("3") 3) ($_ (bench:fail "use run [1|3]")))))
        ($done (collapse (bench:main $dir $budget))))
   (case $done
     (((($a $b $c $d $e)) (println! COMPLETE))
      ($bad (bench:fail $bad)))))
