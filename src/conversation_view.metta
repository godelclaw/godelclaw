; What the agent reads of its conversation, as the turns they were: what
; somebody said to it, what it answered, and what came of that. Its answers are
; the assistant's messages, in the very words it must write them in. Every
; other message is a user message whose first line says what it is. The ledger
; keeps the original records; this is only how they are read.
!(import! &self (library str))
!(import! &self (library json))
!(import! &self (library list))
!(import! &self ./src/message_head.metta)
!(import! &self ./src/state_ledger.metta)
!(import! &self ./src/request_context.metta)
!(import! &self ./src/tool_turns_cetta.metta)

; One recorded step as it is read:
;   (Heard TEXT)                        what somebody said
;   (Did TURN CALL NAME NOTE RESULT COMMAND THOUGHT)
;                                       a command of the agent's, and what came of
;                                       it; what it had thought stands with the
;                                       first command of an answer

; The call in the words the agent wrote. A row recorded before those words were
; kept has only the command's JSON; it is written out the same way, with every
; text quoted.
(= (turns:argument $item)
   (case $item
     (((JsonString $words) (repr $words))
      ((JsonNumber $digits) $digits)
      ((JsonBool $truth) (repr $truth))
      ((JsonArray $inner)
        (str:join "" ("(" (str:join " " (map-atom $inner $one (turns:argument $one))) ")")))
      (JsonNull "()")
      ($object (repr (state:encoded $object))))))
(= (turns:call-of $command)
   (case $command
     (((JsonArray ()) "()")
      ((JsonArray $items)
        (let* (($first (car-atom $items))
               ($name (case $first (((JsonString $word) $word) ($computed (turns:argument $computed)))))
               ($arguments (map-atom (cdr-atom $items) $one (turns:argument $one))))
          (str:join "" ("(" (str:join " " (cons-atom $name $arguments)) ")"))))
      ($other (turns:argument $other)))))
(= (turns:call $pair)
   (case (state:json-field $pair "call")
     (((JsonString $written) $written)
      ($unkept (turns:call-of (state:json-field $pair "command"))))))
(= (turns:name $pair)
   (case (state:json-field $pair "command")
     (((JsonArray $items)
        (if (== $items ()) "command"
          (case (car-atom $items) (((JsonString $word) $word) ($computed "command")))))
      ($other "command"))))

; The answer a call belongs to: its identity without the position in it.
(= (turns:answer-of $id)
   (let $parts (str:split ":" $id)
     (str:join ":" (list:take (max 0 (- (size-atom $parts) 1)) $parts))))
(= (turns:note $pair)
   (let* (($when (case (state:json-field $pair "at") (((JsonString $at) $at) ($unkept ""))))
          ($ending (state:text (state:json-field $pair "disposition")))
          ($said (case $ending
                   (("returned" "") ("not_run" "not run") ("uncertain" "outcome unknown") ($word $word))))
          ($about (heard:present ($said $when))))
     (if (== $about ()) "" (str:concat ", " (str:join ", " $about)))))
(= (turns:rests $count) (if (> $count 1) (str:join "" ("resting; " (repr $count) " such rests in a row")) "resting"))
(= (turns:result $pair $text $count)
   (if (str:starts-with $text "(RESTING ") (turns:rests $count)
     (if (== (str:trim $text) "") "(nothing)" (heard:plain-lines $text))))
(= (turns:did $pair $id $text $count)
   (Did (turns:answer-of $id) (turns:call $pair) (turns:name $pair) (turns:note $pair) (turns:result $pair $text $count)
        (state:json-field $pair "command") (turns:thought $pair)))
(= (turns:thought $pair) (case (state:json-field $pair "thought") (((JsonString $text) $text) ($none ""))))

; The commands of one answer stand in one message, as they were written; what
; came of them stands in the next.
(= (turns:same-answer $answer $items $taken)
   (if (== $items ()) (TurnGroup (list:reverse $taken) ())
     (let $item (car-atom $items)
       (case $item
         (((Did $of $call $name $note $result $command $thought)
            (if (== $of $answer) (turns:same-answer $answer (cdr-atom $items) (cons-atom $item $taken))
              (TurnGroup (list:reverse $taken) $items)))
          ($heard (TurnGroup (list:reverse $taken) $items)))))))
(= (turns:written $group)
   (str:join "" ("(" (str:join " " (map-atom $group $did (let (Did $of $call $name $note $result $command $thought) $did $call))) ")")))
(= (turns:numbered $group $at $count $out)
   (if (== $group ()) (str:join "\n\n" (list:reverse $out))
     (let* (((Did $of $call $name $note $result $command $thought) (car-atom $group))
            ($shown (str:join "" ("[result " (repr $at) " of " (repr $count) ": " $name $note "]\n" $result))))
       (turns:numbered (cdr-atom $group) (+ $at 1) $count (cons-atom $shown $out)))))
(= (turns:came-of $group)
   (if (== (size-atom $group) 1)
     (turns:came (car-atom $group))
     (turns:numbered $group 1 (size-atom $group) ())))
(= (turns:came (Did $of $call $name $note $result $command $thought)) (str:join "" ("[result" $note "]\n" $result)))
; The same two messages, or a call and a result for each command in a model's
; own form (src/tool_turns_cetta.metta). Newest first, as they are gathered.
(= (turns:exchange $group $out)
   (if (tools:on?)
     (let* ((($calls $results) (turns:calls $group 0 () ())) ($thoughts (map-atom $group $did (let (Did $of $call $name $note $result $command $thought) $did $thought))))
       (append $results (cons-atom (tools:message (str:join "" $thoughts) $calls) $out)))
     (cons-atom (request:message "user" (turns:came-of $group)) (cons-atom (request:message "assistant" (turns:written $group)) $out))))
(= (turns:calls $group $at $calls $results)
   (if (== $group ()) ((list:reverse $calls) $results)
     (let* (($did (car-atom $group)) ((Did $of $call $name $note $result $command $thought) $did) ($id (tools:call-id $of $at))
            ($one (tools:call $id $command $call)) ($came (turns:came $did)) ($answer (tools:result $id $came)))
       (turns:calls (cdr-atom $group) (+ $at 1) (cons-atom $one $calls) (cons-atom $answer $results)))))
(= (turns:walk $items $out)
   (if (== $items ()) (list:reverse $out)
     (let $item (car-atom $items)
       (case $item
         (((Heard $said) (turns:walk (cdr-atom $items) (cons-atom (request:message "user" $said) $out)))
          ((Did $answer $call $name $note $result $command $thought)
            (let (TurnGroup $group $others) (turns:same-answer $answer $items ())
              (turns:walk $others (turns:exchange $group $out)))))))))
; A conversation is opened by what came before it, when there is something;
; every provider wants it to begin with a user message.
(= (turns:conversation $earlier $items)
   (let $turns (turns:walk $items ())
     (if (!= $earlier "") (cons-atom (request:message "user" $earlier) $turns)
       (if (== $turns ()) ()
         (if (== (state:json-field (car-atom $turns) "role") (JsonString "assistant"))
           (cons-atom (request:message "user" "[earlier]\nThis is where your record begins.") $turns)
           $turns)))))
