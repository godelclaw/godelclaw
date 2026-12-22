; Growth checks without wall-clock thresholds.
;
; A workload runs at sizes n, 4n and 16n, each size in fresh processes on the
; Python-disabled core engine, or on the SDK engine for a check of the engine
; library the agents load. Only ratios between neighbouring sizes are
; asserted: a linear path may take at most about 6x the time and 4x the memory
; (plus a constant) per 4x of input, so a quadratic path (16x) fails. Load on
; the machine can still disturb one size more than its neighbour, so readings
; that break a bound are taken again, for up to three rounds: a path that grows
; too fast breaks it in every one. A run's time is the
; smaller of its wall time and the CPU time its threads ran: a busy host makes
; a process wait for a processor, which only wall time counts, and threads
; running at once add up in CPU time only, while a slower path shows in both.
; Each size runs three times. Time keeps the fastest run: contention for
; caches and cores only ever adds to it. Memory
; keeps the middle reading: a resident peak can read low as well as high (the
; kernel reclaims pages under memory pressure, and the allocator reuses pages
; a run left resident), and the lowest of three is the run that undercounted.
!(import! &self ./native_test_support.metta)

;; ------------------------------------------------- in the measured child

(= (growth:status-kib $key)
   (growth:status-line (str:split "\n" (fs:read-text "/proc/self/status")) $key))
(= (growth:status-line $lines $key)
   (if (== $lines ()) 0
     (let $line (car-atom $lines)
       (if (str:starts-with $line $key)
         (str:string->number (car-atom (str:split-whitespace (str:char-slice $line (str:char-length $key) (str:char-length $line)))))
         (growth:status-line (cdr-atom $lines) $key)))))
; Peak memory restarts at the current resident size, so setup does not count.
(= (growth:reset-peak)
   (let $writer (fs:open-write "/proc/self/clear_refs" () 384)
     (let* (($_ (fs:write-all $writer "5")) ($_ (fs:close $writer))) True)))
(= (growth:size) (str:string->number (nt:required-env "GROWTH_SIZE")))
(= (growth:directory) (nt:required-env "GROWTH_DIR"))
; The nanoseconds this process's threads have run on a processor: the first
; field of each thread's schedstat. A thread gone before it is read counts 0.
; A running thread's total advances only at scheduler ticks (about 1 ms); a
; 1 ms sleep first takes the reader off the processor, which settles it.
(= (growth:cpu-ns)
   (let $_ (host:wait () 1) (growth:sum-cpu (fs:entries "/proc/self/task") 0)))
(= (growth:sum-cpu $tasks $total)
   (if (== $tasks ()) $total
     (growth:sum-cpu (cdr-atom $tasks)
       (+ $total (case (fs:read-text-result (str:join "" ("/proc/self/task/" (car-atom $tasks) "/schedstat")) 0 "replace")
                   ((("ok" $text) (str:string->number (car-atom (str:split " " $text))))
                    ($gone 0)))))))
; Measure the workload: its CPU time, the peak resident memory it added, and
; its wall time.
(: growth:measure (-> Atom %Undefined%))
(= (growth:measure $workload)
   (let* (($_ (growth:reset-peak)) ($before (growth:status-kib "VmRSS:"))
          ($start (system:monotonic-ns))
          ($cpu-start (growth:cpu-ns))
          ($answers (collapse (eval $workload)))
          ($cpu (- (growth:cpu-ns) $cpu-start))
          ($elapsed (- (system:monotonic-ns) $start))
          ($peak (growth:status-kib "VmHWM:"))
          ($added (if (> $peak $before) (- $peak $before) 0)))
     (fs:write (nt:required-env "GROWTH_RESULT") (format-args "{} {} {} {}" ($cpu $added (size-atom $answers) $elapsed)))))

;; ------------------------------------------------------ in the driver

(= (growth:append $left $right)
   (if (== $left ()) $right (cons-atom (car-atom $left) (growth:append (cdr-atom $left) $right))))

; (GrowthBounds time-ratio time-slack-ns memory-ratio memory-slack-kib)
; Linear memory a + b*n passes a 4x step when 3a + slack >= 0. If setup
; leaves a size-dependent pool of reusable pages, the measured increment
; need not have a constant intercept. The linear control includes setup.
(= (growth:linear) (GrowthBounds 6 2000000 4 2048))
; A bounded path: its cost may not follow its input at all.
(= (growth:bounded) (GrowthBounds 2 2000000 2 2048))

