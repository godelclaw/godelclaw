; Project-04b native writers, selected by branch-only loop/skill wiring.
; No installation/deployment is implied. Raw decode diagnostics use the
; explicitly qualified str:utf8-error primitive; never a lossy Python bridge.
; A single serial evaluator owns writes and the in-process wake token. No
; cross-process lock, two-file transaction, rollback or retry is claimed.
!(import! &self (library fs))
!(import! &self (library str))
!(import! &self (library re))
!(import! &self (library json))
!(import! &self (library math))
!(import! &self (library system))
!(import! &self (library path))
!(import! &self ./src/goal_views_cetta.metta)
!(import! &self ./src/pins_context_cetta.metta)
!(import! &self ./src/goal_bookkeeping_math_cetta.metta)
!(import! &self ./src/text_cetta.metta)
!(import! &self ./src/turn_frame_cetta.metta)

!(bind! &gk-last-wake (new-state GkNoWake))
; Goals dropped in this process since the attention graph last forgot them
; (src/goal_attention_cetta.metta).
!(bind! &gk-dropped (new-state ()))
(= (gk:take-dropped) (let $names (get-state &gk-dropped) (let $_ (change-state! &gk-dropped ()) $names)))
(= (gk:dims) ("Cn" "C" "Ct" "I" "J" "A" "S" "Co" "Sp"))
(= (gk:kernel-path $path) (gv:neighbor $path "goals_kernel.json"))
(= (gk:compost-path $path) (gv:neighbor $path "goals_compost.log"))
(= (gk:default-log) (system:getenv-or-default "METTACLAW_TELEGRAM_LOG_PATH" ""))
(= (gk:detail $value) (if (== (get-type $value) String) $value (repr $value)))
(= (gk:pytype $value)
   (case $value
     ((JsonNull "NoneType") (True "bool") (False "bool")
      ((JsonObject $_) "dict") ((JsonArray $_) "list")
      ($other (if (== (get-type $other) String) "str"
        (if (== (get-type $other) Number)
          (if (or (claw-text:contains? (repr $other) ".") (claw-text:contains? (repr $other) "e")) "float" "int") "object"))))))
(= (gk:no-get $value) (GkErr (str:join "" ("'" (gk:pytype $value) "' object has no attribute 'get'"))))
(= (gk:text $value)
   (case $value
     ((True "True") (False "False") (JsonNull "None")
      ($other (if (== (get-type $other) String) $other
        (if (== (get-type $other) Number)
          (if (math:isnan $other) "nan"
            (if (math:isinf $other) (if (< $other 0) "-inf" "inf") (json:stringify-python $other)))
          (if (== (get-metatype $other) Symbol) (str:symbol->string $other)
            (format-args "{}" (cons-atom $other ())))))))))
(= (gk:r $x)
   (if (== (get-type $x) String) (gv:r $x)
     (gk:r-double (if (== (get-type $x) Number) $x (gv:float $x)))))
(= (gk:r-double $value)
   (if (math:isnan $value) "nan"
     (if (math:isinf $value) (if (< $value 0) "-inf" "inf") (gv:r-number $value))))
(= (gk:budget $value) (if (== $value GkNoBudget) 3.0 $value))
(= (gk:set $object $key $value)
   (let (JsonObject $pairs) $object (JsonObject (gk:set-pair $pairs $key $value))))
(= (gk:set-pair $pairs $key $value)
   (if (== $pairs ()) ((JsonPair $key $value))
     (let* (($head (car-atom $pairs)) ((JsonPair $name $_) $head))
       (if (== $name $key) (cons-atom (JsonPair $key $value) (cdr-atom $pairs))
         (cons-atom $head (gk:set-pair (cdr-atom $pairs) $key $value))))))
(= (gk:object $value)
   (case $value (((JsonObject $pairs) (JsonObject (sv:unique-pairs $pairs)))
     ($other (gk:no-get $other)))))
(= (gk:state $path) (gk:object (gv:kernel $path)))
(= (gk:inventory $path $missing)
   (case (catch (fs:read-text-result $path 0 "raw"))
     ((("ok" $raw)
       (case (str:utf8-error $raw)
         ((StrUtf8WellFormedV1 (gk:parse (gv:lines (sv:universal $raw))))
          ((StrUtf8ErrorV1 $start $end $byte $reason)
            (GkReadErr (gk:utf8-message $start $end $byte $reason)))
          ($unsupported (GkErr (str:concat "native UTF-8 error primitive unavailable: " (gk:detail $unsupported)))))))
      (("missing" $_) (gk:parse $missing)) (("directory" $_) (gk:parse $missing))
      (("denied" $_) (gk:parse $missing))
      (("error" $class $why) (if (pinsctx:os-error? $class) (gk:parse $missing) (GkErr (gk:detail $why))))
      ((Error $_ $why) (GkErr (gk:detail $why)))
      ($other (GkErr (gk:detail $other))))))
(= (gk:utf8-message $start $end $byte $reason)
   (let $why (case $reason
     ((invalid-start-byte "invalid start byte")
      (invalid-continuation-byte "invalid continuation byte")
      (unexpected-end-of-data "unexpected end of data")))
     (str:join "" ("'utf-8' codec can't decode "
       (if (== (- $end $start) 1)
         (str:join "" ("byte 0x" (sv:hex $byte 2) " in position " (repr $start)))
         (str:join "" ("bytes in position " (repr $start) "-" (repr (- $end 1)))))
       ": " $why))))

; Keep raw vibes and notes; canonical beats legacy and same-format last wins
; without changing the first stack position. Budget is last-wins too.
(= (gk:record $match $line $canonical)
   (let (GvGoal $name $area $sti $lti $blocked $verified $note $_)
        (gv:record $match $line $canonical)
     (GkGoal $name $area $sti $lti (gv:group $match $line 5)
             $blocked $verified $note $canonical)))
(= (gk:name (GkGoal $name $_ $_ $_ $_ $_ $_ $_ $_)) $name)
(= (gk:put $goal $goals)
   (if (== $goals ()) ($goal)
     (let* (($head (car-atom $goals))
            ((GkGoal $_ $_ $_ $_ $_ $_ $_ $_ $canonical) $goal)
            ((GkGoal $_ $_ $_ $_ $_ $_ $_ $_ $was-canonical) $head))
       (if (== (gk:name $goal) (gk:name $head))
         (cons-atom (if (or $canonical (not $was-canonical)) $goal $head) (cdr-atom $goals))
         (cons-atom $head (gk:put $goal (cdr-atom $goals)))))))
(= (gk:parse $lines) (gk:parse-lines $lines 1 () () GkNoBudget ()))
(= (gk:parse-lines $lines $number $goals $flags $budget $other)
   (if (== $lines ()) (GkParsed $goals $flags $budget $other)
     (let* (($line (car-atom $lines)) ($canonical (re:captures (get-state &gv-goal) $line))
            ($legacy (if (== $canonical re:no-match) (re:captures (get-state &gv-legacy) $line) re:no-match)))
       (if (!= $canonical re:no-match)
         (gk:parse-lines (cdr-atom $lines) (+ $number 1)
           (gk:put (gk:record $canonical $line True) $goals) $flags $budget $other)
         (if (!= $legacy re:no-match)
           (gk:parse-lines (cdr-atom $lines) (+ $number 1)
             (gk:put (gk:record $legacy $line False) $goals) $flags $budget $other)
           (gk:parse-other $lines $number $goals $flags $budget $other))))))
(= (gk:parse-other $lines $number $goals $flags $budget $other)
   (let* (($line (car-atom $lines)) ($flag (re:captures (get-state &gv-flag) $line))
          ($limit (re:captures (get-state &gv-budget) $line)))
     (if (!= $flag re:no-match)
       (gk:parse-lines (cdr-atom $lines) (+ $number 1) $goals
         (unique-atom (cons-atom ((gv:group $flag $line 1) (gv:group $flag $line 2)) $flags)) $budget $other)
       (if (!= $limit re:no-match)
         (gk:parse-lines (cdr-atom $lines) (+ $number 1) $goals $flags
           (gv:float (gv:group $limit $line 1)) $other)
         (if (re:is-match (get-state &gv-mood) $line)
           (gk:parse-lines (cdr-atom $lines) (+ $number 1) $goals $flags $budget $other)
           (let $stripped (sv:strip $line)
             (if (or (str:starts-with $stripped "(goal ") (str:starts-with $stripped "(goal-budget"))
               (GkErr (str:concat "malformed goal record at line " (repr $number)))
               (gk:parse-lines (cdr-atom $lines) (+ $number 1) $goals $flags $budget
                 (append $other ($line))))))))))

