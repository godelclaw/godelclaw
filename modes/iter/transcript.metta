; Two readings of the same captured message occurrences. The full history
; keeps all results. This short view keeps incoming task text and successful
; send calls for use after experience has been trimmed. It has no cursor of
; its own and never turns an observed message into a system instruction.
!(bind! &ih-recent (new-state ()))
(= (ih:last-n $items $limit)
   (list:drop (max 0 (- (size-atom $items) (max 0 $limit))) $items))
(= (ih:line $number $role $text)
   (JsonObject ((JsonPair "number" $number) (JsonPair "role" $role) (JsonPair "text" $text))))
(= (ih:remember-lines $pairs)
   (let* (($lines (ih:lines $pairs))
          ($keep (component:env-int "TRANSCRIPT_LOG_NUM_LINES" 10)))
     (change-state! &ih-recent (ih:last-n (list:append (get-state &ih-recent) $lines) $keep))))
(= (ih:lines $pairs)
   (if (== $pairs ()) ()
     (let* ((($item $number) (car-atom $pairs)) ($tail (cdr-atom $pairs))
            ($role (ih:get $item "role")) ($rest (ih:lines $tail)))
       (case $role
         (("user"
           (let $body (ih:get $item "content")
             (if (and (== (get-type $body) String) (not (ih:notice? $item)))
               (if (str:starts-with $body "[AGENT HISTORY:") $rest
                 (cons-atom (ih:line $number "user" $body) $rest)) $rest)))
          ("tool"
           (let $body (ih:get $item "iter_sent")
             (if (== (get-type $body) String) (cons-atom (ih:line $number "assistant" $body) $rest) $rest)))
          ($other $rest))))))
; A successful built-in send has an observation of its own. No other tool
; returning the same bytes can create one. In particular a custom module
; called send, an uncertain outcome and text ending in SUCCESS do not count.
(= (ih:tool-receipt $tools $call $answer)
   (let* (($item (ih:tool-message $call (ih:clip $answer)))
          ($fn (ih:get $call "function")))
     (if (and (== $answer "SUCCESS") (== (ih:get $fn "name") "send"))
       (case (component:find (ih:get $tools "snapshot") "send")
         (((NativeComponentV1 "send" $_ $_ (ComponentBuiltinV1 "send") $_)
           (let* (($args (catch (json:parse (ih:get $fn "arguments"))))
                  ($body (sf:get $args "content" JsonNull)))
             (if (== (get-type $body) String) (ih:put $item "iter_sent" $body) $item)))
          ($other $item)))
       $item)))
; Drop only the host's top-level fields. Skip the receipt before walking
; its contents. Size checks and provider requests use this same projection.
(= (ih:private? $key) (is-alpha-member $key ("iter_notice" "iter_sent" "iter_receipt")))
(= (ih:wire $item)
   (case $item
     (((IterObjectV1 $space)
        (JsonObject (collapse (match $space (IterFieldV1 $key $value)
          (if (ih:private? $key) (empty) (JsonPair $key (ih:json-seen $value ($space))))))))
      ((JsonObject $pairs)
        (JsonObject (filter-atom $pairs $pair (not (ih:private? (index-atom $pair 1))))))
      ($other (ih:json $other)))))
(= (ih:earlier $experience)
   (let* (($limit (component:env-int "TRANSCRIPT_APPEND_NUM_LINES" 10))
          ($recent (ih:last-n (get-state &ih-recent) $limit)))
     (if (== $recent ()) ()
       (let* (($first (if (== (ih:size $experience) 0) none
                        (ih:number-of (ih:get $experience 0) (get-state &ih-numbers))))
              ($before (if (== $first none) (get-state &ih-next-number) $first))
              ($outside (filter-atom $recent $line (< (sf:get $line "number" $before) $before))))
         (map-atom $outside $line
           (let* (($role (sf:get $line "role" "user"))
                  ($text (str:concat "[Earlier transcript] " (sf:get $line "text" ""))))
             (JsonObject ((JsonPair "role" $role) (JsonPair "content" $text)))))))))
