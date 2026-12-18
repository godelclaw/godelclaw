; Message authority is explicit. Quoted text cannot assign roles, and cache
; layout assigns one only where a route says so: the ChatGPT-plan route sends
; evidence before the first user message as developer items, because that
; route reuses a cached prefix only at system and developer items
; (chatgpt:evidence-roles). Evidence never becomes system, and the
; conversation keeps its roles. The context renderer carries this value
; through compaction and binds coverage to its final serialized bytes, before
; provider admission.
; Only core import! is needed here. The PeTTa-only lib_import package provides
; Prolog/git import helpers, none of which the request renderer calls.
!(import! &self (library json))
!(import! &self (library str))
!(import! &self ./src/commentary_contract_cetta.metta)


(= (request:text $value)
   (if (== (get-type $value) String) $value (repr $value)))
(= (request:message $role $text)
   (JsonObject ((JsonPair "role" (JsonString $role))
                (JsonPair "content" (JsonString (request:text $text))))))

; Attach the per-turn snapshot after any Iter transformations. This keeps
; reference material out of the system text and the transformation API.
(= (request:with-notes $request $notes)
   (if (== $notes "") $request
     (case $request
       (((RoleContext $messages $advertised $obs $history $index $data $instructions)
         (RoleContext $messages $advertised (WithNotes $obs $notes) $history $index $data $instructions))
        ($legacy $legacy)))))
(= (request:initial-messages $system $activity)
   (case $system
     (((InstructionContext $instructions $evidence)
       (coding-message-list (coding-message system $instructions)
         (coding-message-list (coding-message assistant $evidence)
           (coding-message-list (coding-message user $activity) coding-messages-empty))))
      ($plain (coding-message-list (coding-message system $plain)
        (coding-message-list (coding-message user $activity) coding-messages-empty))))))
(= (request:append $request $text)
   (case $request
     (((RoleContext $messages $advertised $observations $history $index $data $instructions)
       (RoleContext $messages $advertised $observations $history $index
         (request:joined-data $data $text) $instructions))
      ($plain (str:join "\n\n" ($plain $text))))))
(= (request:joined-data $data $text)
   (case $data
     (((AfterRecent $recent $rest) (AfterRecent $recent (request:joined $rest $text)))
      ($plain (request:joined $plain $text)))))
(= (request:joined $left $right)
   (if (== $left "") $right (if (== $right "") $left (str:join "\n\n" ($left $right)))))
; The newest steps of the transcript are a message of their own, before the
; facts that change on every call: a route that reuses the longest unchanged
; prefix then reuses them too.
(= (request:recent $request $text)
   (case $request
     (((RoleContext $messages $advertised $observations $history $index $data $instructions)
       (RoleContext $messages $advertised $observations $history $index (AfterRecent $text $data) $instructions))
      ($plain (request:append $plain $text)))))
(= (request:instruct $request $text)
   (case $request
     (((RoleContext $messages $advertised $observations $history $index $data $instructions)
       (RoleContext $messages $advertised $observations $history $index $data
         (str:join "\n\n" ($instructions $text))))
      ($plain (str:concat $plain $text)))))
(= (request:rewrite-messages coding-messages-empty) coding-messages-empty)
(= (request:rewrite-messages (coding-message-list (coding-message $role $text) $tail))
   (coding-message-list
     (coding-message $role
       (if (or (== $role system) (== $role developer))
         (commentary:rewrite (request:text $text)) $text))
     (request:rewrite-messages $tail)))
(= (request:format $request)
   (case $request
     (((RoleContext $messages $advertised $observations $history $index $data $instructions)
       (RoleContext (request:rewrite-messages $messages) $advertised $observations $history $index $data
         (str:join "\n\n" ($instructions (commentary:instruction-tail)))))
      ($plain (commentary:prompt (request:text $plain))))))
(= (request:place
     (RoleContext $messages $advertised $observations $history $old-index $data $instructions) $chunks $index)
   (RoleContext $messages $advertised $observations $chunks $index $data $instructions))
; The request index is a list of chunk texts once placed (one evidence message
; each, so a new request rewrites only the last one), and text before that.
(= (request:index-list $index)
   (if (== (get-type $index) String) ($index) $index))
(= (request:data-messages $chunks)
   (if (== $chunks ()) ()
     (if (== (car-atom $chunks) "") (request:data-messages (cdr-atom $chunks))
       (cons-atom (request:message "assistant" (car-atom $chunks))
         (request:data-messages (cdr-atom $chunks))))))