!(bind! &gk-escaped-quote (new-state (re:compile "\\\\\"")))
(= (gk:note-field $note)
   (str:join "" ("\""
     (if (or (str:starts-with $note "json:") (or (claw-text:contains? $note "\"") (re:is-match (get-state &sv-lines) $note)))
       (let $json (gk:escaped $note)
         (str:concat "json:" (re:replace-literal (get-state &gk-escaped-quote) (str:byte-slice $json 1 (- (str:byte-length $json) 1)) "\\u0022")))
       $note) "\"")))
; Letters stay readable, unless one of them would break the line as well.
(= (gk:escaped $note)
   (let $json (json:stringify-python-with (JsonString $note) ((ensure-ascii False)))
     (if (re:is-match (get-state &sv-lines) $json) (json:stringify-python-with (JsonString $note) ((ensure-ascii True))) $json)))
(= (gk:fmt (GkGoal $name $area $_ $_ $vibes $blocked $verified $note $_) $sti $lti)
   (str:join "" ("(goal " $name " " $area " sti:" $sti " lti:" $lti " vibes:(" $vibes
     ") blocked-by:" $blocked " last-verified:" $verified " note:" (gk:note-field $note) ")")))
(= (gk:goal-line $goal)
   (let (GkGoal $_ $_ $sti $lti $_ $_ $_ $_ $_) $goal
     (gk:fmt $goal (gk:r $sti) (gk:r $lti))))
(= (gk:mood-line $mood)
   (str:join "" ("(mood " (str:join " " (map-atom (gk:dims) $dim
     (str:join ":" ($dim (gk:r (sv:field $mood $dim 0.0)))))) ")")))
(= (gk:emit $goals $flags $budget $other $mood)
   (let* (($prefix (if (== $other ()) $other
                    (if (!= (sv:strip (index-atom $other (- (size-atom $other) 1))) "")
                      (append $other ("")) $other)))
          ($lines (append $prefix (cons-atom (str:join "" ("(goal-budget " (gk:r $budget) ")"))
            (append (map-atom $goals $goal (gk:goal-line $goal))
              (append (map-atom (sort-atom $flags) $flag
                (let ($name $kind) $flag (str:join "" ("(goal-flag " $name " " $kind ")"))))
                (if (sv:truth $mood) ((gk:mood-line $mood)) ())))))))
     (str:concat (str:join "\n" $lines) "\n")))

; I/O results are checked explicitly. A let-bound Error is not automatically
; exceptional in PeTTa. Failed/uncertain effects are never retried here.
(= (gk:io-result $result)
   (case $result
     ((() (GkOk ())) ((Error $_ $why) (GkErr (gk:detail $why)))
      ($other (GkErr (gk:detail $other))))))
(= (gk:write $path $text) (gk:io-result (catch (fs:write $path $text))))
(= (gk:rename $source $target) (gk:io-result (catch (fs:rename $source $target))))
(= (gk:append $path $text) (gk:io-result (catch (fs:append-text $path $text))))
(= (gk:atomic $path $text)
   (case (gk:write (str:concat $path ".tmp") $text)
     (((GkOk $_) (gk:rename (str:concat $path ".tmp") $path)) ($failure $failure))))
(= (gk:json $value)
   (let $result (catch (json:stringify-python $value))
     (if (== (get-type $result) String) (GkOk $result)
       (GkErr (str:concat "native json:stringify-python emission failed: " (gk:detail $result))))))
(= (gk:emit-result $goals $flags $budget $other $mood)
   (let $text (catch (gk:emit $goals $flags $budget $other $mood))
     (if (== (get-type $text) String) (GkOk $text) (GkErr (gk:detail $text)))))

; Offset is a BYTE offset before replacement decoding/newline translation.
; metadata + native tail reader seeks before replacement decoding. A changed
; size between these observations is an explicit failure, never shifted data.
; Concurrent log mutation is not qualified as equivalent to Python's open/seek.
!(bind! &gk-affect (new-state (re:compile "⋄⟨([^⟩]*)⟩")))
!(bind! &gk-affect-pair (new-state (re:compile "(Cn|Ct|Co|Sp|C|I|J|A|S):(-?(?:\\d+(?:\\.\\d*)?|\\.\\d+))")))
(= (gk:mood-samples $path $offset)
   (if (< $offset 0) (GkErr (str:concat "negative seek position " (repr $offset)))
     (case (fs:metadata $path follow)
       (((fs:info regular $size $_)
         (let $start (if (> $offset $size) 0 $offset)
           (if (== $start $size) (GkSamples () $size)
             (case (fs:tail-text $path (- $size $start))
               (((fs:tail $actual $_ $text)
                 (if (== $actual $size)
                   (gk:sample-lines (str:split "\n" (sv:universal $text)) () $actual)
                   (GkErr "log size changed during read; absolute-offset read primitive required")))
                ($unreadable (GkSamples () $start)))))))
        ($unreadable (GkSamples () $offset))))))
(= (gk:sample-lines $lines $samples $offset)
   (if (== $lines ()) (GkSamples $samples $offset)
     (case (json:parse (car-atom $lines))
       (((JsonFailureV1 $_ $_ $_ $_) (gk:sample-lines (cdr-atom $lines) $samples $offset))
        ((JsonObject $pairs)
          (let $record (JsonObject (sv:unique-pairs $pairs))
            (if (== (sv:field $record "kind" JsonNull) "outbound")
              (let $text (sv:field $record "text" "")
                (if (== (get-type $text) String)
                  (let $next (gk:traces $text)
                    (gk:sample-lines (cdr-atom $lines) (append $samples $next) $offset))
                  (GkErr (str:join "" ("expected string or bytes-like object, got '" (gk:pytype $text) "'")))))
              (gk:sample-lines (cdr-atom $lines) $samples $offset))))
        ((JsonArray $_) (GkErr "'list' object has no attribute 'get'"))
        (JsonNull (GkErr "'NoneType' object has no attribute 'get'"))
        ($other (gk:no-get $other))))))
(= (gk:traces $text)
   (let (re:matches $matches) (re:find-all (get-state &gk-affect) $text)
     (gk:trace-matches $matches $text)))
(= (gk:trace-matches $matches $text)
   (case $matches
     ((LNil ())
      ((LCons $match $rest)
        (let* (($trace (re:group-text $match $text 1))
               ((re:matches $pairs) (re:find-all (get-state &gk-affect-pair) $trace))
               ($sample (gk:affect-pairs $pairs $trace (JsonObject ())))
               ((JsonObject $fields) $sample))
          (if (>= (size-atom $fields) 6)
            (cons-atom $sample (gk:trace-matches $rest $text))
            (gk:trace-matches $rest $text)))))))
(= (gk:affect-pairs $pairs $text $sample)
   (case $pairs
     ((LNil $sample)
      ((LCons $match $rest)
        (let $value (gk:affect-value (re:group-text $match $text 2))
          (gk:affect-pairs $rest $text
            (if (== $value GkaAbsent) $sample
              (gk:set $sample (re:group-text $match $text 1) $value))))))))
; _NUMBER has no exponent. Reject integer parts >=2 before any double
; conversion (400-digit decimals may otherwise overflow the evaluator).
; Integer part 1 still needs ordinary double parsing: 1.00000000000000001
; rounds to 1.0 in Python and is valid. Preserve signed zero with float syntax.
(= (gk:affect-value $raw)
   (let* (($digits (if (str:is-all-in ascii $raw) $raw (sv:ascii-digits $raw (aw:decimal-patterns))))
          ($absolute (if (str:starts-with $digits "-") (str:byte-slice $digits 1 (str:byte-length $digits)) $digits))
          ($head (car-atom (str:split "." $absolute)))
          ($whole (if (== $head "") 0 (str:string->number $head))))
     (if (>= $whole 2) GkaAbsent
       (let $value (gv:float-digits (if (claw-text:contains? $digits ".") $digits (str:concat $digits ".0")))
         (if (and (>= $value -1.0) (<= $value 1.0)) $value GkaAbsent)))))
(= (gk:mood-vector $mood)
   (map-atom (gk:dims) $dim (gv:float (sv:field $mood $dim 0.0))))
