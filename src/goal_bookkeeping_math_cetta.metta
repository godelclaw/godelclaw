; Project-04b runtime arithmetic. Bounded kernel inputs; no generic overflow claim.
!(import! &self (library math))

; Python 3.12 Neumaier accumulation, in precisely this double operation order.
; Generic scalar entry point exists to qualify signed zero and cancellation,
; even though kernel STI inputs are nonnegative. No FMA or reassociation.
(= (gka:sum-values $values $start)
   (gka:accumulate $values (* 1.0 $start) 0.0))
(= (gka:accumulate $values $f $c)
   (if (== $values ())
     (if (and (!= $c 0.0) (not (or (math:isnan $c) (math:isinf $c)))) (+ $f $c) $f)
     (let* (($x (car-atom $values)) ($t (+ $f $x))
            ($next-c (if (>= (math:abs $f) (math:abs $x))
                       (+ $c (+ (- $f $t) $x))
                       (+ $c (+ (- $x $t) $f)))))
       (gka:accumulate (cdr-atom $values) $t $next-c))))
(= (gka:total $pairs $start)
   (gka:sum-values (map-atom $pairs $pair (car-atom $pair)) $start))
(= (gka:decay $pair)
   (let* ((($sti $lti) $pair) ($next (* $sti 0.95)))
     ($next (+ $lti (* 0.05 (math:max 0.0 (- $next $lti)))))))
; Decay alone cannot see the work: whatever is worked on, every goal decays the
; same way, and no work lifts a goal over one that is ignored. The focused goal
; therefore gains this stimulus, capped at 1, when it is chosen and at each pass
; after work on it, inside the budget; a goal worked on at every pass overtakes
; the goals left idle (MeTTapedia, CognitiveArchitecture/GoalAttention.lean).
; Several goals the work was for share it.
(= (gka:focus-stimulus) 0.2)
(= (gka:stimulate $sti $count) (math:min 1.0 (+ $sti (/ (gka:focus-stimulus) $count))))
; Every other goal gains the same stimulus per unit of attention that spreading
; from the work delivers to it (MeTTapedia,
; CognitiveArchitecture/GoalAttentionSpreading.lean); with no attention it is
; left exactly as decay made it.
(= (gka:goal-stimulus $mass) (* (gka:focus-stimulus) $mass))
(= (gka:feed $sti $amount) (if (> $amount 0) (math:min 1.0 (+ $sti $amount)) $sti))
; A reported root keeps 98% of its level and gains 2% of its mean
; observation. Normalized allocations include zeros for unserved roots
; (MeTTapedia, CognitiveArchitecture/IntentionalGoalTanks.lean). Sparse
; reports distinguish an unknown degree from a measured zero.
(= (gka:tank-retain) 0.98)
(= (gka:tank $level $credit) (+ (* (gka:tank-retain) $level) (* (- 1 (gka:tank-retain)) $credit)))
(= (gka:observed-tank $level $sparse $sum $count)
   (if (> $count 0) (gka:tank $level (/ $sum $count))
     (if $sparse $level (gka:tank $level 0))))
; What came of a stretch of work, for one goal, and one step of either number the
; goal keeps, how much helped and how much was counted: at 98% a step, the last
; fifty results or so decide their ratio, and work that no longer helps halves it
; within 35 (MeTTapedia, CognitiveArchitecture/OutcomeStrength.lean).
(= (gka:contribution $answer) (case $answer (("yes" 1) ("partly" 0.5) ("no" 0))))
(= (gka:tick $sum $new) (+ (* (gka:tank-retain) $sum) $new))
(= (gka:advance $pairs $budget)
   (let* (($decayed (map-atom $pairs $pair (gka:decay $pair)))
          ($total (gka:total $decayed 0)))
     (if (and (> $total $budget) (> $budget 0))
       (let $scale (/ $budget $total)
         (map-atom $decayed $pair
           (let ($sti $lti) $pair ((* $sti $scale) $lti)))) $decayed)))
(= (gka:seed $sample)
   (map-atom $sample $value (if (== $value GkaAbsent) 0.0 $value)))
(= (gka:mood $old $sample)
   (if (== $old ()) ()
     (let* (($previous (car-atom $old)) ($value (car-atom $sample))
            ($observed (if (== $value GkaAbsent) $previous $value)))
       (cons-atom (+ (* 0.69 $previous) (* (- 1 0.69) $observed))
         (gka:mood (cdr-atom $old) (cdr-atom $sample))))))
