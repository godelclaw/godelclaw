; Control port of patham9/iter d207c43eed3b41888cb9ad48d1bb057b2f2a9a4c.
; Iter.module chooses each transition. The host owns messages, snapshots,
; deadlines and effects. Each continuation is ready once or waits as data.
!(import! &self ./host_cetta.metta)
!(import! &self ../../src/native_llm.metta)
; Older hosts also report Boolean values as text.
(= (iter:true $value) (case $value ((True True) (true True) ("true" True) ($other False))))
!(import! &self (library proc))

(= (iter:prune $history $i $outputs $images)
   (if (and (>= $i $outputs) (>= $i $images)) True
     (let* (($item (ih:get $history $i))
            ($_ (if (< $i $outputs) (ih:cleanup-message $item) True))
            ($_ (if (< $i $images) (iter:trim-images $item) True)))
       (iter:prune $history (+ $i 1) $outputs $images))))
(= (iter:trim-images $item)
   (if (!= (ih:get $item "role") "user") True
     (case (ih:json (ih:get $item "content"))
       (((JsonArray $parts)
          (let $kept (map-atom $parts $part
                       (if (== (sf:get $part "type" "") "image_url")
                         (JsonObject ((JsonPair "type" "text") (JsonPair "text" "[IMAGE TRUNCATED]"))) $part))
            (ih:put $item "content" (ih:box (JsonArray $kept)))))
        ($other True)))))
; The character allowance counts each JSON message with Unicode preserved.
; Keep the newest even when it is large, then drop orphaned tool results.
(= (iter:skip $sizes $excess $n)
   (if (or (<= $excess 0) (<= (size-atom $sizes) 1)) $n
     (iter:skip (cdr-atom $sizes) (- $excess (car-atom $sizes)) (+ $n 1))))
(= (iter:skip-tools $history $i)
   (if (>= $i (ih:size $history)) $i
     (if (== (ih:get (ih:get $history $i) "role") "tool")
       (iter:skip-tools $history (+ $i 1)) $i)))
(= (iter:trim $history)
   (let* (($sizes (map-atom (ih:values $history) $item
                    (str:char-length (json:stringify-python-with (ih:json $item) ((ensure-ascii False))))))
          ($total (foldl-atom $sizes 0 $sum $size (+ $sum $size)))
          ($omit (iter:skip $sizes (- $total (ih:cfg-max-experience-chars)) 0))
          ($drop (iter:skip-tools $history $omit)))
     (if (== $drop 0) $history (ih:range $history $drop (- (ih:size $history) $drop)))))
(= (iter:clean $history $bucket)
   (let* (($max-exp (ih:cfg-max-experience-size))
          ($retain (ih:cfg-retain-experience-size))
          ($interval (max 1 (- $max-exp $retain)))
          ($length (ih:size $history))
          ($current (math:floor (/ $length $interval)))
          ($_ (if (> $current $bucket)
                  (iter:prune $history 0 (- $length (ih:cfg-return-value-preserve-messages))
                                       (- $length (ih:cfg-image-preserve-messages))) True))
          ($pruned (if (>= $length $max-exp) (ih:tail $history $retain) $history))
          ($next (if (>= $length $max-exp)
                     (math:floor (/ $retain $interval)) (max $current $bucket))))
     (iter:cleaned (iter:trim $pruned) $next)))

(= (iter:direction ("Select"))
   "[TASK COMPLETED. DO NOT RE-SEND THE COMPLETED RESPONSE BUT SEND IN CASE YOU FORGOT. NOW QUERY FOR AND PICK A TASK BASED ON YOUR GOALS, PREFERABLY MEMORY CONSOLIDATION: FINDING EPISODES WHICH SUPPORT / CONTRADICT LTM ITEMS, LINKING EPISODES, PROMOTING USEFUL MEMORIES]")
(= (iter:direction ("Explore"))
   "[NO NEW USER INPUT. CONTINUE AUTONOMOUS WORK. DO NOT REPEAT THE PREVIOUS RESPONSE. ONLY USE send FOR GENUINELY NEW INFORMATION OR WHEN USER INPUT IS NEEDED.]")
(= (iter:direction ("Continue")) "[NO ADDITIONAL USER INPUT. CONTINUE THE CURRENT USER TASK.]")
(= (iter:temporary $direction $errors)
   (let* (($base (ih:empty-list))
          ($_ (if (== $direction ("Direct")) True
                 (ih:append $base (ih:message "user" (ih:step (iter:direction $direction))))))
          ($_ (if (== $errors ()) True
                 (ih:append $base (ih:message "user" (str:join "\n" (unique-atom $errors)))))))
     $base))

