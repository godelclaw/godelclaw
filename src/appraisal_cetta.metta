; A bounded projection of decision forecasts and later evidence.
; The normal command receipts keep the history. No decision is executed here.
!(import! &self ./state_file_cetta.metta)
!(import! &self (library re))
!(import! &self (library math))
!(import! &self (library list))

(= (appraisal:path) (system:getenv-or-default "METTACLAW_APPRAISAL_PATH" ""))
(= (appraisal:on?) (!= (appraisal:path) ""))
(= (appraisal:now) (system:format-time "%Y-%m-%dT%H:%M:%SZ" (math:floor (system:wall-time)) "utc"))
(= (appraisal:tag $s)
   (if (== (get-type $s) String) (re:is-match (re:pattern "\\A[a-z0-9][a-z0-9._-]{0,31}\\z") $s) False))
(= (appraisal:prob $s)
   (if (== (get-type $s) String) (re:is-match (re:pattern "\\A(?:0|1|0?\\.[0-9]{1,4}|1\\.0{1,4})\\z") $s) False))
; One foreground question can cover any short list of named alternatives.
; A missing option has no estimate. It is never assigned zero.
(= (appraisal:scores $text $choice)
   (if (!= (get-type $text) String) False
     (if (> (str:byte-length $text) 192) False
       (let* (($items (str:split " " $text))
              ($keys (map-atom $items $item
                       (case (str:split "=" $item)
                         ((($k $p) (if (and (appraisal:tag $k) (appraisal:prob $p)) $k ""))
                          ($bad ""))))))
         (and (== (size-atom (unique-atom $keys)) (size-atom $items))
              (and (not (is-alpha-member "" $keys)) (is-alpha-member $choice $keys)))))))

; A state from another version or an incomplete write is unavailable.
; A missing state starts empty.
(= (appraisal:row? $row $width)
   (case $row
     (((JsonArray $fields)
       (and (== (size-atom $fields) $width)
            (== (filter-atom $fields $f (!= (get-type $f) String)) ())))
      ($bad False))))
; Version, next decision id, recent observations, recent proposals.
(= (appraisal:load $path)
   (case (fs:read-text-result $path 0 "raw")
     ((("ok" $text)
       (case (catch (json:parse $text))
         (((JsonArray (1 $next (JsonArray $notes) (JsonArray $plans)))
           (if (and (and (== (get-type $next) Number) (> $next 0))
                    (and (== (filter-atom $notes $r (not (appraisal:row? $r 6))) ())
                         (== (filter-atom $plans $r (not (appraisal:row? $r 9))) ())))
             (Appraisal $next $notes $plans) ApUnavailable))
          ($other ApUnavailable))))
      (("missing" $_) (Appraisal 1 () ()))
      ($other ApUnavailable))))
(= (appraisal:save $path (Appraisal $n $observations $plans) $receipt)
   (let* (($state (JsonArray (1 $n (JsonArray (list:take 8 $observations)) (JsonArray (list:take 8 $plans)))))
          ($saved (sf:replace $path (json:stringify-python-with $state ((ensure-ascii False))) 384 True)))
     (if (== $saved True) $receipt (Error appraisal $saved))))
(= (appraisal:change $event)
   (let $path (appraisal:path)
     (if (== $path "") "Appraisal disabled"
       (sf:locked (str:concat $path ".lock") 384 (appraisal:update $path (appraisal:load $path) $event)))))
(= (appraisal:update $path ApUnavailable $event) (Error appraisal unreadable-state))

; A forecast is immutable, including when a later observation contradicts it.
(= (appraise $who $aspect $scores $choice)
   (if (and (appraisal:tag $who) (and (appraisal:tag $aspect) (appraisal:scores $scores $choice)))
     (appraisal:change (Forecast $who $aspect $scores $choice))
     "Use short lowercase keys and distinct action=probability entries including the intended action."))
(= (appraisal:update $path (Appraisal $next $notes $plans) (Forecast $who $aspect $scores $choice))
   (let* (($id (repr $next))
          ($row (JsonArray ($id (appraisal:now) $who $aspect $scores $choice "?" "" ""))))
     (appraisal:save $path (Appraisal (+ $next 1) $notes (cons-atom $row $plans))
       (str:join "" ("Ψ " $id " intention recorded")))))

; A reference names the source the agent attributes the observation to.
; Direct reports and self-reports can displace a guess. Repeating a guess
; cannot override either one. Unknown feedback stays unscored.
(= (appraisal-note $who $aspect $kind $value $ref)
   (appraisal-note $who $aspect $kind $value $ref ""))
