; Control port of patham9/iter d207c43eed3b41888cb9ad48d1bb057b2f2a9a4c.
; native_main.metta calls iter:start. Both iteration:read and iteration:step
; run the Recorded theory of Iter.module through tcalc:step in src/iteration.metta.
!(import! &self ../../src/iteration.metta)
!(import! &self ./host_cetta.metta)
!(import! &self ../../src/native_llm.metta)
!(import! &self (library proc))

(= (iter:start)
   (let* (($history (ih:initialize))
          (($_ $_ $_ $pending) (get-state &iter-control)))
     (iter:loop $history -1 $pending (ih:chat?))))

; Enter selects the first command. iter:perform runs it until the next observation.
(= (iter:loop $history $bucket $pending $chat)
   (iter:perform (iteration:read ("Enter" (iteration:bit $chat)))
                 $history $bucket $pending (ih:cfg-default-delay)))

; Older hosts also report Boolean values as text.
(= (iter:true $value) (case $value ((True True) (true True) ("true" True) ($other False))))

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
                    (str:char-length (json:stringify-python-with (ih:wire $item) ((ensure-ascii False))))))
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

; The module returns a binder with the remaining tries. Keep it with
; this prompt, across retries and any number of provider suspensions.
(= (iter:ask $history $base)
   (iter:request $history (IterAttempt $base (iteration:read ("Request"))) ""))