(= (gk:vector-object $dims $values)
   (if (== $dims ()) ()
     (cons-atom (JsonPair (car-atom $dims) (car-atom $values))
       (gk:vector-object (cdr-atom $dims) (cdr-atom $values)))))
(= (gk:ema $samples $mood $have)
   (if (== $samples ()) (if $have (JsonObject (gk:vector-object (gk:dims) $mood)) (JsonObject ()))
     (let* (($sample (car-atom $samples))
            ($values (map-atom (gk:dims) $dim (sv:field $sample $dim GkaAbsent)))
            ($next (if $have (gka:mood $mood $values) (gka:seed $values))))
       (gk:ema (cdr-atom $samples) $next True))))

(= (gk:without-flag $flags $name $flag)
   (filter-atom $flags $pair (!= $pair ($name $flag))))
(= (gk:flag $flags $name $flag $on)
   (if $on (unique-atom (cons-atom ($name $flag) $flags)) (gk:without-flag $flags $name $flag)))
; Each goal decays, then gains its share of the attention the work sent it
; (src/goal_attention_cetta.metta); the cull review sees the result.
(= (gk:decay-goals $goals $streaks $flags $out $fed)
   (if (== $goals ()) (GkDecayed (path:reverse-atom-expr $out) $streaks $flags)
     (let* (($goal (car-atom $goals))
            ((GkGoal $name $area $sti $lti $vibes $blocked $verified $note $canonical) $goal)
            (($decayed-sti $next-lti) (gka:decay ($sti $lti)))
            ($next-sti (gka:feed $decayed-sti (gk:stimulus-for $fed $name)))
            ($prev (sv:field $streaks $name (JsonObject ())))
            ($streak (if (and (not (gv:dated? $blocked))
                            (and (!= $blocked "none") (== $blocked (sv:field $prev "blocked" JsonNull))))
                       (+ (sv:field $prev "streak" 0) 1) 0))
            ($next-streaks (gk:set $streaks $name (JsonObject
              ((JsonPair "blocked" $blocked) (JsonPair "streak" $streak)))))
            ($next-flags (gk:flag (gk:flag $flags $name "stuck" (>= (+ $streak 1) 3))
                          $name "cull-review" (and (< $next-sti 0.05) (< $next-lti 0.1)))))
       (gk:decay-goals (cdr-atom $goals) $next-streaks $next-flags
         (cons-atom (GkGoal $name $area $next-sti $next-lti $vibes $blocked $verified $note $canonical) $out) $fed))))
(= (gk:stimulus-for $pairs $name)
   (if (== $pairs ()) 0
     (let ($key $amount) (car-atom $pairs)
       (if (== $key $name) $amount (gk:stimulus-for (cdr-atom $pairs) $name)))))
(= (gk:pairs $goals)
   (map-atom $goals $goal (let (GkGoal $_ $_ $sti $lti $_ $_ $_ $_ $_) $goal ($sti $lti))))
(= (gk:scale $goals $budget)
   (let $total (gka:total (gk:pairs $goals) 0)
     (if (and (> $total $budget) (> $budget 0))
       (let $scale (/ $budget $total)
         (map-atom $goals $goal
           (let (GkGoal $name $area $sti $lti $vibes $blocked $verified $note $canonical) $goal
             (GkGoal $name $area (* $sti $scale) $lti $vibes $blocked $verified $note $canonical)))) $goals)))
(= (gk:status $goals $flags $budget)
   (str:join "" ("goal-kernel: " (repr (size-atom $goals)) " goals, sti "
     (gk:r (gka:total (gk:pairs $goals) 0)) "/" (gk:r $budget)
     (if (== $flags ()) "" (str:concat ", flags " (str:join " " (map-atom (sort-atom $flags) $pair
       (let ($name $flag) $pair (str:join ":" ($name $flag))))))))))
; $stimulus pairs goal names with the attention the work sent them since the
; last pass; the goals it was for take their own stimulus below instead.
(= (gk:prepare $path $log $token $stimulus)
   (case (gk:inventory $path (";; goal stack — syntax in SKILLS; kernel decays/flags at each wake"))
     (((GkParsed $goals $flags $budget $other)
       (case (gk:state $path)
         (((JsonObject $pairs) (gk:prepare-state $goals $flags (gk:budget $budget) $other
                               (JsonObject $pairs) $log $token $stimulus)) ($failure $failure))))
      ($failure $failure))))
(= (gk:prepare-state $goals $flags $budget $other $state $log $token $stimulus)
   (let* (($wake (if (or (== $token GkNoWake) (== $token "")) GkNoWake (str:sha256 $token)))
          ($previous (sv:field $state "last_human_wake" JsonNull)))
     (if (and (!= $wake GkNoWake) (== $wake $previous)) (GkRepeat "goal-kernel: human wake already applied")
       (case (gk:object (sv:field $state "streaks" (JsonObject ())))
         (((JsonObject $streaks) (gk:prepare-decay $goals $flags $budget $other $state $log $wake $previous
                                  (JsonObject $streaks) $stimulus)) ($failure $failure))))))
(= (gk:prepare-decay $goals $flags $budget $other $state $log $wake $previous $streaks $stimulus)
   (let* (($names (map-atom $goals $goal (gk:name $goal)))
          ($focus (gk:live-focus $state $names))
          ($served (gk:served $state $names))
          ($fed (filter-atom $stimulus $pair (not (is-alpha-member (car-atom $pair) $served))))
          ((GkDecayed $decayed $updated $marks) (gk:decay-goals $goals $streaks $flags () $fed))
          ($scaled (gk:scale $decayed $budget))
          ($focused (if (== $served ()) $scaled (gk:reserve (gk:stimulate $scaled $served) $served $budget)))
          ($pruned-flags (filter-atom $marks $pair
            (let ($flagged $mark) $pair
              (and (is-alpha-member $flagged $names)
                   (not (and (== $mark "cull-review") (is-alpha-member $flagged (cons-atom $focus $served))))))))
          ((JsonObject $all-streaks) $updated)
          ($pruned-streaks (JsonObject (filter-atom $all-streaks $pair
            (let (JsonPair $name $_) $pair (is-alpha-member $name $names)))))
          ($mood (sv:field $state "mood" (JsonObject ())))
          ($offset (sv:int (sv:field $state "log_offset" 0)))
          ($observations (if (== $log "") (GkSamples () $offset) (gk:mood-samples $log $offset))))
     (case $observations
       (((GkSamples $samples $next-offset)
         (let* (($next-mood (gk:ema $samples (gk:mood-vector $mood) (sv:truth $mood)))
                ($kept (JsonObject ((JsonPair "streaks" $pruned-streaks)
                  (JsonPair "log_offset" $next-offset) (JsonPair "mood" $next-mood))))
                ($focused-state (if (== $focus "") $kept (gk:with-focus $kept $focus)))
                ($roots (gk:roots $goals))
                ($base (gk:carry-results (gk:with-roots $focused-state $state $roots) $state $roots))
                ($next-state (if (!= $wake GkNoWake) (gk:set $base "last_human_wake" $wake)
                               (if (sv:truth $previous) (gk:set $base "last_human_wake" $previous) $base))))
           (GkReady $focused $pruned-flags $budget $other $next-state (gk:status $focused $pruned-flags $budget))))
        ($failure $failure)))))
; The goal being worked on is named in the kernel state; "focus_worked" is set
; when there was work since the last pass. Both keys are absent when nothing is
; focused. The focus says what is chosen; the mark is the evidence of work,
; though not that it served the focus: the rest that ends the work settles which
; goals it was for, those it names or else the worked focus, in "worked_on". A
; pass raises a goal only on that evidence, inside the budget (gk:reserve), and
; clears both; in the middle of the work it raises the worked focus. It never
; flags the focus or a goal it raises for culling. The focus lapses when its goal
; leaves the inventory (MeTTapedia, CognitiveArchitecture/GoalAttention.lean).
(= (gk:focus-of $state)
   (let $value (sv:field $state "focus" "") (if (== (get-type $value) String) $value "")))
(= (gk:focus-worked? $state) (== (sv:field $state "focus_worked" False) True))
(= (gk:live-focus $state $names)
   (let $wanted (gk:focus-of $state) (if (is-alpha-member $wanted $names) $wanted "")))
(= (gk:served $state $names)
   (filter-atom (unique-atom (append (gk:worked-on $state) (gk:worked-focus $state))) $name (is-alpha-member $name $names)))
