; SPDX-License-Identifier: MIT
; Goals inside the attention graph (MeTTapedia,
; CognitiveArchitecture/GoalAttentionSpreading.lean). Each turn, and each timed
; continuation, opens a fresh use scope and notes the focus it starts under.
; After it, the memories it used join the next kernel pass's seeds; when the
; focus held through it they are also credited once, by co-use, to that goal (a
; turn that changed the focus credits nobody). A goal dropped in it is forgotten. The pass brings every goal's links to the memories
; nearest its name and note up to date, then spreads the seeds, with the focus
; if it was worked, over memories and goals: every goal but a worked focus,
; which has its own raise, gains the attention that reaches it
; (gka:goal-stimulus), and a goal that nothing used reaches gains nothing. After the pass the worked focus pays its memories one
; exposure. A failure here costs only this stimulus; the kernel pass itself
; runs as before.
!(import! &self ./src/goal_bookkeeping.metta)
!(import! &self ./src/semantic_memory_cetta)
!(import! &self (library str))

!(bind! &ga-used (new-state ()))
!(bind! &ga-credited (new-state ()))
!(bind! &ga-seen (new-state (GaSeen -1 ())))
!(bind! &ga-start-focus (new-state GaUnknown))

(= (ga:begin-turn)
   (let* (($_ (gk:begin-batch)) ($_ (am:begin-turn)) ($_ (change-state! &ga-start-focus (ga:focus-now)))) True))

(= (ga:note-work $text)
   (let* (($noted (gk:note-work $text))
          ($_ (collapse (ga:forget-dropped)))
          ($_ (collapse (ga:take-used (am:turn) (am:used-ids)))))
     $noted))
; A scope noted twice counts only the uses not yet seen.
(= (ga:take-used $turn $used)
   (let* (((GaSeen $seen-turn $seen) (get-state &ga-seen))
          ($fresh (if (== $seen-turn $turn) (filter-atom $used $id (not (is-alpha-member $id $seen))) $used))
          ($_ (change-state! &ga-seen (GaSeen $turn $used)))
          ($before (get-state &ga-start-focus))
          ($focus (if (== $fresh ()) "" (ga:focus-now))))
     (if (== $fresh ()) True
       (let $_ (change-state! &ga-used (unique-atom (union-atom (get-state &ga-used) $fresh)))
         (if (or (== $focus "") (!= $focus $before)) True (ga:credit $focus $fresh))))))
(= (ga:credit $focus $ids)
   (let* (($done (get-state &ga-credited))
          ($new (filter-atom $ids $id (not (is-alpha-member ($focus $id) $done)))))
     (if (== $new ()) True
       (let* (($_ (am:goal-co-use $focus $new))
              ($_ (change-state! &ga-credited (unique-atom (union-atom $done (map-atom $new $id ($focus $id)))))))
         True))))
(= (ga:focus-now)
   (case (catch (gk:state (gv:path))) (((JsonObject $pairs) (gk:focus-of (JsonObject $pairs))) ($bad ""))))
(= (ga:forget-dropped)
   (let $names (gk:take-dropped)
     (if (== $names ()) True
       (let* (($_ (collapse (let $name (superpose $names) (am:forget-goal $name))))
              ($_ (change-state! &ga-credited (filter-atom (get-state &ga-credited) $pair
                    (not (is-alpha-member (car-atom $pair) $names))))))
         True))))

(= (ga:kernel-pass)
   (let* (($path (gv:path)) ((GaPlan $stimulus $focus $worked) (ga:plan $path))
          ((GkStatus $applied $message) (gk:kernel-status $path (gk:default-log) GkNoWake $stimulus))
          ($_ (if $applied (collapse (ga:after $focus $worked)) ())))
     $message))
(= (ga:human-wake $token)
   (if (gk:wake-repeat? $token) (gk:human-wake $token) (ga:fresh-wake $token)))
(= (ga:fresh-wake $token)
   (let* (($path (gv:path)) ((GaPlan $stimulus $focus $worked) (ga:plan $path))
          ((GoalWake $fresh $applied $message) (gk:human-wake $token $path (gk:default-log) $stimulus))
          ($_ (if (== $applied 1) (collapse (ga:after $focus $worked)) ())))
     (GoalWake $fresh $applied $message)))

(= (ga:plan $path)
   (case (collapse (catch (ga:plan-ready $path)))
     ((((GaPlan $stimulus $focus $worked)) (GaPlan $stimulus $focus $worked))
      ($other (GaPlan () "" False)))))
(= (ga:plan-ready $path)
   (case (gk:inventory $path ())
     (((GkParsed $goals $flags $budget $other)
       (let* (($_ (collapse (ga:forget-dropped)))
              ($names (map-atom $goals $goal (gk:name $goal)))
              ($state (case (gk:state $path) (((JsonObject $pairs) (JsonObject $pairs)) ($bad (JsonObject ())))))
              ($focus (gk:live-focus $state $names))
              ($worked (and (!= $focus "") (gk:focus-worked? $state)))
              ($_ (collapse (am:goal-graph (map-atom $goals $goal (ga:goal-text $goal)))))
              ($used (get-state &ga-used))
              ($seeds (if $worked (unique-atom (cons-atom (am:goal-node $focus) $used)) $used))
              ($masses (if (== $seeds ()) () (am:goal-masses $seeds $names))))
         (GaPlan (map-atom $masses $pair (let ($name $mass) $pair ($name (gka:goal-stimulus $mass))))
                 $focus $worked)))
      ($failure (GaPlan () "" False)))))
(= (ga:goal-text $goal)
   (let (GkGoal $name $area $sti $lti $vibes $blocked $verified $note $canonical) $goal
     ($name (if (== (get-type $note) String) (str:join " " ($name $note)) $name))))

(= (ga:after $focus $worked)
   (let* (($_ (change-state! &ga-used ())) ($_ (change-state! &ga-credited ()))
          ($_ (if $worked (collapse (am:goal-pulse $focus)) ())))
     True))