(= (iter:request $history $attempt $retry)
   (let* (((IterAttempt $base $_) $attempt)
          ($temporary (ih:take $base (ih:size $base)))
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
     (iter:requested $history $attempt $tools $response)))
(= (iter:requested $history $attempt $tools $response)
   (case $response
     (((IterWait $pending $route) (iter:blocked $pending $route $attempt $tools))
      ($ready (iter:answer $history $attempt $ready $tools)))))
; The last attempt can still return a valid batch. A provider failure
; keeps its own diagnostic through the same decision as a normal reply.
(= (iter:answer $history (IterAttempt $base $ask) $response $tools)
   (let* (($failed (turn:failed? $response))
          ($message (if $failed JsonNull (ih:get $response "message")))
          ($content (ih:optional $message "content"))
          ($_ (if (iter:true (ih:truth $content))
                  (ih:put $message "content" (ih:concat $content "\n[NOT DELIVERED TO ANY CHANNEL. IF THIS WAS INTENDED AS COMMUNICATION, USE send.]")) True))
          ($calls (ih:optional $message "tool_calls"))
          ($event (if $failed ("Failed")
                    (if (iter:true (ih:truth $calls)) ("Calls")
                      (if (iter:true (ih:equal (ih:get $response "finish") "length")) ("Length") ("Empty")))))
          ($next (iteration:read ("Received" $ask $event))))
     (case $next
       ((("Execute")
         (progn (ih:put $message "tool_calls" (ih:take $calls (ih:cfg-max-tool-calls)))
                (ih:put $tools "provider_call_id" (ih:get $response "call_id"))
                (iter:response $message $tools)))
        (("FailureStep") $response)
        (("NoTool") (Error iter:answer (NoToolCall "three answers in a row without a tool call")))
        (("AskAgain" $hint $again)
         (iter:request $history (IterAttempt $base $again)
           (case $hint
             ((("Shorter") "[OUTPUT TOKEN LIMIT REACHED. CALL THE REQUIRED TOOL CONCISELY.]")
              (("Retry") (ih:retry-no-tool (ih:optional $message "content")))))))))))

; The native provider call. Its request and reply cross the host as JSON
; files, so model text never becomes an interned symbol.
(= (iter:structured $history $temporary $tools $surface)
   (ih:provider $history $temporary $tools $surface))
(= (iter:structured $history $temporary $tools $transforms $skills-surface $surface)
   (ih:provider-full $history $temporary $tools $transforms $skills-surface $surface))

; Preserve the actual outcome separately from its text. A worker
; interruption leaves the effect uncertain. Ordinary text with the same
; wording remains an ordinary return.
(= (iter:tool-run $tools $name $arguments)
   (iter:classify (collapse (catch (ih:invoke $tools $name $arguments)))))
(= (iter:classify $answers)
   (case $answers
     ((() (Outcome ("Fault") "Tool execution failed: no result"))
      (((Error $where (Incomplete $why)))
       (let $text (str:concat "Tool outcome uncertain: " (diagnostic:text (Error $where (Incomplete $why)) 600))
         (Outcome ("Uncertain") $text)))
      (((Error $where $why))
       (let $text (str:concat "Tool execution failed: " (diagnostic:text (Error $where $why) 600))
         (Outcome ("Fault") $text)))
      (($result) (let $text (if (== (get-type $result) String) $result (repr $result)) (Outcome ("Returned") $text)))
      ($results (let $text (repr $results) (Outcome ("Returned") $text))))))
; Consecutive failed steps: upstream waits one second and tries again, which
; repeats a deterministic failure, and its provider call, without end. After
; three in a row each wait doubles from 15 seconds up to ten minutes. The wait
; passes the mode gate and ends early on new input, which the next step takes;
; a step that succeeds starts the count again.
!(bind! &iter-failures (new-state 0))
(= (iter:failure-wait $count)
   (if (<= $count 3) (ih:cfg-error-recovery-time) (min 600 (* 15 (iter:power-of-two (- $count 4))))))
(= (iter:power-of-two $n) (if (<= $n 0) 1 (* 2 (iter:power-of-two (- $n 1)))))
; Carry the published receipt, remaining rights and actual history of this
; batch. There is no reason to construct more credits than there are calls.
(= (iter:credits $n)
   (if (<= $n 0) ("None") ("Credit" ("Tool") (iter:credits (- $n 1)))))
(= (iter:dispatch-all $history $tools $calls $limit)
   (let $purse (iter:credits (min (ih:size $calls) $limit))
     (iter:batch $history $tools $calls 0 (Account ("Off") $limit $purse ("Nil")))))
(= (iter:batch $history $tools $calls $i $account)
   (if (>= $i (ih:size $calls))
     (let (Account $prior $_ $_ $_) $account (== $prior ("On")))
     (let* (($call (ih:get $calls $i))
            ((ToolReply $text $receipt $next) (iter:dispatch $history $tools $call $i $account))
            ($item (ih:tool-receipt $tools $call (ih:stringify $text)))
            ($_ (ih:append $history (ih:attach $item $receipt))))
       (iter:batch $history $tools $calls (+ $i 1) $next))))
(= (iter:dispatch $history $tools $call $i $account)
   (let* (((Account $prior $balance $purse $past) $account)
          ($function (ih:get $call "function"))
          ($name (ih:get $function "name"))
          ($decoded (ih:decode (ih:get $function "arguments")))
          ($shape (if (iter:true (ih:flag $decoded "ok"))
                    (if (iter:true (ih:flag $decoded "object")) ("Object") ("Scalar"))
                    ("Malformed")))
          ($grant (if (iter:true (ih:has-tool $tools $name)) ("Allow" ("Tool") ("Refuse")) ("Refuse")))
          ($proposal ("Propose" (iteration:bit (== $name "nop")) $shape $prior)))
     (case (iteration:step $proposal $grant $purse $past)
       (((Transition ("Invoke" $k) $rest $sent)
         (let* (($left (- $balance 1))
                ($receipt (ih:reserve $history $i $call $tools $left))
                ((Outcome $verdict $output) (iter:tool-run $tools $name (ih:get $decoded "value"))))
           (case (iteration:step ("ReturnedTo" ("Invoke" $k) $verdict) ("Refuse") $rest $sent)
             (((Transition ("Burst" $next) $rest ("Result" ("Tool") $verdict $past))
               (ToolReply $output (ih:close $receipt (car-atom $verdict))
                 (Account $next $left $rest ("Result" ("Tool") $verdict $past))))
              ($bad (mode-host:stop-uncommitted (Error iter:resolve invalid-reservation)))))))
        ((Transition ("BadJson") $purse $past) (ToolReply (ih:get $decoded "error") JsonNull $account))
        ((Transition ("UnknownTool") $purse $past) (ToolReply (ih:unknown $name) JsonNull $account))
        ((Transition ("BadShape") $purse $past) (ToolReply "Tool arguments must be a JSON object" JsonNull $account))
        (Refused (ToolReply "Tool call outside the captured allowance" JsonNull $account))
        ($bad (Error iter:dispatch $bad))))))

; When the operator owns completion, nop still requests a pause.
; Commit the Limit successor before running the check. Even a crash in
; the check leaves Focus and the original task intact.
(= (iter:boundary $nop $full $checked)
   (iteration:read ("Batch" (iteration:bit $nop) (iteration:bit $full) (iteration:bit $checked))))

(= (iter:acted $history $message $tools $clock $post $steps $bucket)
   (let* (($_ (if (iter:true (ih:cfg-keep-reasoning)) True (ih:strip-reasoning $message)))
          ($_ (ih:append $history $message))
          ($nop (iter:dispatch-all $history $tools (ih:get $message "tool_calls") (ih:cfg-max-tool-calls)))
          ($used (if (== $clock ("Reset")) 0 (+ $steps 1)))
          (("Boundary" $pace $fresh $zero) (iter:boundary $nop (>= $used (ih:cfg-max-fast-steps)) (ih:checked?)))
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
     (iter:advance $history $clock $post-next $steps-next $bucket (iter:ask $history $base))))
(= (iter:advance $history $clock $post $steps $bucket $response)
   (case $response
     (((iter:response $message $tools) (iter:acted $history $message $tools $clock $post $steps $bucket))
      ((iter:blocked $pending $route $attempt $tools)
        (iter:waiting $pending $route $attempt $tools $clock $post $steps))
      ($failed $failed))))
; Only the original tool snapshot can act on this reply.
(= (iter:progress $history $bucket $route $outcome $attempt $tools $clock $post $steps)
   (let $answer (iter:requested $history $attempt $tools (ih:provider-result $route $outcome))
     (iter:advance $history $clock $post $steps $bucket $answer)))

; Interpret the command up to its next observation. A callback closes over
; the remaining program and the owner's values. Only the closed observation
; goes back to Loop, even after a timer or check has suspended this turn.
(= (iter:perform $command $history $bucket $pending $left)
   (case $command
     ((("Clean" $k)
       (let* ((($post $steps $new $_) (get-state &iter-control))
              ($_ (ih:observe $history $post $steps $new $pending $bucket))
              ((iter:cleaned $clean $next) (iter:clean $history $bucket))
              ($_ (change-state! &iter-checkpoint (ih:size $clean))))
         (iter:perform $k $clean $next $pending $left)))
      (("Delay" $k)
       (let $resume (|-> ($tick) (iter:perform $k $history $bucket $pending 0))
         (if (<= $left 0) ($resume ()) (ih:park $left $resume))))
      (("ReadInput")
       (let ($post $steps $new $_) (get-state &iter-control)
         (iter:drive $history $bucket
           (collapse (once (catch (iter:cycle $history $post $steps $new $pending $bucket)))))))
      (("Rested") (ih:rested))
      (("Check" $k)
       (ih:after-batch (|-> ($exit) (iter:perform $k $history $bucket $pending $left))))
      (("WaitInput" $k) (iter:perform $k $history $bucket (iter:incoming $pending) 0))
      (("Pause" $chat)
       (let $wake ("Wake" (iteration:bit (iter:has-input? $pending)) (iteration:bit (<= $left 0)) $chat)
         (iter:perform (iteration:read $wake) $history $bucket $pending $left)))
      (("Listen" $k)
       (ih:rest (|-> ($heard)
         (iter:perform $k $history $bucket (iter:join $pending $heard) (max 0 (- $left 1))))))
      (("Again") (iter:again $history $bucket $pending))
      ($bad (Error iter:perform $bad)))))

; Yield between steps. Keep any interrupt with the new pacing state before
; going on, even if the process never reaches the next iteration.
(= (iter:again $history $bucket $pending)
   (let* ((($post $steps $new $_) (get-state &iter-control))
          ($_ (change-state! &iter-control ($post $steps $new $pending)))
          ($_ (if (iter:has-input? $pending) (ih:pending $history) True)))
     (par (iter:loop $history $bucket $pending False))))
(= (iter:recover $clean $bucket $error)
   (let* (($count (+ 1 (get-state &iter-failures)))
          ($_ (change-state! &iter-failures $count))
          ($wait (iter:failure-wait $count))
          ($_ (system:write stderr (str:join "" ("Output> " (diagnostic:text $error 800)
                " [failed step " (repr $count) "; next attempt in " (repr $wait) " s or on new input]\n"))))
          (($p $s $n $pending) (get-state &iter-control))
          ($saved (ih:take $clean (get-state &iter-checkpoint))))
     (let $broken ("Broken" (iteration:bit (<= $count 3)) (iteration:bit (iter:has-input? $pending)))
       (iter:perform (iteration:read $broken) $saved $bucket $pending $wait))))
(= (iter:drive $clean $bucket $outcomes)
   (case $outcomes
     ((((iter:waiting $pending $route $attempt $tools $clock $post $steps))
       (llm:when-ready $pending
         (|-> ($outcome)
           (iter:drive $clean $bucket
             (collapse (once (catch (iter:progress $clean $bucket $route $outcome $attempt $tools $clock $post $steps))))))))
      (((iter:next $history $next-bucket $pace))
       (let* (($_ (change-state! &iter-failures 0))
              (($_ $_ $new $_) (get-state &iter-control)))
         (iter:perform (iteration:read ("Saved" $pace (iteration:bit $new) (ih:session)))
                       $history $next-bucket (iter:quiet) (ih:cfg-slow-step-delay))))
      (((Error $a $b)) (iter:recover $clean $bucket (Error $a $b)))
      ($failure (iter:recover $clean $bucket (Error iter:cycle no-successor))))))