(= (gk:worked-focus $state)
   (if (and (!= (gk:focus-of $state) "") (gk:focus-worked? $state)) ((gk:focus-of $state)) ()))
(= (gk:worked-on $state) (gk:names $state "worked_on"))
(= (gk:names $state $key)
   (case (sv:field $state $key JsonNull) (((JsonArray $names) $names) ($none ()))))
(= (gk:with-focus $state $focus)
   (if (== $focus (gk:focus-of $state))
     (gk:without-key $state "focus_worked")
     (gk:set (gk:without-focus $state) "focus" $focus)))
(= (gk:without-focus $state)
   (let (JsonObject $pairs) $state
     (JsonObject (filter-atom $pairs $pair
       (let (JsonPair $key $_) $pair (not (is-alpha-member $key ("focus" "focus_worked" "relevance_focus"))))))))
; A turn's execution records from the dispatcher, as the text the loop renders
; them to (never the command values, which must not be evaluated outside the
; broker): a dispatched command, (COMMAND_RETURN: (<command> <text>)), is work
; unless its head is rest or nop, or a goal command that only chooses or shows
; (goal-intent, goal-focus, goals), whether it returned, gave no result, raised or
; had its arguments rejected: attention follows effort, not success, and a batch
; that only states an intent is no work. Withheld or refused commands
; (COMMAND_NOT_RUN:, COMMAND_BATCH_WITHHELD:) are not work, and only the top-level
; head counts, so a command a timed rest carries is not work until it runs. String
; arguments are blanked first. Noting it never fails the turn.
!(bind! &gk-strings (new-state (re:compile "\"(?:[^\"\\\\]|\\\\.)*\"")))
!(bind! &gk-idle-heads (new-state (re:compile "\\(COMMAND_RETURN: \\(\\((?:rest|nop|goal-intent|goal-focus|goals)(?=[\\s)])")))
!(bind! &gk-any-head (new-state (re:compile "\\(COMMAND_RETURN: \\(\\([^\\s()\"]")))
(= (gk:work-text? $text)
   (let* (($bare (re:replace-literal (get-state &gk-strings) $text "\"\""))
          ($kept (re:replace-literal (get-state &gk-idle-heads) $bare "")))
     (re:is-match (get-state &gk-any-head) $kept)))
; A one-batch declaration must be written in this evaluator. Only an
; explicit focus binding can keep a report active between batches.
!(bind! &gk-batch-report (new-state GkNoReport))
; What a rest of this batch reported (gk:rest-report), until its work is noted.
!(bind! &gk-rest (new-state GkAwake))
(= (gk:begin-batch)
   (let $_ (change-state! &gk-rest GkAwake) (change-state! &gk-batch-report GkNoReport)))
(= (gk:note-work $text) (gk:note-work $text (gv:path)))
(= (gk:note-work $text $path)
   (let* (($report (get-state &gk-batch-report)) ($rest (get-state &gk-rest))
          ($_ (gk:begin-batch)))
     (gk:note-batch $text $path $report $rest)))
; One write notes the batch's work and ends the stretch it may close. The
; commands of a batch are all written before any of their results is known, so
; a rest ends the stretch with the whole batch, wherever it stands in it. When
; the write or the reading of the goals fails the stretch stays open, and the
; answer says why.
(= (gk:note-batch $text $path $report $rest)
   (let $worked (gk:work-text? $text)
     (if (and (not $worked) (== $rest GkAwake)) ok
       (case (catch (gk:state $path))
         (((JsonObject $pairs)
           (let* (($state (JsonObject $pairs))
                  ($noted (if $worked (gk:note-worked $state $path $report) $state)))
             (case (gk:end-stretch $noted $path $rest)
               (((GkErr $why) (let $_ (gk:write-noted $state $noted $path) (Error gk:note-work $why)))
                ($next (gk:write-noted $state $next $path))))))
          ($bad (Error gk:note-work "the goal record cannot be read")))))))
(= (gk:write-noted $state $next $path)
   (if (== $next $state) ok
     (case (case (gk:json $next) (((GkOk $json) (gk:atomic (gk:kernel-path $path) $json)) ($bad $bad)))
       (((GkErr $why) (Error gk:note-work $why)) ($written ok)))))
(= (gk:note-worked $state $path $report)
   (let* (($open (gk:with-dropped (gk:set $state "stretch_worked" True) (gk:just-dropped $state)))
          ($marked (if (== (gk:focus-of $state) "") $open (gk:set $open "focus_worked" True))))
     (if (== $report (GkRejected $path)) $marked
       (gk:credit-batch $marked (== $report (GkReported $path))))))

; What came of the work. A stretch is the work between two rests, and the rest
; that ends it may say which goals it was for and whether it helped them. Each
; root keeps how much helped and how much was counted; both fade with every
; result, so their ratio is the average result, recent ones weighing more
; (MeTTapedia, CognitiveArchitecture/OutcomeStrength.lean). "stretch_worked" marks
; work since the last rest, across restarts, and the write that counts a stretch
; clears it: a report repeated without new work counts nothing.
; Several rests of one batch end one stretch, in whatever order they stand:
; their reports count together, the later answer for a goal that has two. If
; none can be read but one was given, the stretch stays open for the next rest.
(= (gk:rested) (if (== (get-state &gk-rest) GkAwake) (change-state! &gk-rest (GkRested ())) True))
(= (gk:reported $results)
   (let* (($named (map-atom $results $pair (car-atom $pair)))
          ($before (case (get-state &gk-rest) (((GkRested $earlier) $earlier) ($none ()))))
          ($kept (filter-atom $before $pair (not (is-alpha-member (car-atom $pair) $named)))))
     (change-state! &gk-rest (GkRested (append $kept $results)))))
(= (gk:unread) (if (== (get-state &gk-rest) (GkRested ())) (change-state! &gk-rest GkUnread) True))
; Gives what the rest's answer adds: what was read, or why nothing was.
(= (gk:rest-report $text) (gk:rest-report $text (gv:path)))
(= (gk:rest-report $text $path)
   (let $said (sv:strip (gk:text $text))
     (if (== $said "") ()
       (case (gk:read-results $said $path)
         (((GkResults $results)
           (let* (($_ (gk:reported $results)) ($shown (gk:results-text $results))) (helped $shown)))
          ((GkErr $why) (let $_ (gk:unread) (helped-not-counted $why))))))))
(= (gk:results-text $results)
   (str:join ", " (map-atom $results $pair (let ($name $answer) $pair (str:join ": " ($name $answer))))))
; "name: yes", partly, no or not yet, for each goal; a name without an answer
; shares the next one. A comment in parentheses may follow an answer and is left
; out, unless it holds an answer itself. The whole text must be read, like a
; sparse intent: a slip would otherwise count as a goal the work was not for.
!(bind! &gk-comment (new-state (re:compile
  "(?i)(?<=[\\s:=]yes|[\\s:=]partly|[\\s:=]no|[\\s:=]not[ _-]yet)\\.?\\s*\\((?![^()]*(?:[:=]\\s*(?:yes|partly|no|not[ _-]yet)\\b|\\b(?:yes|partly|no|not[ _-]yet)\\s*[,;.!)]))[^()]*\\)")))
!(bind! &gk-between (new-state (re:compile "[,;\\n]|\\s+and\\s+")))
!(bind! &gk-answer (new-state (re:compile "(?i)\\A([^\\s()]+?)(?:\\s*[:=]\\s*|\\s+)(yes|partly|no|not[ _-]yet)\\.?\\z")))
!(bind! &gk-one-name (new-state (re:compile "\\A[^\\s:=()]+\\z")))
(= (gk:read-results $said $path)
   (case (catch (gk:inventory $path ()))
     (((GkParsed $goals $flags $budget $other)
       (let* (($plain (re:replace-literal (get-state &gk-comment) $said ""))
              ($parts (map-atom (str:split "\n" (re:replace-literal (get-state &gk-between) $plain "\n")) $part (sv:strip $part))))
         (gk:check-results (gk:results-of (filter-atom $parts $part (!= $part "")) ())
                           (append (map-atom $goals $goal (gk:name $goal)) (gk:just-dropped (gk:known-state $path))))))
      ($bad (GkErr "the goals cannot be read")))))
