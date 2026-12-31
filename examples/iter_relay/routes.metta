; A direction for the next prompt. No claim about its contents or authority.
!(include "Iter.metta")
!(include "Views.metta")

(= (see Task (Route $s $_ $_p $_d)) (== $s User))
(= (see Fresh (Route $_ $fresh $_p $_d)) $fresh)
(= (see Mode (Route $_ $_f $mode $_d)) $mode)
(= (answer (Route $_ $_f $_p $direction)) $direction)

; The environment can offer any one of these events at a poll.
(= (arrivals) (amb User Notice Quiet))
(= (route $event $fresh $mode)
   (case (advance (Port Poll (Ready $fresh $mode)) (Input $event))
     (((Port (AskFor $d First) $_) (Route $event $fresh $mode $d))
      ($other (NoRoute $event $fresh $mode $other)))))
(= (explore)
   (let* (($s (arrivals)) ($b (amb Off On)) ($p (amb Focus Auto))) (route $s $b $p)))
!(bind! &rows (answers:values (collapse (explore))))
!(Routes &rows)

; Compute the minimal sufficient observation sets for each decision.
(= (sets) (() (Task) (Fresh) (Mode) (Task Fresh) (Task Mode) (Fresh Mode) (Task Fresh Mode)))
(= (lenses $r)
   (filter-atom (sets) $xs (minimal $xs $r &rows)))
!(Lenses (map-atom &rows $row (For $row (lenses $row))))

; Save the supporting observations with the direction. At use time the
; controller sees only those observations, projected from the new input.
(= (proposal $r)
   (case (lenses $r)
     ((($xs) (Intent $xs (view $xs $r) (answer $r)))
      ($else Recompute))))
(= (review (Intent $fields $prior $d) $now)
   (if (== (view $fields $now) $prior) (ReuseDirection $d) Recompute))
(= (review Recompute $now) Recompute)
(= (arrive $plan $signal $fresh $mode)
   (After $signal
     (case (review $plan (Route $signal $fresh $mode Hidden))
       ((Recompute (Recompute (answer (route $signal $fresh $mode))))
        ($reuse $reuse)))))
!(bind! &old (route Quiet Off Focus))
!(bind! &plan (proposal &old))
!(Changes (map-atom (answers:values (collapse (arrivals))) $event
           (arrive &plan $event Off Focus)))

; All legal schedules for a revision between planning and use.
(= (justified $plan $row)
   (case (review $plan $row)
     (((ReuseDirection $d) (== $d (answer $row)))
      (Recompute True))))
!(bind! &plans (map-atom &rows $r (proposal $r)))
!(BadReuses (filter-atom &plans $plan
   (not (== () (filter-atom &rows $next (not (justified $plan $next)))))))

; Show what breaks if we omit one supporting fact for the example.
!(Without (map-atom (Task Fresh Mode) $x
   (let $keep (without (Task Fresh Mode) $x)
      (Losing $x (filter-atom &rows $r (conflict $keep &old $r))))))
; Non-vacuity. How many times does a saved direction really get used?
(= (reuse-count $p)
   (size-atom (filter-atom &rows $row (not (== (review $p $row) Recompute)))))
!(Reuses (map-atom &plans $plan (reuse-count $plan)))
