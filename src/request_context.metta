; What one model call is sent. Message authority is explicit: the system
; message holds the standing text and the commands, the history is the
; conversation as it was, and the last user message says how things stand now.
; Quoted text cannot assign roles. The history only ever grows at its end, so
; every provider can reuse what it has already read. The renderer carries this
; value through compaction and binds coverage to its final serialized bytes,
; before provider admission.
;   (RoleContext MESSAGES COMMANDS OBSERVATIONS HISTORY FACTS INSTRUCTIONS)
; MESSAGES are the caller's own: the standing text and the latest words.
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
(= (request:paragraphs $texts)
   (str:join "\n\n" (filter-atom $texts $text (not (== (str:trim $text) "")))))

; Attach the per-turn notes after any Iter transformations. This keeps
; reference material out of the system text and the transformation API.
(= (request:with-notes $request $notes)
   (if (== $notes "") $request (request:append $request $notes)))
(= (request:initial-messages $system $now)
   (coding-message-list (coding-message system $system)
     (coding-message-list (coding-message user $now) coding-messages-empty)))
; A fact for the last message.
(= (request:append $request $text)
   (case $request
     (((RoleContext $messages $advertised $observations $history $facts $instructions)
       (RoleContext $messages $advertised $observations $history (request:paragraphs ($facts $text)) $instructions))
      ($plain (request:paragraphs ($plain $text))))))
(= (request:rewrite-messages coding-messages-empty) coding-messages-empty)
(= (request:rewrite-messages (coding-message-list (coding-message $role $text) $tail))
   (coding-message-list
     (coding-message $role
       (if (or (== $role system) (== $role developer))
         (commentary:rewrite (request:text $text)) $text))
     (request:rewrite-messages $tail)))
(= (request:format $request)
   (case $request
     (((RoleContext $messages $advertised $observations $history $facts $instructions)
       (RoleContext (request:rewrite-messages $messages) $advertised $observations $history $facts
         (request:paragraphs ($instructions (commentary:instruction-tail)))))
      ($plain (commentary:prompt (request:text $plain))))))
; Put the conversation so far, a list of messages, before the latest words.
(= (request:converse $request $history)
   (case $request
     (((RoleContext $messages $advertised $observations $earlier $facts $instructions)
       (RoleContext $messages $advertised $observations $history $facts $instructions))
      ($plain (request:paragraphs (cons-atom $plain (request:contents $history)))))))
(= (request:contents $messages)
   (map-atom $messages $message
     (case (json-object-get $message "content") (((JsonString $text) $text) ($other "")))))
(= (request:conversation coding-messages-empty) ())
(= (request:conversation (coding-message-list (coding-message $role $text) $tail))
   (let $message (request:message (if (== $role tool) "user" (repr $role)) $text)
     (let $later (request:conversation $tail) (cons-atom $message $later))))
(= (request:partition coding-messages-empty $instructions $conversation)
   (RequestParts $instructions $conversation))
(= (request:partition (coding-message-list (coding-message $role $text) $tail) $instructions $conversation)
   (if (or (== $role system) (== $role developer))
     (request:partition $tail (append $instructions ((request:text $text))) $conversation)
     (RequestParts $instructions
       (append $conversation (request:conversation (coding-message-list (coding-message $role $text) $tail))))))
; The facts of the moment close the last user message.
(= (request:with-facts $latest $facts)
   (if (== $facts "") $latest
     (if (== $latest ()) ((request:message "user" $facts))
       (let* (($last (last $latest)) ($before (list:take (- (size-atom $latest) 1) $latest)))
         (if (== (json-object-get $last "role") (JsonString "user"))
           (let $said (car-atom (request:contents (cons-atom $last ())))
             (append $before ((request:message "user" (request:paragraphs ($said $facts))))))
           (append $latest ((request:message "user" $facts))))))))
; How things stand closes the last message, and stays there (turns:told): a
; message of its own would be somebody speaking. A Claude model takes it apart,
; as a word of the program itself (preq:notes-apart): what stands in a tool's
; result it does not believe.
!(bind! &request-note-apart (new-state False))
(= (request:joined $history $now)
   (if (or (get-state &request-note-apart) (or (== $history ()) (!= (size-atom $now) 1))) (union-atom $history $now)
     (let* (($last (last $history)) (($stands) (request:contents $now)))
       (if (== (json-object-get $last "role") (JsonString "assistant")) (union-atom $history $now)
         (let $closed (request:closed $last $stands) (append (list:take (- (size-atom $history) 1) $history) ($closed)))))))
(= (request:closed $message $text)
   (case $message
     (((JsonObject $pairs)
        (JsonObject (map-atom $pairs $pair
          (case $pair (((JsonPair "content" (JsonString $said)) (JsonPair "content" (JsonString (request:paragraphs ($said $text))))) ($other $other))))))
      ($none $none))))
; The text a request begins with: who the agent is and how it acts, its commands,
; and the forms of what it writes.
(= (request:opening $standing $advertised $instructions)
   (let $commands (if (== $advertised "") "" (str:concat "# Your commands\n\n" $advertised))
     (request:paragraphs (append $standing ($commands $instructions)))))
(= (request:render $request)
   (case $request
     (((RoleContext $messages $advertised $observations $history $facts $instructions)
       (let* (((RequestParts $standing $latest) (request:partition $messages () ()))
              ($system (request:message "system" (request:opening $standing $advertised $instructions)))
              ($now (request:with-facts $latest (request:paragraphs ($observations $facts))))
              ($all (cons-atom $system (request:joined $history $now))))
         (request:envelope $all)))
      ($plain $plain))))
(= (request:envelope $messages)
   (json-stringify (JsonObject ((JsonPair "kind" (JsonString "role-context-v1")) (JsonPair "messages" (JsonArray $messages))))))
(= (request:bytes $request) (str:byte-length (request:render $request)))

; Only a caller-authored outer envelope declares roles. Content is never
; rescanned for cache delimiters, role labels or nested request envelopes.
(= (request:decode $text)
   (if (str:starts-with $text "{")
     (let $json (json-parse $text)
       (if (== (json-object-get $json "kind") (JsonString "role-context-v1"))
         (let (JsonArray $messages) (json-object-get $json "messages")
           (RoleMessages $messages)) LegacyPrompt))
     LegacyPrompt))