; Instructions retain their explicit roles. Free-form tool observations are
; evidence, not native tool results (which require a matching call identity).
(= (request:conversation coding-messages-empty) ())
(= (request:conversation (coding-message-list (coding-message $role $text) $tail))
   (cons-atom (request:message (if (== $role tool) "assistant" (repr $role)) $text)
     (request:conversation $tail)))
(= (request:partition coding-messages-empty $instructions $conversation)
   (RequestParts $instructions $conversation))
(= (request:partition (coding-message-list (coding-message $role $text) $tail) $instructions $conversation)
   (if (or (== $role system) (== $role developer))
     (request:partition $tail
       (append $instructions ((request:message (repr $role) $text))) $conversation)
     (RequestParts $instructions
       (append $conversation
         (request:conversation (coding-message-list (coding-message $role $text) $tail))))))
; Cache points index the rendered messages (the policy is message 0). Only the
; Anthropic route reads them: it reuses a cached prefix only at a marked block,
; looking back at most 20 blocks for an earlier entry, with at most four marks
; per request. The history (the handoff, the request-index chunks settled before
; the transcript window, then the transcript chunks) only grows at its end while
; the window stays, and a new request rewrites only the last chunk of the index
; that follows it, so the marks go on the last two index chunks, the end of the
; history and the end of the trusted instructions.
; Observations and data change on every call: a mark there is written at the
; cache-write price and never read back.
(= (request:cache-points $trusted $past $requests)
   (let* (($history-end (+ $trusted $past)) ($index-end (+ $history-end $requests)))
     (if (> $requests 1) ($index-end (- $index-end 1) $history-end $trusted)
       (if (== $requests 1) ($index-end $history-end $trusted) ($history-end $trusted)))))
(= (request:numbers $values)
   (if (== $values ()) ()
     (cons-atom (JsonNumber (repr (car-atom $values))) (request:numbers (cdr-atom $values)))))
(= (request:render $request)
   (case $request
     (((RoleContext $messages $advertised $observations $history $index $data $instructions)
       (let* (((RequestParts $trusted $conversation) (request:partition $messages () ()))
              ($policy (request:message "system" (str:join "\n\n"
                 ((str:concat "ADVERTISED_CAPABILITIES:\n" $advertised) $instructions))))
              ($past (request:data-messages $history))
              ($requests (request:data-messages (request:index-list $index)))
              (($obs $notes) (case $observations
                 (((WithNotes $ordinary $text) ($ordinary $text)) ($plain ($plain "")))))
              ($current (request:data-messages (case $data
                 (((AfterRecent $newest $facts) ($newest $obs $facts)) ($only-facts ($obs $only-facts))))))
              ($evidence (append $past (append $requests $current)))
              ($prior (cons-atom $policy (append $trusted $evidence)))
              ; The envelope marks a position, never a magic substring in
              ; a note. Only the subscription adapter needs the position.
              (($tail $extra) (if (== $notes "") ($conversation ())
                ((cons-atom (request:message "assistant" $notes) $conversation)
                 ((JsonPair "reference_at" (JsonNumber (repr (length $prior))))))))
              ($all (append $prior $tail))
              ($points (request:cache-points (length $trusted) (length $past) (length $requests))))
         (json-stringify (JsonObject
           (append ((JsonPair "kind" (JsonString "role-context-v1"))
                    (JsonPair "messages" (JsonArray $all))
                    (JsonPair "cache_points" (JsonArray (request:numbers $points)))) $extra)))))
      ($plain $plain))))
(= (request:bytes $request) (str:byte-length (request:render $request)))

; Only a caller-authored outer envelope declares roles. Content is never
; rescanned for cache delimiters, role labels or nested request envelopes.
(= (request:decode $text)
   (if (str:starts-with $text "{")
     (let $json (json-parse $text)
       (if (== (json-object-get $json "kind") (JsonString "role-context-v1"))
         (let (JsonArray $messages) (json-object-get $json "messages")
           (let $points (json-object-get $json "cache_points")
             (case (json-object-get $json "reference_at")
               (((JsonNumber $at) (RoleMessagesWithNotes $messages $points (str:string->number $at)))
                ($other (RoleMessages $messages $points)))))) LegacyPrompt))
     LegacyPrompt))