(= (growth:run-once $root $engine $script $size $dir $index)
   (let* (($result (nt:join $dir (format-args "result-{}-{}" ($size $index))))
          ($env (growth:append (nt:environment $dir)
                  (("GROWTH_SIZE" (repr $size)) ("GROWTH_DIR" $dir) ("GROWTH_RESULT" $result)
                   ("NATIVE_QUEUE_VARIANT" (system:getenv-or-default "NATIVE_QUEUE_VARIANT" "")))))
          ($run (proc:run ((nt:join $engine "cetta") "--lang" "petta" "--import-mode" "ancestor-walk" "--quiet"
                           (nt:join $root $script)) $root $env 600000 1048576))
          ($_ (nt:exit-ok $run))
          ($fields (str:split " " (fs:read-text $result)))
          (($cpu $memory $answers $wall) (map-atom $fields $f (str:string->number $f))))
     ((min $cpu $wall) $memory)))
(= (growth:median3 $a $b $c) (max (min $a $b) (min (max $a $b) $c)))
; Three (time memory) readings of one size: the fastest time, the middle memory.
(= (growth:statistic ($t1 $m1) ($t2 $m2) ($t3 $m3))
   ((min $t1 (min $t2 $t3)) (growth:median3 $m1 $m2 $m3)))
(= (growth:sample $root $engine $script $size $dir)
   (let* (($first (growth:run-once $root $engine $script $size $dir 1))
          ($second (growth:run-once $root $engine $script $size $dir 2))
          ($third (growth:run-once $root $engine $script $size $dir 3)))
     (growth:statistic $first $second $third)))
(= (growth:within $name $small $large $bounds)
   (let* (((GrowthBounds $tr $ts $mr $ms) $bounds)
          (($size-a $time-a $memory-a) $small) (($size-b $time-b $memory-b) $large)
          ($_ (nt:require (GrowthTime $name $size-a $size-b) (<= $time-b (+ (* $tr $time-a) $ts))))
          ($_ (nt:require (GrowthMemory $name $size-a $size-b) (<= $memory-b (+ (* $mr $memory-a) $ms)))))
     True))
; The readings (size time memory) at n, 4n and 16n: those of the first round that
; keeps the bound DIMENSION names (time, memory or either), or of the last.
(= (growth:readings $root $engine $artifacts $name $script $n $bounds $dimension $rounds)
   (let* (($dir (nt:join $artifacts (format-args "growth-{}-{}" ($name (system:uuid4-hex)))))
          ($_ (fs:make-directories $dir 448)) ($n4 (* 4 $n)) ($n16 (* 16 $n))
          (($t1 $m1) (growth:sample $root $engine $script $n $dir))
          (($t4 $m4) (growth:sample $root $engine $script $n4 $dir))
          (($t16 $m16) (growth:sample $root $engine $script $n16 $dir))
          ($_ (println! (GROWTH $name (size $n time-ns $t1 kib $m1) (size $n4 time-ns $t4 kib $m4)
                                (size $n16 time-ns $t16 kib $m16)
                                (time-ratios (/ $t4 (max 1 $t1)) (/ $t16 (max 1 $t4))))))
          ($readings (($n $t1 $m1) ($n4 $t4 $m4) ($n16 $t16 $m16))))
     (if (and (> $rounds 1) (growth:break? $dimension $readings $bounds))
       (growth:readings $root $engine $artifacts $name $script $n $bounds $dimension (- $rounds 1))
       $readings)))
; Run one registered check and assert both neighbouring ratios.
(= (growth:check $root $engine $artifacts $name $script $n $bounds)
   (let ($small $middle $large) (growth:readings $root $engine $artifacts $name $script $n $bounds either 3)
     (and (growth:within $name $small $middle $bounds) (growth:within $name $middle $large $bounds))))

;; ------------------------------------------------ the gate's own mutants

; Whether one 4x step breaks the bound DIMENSION names (time, memory or
; either), without failing the run.
(= (growth:breaks? $dimension $small $large $bounds)
   (let* (((GrowthBounds $tr $ts $mr $ms) $bounds)
          (($size-a $time-a $memory-a) $small) (($size-b $time-b $memory-b) $large)
          ($time (> $time-b (+ (* $tr $time-a) $ts))) ($memory (> $memory-b (+ (* $mr $memory-a) $ms))))
     (case $dimension ((time $time) (memory $memory) (either (or $time $memory))))))
(= (growth:break? $dimension ($small $middle $large) $bounds)
   (or (growth:breaks? $dimension $small $middle $bounds) (growth:breaks? $dimension $middle $large $bounds)))
; A registered mutant must break its bound in every round: this shows the gate
; can fail.
(= (growth:rejects $root $engine $artifacts $name $script $n $bounds $dimension)
   (let $readings (growth:readings $root $engine $artifacts $name $script $n $bounds $dimension 3)
     (growth:break? $dimension $readings $bounds)))
