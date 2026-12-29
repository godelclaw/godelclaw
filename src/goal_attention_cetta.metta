; SPDX-License-Identifier: MIT
; Goals inside the attention graph (MeTTapedia,
; CognitiveArchitecture/GoalAttentionSpreading.lean). Each turn, and each timed
; continuation, opens a fresh use scope and notes the focus it starts under.
; After it, the memories it used join the next kernel pass's seeds. The rest
; that ends the stretch of work credits them once, by co-use, to the goals it
; says the work was for; when it names none, each goes to the focus that held
; through the turn that used it (a turn that changed the focus credits nobody).
; Until then they are owed, in this process only. A goal dropped in it is
; forgotten. The pass brings every goal's links to the memories nearest its name
; and note up to date, then spreads the seeds, with the goals the work was for,
; over memories and goals: every goal but these, which have their own raise,
; gains the attention that reaches it (gka:goal-stimulus), and a goal that
; nothing used reaches gains nothing. After the pass the goals the work was for
; pay their memories one exposure between them. A turn is noted once, whatever
; comes back a second time. While its end can't be written, a stretch stays open
; and its memories stay owed. A failure here costs only this stimulus; the kernel
; pass itself runs as before.
!(import! &self ./src/goal_bookkeeping.metta)
!(import! &self ./src/semantic_memory_cetta)
!(import! &self (library str))

!(bind! &ga-used (new-state ()))
!(bind! &ga-owed (new-state ()))
!(bind! &ga-credited (new-state ()))
!(bind! &ga-noted (new-state False))
!(bind! &ga-start-focus (new-state GaUnknown))

(= (ga:begin-turn)
   (let* (($_ (gk:begin-batch)) ($_ (am:begin-turn)) ($_ (change-state! &ga-noted False))
          ($_ (change-state! &ga-start-focus (ga:focus-now)))) True))

(= (ga:note-work $text)
   (if (get-state &ga-noted) ok
     (let* (($_ (change-state! &ga-noted True))
            ($rest (get-state &gk-rest)) ($noted (gk:note-work $text))
            ($_ (collapse (ga:take-used (am:used-ids))))
            ($_ (collapse (ga:forget-dropped)))
            ($_ (if (== $noted ok) (collapse (ga:end-stretch $rest)) (println! (GOAL_STATE_NOT_WRITTEN $noted)))))
       $noted)))
(= (ga:take-used $used)
   (if (== $used ()) True
     (let* (($focus (ga:focus-now)) ($held (if (== $focus (get-state &ga-start-focus)) $focus ""))
            ($_ (change-state! &ga-used (unique-atom (union-atom (get-state &ga-used) $used))))
            ($_ (change-state! &ga-owed (unique-atom (union-atom (get-state &ga-owed) (map-atom $used $id ($held $id)))))))
       True)))
; A memory forgotten since it was used links to nothing and seeds nothing, and
; nothing links to a goal that is gone.
(= (ga:end-stretch $rest)
   (case $rest
     (((GkRested $results)
       (let* (($owed (filter-atom (get-state &ga-owed) $use (let ($by $id) $use (am:current? $id))))
              ($_ (change-state! &ga-owed ()))
              ($goals (if (== $results ()) (unique-atom (map-atom $owed $pair (car-atom $pair)))
                        (let $live (ga:goal-names) (filter-atom (map-atom $results $result (car-atom $result)) $goal (is-alpha-member $goal $live)))))
              ($_ (collapse (let $goal (superpose $goals)
                    (if (== $goal "") True
                      (ga:credit $goal (unique-atom (ga:ids-for $goal (== $results ()) $owed))))))))
         True))
      ($awake True))))
; The memories owed to a goal: all of the stretch's when the rest named it,
; else those used while it was the focus.
(= (ga:ids-for $goal $by-focus $owed)
   (map-atom (if $by-focus (filter-atom $owed $pair (== (car-atom $pair) $goal)) $owed)
     $use (let ($held $id) $use $id)))