(= (iter:request $history $base $retry)
   (let* (($temporary (ih:take $base (ih:size $base)))
          ($_ (if (iter:true (ih:not-equal $retry ""))
                  (ih:append $temporary (ih:message "user" $retry)) True))
          ($tools (ih:tools))
          ($errors (ih:get $tools "errors"))
          ($_ (if (iter:true (ih:not-equal $errors ""))
                  (ih:append $temporary (ih:message "user" $errors)) True))
          ($omitted (ih:get $tools "omitted"))
          ($_ (if (> $omitted 0)
                  (ih:append $temporary (ih:message "user" (ih:tool-limit $omitted))) True))
          ($transforms (ih:transformations))
          ($omitted-transforms (ih:get $transforms "omitted"))
          ($_ (if (> $omitted-transforms 0)
                  (ih:append $temporary (ih:message "user" (ih:transform-limit $omitted-transforms))) True))
          ($skills (ih:skills))
          ($omitted-skills (ih:get $skills "omitted"))
          ($_ (if (> $omitted-skills 0)
                  (ih:append $temporary (ih:message "user" (ih:skill-limit $omitted-skills))) True))
          ($memory (ih:memory))
          ($max-memory (ih:cfg-max-memory-chars))
          ($length (ih:get $memory "length"))
          ($_ (if (> $length $max-memory)
                  (ih:append $temporary (ih:message "user" (ih:memory-overflow $length))) True))
          ($surface (ih:memory-surface $memory (<= $length $max-memory)))
          ($response (iter:structured $history $temporary $tools $transforms (ih:get $skills "surface") $surface)))
     (iter:requested $history $base $tools $response)))
(= (iter:requested $history $base $tools $response)
   (case $response
     (((IterWait $id $owner) (iter:blocked $id $owner $base $tools))
      ($ready
       (if (turn:failed? $ready)
         (case (iteration:response ("Failed")) ((("Handle" ("Recover")) $ready)))
         (iter:answer $history $base $ready $tools))))))
; A reply without a tool call is asked again, as upstream asks, but not without
; end: each time costs a whole answer. The third in a row fails the step, and
; the steps after it wait as after any other failure (iter:failure-wait).
!(bind! &iter-wordy (new-state 0))
(= (iter:answer $history $base $response $tools)
   (let* (($message (ih:get $response "message"))
          ($content (ih:optional $message "content"))
          ($_ (if (iter:true (ih:truth $content))
                  (ih:put $message "content" (ih:concat $content "\n[NOT DELIVERED TO ANY CHANNEL. IF THIS WAS INTENDED AS COMMUNICATION, USE send.]")) True))
          ($calls (ih:optional $message "tool_calls"))
          ($event (if (iter:true (ih:truth $calls)) ("Calls")
                    (if (iter:true (ih:equal (ih:get $response "finish") "length")) ("Length") ("Empty"))))
          (("Handle" $decision) (iteration:response $event)))
     (if (== $decision ("Dispatch"))
         (progn (change-state! &iter-wordy 0)
                (ih:put $message "tool_calls" (ih:take $calls (ih:cfg-max-tool-calls)))
                (iter:response $message $tools))
         (if (>= (+ (get-state &iter-wordy) 1) 3)
             (progn (change-state! &iter-wordy 0) (Error iter:answer (NoToolCall "three answers in a row without a tool call")))
             (progn (change-state! &iter-wordy (+ (get-state &iter-wordy) 1))
                    (iter:request $history $base
                      (if (== $decision ("Shorter"))
                          "[OUTPUT TOKEN LIMIT REACHED. CALL THE REQUIRED TOOL CONCISELY.]"
                          (ih:retry-no-tool (ih:optional $message "content")))))))))

; The native provider call. Its request and reply cross the host as JSON
; files, so model text never becomes an interned symbol.
(= (iter:structured $history $temporary $tools $surface)
   (ih:provider $history $temporary $tools $surface))
(= (iter:structured $history $temporary $tools $transforms $skills-surface $surface)
   (ih:provider-full $history $temporary $tools $transforms $skills-surface $surface))

(= (iter:dynamic $tools $name $arguments)
   (ih:invoke $tools $name $arguments))