(= (gk:results-of $parts $waiting)
   (if (== $parts ())
     (if (== $waiting ()) (GkResults ())
       (GkErr (str:concat "say yes, partly, no or not yet for " (car-atom $waiting))))
     (let* (($part (car-atom $parts)) ($match (re:captures (get-state &gk-answer) $part)))
       (if (!= $match re:no-match)
         (let* (($name (gv:group $match $part 1)) ($word (str:lower (gv:group $match $part 2)))
                ($answer (if (str:starts-with $word "not") "not yet" $word)))
           (case (gk:results-of (cdr-atom $parts) ())
             (((GkResults $later)
               (GkResults (append (map-atom (append $waiting ($name)) $goal ($goal $answer)) $later)))
              ($failure $failure))))
         (if (re:is-match (get-state &gk-one-name) $part)
           (gk:results-of (cdr-atom $parts) (append $waiting ($part)))
           (GkErr (str:join "" ("\"" $part "\" is not a goal with yes, partly, no or not yet"))))))))
(= (gk:check-results $read $goals)
   (case $read
     (((GkResults $results)
       (let* (($names (map-atom $results $pair (car-atom $pair)))
              ($unknown (filter-atom $names $name (not (is-alpha-member $name $goals)))))
         (if (!= $unknown ()) (GkErr (str:join "" ("no goal named " (car-atom $unknown) "; (goals) lists them")))
           (if (!= (size-atom $names) (size-atom (unique-atom $names))) (GkErr "give each goal one answer")
             (if (== $results ()) (GkErr "name a goal") $read)))))
      ($failure $failure))))
; An earlier version marked work for the focus only.
(= (gk:stretch-worked? $state)
   (or (== (sv:field $state "stretch_worked" False) True) (gk:focus-worked? $state)))
(= (gk:end-stretch $state $path $rest)
   (if (not (gk:stretch-worked? $state)) $state
     (case $rest
       (((GkRested ()) (gk:ended $state (gk:worked-focus $state)))
        ((GkRested $results)
          (case (catch (gk:inventory $path ()))
            (((GkParsed $goals $flags $budget $other)
              (let $served (filter-atom (map-atom $goals $goal (gk:name $goal)) $name
                             (is-alpha-member $name (map-atom $results $pair (car-atom $pair))))
                (gk:count-results (gk:ended $state $served) $results (gk:roots $goals))))
             ($bad (GkErr "the goals cannot be read, so the report was not counted")))))
        ($open $state)))))
(= (gk:ended $state $served)
   (let (JsonObject $pairs) (gk:attend $state $served)
     (JsonObject (filter-atom $pairs $pair
       (let (JsonPair $key $_) $pair (not (is-alpha-member $key ("stretch_worked" "focus_worked" "dropped"))))))))
; Goals dropped in the stretch, which the rest that ends it may still name: in
; this batch, and in those noted before it.
(= (gk:just-dropped $state) (unique-atom (append (get-state &gk-dropped) (gk:names $state "dropped"))))
(= (gk:with-dropped $state $names) (if (== $names ()) $state (gk:set $state "dropped" (JsonArray $names))))
(= (gk:known-state $path)
   (case (catch (gk:state $path)) (((JsonObject $pairs) (JsonObject $pairs)) ($bad (JsonObject ())))))
(= (gk:attend $state $names)
   (if (== $names ()) $state
     (gk:set $state "worked_on" (JsonArray (unique-atom (append (gk:worked-on $state) $names))))))
; "not yet" counts nothing for its root. A root the report leaves out was not
; helped, once the report knows the result for any root.
(= (gk:count-results $state $results $roots)
   (let $answers (map-atom $roots $root ($root (gk:answer-for $root $results)))
     (if (== (filter-atom $results $pair (let ($name $answer) $pair
               (and (is-alpha-member $name $roots) (!= $answer "not yet")))) ()) $state
       (gk:set (gk:set $state "helped" (gk:counted $state "helped" $answers))
               "counted" (gk:counted $state "counted" $answers)))))
(= (gk:answer-for $root $results)
   (if (== $results ()) "no"
     (let ($name $answer) (car-atom $results)
       (if (== $name $root) $answer (gk:answer-for $root (cdr-atom $results))))))
(= (gk:counted $state $key $answers)
   (let $kept (sv:field $state $key (JsonObject ()))
     (JsonObject (map-atom $answers $pair
       (let* ((($root $answer) $pair) ($old (sv:field $kept $root 0)))
         (JsonPair $root (if (== $answer "not yet") $old
           (gka:tick $old (if (== $key "counted") 1 (gka:contribution $answer))))))))))
; A pass keeps an unfinished stretch and the results of the roots still there.
(= (gk:carry-results $base $state $roots)
   (let $open (if (gk:stretch-worked? $state) (gk:with-dropped (gk:set $base "stretch_worked" True) (gk:names $state "dropped")) $base)
     (gk:carry-live (gk:carry-live $open $state "helped" $roots) $state "counted" $roots)))
(= (gk:carry-live $base $state $key $roots)
   (case (sv:field $state $key JsonNull)
     (((JsonObject $pairs)
       (let $live (gv:live-degrees $pairs $roots)
         (if (== $live ()) $base (gk:set $base $key (JsonObject $live)))))
      ($none $base))))
; Allocations count every root, including implicit zeroes. A sparse
; observation only enters the denominator of the roots explicitly named.
(= (gk:credit-batch $state $fresh)
   (case (sv:field $state "relevance" JsonNull)
     (((JsonObject $degrees)
       (if (not (or $fresh (gv:held-relevance? $state))) $state
         (let* (($observed (map-atom $degrees $pair (let (JsonPair $name $_) $pair (JsonPair $name 1))))
                ($sum (gk:add-weights (sv:field $state "relevance_sum" (JsonObject ())) $degrees))
                ($count (gk:add-weights (sv:field $state "relevance_count" (JsonObject ())) $observed)))
           (gk:set (gk:set $state "relevance_sum" $sum) "relevance_count" $count))))
      ($other (gk:credit-intent $state)))))
(= (gk:credit-intent $state)
   (case (sv:field $state "intent" (JsonObject ()))
     (((JsonObject $weights)
       (if (== $weights ()) $state
         (gk:set (gk:set $state "intent_credit" (gk:add-weights (sv:field $state "intent_credit" (JsonObject ())) $weights))
                 "intent_turns" (+ (sv:field $state "intent_turns" 0) 1))))
      ($other $state))))
(= (gk:add-weights $credit $weights)
   (if (== $weights ()) $credit
     (let (JsonPair $name $w) (car-atom $weights)
       (gk:add-weights (gk:set $credit $name (+ (sv:field $credit $name 0) $w)) (cdr-atom $weights)))))
; The tank tracks declared support on worked turns, not what came of them.
(= (gk:roots $goals)
   (map-atom (filter-atom $goals $goal (let (GkGoal $_ $area $_ $_ $_ $_ $_ $_ $_) $goal (== $area "Root")))
     $goal (gk:name $goal)))
(= (gk:with-roots $base $state $roots)
   (if (== $roots ()) $base
     (let $tanks (gk:set $base "tanks" (gk:next-tanks $state $roots))
       (case (sv:field $state "relevance" JsonNull)
         (((JsonObject $degrees)
           (gk:carry-relevance $state $tanks $degrees $roots))
          ($other (let $intent (gk:live-intent $state $roots)
                    (if (== $intent ()) $tanks (gk:set $tanks "intent" (JsonObject $intent))))))))))
; A missing observation cannot lower a rating. Keep its age visible instead.
; Every allocation is an observation of all roots, including implicit zeroes.
(= (gk:carry-relevance $state $base $degrees $roots)
   (let* (($scores (gv:live-degrees $degrees $roots))
          ($with-score (gk:set $base "relevance" (JsonObject $scores)))
          ($focus (gk:focus-of $base))
          ($held (if (and (!= $focus "") (== $focus (sv:field $state "relevance_focus" "")))
                   (gk:set $with-score "relevance_focus" $focus) $with-score))
          ($counts (sv:field $state "relevance_count" (JsonObject ())))
          ($ages (sv:field $state "unrated_wakes" (JsonObject ())))
          ($missing (if (> (sv:field $state "intent_turns" 0) 0) ()
                      (filter-atom $roots $root (== (sv:field $counts $root 0) 0)))))
     (if (== $missing ()) $held
       (gk:set $held "unrated_wakes" (JsonObject (map-atom $missing $root
          (JsonPair $root (+ 1 (sv:field $ages $root 0)))))))))