(= (ga:credit $focus $ids)
   (let* (($done (get-state &ga-credited))
          ($new (filter-atom $ids $id (not (is-alpha-member ($focus $id) $done)))))
     (if (== $new ()) True
       (let* (($_ (am:goal-co-use $focus $new))
              ($_ (change-state! &ga-credited (unique-atom (union-atom $done (map-atom $new $id ($focus $id)))))))
         True))))
(= (ga:goal-names)
   (case (catch (gk:inventory (gv:path) ()))
     (((GkParsed $goals $flags $budget $other) (map-atom $goals $goal (gk:name $goal))) ($bad ()))))
(= (ga:focus-now)
   (case (catch (gk:state (gv:path))) (((JsonObject $pairs) (gk:focus-of (JsonObject $pairs))) ($bad ""))))
(= (ga:forget-dropped)
   (let $names (gk:take-dropped)
     (if (== $names ()) True
       (let* (($_ (collapse (let $name (superpose $names) (am:forget-goal $name))))
              ($_ (change-state! &ga-owed (map-atom (get-state &ga-owed) $use
                    (let ($held $id) $use (if (is-alpha-member $held $names) ("" $id) $use)))))
              ($_ (change-state! &ga-credited (filter-atom (get-state &ga-credited) $pair
                    (not (is-alpha-member (car-atom $pair) $names))))))
         True))))

(= (ga:kernel-pass)
   (let* (($path (gv:path)) ((GaPlan $stimulus $served) (ga:plan $path))
          ((GkStatus $applied $message) (gk:kernel-status $path (gk:default-log) GkNoWake $stimulus))
          ($_ (if $applied (collapse (ga:after $served)) ())))
     $message))
(= (ga:human-wake $token)
   (if (gk:wake-repeat? $token) (gk:human-wake $token) (ga:fresh-wake $token)))
(= (ga:fresh-wake $token)
   (let* (($path (gv:path)) ((GaPlan $stimulus $served) (ga:plan $path))
          ((GoalWake $fresh $applied $message) (gk:human-wake $token $path (gk:default-log) $stimulus))
          ($_ (if (== $applied 1) (collapse (ga:after $served)) ())))
     (GoalWake $fresh $applied $message)))

(= (ga:plan $path)
   (case (collapse (catch (ga:plan-ready $path)))
     ((((GaPlan $stimulus $served)) (GaPlan $stimulus $served))
      ($other (GaPlan () ())))))
(= (ga:plan-ready $path)
   (case (gk:inventory $path ())
     (((GkParsed $goals $flags $budget $other)
       (let* (($_ (collapse (ga:forget-dropped)))
              ($names (map-atom $goals $goal (gk:name $goal)))
              ($state (gk:known-state $path))
              ($served (gk:served $state $names))
              ($_ (collapse (am:goal-graph (map-atom $goals $goal (ga:goal-text $goal)))))
              ($used (filter-atom (get-state &ga-used) $id (am:current? $id)))
              ($seeds (unique-atom (union-atom (map-atom $served $goal (am:goal-node $goal)) $used)))
              ($masses (if (== $seeds ()) () (am:goal-masses $seeds $names))))
         (GaPlan (map-atom $masses $pair (let ($name $mass) $pair ($name (gka:goal-stimulus $mass)))) $served)))
      ($failure (GaPlan () ())))))
(= (ga:goal-text $goal)
   (let (GkGoal $name $area $sti $lti $vibes $blocked $verified $note $canonical) $goal
     ($name (if (== (get-type $note) String) (str:join " " ($name $note)) $name))))

(= (ga:after $served)
   (let* (($_ (change-state! &ga-used ())) ($_ (change-state! &ga-credited ())) ($count (size-atom $served))
          ($_ (collapse (let $goal (superpose $served) (am:goal-pulse $goal (/ 1 $count))))))
     True))
