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
; References come from the cited record. Episode IDs contain a colon,
; and changing case can name a different source.
(= (appraisal:reference $s)
   (if (== (get-type $s) String) (re:is-match (re:pattern "\\A[A-Za-z0-9][A-Za-z0-9._:-]{0,63}\\z") $s) False))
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

; The file and the tool calls share the same boundaries. Subject and
; event form the note key. A forecast id names one immutable menu.
(= (appraisal:all-tags $fields)
   (== (filter-atom $fields $x (not (appraisal:tag $x))) ()))
(= (appraisal:basis? $who $kind)
   (case $kind
     (("self" (== $who "self")) ("report" (!= $who "self"))
      ("observed" True) ($other False))))
(= (appraisal:stamp? $s)
   (if (== (get-type $s) String)
     (re:is-match (re:pattern "\\A[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}Z\\z") $s) False))
(= (appraisal:note-key $row)
   (case $row
     (((JsonArray ($who $aspect $kind $value $ref $at))
       (if (and (and (appraisal:all-tags ($who $aspect $value)) (appraisal:reference $ref))
                (and (appraisal:stamp? $at) (or (== $kind "guess") (appraisal:basis? $who $kind))))
         ($who $aspect) Invalid))
      ($bad Invalid))))
(= (appraisal:feedback? $who $scores $value $kind $ref $actual)
   (if (== $value "?") (== ($kind $ref $actual) ("" "" ""))
     (and (and (appraisal:basis? $who $kind) (is-alpha-member $value ("0" "1")))
          (and (appraisal:reference $ref) (!= (appraisal:probability $scores $actual) "")))))
(= (appraisal:plan-key $row $next)
   (case $row
     (((JsonArray ($id $at $who $aspect $scores $choice $value $kind $ref $actual))
       (if (and (appraisal:all-tags ($id $who $aspect $choice)) (appraisal:stamp? $at))
         (if (and (re:is-match (re:pattern "\\A[1-9][0-9]*\\z") $id) (appraisal:scores $scores $choice))
           (if (and (< (str:string->number $id) $next)
                    (appraisal:feedback? $who $scores $value $kind $ref $actual)) $id Invalid)
           Invalid)
         Invalid))
      ($bad Invalid))))
(= (appraisal:keys? $xs)
   (and (not (is-alpha-member Invalid $xs)) (== (size-atom $xs) (size-atom (unique-atom $xs)))))
(= (appraisal:valid? $next $notes $plans)
   (if (and (== (get-type $next) Number) (re:is-match (re:pattern "\\A[1-9][0-9]*\\z") (repr $next)))
     (if (and (<= (size-atom $notes) 8) (<= (size-atom $plans) 8))
       (and (appraisal:keys? (map-atom $notes $r (appraisal:note-key $r)))
            (appraisal:keys? (map-atom $plans $r (appraisal:plan-key $r $next))))
       False)
     False))
; Version, next decision id, recent observations, recent proposals.
(= (appraisal:load $path)
   (case (fs:read-text-result $path 0 "raw")
     ((("ok" $text)
       (case (catch (json:parse $text))
         (((JsonArray (2 $next (JsonArray $notes) (JsonArray $plans)))
           (if (appraisal:valid? $next $notes $plans)
             (Appraisal $next $notes $plans) ApUnavailable))
          ($other ApUnavailable))))
      (("missing" $_) (Appraisal 1 () ()))
      ($other ApUnavailable))))
(= (appraisal:save $path (Appraisal $n $observations $plans) $receipt)
   (let* (($state (JsonArray (2 $n (JsonArray (list:take 8 $observations)) (JsonArray (list:take 8 $plans)))))
          ($saved (sf:replace $path (json:stringify-python-with $state ((ensure-ascii False))) 384 True)))
     (if (== $saved True) $receipt (Error appraisal $saved))))
(= (appraisal:change $event)
   (let $path (appraisal:path)
     (if (== $path "") "Appraisal disabled"
       (sf:locked (str:concat $path ".lock") 384 (appraisal:update $path (appraisal:load $path) $event)))))
(= (appraisal:update $path ApUnavailable $event) (Error appraisal unreadable-state))

; A forecast is immutable, including when a later observation contradicts it.
(= (appraisal:subject-event $who $aspect)
   (if (not (appraisal:tag $who)) "Subject needs a short lowercase key."
     (if (appraisal:tag $aspect) True "Event needs a short lowercase key.")))
(= (appraise $who $aspect $scores $choice)
   (case (appraisal:subject-event $who $aspect)
     ((True (if (appraisal:scores $scores $choice)
              (appraisal:change (Forecast $who $aspect $scores $choice))
              "Use distinct action=probability pairs separated by spaces. Intention must match an action key."))
      ($problem $problem))))