(= (gk:next-tanks $state $roots)
   (let* (($old (sv:field $state "tanks" (JsonObject ())))
          ($credit (sv:field $state "intent_credit" (JsonObject ())))
          ($turns (sv:field $state "intent_turns" 0))
          ($sparse (!= (sv:field $state "relevance" JsonNull) JsonNull))
          ($sum (sv:field $state "relevance_sum" (JsonObject ())))
          ($counts (sv:field $state "relevance_count" (JsonObject ()))))
     (JsonObject (map-atom $roots $root
       (JsonPair $root (gka:observed-tank (sv:field $old $root 0) $sparse
         (+ (sv:field $credit $root 0) (sv:field $sum $root 0))
         (+ $turns (sv:field $counts $root 0))))))))
(= (gk:live-intent $state $roots)
   (case (sv:field $state "intent" (JsonObject ()))
     (((JsonObject $weights)
       (filter-atom $weights $pair (let (JsonPair $name $_) $pair (is-alpha-member $name $roots))))
      ($other ()))))

; "name~.6" grades one batch. The older "name weight" form keeps a
; normalized allocation until replaced. Empty text clears either form.
!(bind! &gk-intent-pair (new-state (re:compile "([A-Za-z0-9_.-]+)\\s*[:= ]\\s*([0-9]*\\.?[0-9]+)")))
(= (gk:goal-intent $text) (gk:goal-intent $text (gv:path)))
(= (gk:goal-intent $text $path)
   (let $_ (change-state! &gk-batch-report (GkRejected $path))
     (gk:intent-text (sv:strip (gk:text $text)) $path)))
(= (gk:intent-text $text $path)
   (case (gk:inventory $path ())
     (((GkErr $why) (str:concat "goal-intent rejected: " $why))
      ((GkReadErr $why) (Error UnicodeDecodeError $why))
      ((GkParsed $goals $flags $budget $other)
        (let $roots (gk:roots $goals)
          (if (== $roots ())
            "goal-intent rejected: no root goals yet; a root is a goal of area Root, written with (goal-write (goal <name> Root ...))"
            (case (gk:state $path)
              (((JsonObject $pairs)
                (let* (($record (gk:without-key (JsonObject $pairs) "relevance_focus"))
                       ($cleared (gk:without-key (gk:without-key $record "intent") "relevance")))
                  (if (== $text "") (gk:intent-write $path $cleared "goal-intent cleared")
                    (if (str:starts-with $text "@ ")
                      (let $focus (gk:focus-of $cleared)
                        (if (or (== $focus "") (not (is-alpha-member $focus (map-atom $goals $goal (gk:name $goal)))))
                          "goal-intent rejected: choose a goal-focus before using @"
                          (gk:sparse-intent $path (gk:set $cleared "relevance_focus" $focus)
                            (sv:strip (str:byte-slice $text 2 (str:byte-length $text))) $roots)))
                      (if (claw-text:contains? $text "~")
                        (gk:sparse-intent $path $cleared $text $roots)
                        (gk:intent-check $path $cleared (gk:intent-pairs $text) $roots))))))
               ($failure (str:concat "goal-intent failed: " (gk:detail $failure)))))))))))

; Match the entire sparse declaration before extracting any pair. A partial
; parse could silently turn a typo into the omission of a different root.
(= (gk:degree-pattern) "([^\\s,~]+)~(0?\\.[0-9]+|1(?:\\.0+)?|0)")
!(bind! &gk-degree (new-state (re:compile (gk:degree-pattern))))
!(bind! &gk-degrees (new-state (re:compile
   (str:join "" ("\\A" (gk:degree-pattern) "(?:(?:\\s*,\\s*|\\s+)" (gk:degree-pattern) ")*\\z")))))
(= (gk:sparse-intent $path $state $text $roots)
   (if (not (re:is-match (get-state &gk-degrees) $text))
     "goal-intent rejected: use name~score with each score between 0 and 1"
     (let* (((re:matches $matches) (re:find-all (get-state &gk-degree) $text))
            ($pairs (gk:intent-matches $matches $text))
            ($names (map-atom $pairs $pair (car-atom $pair)))
            ($unknown (filter-atom $names $name (not (is-alpha-member $name $roots)))))
       (if (!= $unknown ())
         (str:join "" ("goal-intent rejected: " (car-atom $unknown) " is not a root goal; roots: " (str:join ", " $roots)))
         (if (!= (size-atom $names) (size-atom (unique-atom $names)))
           "goal-intent rejected: give each root one relevance score"
           (let $degrees (map-atom $pairs $pair (let ($name $value) $pair (JsonPair $name $value)))
             (gk:intent-write $path (gk:set $state "relevance" (JsonObject $degrees))
               (str:join "" ("goal-intent: " (if (gv:held-relevance? $state) "@ " "")
                                  (gv:degree-text $degrees))))))))))
(= (gk:intent-pairs $text)
   (let (re:matches $matches) (re:find-all (get-state &gk-intent-pair) $text)
     (gk:intent-matches $matches $text)))
(= (gk:intent-matches $matches $text)
   (case $matches
     ((LNil ())
      ((LCons $match $rest)
        (cons-atom ((re:group-text $match $text 1) (str:string->number (re:group-text $match $text 2)))
                   (gk:intent-matches $rest $text))))))
(= (gk:intent-check $path $state $weights $roots)
   (if (== $weights ())
     (str:join "" ("goal-intent rejected: expected \"root weight, root weight\" or \"name~.8 other~.6\"; roots: " (str:join ", " $roots)))
     (let $unknown (filter-atom $weights $pair (not (is-alpha-member (car-atom $pair) $roots)))
       (if (!= $unknown ())
         (str:join "" ("goal-intent rejected: " (car-atom (car-atom $unknown)) " is not a root goal; roots: " (str:join ", " $roots)))
         (let $total (gk:weight-sum $weights)
           (if (<= $total 0) "goal-intent rejected: give at least one root a positive weight"
             (let $normal (gk:normal-weights $weights $total (JsonObject ()))
               (gk:intent-write $path (gk:set $state "intent" $normal)
                 (str:concat "goal-intent: " (gk:intent-show $normal))))))))))
(= (gk:weight-sum $weights)
   (if (== $weights ()) 0 (let ($name $w) (car-atom $weights) (+ $w (gk:weight-sum (cdr-atom $weights))))))
(= (gk:normal-weights $weights $total $out)
   (if (== $weights ()) $out
     (let* ((($name $w) (car-atom $weights)) ($share (/ $w $total)))
       (gk:normal-weights (cdr-atom $weights) $total (gk:set $out $name (+ (sv:field $out $name 0) $share))))))
(= (gk:intent-show $intent)
   (let (JsonObject $pairs) $intent
     (str:join ", " (map-atom $pairs $pair (let (JsonPair $name $w) $pair (str:join " " ($name (gk:r $w))))))))
(= (gk:intent-write $path $state $message)
   (case (gk:json $state)
     (((GkOk $json)
       (case (gk:atomic (gk:kernel-path $path) $json)
         (((GkOk $_) (let $_ (change-state! &gk-batch-report
            (if (gv:held-relevance? $state) GkNoReport (GkReported $path))) $message))
          ((GkErr $why) (str:concat "goal-intent failed: " $why)))))
      ((GkErr $why) (str:concat "goal-intent failed: " $why)))))
(= (gk:without-key $state $key)
   (let (JsonObject $pairs) $state
     (JsonObject (filter-atom $pairs $pair (let (JsonPair $name $_) $pair (!= $name $key))))))
; Whether the agent has root goals: metadata.md's goal-intent section is shown
; only then.
(= (gk:has-roots?) (gk:has-roots? (gv:path)))
(= (gk:has-roots? $path)
   (case (collapse (catch (gk:inventory $path ())))
     ((((GkParsed $goals $flags $budget $other)) (not (== (gk:roots $goals) ())))
      ($other False))))
; Goals raised together share one stimulus.
(= (gk:stimulate $goals $chosen)
   (let $count (size-atom $chosen)
     (map-atom $goals $goal
       (let (GkGoal $name $area $sti $lti $vibes $blocked $verified $note $canonical) $goal
         (if (is-alpha-member $name $chosen)
           (GkGoal $name $area (gka:stimulate $sti $count) $lti $vibes $blocked $verified $note $canonical)
           $goal)))))