; As upstream Iter (iter.py:306-316): a tool's failure, raised or returned,
; is its output, and its output is the text of what it returned; the step
; goes on either way. A failure whose effect may have happened (Incomplete,
; such as a worker that died) is said to be uncertain, not failed, so that it
; is not simply done again. An ordinary value is its text, whatever it says.
(= (iter:tool-run $tools $name $arguments)
   (iter:tool-outcome (collapse (catch (iter:dynamic $tools $name $arguments)))))
(= (iter:tool-outcome $answers)
   (case $answers
     ((() "Tool execution failed: no result")
      (((Error $where (Incomplete $why)))
        (str:concat "Tool outcome uncertain: " (diagnostic:text (Error $where (Incomplete $why)) 600)))
      (((Error $where $why)) (str:concat "Tool execution failed: " (diagnostic:text (Error $where $why) 600)))
      (($result) (if (== (get-type $result) String) $result (repr $result)))
      ($results (repr $results)))))
; Consecutive failed steps: upstream waits one second and tries again, which
; repeats a deterministic failure, and its provider call, without end. After
; three in a row each wait doubles from 15 seconds up to ten minutes. The wait
; passes the mode gate and ends early on new input, which the next step takes;
; a step that succeeds starts the count again.
!(bind! &iter-failures (new-state 0))
(= (iter:failure-wait $count)
   (if (<= $count 3) (ih:cfg-error-recovery-time) (min 600 (* 15 (iter:power-of-two (- $count 4))))))
(= (iter:power-of-two $n) (if (<= $n 0) 1 (* 2 (iter:power-of-two (- $n 1)))))
; The captured call list supplies one position per proposed action.
; Authority is read from the captured executable snapshot. A tool advertised
; by a transformation alone cannot consume a position as an issued call.
(= (iter:dispatch $history $tools $call $i)
   (let* (($function (ih:get $call "function"))
          ($name (ih:get $function "name"))
          ($decoded (ih:decode (ih:get $function "arguments"))))
     (if (not (iter:true (ih:flag $decoded "ok"))) (ih:get $decoded "error")
       (let* (($known (iter:true (ih:has-tool $tools $name)))
              ($valid (iter:true (ih:flag $decoded "object")))
              ($available (- (ih:cfg-max-tool-calls) $i)))
         (case (iteration:debit ("Tool") (and $known $valid) $available)
           (((Spent $remaining)
             (let $_ (ih:issuing $history $i $call)
               (iter:tool-run $tools $name (ih:get $decoded "value"))))
            (Refused (if (not $known) (ih:unknown $name)
                       (if $valid "Tool call outside the captured allowance" "Tool arguments must be a JSON object")))
            ($other (Error iter:dispatch unauthorized-step))))))))
(= (iter:dispatch-all $history $tools $calls $i $nop)
   (if (>= $i (ih:size $calls)) $nop
     (let* (($call (ih:get $calls $i))
            ($name (ih:get (ih:get $call "function") "name"))
            ($output (ih:clip (ih:stringify (iter:dispatch $history $tools $call $i))))
            ($_ (ih:append $history (ih:tool-message $call $output))))
       (iter:dispatch-all $history $tools $calls (+ $i 1) (or $nop (iter:true (ih:equal $name "nop")))))))

(= (iter:acted $history $message $tools $clock $post $steps $bucket)
   (let* (($_ (if (iter:true (ih:cfg-keep-reasoning)) True (ih:strip-reasoning $message)))
          ($_ (ih:append $history $message))
          ($nop (iter:dispatch-all $history $tools (ih:get $message "tool_calls") 0 False))
          ($used (if (== $clock ("Reset")) 0 (+ $steps 1)))
          (("Boundary" $pace $fresh $zero) (iteration:finish $nop (>= $used (ih:cfg-max-fast-steps))))
          ($new (== $fresh ("On"))) ($next (if (== $zero ("On")) 0 $used))
          ($_ (change-state! &iter-control ($post $next $new (IterInput () False ()))))
          ($_ (change-state! &iter-checkpoint (ih:size $history)))
          ($_ (ih:save $history)))
     (iter:next $history $bucket $pace)))

(= (iter:cycle $history $post $steps $new $pending $bucket)
   (let* (($input (iter:incoming $pending))
          ((IterInput $messages $_ $errors) $input)
          (("Prepare" $direction $phase $clock) (iteration:prepare (iter:signal $input) $new $post))
          ($post-next (== $phase ("Auto")))
          ($steps-next (if (== $clock ("Reset")) 0 $steps))
          ($_ (change-state! &iter-control ($post-next $steps-next False (IterInput () False ()))))
          ($base (iter:temporary $direction $errors))
          ($_ (iter:accept $history $messages))
          ($_ (change-state! &iter-checkpoint (ih:size $history))))
     (iter:advance $history $clock $post-next $steps-next $bucket (iter:request $history $base ""))))