(= (appraisal:update $path (Appraisal $next $notes $plans) (Forecast $who $aspect $scores $choice))
   (let* (($id (repr $next))
          ($row (JsonArray ($id (appraisal:now) $who $aspect $scores $choice "?" "" "" ""))))
     (appraisal:save $path (Appraisal (+ $next 1) $notes (cons-atom $row $plans))
       (str:join "" ("Ψ " $id " intention recorded")))))

; A reference names the source the agent attributes the observation to.
; Direct reports and self-reports can displace a guess. Repeating a guess
; cannot override either one. Unknown feedback stays unscored.
(= (appraisal-note $who $aspect $kind $value $ref)
   (appraisal-note $who $aspect $kind $value $ref ""))
(= (appraisal-note $who $aspect $kind $value $ref $link)
   (case (appraisal:subject-event $who $aspect)
     ((True (if (appraisal:reference $ref)
              (appraisal:note-or-feedback $who $aspect $kind $value $ref $link)
              "Reference needs a source ID of 1 to 64 letters or digits, with . _ : - allowed after the first character."))
      ($problem $problem))))
(= (appraisal:note-or-feedback $who $aspect $kind $value $ref $link)
   (if (== (get-type $link) String)
     (if (== $link "")
       (if (and (appraisal:tag $value) (or (is-alpha-member $kind ("guess" "clear")) (appraisal:basis? $who $kind)))
         (appraisal:change (Note $who $aspect $kind $value $ref))
         "A current note needs a short tag and a valid basis.")
       (case (str:split "/" $link)
         ((($id $actual) (appraisal:feedback $id $who $aspect $actual $value $kind $ref False))
          (("correct" $id $actual) (appraisal:feedback $id $who $aspect $actual $value $kind $ref True))
          ($bad "Feedback needs the forecast number/action taken."))))
     "Forecast link must be text."))
(= (appraisal:feedback $id $who $aspect $actual $value $kind $ref $correct)
   (if (or (and (appraisal:basis? $who $kind) (is-alpha-member $value ("0" "1")))
           (and $correct (and (== $kind "clear") (== $value "unknown"))))
     (appraisal:change (Feedback $id $who $aspect $actual $value $kind $ref $correct))
     "Feedback needs a sourced outcome of 0 or 1."))
(= (appraisal:key? (JsonArray ($who $aspect $_ $_ $_ $_)) $w $a) (and (== $who $w) (== $aspect $a)))
(= (appraisal:probability $scores $action)
   (let* (($items (map-atom (str:split " " $scores) $s (str:split "=" $s)))
          ($named (filter-atom $items $item (== (car-atom $item) $action))))
     (case $named (((($_ $p)) $p) ($other "")))))
; Intending a move does not establish that it happened. Only update the
; forecast for the reported action. The present note keeps its own date.
(= (appraisal:target? (JsonArray ($id $_ $who $aspect $scores $_ $_ $_ $_ $_)) $i $w $a $actual)
   (and (== $i $id) (and (== $who $w) (and (== $aspect $a)
       (!= (appraisal:probability $scores $actual) "")))))
(= (appraisal:resolve (JsonArray ($id $at $who $aspect $scores $choice $_ $_ $_ $_)) $actual $value $kind $ref)
   (if (== $kind "clear")
     (JsonArray ($id $at $who $aspect $scores $choice "?" "" "" ""))
     (JsonArray ($id $at $who $aspect $scores $choice $value $kind $ref $actual))))
(= (appraisal:update $path (Appraisal $n $notes $plans) (Feedback $id $who $aspect $actual $value $kind $ref $correct))
   (let $matches (filter-atom $plans $x (appraisal:target? $x $id $who $aspect $actual))
     (case $matches
       ((($match)
         (let* (((JsonArray $fields) $match)
                ($pending (== (index-atom $fields 6) "?"))
                ($resolved (appraisal:resolve $match $actual $value $kind $ref)))
           (if (== $match $resolved) "Already recorded"
             (if (not (or $pending $correct)) "Outcome already recorded. A correction uses correct/number/action."
               (let $new (map-atom $plans $x (if (== $x $match) $resolved $x))
                 (appraisal:save $path (Appraisal $n $notes $new) (if $pending "Recorded" "Corrected")))))))
        ($other "No matching recent forecast and action")))))