; The stimulus is a transfer inside the budget, not inflation: the chosen goals
; keep their value, together at most the budget, and when the total is over the
; budget the other goals shrink to fit what is left.
(= (gk:reserve $goals $chosen $budget)
   (if (<= $budget 0) $goals
     (let* (($theirs (gka:total (gk:pairs (filter-atom $goals $g (is-alpha-member (gk:name $g) $chosen))) 0))
            ($others (gka:total (gk:pairs (filter-atom $goals $g (not (is-alpha-member (gk:name $g) $chosen)))) 0))
            ($held (math:min $theirs $budget))
            ($fit (if (> $theirs $budget) (/ $budget $theirs) 1))
            ($scale (if (and (> $others 0) (> (+ $held $others) $budget)) (/ (- $budget $held) $others) 1)))
       (map-atom $goals $goal
         (let (GkGoal $name $area $sti $lti $vibes $blocked $verified $note $canonical) $goal
           (GkGoal $name $area (* $sti (if (is-alpha-member $name $chosen) $fit $scale))
                   $lti $vibes $blocked $verified $note $canonical))))))
; (goal-focus "name") chooses the goal being worked on and raises it once, inside
; the budget; (goal-focus "") clears the choice.
(= (gk:goal-focus $name) (gk:goal-focus $name (gv:path)))
(= (gk:goal-focus $name $path) (gk:focus-text (sv:strip (gk:text $name)) $path))
(= (gk:focus-text $name $path)
   (case (gk:inventory $path ())
     (((GkErr $why) (str:concat "goal-focus rejected: " $why))
      ((GkReadErr $why) (Error UnicodeDecodeError $why))
      ((GkParsed $goals $flags $budget $other)
        (if (and (!= $name "") (not (is-alpha-member $name (map-atom $goals $goal (gk:name $goal)))))
          (str:join "" ("goal-focus rejected: no goal named " $name
                        "; (goals) lists them, (goal-write ...) adds one"))
          (case (gk:state $path)
            (((JsonObject $pairs)
              (if (== $name "") (gk:focus-cleared $path (gk:without-focus (JsonObject $pairs)))
                (gk:focus-chosen $path $name $goals $flags (gk:budget $budget) $other (JsonObject $pairs))))
             ($failure (str:concat "goal-focus failed: " (gk:detail $failure))))))))))
(= (gk:focus-cleared $path $state)
   (case (gk:json $state)
     (((GkOk $json)
       (case (gk:atomic (gk:kernel-path $path) $json)
         (((GkOk $_) "goal-focus cleared") ((GkErr $why) (str:concat "goal-focus failed: " $why)))))
      ((GkErr $why) (str:concat "goal-focus failed: " $why)))))
(= (gk:focus-chosen $path $name $goals $flags $budget $other $state)
   (let* (($raised (gk:reserve (gk:stimulate (gk:scale $goals $budget) ($name)) ($name) $budget))
          ($kept-flags (filter-atom $flags $pair (not (== $pair ($name "cull-review")))))
          ($next (gk:with-focus $state $name)))
     (case (gk:persist $path (GkReady $raised $kept-flags $budget $other $next (str:concat "goal-focus: " $name)))
       (((GkStatus True $message) $message)
        ($failure (str:concat "goal-focus failed: " (gk:detail $failure)))))))
(= (gk:persist $path (GkReady $goals $flags $budget $other $state $message))
   (case (gk:emit-result $goals $flags $budget $other (sv:field $state "mood" (JsonObject ())))
     (((GkOk $text)
       (case (gk:atomic $path $text)
         (((GkOk $_)
           (case (gk:json $state)
             (((GkOk $json)
               (case (gk:atomic (gk:kernel-path $path) $json)
                 (((GkOk $_) (GkStatus True $message)) ($failure $failure))))
              ($failure $failure)))) ($failure $failure))))
      ($failure $failure))))
(= (gk:kernel-status $path $log $token) (gk:kernel-status $path $log $token ()))
(= (gk:kernel-status $path $log $token $stimulus)
   (let $result (catch (gk:kernel-attempt $path $log $token $stimulus))
     (case $result
       (((GkStatus $applied $message) (GkStatus $applied $message))
        ((GkErr $why) (GkStatus False (str:concat "goal-kernel error: " $why)))
        ((GkReadErr $why) (GkStatus False (str:concat "goal-kernel error: " $why)))
        ((Error $_ $why) (GkStatus False (str:concat "goal-kernel error: " (gk:detail $why))))
        ($other (GkStatus False (str:concat "goal-kernel error: " (gk:detail $other))))))))
(= (gk:kernel-attempt $path $log $token $stimulus)
   (case (gk:prepare $path $log $token $stimulus)
     (((GkRepeat $message) (GkStatus False $message))
      ((GkReady $goals $flags $budget $other $state $message)
        (gk:persist $path (GkReady $goals $flags $budget $other $state $message)))
      ($failure $failure))))
(= (gk:kernel-pass)
   (let (GkStatus $_ $message) (gk:kernel-status (gv:path) (gk:default-log) GkNoWake) $message))
(= (gk:human-wake $token) (gk:human-wake $token (gv:path) (gk:default-log)))
(= (gk:human-wake $token $path $log) (gk:human-wake $token $path $log ()))
(= (gk:wake-repeat? $token)
   (== (str:sha256 (if (sv:truth $token) (gk:text $token) "")) (get-state &gk-last-wake)))
(= (gk:human-wake $token $path $log $stimulus)
   (let* (($text (if (sv:truth $token) (gk:text $token) ""))
          ($digest (str:sha256 $text)))
     (if (== $digest (get-state &gk-last-wake)) (GoalWake 0 0 "goal-kernel: human wake already applied")
       (progn (change-state! &gk-last-wake $digest)
         (let (GkStatus $applied $message) (gk:kernel-status $path $log $text $stimulus)
           (GoalWake (if (or $applied (str:starts-with $message "goal-kernel error:")) 1 0)
                     (if $applied 1 0) $message))))))

; Actual CeTTa skill atoms are rendered/decoded natively, not marshalled to a
; Python list. Literal Python-list-string input is not an atom bridge contract.
!(bind! &gk-vibes (new-state (re:compile "vibes:\\s*\\(([^)]*)\\)")))
!(bind! &gk-vibe-separators (new-state (gv:regex "[,\\s]+")))
(= (gk:join-fields $fields $text)
   (if (== $fields ()) $text
     (let* (($field (car-atom $fields))
            ($joined (re:replace-literal (re:compile (str:join "" ("\\b" $field "\\s+\\(")))
                       $text (str:concat $field "("))))
       (gk:join-fields (cdr-atom $fields) $joined))))
(= (gk:normalize-vibes $text $start)
   (case (re:find (get-state &gk-vibes) (str:byte-slice $text $start (str:byte-length $text)))
     ((re:no-match $text)
      ($match
        (let* (($tail (str:byte-slice $text $start (str:byte-length $text)))
               ((re:span $from $to) (re:group-span $match 0))
               ($words (filter-atom (str:split " " (re:replace-literal (get-state &gk-vibe-separators)
                          (re:group-text $match $tail 1) " ")) $word (!= $word "")))
               ($vibes (str:join "" ("vibes:(" (str:join " " $words) ")")))
               ($prefix (str:concat (str:byte-slice $text 0 (+ $start $from)) $vibes))
               ($next (str:concat $prefix (str:byte-slice $tail $to (str:byte-length $tail)))))
          (gk:normalize-vibes $next (str:byte-length $prefix)))))))
(= (gk:normalize $text)
   (let $joined (gk:normalize-vibes (gk:join-fields
     ("vibes:" "blocked-by:" "last-verified:" "note:" "sti:" "lti:") (sv:strip $text)) 0)
     (if (and (str:starts-with $joined "(goal ") (not (claw-text:contains? $joined "vibes:")))
       (case (re:find (gv:regex "\\s+blocked-by:") $joined)
         ((re:no-match $joined)
          ($match (let (re:span $from $_) (re:group-span $match 0)
            (str:join "" ((str:byte-slice $joined 0 $from) " vibes:()" (str:byte-slice $joined $from (str:byte-length $joined)))))))) $joined)))
(= (gk:rejected)
   "rejected: expected (goal <name> <area> sti:<0-1> lti:<0-1> vibes:(..) blocked-by:<none|hyphenated-token> last-verified:<never|timestamp> note:free text) on one line — no quotes needed, hyphenate blocked-by")