(= (appraisal-note $who $aspect $kind $value $ref $id)
   (if (and (appraisal:tag $who) (and (appraisal:tag $aspect) (appraisal:tag $ref)))
     (if (and (is-alpha-member $kind ("guess" "report" "self" "observed" "clear"))
              (and (if (== $kind "self") (== $who "self") (or (!= $kind "report") (!= $who "self")))
                   (if (== $id "") (appraisal:tag $value)
                     (and (is-alpha-member $kind ("report" "self" "observed")) (is-alpha-member $value ("0" "1"))))))
       (appraisal:change (Note $who $aspect $kind $value $ref $id))
       "Use guess, report, self, observed or clear. A forecast needs a matching subject, event and a sourced 0 or 1.")
     "Use short lowercase subject, event and source keys."))
(= (appraisal:key? (JsonArray ($who $aspect $_ $_ $_ $_)) $w $a) (and (== $who $w) (== $aspect $a)))
(= (appraisal:target? (JsonArray ($id $_ $who $aspect $_ $_ $_ $_ $_)) $i $w $a)
   (and (== $i $id) (and (== $who $w) (== $aspect $a))))
(= (appraisal:resolve (JsonArray ($id $at $who $aspect $scores $choice $_ $_ $_)) $value $kind $ref)
   (JsonArray ($id $at $who $aspect $scores $choice $value $kind $ref)))
(= (appraisal:update $path (Appraisal $n $notes $plans) (Note $who $aspect $kind $value $ref $id))
   (let* (($old (filter-atom $notes $x (appraisal:key? $x $who $aspect)))
          ($matched (filter-atom $plans $x (appraisal:target? $x $id $who $aspect)))
          ($duplicate (case $old
              ((((JsonArray ($_ $_ $k $v $r $_))) (and (== $k $kind) (and (== $value $v) (== $ref $r))))
               ($none False))))
          ($protected (case $old ((((JsonArray ($_ $_ $k $_ $_ $_))) (!= $k "guess")) ($none False)))))
     (if (and (!= $id "") (!= (size-atom $matched) 1)) "No matching recent forecast"
       (if (and (== $kind "guess") $protected) "A guess cannot replace a sourced observation"
         (if (and (== $id "") $duplicate) "Already recorded"
           (let* (($keep (filter-atom $notes $x (not (appraisal:key? $x $who $aspect))))
                  ($entry (JsonArray ($who $aspect $kind $value $ref (appraisal:now))))
                  ; A delayed result says what happened then, not how the person is now.
                  ($new (if (!= $id "") $notes (if (== $kind "clear") $keep (cons-atom $entry $keep))))
                  ($checked (if (== $id "") $plans (map-atom $plans $x
                      (if (appraisal:target? $x $id $who $aspect) (appraisal:resolve $x $value $kind $ref) $x)))))
             (appraisal:save $path (Appraisal $n $new $checked) "Recorded")))))))

(= (appraisal:note-line (JsonArray ($who $aspect $kind $value $ref $at)))
   (str:join "" ($who "." $aspect "=" $value " [" $kind " " $ref " " $at "]")))
; Signed outcome minus prediction on the intended alternative. This is
; descriptive, with no route to the attention weights or the goal budget.
(= (appraisal:residual $scores $choice $value)
   (let* (($items (map-atom (str:split " " $scores) $s (str:split "=" $s)))
          ($chosen (filter-atom $items $item (== (car-atom $item) $choice)))
          ($p (str:string->number (index-atom (car-atom $chosen) 1)))
          ($delta (- (str:string->number $value) $p)))
     (repr (/ (math:round (* 10000 $delta)) 10000))))
(= (appraisal:plan-line (JsonArray ($id $at $who $aspect $scores $choice $value $kind $ref)))
   (str:join "" ("Ψ" $id " " $who "." $aspect " " $scores " → " $choice " · "
     (if (== $value "?") "?" (str:join "" ($value " [" $kind " " $ref "] Δ=" (appraisal:residual $scores $choice $value)))) " " $at)))
(= (appraisal:view $path $part)
   (case (appraisal:load $path)
     (((Appraisal $_ $notes $plans)
       (let $lines (if (== $part "appraisal-notes")
                      (map-atom $notes $row (appraisal:note-line $row))
                      (map-atom $plans $row (appraisal:plan-line $row)))
         (if (== $lines ()) ("missing") ("value" (str:join "\n" $lines)))))
      ($other ("unavailable")))))