(= (appraisal:update $path (Appraisal $n $notes $plans) (Note $who $aspect $kind $value $ref))
   (let* (($old (filter-atom $notes $x (appraisal:key? $x $who $aspect)))
          ($duplicate (case $old
              ((((JsonArray ($_ $_ $k $v $r $_))) (and (== $k $kind) (and (== $value $v) (== $ref $r))))
               ($none False))))
          ($protected (case $old ((((JsonArray ($_ $_ $k $_ $_ $_))) (!= $k "guess")) ($none False)))))
     (if (and (== $kind "guess") $protected) "A guess cannot replace a sourced observation"
       (if (or $duplicate (and (== $kind "clear") (== $old ()))) "Already recorded"
         (let* (($keep (filter-atom $notes $x (not (appraisal:key? $x $who $aspect))))
                ($entry (JsonArray ($who $aspect $kind $value $ref (appraisal:now))))
                ($new (if (== $kind "clear") $keep (cons-atom $entry $keep))))
           (appraisal:save $path (Appraisal $n $new $plans) "Recorded"))))))

(= (appraisal:note-line (JsonArray ($who $aspect $kind $value $ref $at)))
   (str:join "" ("@" $who "/" $aspect " " $value " " $kind "#" $ref " " (str:char-slice $at 0 10))))
(= (appraisal:menu $scores $choice)
   (str:join " " (map-atom (str:split " " $scores) $pair
     (if (== (car-atom (str:split "=" $pair)) $choice) (str:concat "*" $pair) $pair))))
; The outcome belongs to the event under the action taken. No adjustment
; of attention, values or future forecasts follows from a single result.
(= (appraisal:plan-lines (JsonArray ($id $at $who $aspect $scores $choice $value $kind $ref $actual)))
   (let* (($event (str:join "" ($who "/" $aspect)))
          ($line (str:join "" ("Ψ" $id " " $event " " (appraisal:menu $scores $choice)))))
     (if (== $value "?") ($line)
       (let* (($estimate (appraisal:probability $scores $actual))
              ($p (str:string->number $estimate))
              ($delta (- (str:string->number $value) $p))
              ($error (str:concat (if (> $delta 0) "+" "") (repr (/ (math:round (* 10000 $delta)) 10000)))))
         ($line (str:join "" ("Δ" $id " " $actual " " $event "=" $value " " $kind "#" $ref " p=" $estimate " err=" $error)))))))
(= (appraisal:view $path)
   (case (appraisal:load $path)
     (((Appraisal $_ $notes $plans)
       (let $lines (foldl-atom $plans (map-atom $notes $row (appraisal:note-line $row))
                                    $rows $plan (list:append $rows (appraisal:plan-lines $plan)))
         (if (== $lines ()) ("missing") ("value" (str:join "\n" $lines)))))
      ($other ("unavailable")))))

; Each line has a stable first word. Recover the receiver's view from
; retained messages only. If the context is empty, send a complete view.
(= (appraisal:line-key $line) (car-atom (str:split " " $line)))
(= (appraisal:remember-line $seen $line)
   (let $key (appraisal:line-key $line)
     (if (and (or (str:starts-with $key "@") (or (str:starts-with $key "Ψ") (str:starts-with $key "Δ"))) (== (sf:get $seen $key "") "")) (sf:put $seen $key $line) $seen)))
(= (appraisal:prior $known)
   (foldl-atom $known (JsonObject ()) $seen $pair
     (foldl-atom (cdr-atom (str:split "\n" (index-atom $pair 1))) $seen $out $line
       (appraisal:remember-line $out $line))))
; A read failure invalidates no observation. Report it once. A later
; successful read restores the entire current view and any retirements.
(= (appraisal:delta $one $known)
   (let* (($prior (filter-atom $known $p (== (car-atom $p) "Appraisals:")))
          ($last (if (== $prior ()) "" (index-atom (car-atom $prior) 1)))
          ($failed "Appraisals:\n(could not be read"))
     (if (str:starts-with $one $failed)
       (if (== $last $one) "" $one)
       (appraisal:patch $one $prior (str:starts-with $last $failed)))))
(= (appraisal:patch $one $known $refresh)
   (let* (($rows (cdr-atom (str:split "\n" $one)))
          ($now (if (== $rows ("(none now)")) () $rows))
          ($old (appraisal:prior $known))
          ((JsonObject $past) $old)
          ($keys (map-atom $now $row (appraisal:line-key $row)))
          ($changed (if $refresh $now (filter-atom $now $row (!= (sf:get $old (appraisal:line-key $row) "") $row))))
          ($retired (filter-atom $past $p (let (JsonPair $key $line) $p
                      (and (not (is-alpha-member $key $keys)) (!= $line (str:concat $key " -"))))))
          ($out (append $changed (map-atom $retired $p (let (JsonPair $key $_) $p (str:concat $key " -"))))))
     (if (== $out ()) (if $refresh $one "") (str:join "\n" (cons-atom "Appraisals:" $out)))))