(= (gk:goal-write $atom) (gk:goal-write $atom (gv:path)))
(= (gk:goal-write $atom $path)
   (let* (($text (gk:normalize (claw-text:decode-safe $atom)))
          ($budget (re:captures (get-state &gv-budget) $text))
          ($goal (re:captures (get-state &gv-goal) $text)))
     (if (and (== $goal re:no-match) (== $budget re:no-match)) (gk:rejected)
       (let $limit (if (== $budget re:no-match) GkNoBudget (gv:float (gv:group $budget $text 1)))
         (if (== $limit GkNoBudget) (gk:write-valid $path $text $goal $limit)
           (if (and (>= $limit 0.5) (<= $limit 10)) (gk:write-valid $path $text $goal $limit)
             "goal-budget must be in [0.5, 10]"))))))
; Patch only the named fields of an existing goal. The empty tuple means
; omitted, so even the empty string is available as a replacement note.
!(bind! &gk-blocker (new-state (gv:regex "\\A[^\\s()\"]+\\z")))
(= (gk:edit $path $name $note $block)
   (if (or (and (== $note ()) (== $block ()))
           (not (and (or (== $note ()) (== (get-type $note) String))
                     (if (== $block ()) True
                       (if (== (get-type $block) String)
                         (re:is-match (get-state &gk-blocker) $block) False)))))
     "goal-edit rejected: supply a text note or a single-word blocker"
     (case (gk:inventory $path ())
       (((GkParsed $goals $flags $budget $other)
         (case (filter-atom $goals $g (== (gk:name $g) $name))
           ((() (str:concat "goal-edit rejected: no goal named " $name))
            (((GkGoal $_ $area $s $l $v $old $verified $was $_))
              (let* (($next (if (== $note ()) $was $note))
                     ($hold (if (== $block ()) $old (gv:effective $block)))
                     ($goal (GkGoal $name $area $s $l $v $hold $verified $next True)))
                (gk:replace $path $goals $flags $budget $other $goal GkNoBudget))))))
        ($error (Error goal-edit $error))))))
(= (gk:write-valid $path $text $match $limit)
   (case (gk:inventory $path ())
     (((GkErr $why) (str:concat "goal-write rejected: " $why))
      ((GkReadErr $why) (Error UnicodeDecodeError $why))
      ((GkParsed $goals $flags $budget $other)
        (let $goal (if (== $limit GkNoBudget) (gk:record $match $text True) GkNoGoal)
          (gk:replace $path $goals $flags $budget $other $goal $limit))))))
(= (gk:replace $path $goals $flags $budget $other $goal $limit)
   (let* (($next (if (== $limit GkNoBudget) (gk:put $goal $goals) $goals))
          ($verdict (if (!= $limit GkNoBudget) (str:concat "budget set to " (gk:r $limit))
            (str:join "" ("goal " (gk:name $goal)
              (if (is-alpha-member (gk:name $goal) (map-atom $goals $g (gk:name $g))) " updated" " added")))))
          ($state (gk:state $path)))
     (case $state
       (((JsonObject $_)
         (gk:save-edit $path $goals $goal $next $flags (if (== $limit GkNoBudget) (gk:budget $budget) $limit)
           $other $state $verdict))
        ((GkErr $why) (Error gk:goal-write $why))))))
; A new blocker ends inherited focus and its held relevance. A later
; explicit choice to work on removing the obstacle remains possible.
(= (gk:new-hold? $goals $goal $focus)
   (case $goal
     (((GkGoal $name $_ $_ $_ $_ $block $_ $_ $_)
       (and (and (== $name $focus) (!= $block "none"))
         (== (filter-atom $goals $g
               (let (GkGoal $n $_ $_ $_ $_ $old $_ $_ $_) $g
                 (and (== $name $n) (== $block $old)))) ())))
      ($other False))))
(= (gk:save-edit $path $old $goal $goals $flags $budget $other $state $verdict)
   (if (gk:new-hold? $old $goal (gk:focus-of $state))
     (case (gk:persist $path (GkReady $goals $flags $budget $other (gk:without-focus $state) $verdict))
       (((GkStatus True $message) $message) ($failure (Error goal-write $failure))))
     (gk:write-emitted $path $goals $flags $budget $other (sv:field $state "mood" (JsonObject ())) $verdict)))
(= (gk:write-emitted $path $goals $flags $budget $other $mood $verdict)
   (case (gk:emit-result $goals $flags $budget $other $mood)
     (((GkOk $text) (case (gk:atomic $path $text)
       (((GkOk $_) $verdict) ((GkErr $why) (Error gk:write-emitted $why)))))
      ((GkErr $why) (Error gk:write-emitted $why)))))

(= (gk:stamp) (str:symbol->string (format-time "%Y-%m-%dT%H:%M:%S")))
(= (gk:compost-record $goal)
   (let (GkGoal $_ $_ $sti $lti $_ $_ $_ $_ $_) $goal
     (case (gk:json $sti)
       (((GkOk $s) (case (gk:json $lti)
         (((GkOk $l) (GkOk (gk:fmt $goal $s $l))) ($failure $failure))))
        ($failure $failure)))))
(= (gk:goal-drop $name $reason) (gk:goal-drop $name $reason (gv:path)))
(= (gk:goal-drop $name $reason $path)
   (gk:drop-text (gk:text $name) (gk:text $reason) $path))
(= (gk:drop-text $name $reason $path)
   (case (gk:inventory $path ())
     (((GkErr $why) (str:concat "goal-drop rejected: " $why))
      ((GkReadErr $why) (Error UnicodeDecodeError $why))
      ((GkParsed $goals $flags $budget $other)
        (let* (($matches (filter-atom $goals $g (== (gk:name $g) $name))))
          (if (== $matches ()) (str:concat "no goal named " $name)
            (let* (($goal (car-atom $matches)) ((GkGoal $_ $_ $_ $_ $_ $_ $verified $_ $_) $goal))
              (if (== (sv:strip $reason) "") "rejected: give a reason, or 'solved' for a verified goal"
                (if (and (== $reason "solved") (== $verified "never"))
                  "rejected: last-verified is 'never' — verify progress (goal-write with a last-verified timestamp) before claiming solved, or retire it with another reason"
                  (gk:drop-valid $path $name $reason $goal $goals $flags (gk:budget $budget) $other))))))))))
(= (gk:drop-valid $path $name $reason $goal $goals $flags $budget $other)
   (case (gk:compost-record $goal)
     (((GkOk $record)
       (case (gk:append (gk:compost-path $path) (str:join "" ((gk:stamp) " " $reason " " $record "\n")))
         (((GkOk $_) (gk:drop-written $path $name $reason $goals $flags $budget $other))
          ((GkErr $why) (str:concat "goal-drop failed: compost log was not written: " $why)))))
      ((GkErr $why) (Error gk:goal-drop $why)))))
(= (gk:drop-written $path $name $reason $goals $flags $budget $other)
   (let $state (gk:state $path)
     (case $state
       (((JsonObject $_)
         (let $written (gk:write-emitted $path (filter-atom $goals $g (!= (gk:name $g) $name))
             (filter-atom $flags $pair (!= (car-atom $pair) $name)) $budget $other
             (sv:field $state "mood" (JsonObject ())) GkDropped)
           (if (== $written GkDropped) (gk:dropped $path $state $name $reason) $written)))
        ((GkErr $why) (Error gk:goal-drop $why))))))
(= (gk:dropped $path $state $name $reason)
   (let* (($_ (change-state! &gk-dropped (cons-atom $name (get-state &gk-dropped))))
          ($message (str:join "" ("goal " $name " composted (" $reason ") — remember a compost note")))
          ($focused (== (gk:focus-of $state) $name))
          ($next (gk:forget (if $focused (gk:without-focus $state) $state) $name)))
     (if (== $next $state) $message
       (case (case (gk:json $next) (((GkOk $json) (gk:atomic (gk:kernel-path $path) $json)) ($failure $failure)))
         (((GkOk $_) (if $focused (str:concat $message "; focus cleared") $message))
          ((GkErr $why) (str:join "" ($message (if $focused "; focus not cleared: " "; its results not cleared: ") $why))))))))
; A goal written again under the same name starts afresh.
(= (gk:forget $state $name)
   (let (JsonObject $pairs) $state
     (JsonObject (map-atom $pairs $pair
       (let (JsonPair $key $value) $pair
         (JsonPair $key (case $key
           (("helped" (gk:without-key $value $name)) ("counted" (gk:without-key $value $name))
            ("worked_on" (JsonArray (filter-atom (gk:worked-on $state) $served (!= $served $name))))
            ($other $value)))))))))
