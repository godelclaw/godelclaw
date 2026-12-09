; SPDX-License-Identifier: MIT
; Goals inside the attention graph (MeTTapedia,
; CognitiveArchitecture/GoalAttentionSpreading.lean). The memories each turn
; used are kept for the next kernel pass. The pass first links every goal to
; the memories nearest its name and note, then spreads the memories used since
; the last pass, with the focus if it was worked, over memories and goals:
; every goal but the focus gains the attention that reaches it
; (gka:goal-stimulus), and a goal that nothing used reaches gains nothing.
; After the pass the focus is linked to the memories used while it was the
; focus (co-use) and, when worked, pays them one exposure. A failure here costs
; only this stimulus; the kernel pass itself runs as before.
!(import! &self ./src/goal_bookkeeping.metta)
!(import! &self ./src/semantic_memory_cetta)
!(import! &self (library str))

!(bind! &ga-used (new-state ()))

(= (ga:note-work $text)
   (let* (($noted (gk:note-work $text))
          ($_ (collapse (ga:keep-used (am:used-ids)))))
     $noted))
(= (ga:keep-used $ids)
   (if (== $ids ()) True
     (change-state! &ga-used (unique-atom (union-atom (get-state &ga-used) $ids)))))

(= (ga:kernel-pass)
   (let* (($path (gv:path)) ((GaPlan $stimulus $focus $worked) (ga:plan $path))
          ((GkStatus $applied $message) (gk:kernel-status $path (gk:default-log) GkNoWake $stimulus))
          ($_ (if $applied (collapse (ga:after $focus $worked)) ())))
     $message))
(= (ga:human-wake $token)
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
       (let* (($names (map-atom $goals $goal (gk:name $goal)))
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
   (let* (($used (get-state &ga-used))
          ($_ (change-state! &ga-used ()))
          ($_ (if (or (== $focus "") (== $used ())) () (collapse (am:goal-co-use $focus $used))))
          ($_ (if $worked (collapse (am:goal-pulse $focus)) ())))
     True))