(= (iter:advance $history $clock $post $steps $bucket $response)
   (case $response
     (((iter:response $message $tools) (iter:acted $history $message $tools $clock $post $steps $bucket))
      ((iter:blocked $id $owner $base $tools)
        (iter:waiting $id $owner $base $tools $clock $post $steps))
      ($failed $failed))))
; A deadline samples display progress. Only the owned HTTP result can
; finish the call, and only the original tool snapshot can act on it.
(= (iter:progress $history $bucket $owner $base $tools $clock $post $steps)
   (let $answer (iter:requested $history $base $tools (ih:poll $owner))
     (iter:advance $history $clock $post $steps $bucket $answer)))

; Yield between steps. A wait keeps the continuation in a space. If it
; was interrupted by input, save that input with the new pacing state before
; going on, even if the process never reaches the next iteration.
(= (iter:again $history $bucket $pending)
   (let* ((($post $steps $new $_) (get-state &iter-control))
          ($_ (change-state! &iter-control ($post $steps $new $pending)))
          ($_ (if (iter:has-input? $pending) (ih:pending $history) True)))
     (par (iter:loop (iter:state $history $post $steps $new $pending $bucket)))))
(= (iter:slow $history $bucket $left $pending)
   (if (or (<= $left 0) (iter:has-input? $pending))
     (iter:again $history $bucket $pending)
     (ih:rest (|-> ($heard) (iter:slow $history $bucket (- $left 1) (iter:join $pending $heard))))))
(= (iter:later $seconds $resume)
   (if (<= $seconds 0) ($resume ()) (ih:park $seconds $resume)))
(= (iter:recover $clean $bucket $error)
   (let* (($count (+ 1 (get-state &iter-failures)))
          ($_ (change-state! &iter-failures $count))
          ($wait (iter:failure-wait $count))
          ($_ (system:write stderr (str:join "" ("Output> " (diagnostic:text $error 800)
                " [failed step " (repr $count) "; next attempt in " (repr $wait) " s or on new input]\n"))))
          (($p $s $n $pending) (get-state &iter-control))
          ($saved (ih:take $clean (get-state &iter-checkpoint))))
     (if (or (<= $count 3) (iter:has-input? $pending))
       (iter:later $wait (|-> ($tick) (iter:again $saved $bucket $pending)))
       (iter:slow $saved $bucket $wait $pending))))
(= (iter:run $clean $post $steps $new $pending $bucket)
   (iter:drive $clean $bucket
     (collapse (once (catch (iter:cycle $clean $post $steps $new $pending $bucket))))))
(= (iter:drive $clean $bucket $outcomes)
   (case $outcomes
     ((((iter:waiting $id $owner $base $tools $clock $post $steps))
       (reactor:park (io:ids $id) 250
         (|-> ($notice)
           (iter:drive $clean $bucket
             (collapse (once (catch (iter:progress $clean $bucket $owner $base $tools $clock $post $steps))))))))
      (((iter:next $history $next-bucket $pace))
       (let $_ (change-state! &iter-failures 0)
         (if (== $pace ("Rest"))
           (iter:slow $history $next-bucket (ih:cfg-slow-step-delay) (iter:quiet))
           (iter:again $history $next-bucket (iter:quiet)))))
      (((Error $a $b)) (iter:recover $clean $bucket (Error $a $b)))
      ($failure (iter:recover $clean $bucket (Error iter:cycle no-successor))))))
(= (iter:loop (iter:state $history $post $steps $new $pending $bucket))
   (let* (($_ (ih:observe $history $post $steps $new $pending $bucket))
          ((iter:cleaned $clean $next-bucket) (iter:clean $history $bucket))
          ($_ (change-state! &iter-checkpoint (ih:size $clean)))
          ($_ (change-state! &iter-control ($post $steps $new $pending))))
     (iter:later (ih:cfg-default-delay)
       (|-> ($tick) (iter:run $clean $post $steps $new $pending $next-bucket)))))
(= (iter:start)
   (let* (($history (ih:initialize))
          (($post $steps $new $pending) (get-state &iter-control)))
     (iter:loop (iter:state $history $post $steps $new $pending -1))))
