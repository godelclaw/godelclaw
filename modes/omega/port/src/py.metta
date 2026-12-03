; Python value semantics that the port's rules (rules.metta) refer to, limited
; to what Omega's helpers use.

; Python's truthiness: None, False, zero, the empty string and the empty list
; are false; everything else is true.
(= (py.truthy $x)
   (if (== $x None) False
     (if (== $x False) False
       (if (== (get-metatype $x) Expression) (not (== $x ()))
         (if (== (get-type $x) Number) (not (and (<= $x 0) (>= $x 0)))
           (if (== (get-type $x) String) (not (== $x ""))
             True))))))

; One bound of a step-1 slice: None takes the default, a negative index counts
; from the end, and the result is clamped to [0, n].
(= (py.slice-index $i $n $default)
   (if (== $i None) $default
     (if (< $i 0) (let $j (+ $n $i) (if (< $j 0) 0 $j))
       (if (> $i $n) $n $i))))

; The bounds of xs[start:stop] for a sequence of length n; empty when stop is
; before start.
(= (py.slice-bounds $n $start $stop)
   (let* (($a (py.slice-index $start $n 0))
          ($b (py.slice-index $stop $n $n)))
     (if (< $b $a) (Bounds $a $a) (Bounds $a $b))))
