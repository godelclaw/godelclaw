; Host data operations for the Iter loop at patham9/iter d207c43.
!(import! &self ./context.metta)
!(import! &self ./events.metta)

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
; Cost view only. Keep the MIME header, detail, captions and the rest of the
; message. A payload allowance never changes the saved or transmitted image.
(= (iter:priced-url $url $cap)
   (if (!= (get-type $url) String) $url
     (case (str:find $url ",")
       (((TextNotFound $_) $url)
        ($comma (let $header (str:lower (str:byte-slice $url 0 $comma))
           (if (and (str:starts-with $header "data:image/") (str:ends-with $header ";base64"))
             (str:char-slice $url 0 (+ (+ (str:char-length $header) 1) $cap))
             $url)))))))
(= (iter:priced-part $part $cap)
   (if (!= (sf:get $part "type" "") "image_url") $part
     (case (sf:get $part "image_url" none)
       (((JsonObject $pairs)
         (let* (($obj (JsonObject $pairs)) ($url (sf:get $obj "url" none)))
           (if (== $url none) $part
             (sf:put $part "image_url" (sf:put $obj "url" (iter:priced-url $url $cap))))))
        (none $part)
        ($url (sf:put $part "image_url" (iter:priced-url $url $cap)))))))
(= (iter:priced $item $cap)
   (if (< $cap 0) $item
     (case (sf:get $item "content" none)
       (((JsonArray $parts)
         (let $view (map-atom $parts $part (iter:priced-part $part $cap))
           (sf:put $item "content" (JsonArray $view))))
        ($other $item)))))
(= (iter:charge $item $cap)
   (str:char-length (json:stringify-python-with (iter:priced $item $cap) ((ensure-ascii False)))))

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
   (iter:trim-at $history (ih:cfg-max-experience-chars) (ih:cfg-image-payload-chars)))
(= (iter:trim-at $history $limit $cap)
   (let* (($sizes (map-atom (ih:values $history) $item (iter:charge (ih:wire $item) $cap)))
          ($total (foldl-atom $sizes 0 $sum $size (+ $sum $size)))
          ($omit (iter:skip $sizes (- $total $limit) 0))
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
          ; In experience[-retain:], a zero starts the slice at the beginning.
          ($pruned (if (and (>= $length $max-exp) (> $retain 0)) (ih:tail $history $retain) $history))
          ($next (if (>= $length $max-exp)
                     (math:floor (/ (ih:size $pruned) $interval)) (max $current $bucket))))
     (iter:cleaned (iter:trim $pruned) $next)))

(= (iter:temporary $direction $errors)
   (let $items (context:begin $direction $errors ih:step) (ih:box (JsonArray $items))))

; The input checkpoint survives a failed request. The turn owns its
; temporary messages and the counter to commit after the tool batch.
(= (iter:prompt $history (IterInput $messages $_ $errors) $steps $direction $phase $clock)
   (let* (($post (== $phase ("Auto")))
          ($reset (== $clock ("Reset")))
          ($_ (change-state! &iter-control ($post (if $reset 0 $steps) False (iter:quiet))))
          ($base (iter:temporary $direction $errors))
          ($_ (iter:accept $history $messages))
          ($_ (change-state! &iter-checkpoint (ih:size $history))))
     (IterBase $base $post (if $reset 0 (+ $steps 1)))))

; Every attempt loads the current tools. Only this snapshot may act on its reply.
(= (iter:draft $base $hint $tools $transforms $memory $skills)
   (let* (((JsonArray $items) (ih:json $base))
          ($over (- (ih:get $memory "length") (ih:cfg-max-memory-chars))))
     (context:draft $items $hint (ToolNotes (ih:get $tools "errors") (ih:get $tools "omitted"))
       (ih:get $transforms "omitted") (MemoryRows (ih:get $memory "contents") $over)
       (SkillNotes (ih:get $skills "surface") (ih:get $skills "omitted")))))
(= (iter:request $history $base $retry)
   (let* (($tools (ih:tools))
          ($transforms (ih:transformations))
          ($draft (iter:draft $base $retry $tools $transforms (ih:memory) (ih:skills)))
          ($response (ih:provider $history $tools $transforms $draft)))
     (IterSubmission $tools $response)))

(= (iter:reply $response)
   (let* (($message (ih:get $response "message"))
          ($content (ih:optional $message "content"))
          ($_ (if (iter:true (ih:truth $content))
                 (ih:put $message "content" (ih:concat $content (context:phrase "Undelivered"))) True)))
     (if (iter:true (ih:truth (ih:optional $message "tool_calls"))) ("Calls")
       (if (iter:true (ih:equal (ih:get $response "finish") "length")) ("Length") ("Empty")))))
(= (iter:hint $answer $reply)
   (context:hint $answer (ih:optional (ih:get $reply "message") "content")))

; Dispatch the whole retained batch, including calls after nop.
(= (iter:tools $history $tools $reply)
   (let* (($message (ih:get $reply "message"))
          ($limit (ih:cfg-max-tool-calls))
          ($calls (ih:take (ih:get $message "tool_calls") $limit))
          ($_ (ih:put $message "tool_calls" $calls))
          ($_ (ih:put $tools "provider_call_id" (ih:get $reply "call_id")))
          ($_ (if (iter:true (ih:cfg-keep-reasoning)) True (ih:strip-reasoning $message)))
          ($_ (ih:append $history $message)))
     (ih:dispatch-all $history $tools $calls $limit)))
(= (iter:commit $history $post $used $fresh $reset)
   (let* (($next (if (== $reset ("On")) 0 $used))
          ($_ (change-state! &iter-control ($post $next (== $fresh ("On")) (iter:quiet))))
          ($_ (change-state! &iter-checkpoint (ih:size $history))))
     (ih:save $history)))
