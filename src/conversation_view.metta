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
!(import! &self ./src/standing_facts_cetta.metta)
!(import! &self ./src/conversation_opening_cetta.metta)

; One recorded step as it is read:
;   (Heard TEXT)                        what somebody said
;   (Did TURN CALL NAME NOTE RESULT COMMAND KEPT TOLD)
;                                       a command of the agent's, and what came of
;                                       it; the answer it stood in, and what the
;                                       agent was told of the moment before that,
;                                       stand with the first command of an answer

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
        (state:json-field $pair "command") (turns:kept $pair) (turns:now $pair)))
(= (turns:now $pair) (case (state:json-field $pair "now") (((JsonString $text) $text) ($none ""))))
; Steps of 2026-12-18 have only the thought of their answer.
(= (turns:kept $pair) (let $answer (state:json-field $pair "answer") (if (== $answer JsonNull) (state:json-field $pair "thought") $answer)))

; The commands of one answer stand in one message, as they were written; what
; came of them stands in the next.
(= (turns:same-answer $answer $items $taken)
   (if (== $items ()) (TurnGroup (list:reverse $taken) ())
     (let $item (car-atom $items)
       (case $item
         (((Did $of $call $name $note $result $command $kept $told)
            (if (== $of $answer) (turns:same-answer $answer (cdr-atom $items) (cons-atom $item $taken))
              (TurnGroup (list:reverse $taken) $items)))
          ($heard (TurnGroup (list:reverse $taken) $items)))))))
(= (turns:written $group)
   (let* (($commands (str:join "" ("(" (str:join " " (map-atom $group $did (let (Did $of $call $name $note $result $command $kept $told) $did $call))) ")")))
          ((Did $_ $_ $_ $_ $_ $_ $kept $_) (car-atom $group))
          ($card (tools:card $kept)))
     (if (== $card "") $commands (str:join "\n" ($card $commands)))))
(= (turns:numbered $group $at $count $out)
   (if (== $group ()) (str:join "\n\n" (list:reverse $out))
     (let* (((Did $of $call $name $note $result $command $kept $told) (car-atom $group))
            ($shown (str:join "" ("[result " (repr $at) " of " (repr $count) ": " $name $note "]\n" $result))))
       (turns:numbered (cdr-atom $group) (+ $at 1) $count (cons-atom $shown $out)))))
(= (turns:came-of $group)
   (if (== (size-atom $group) 1)
     (turns:came (car-atom $group))
     (turns:numbered $group 1 (size-atom $group) ())))
(= (turns:came (Did $of $call $name $note $result $command $kept $told)) (str:join "" ("[result" $note "]\n" $result)))
; The same two messages, or in a model's own form (src/tool_turns_cetta.metta)
; its very answer and a result for each of its calls. Newest first, as they are
; gathered.
(= (turns:exchange $group $out)
   (let* (((Did $of $call $name $note $result $command $kept $told) (car-atom $group)) ($before (turns:told $out $told)))
     (if (not (tools:on?))
       (cons-atom (request:message "user" (turns:came-of $group)) (cons-atom (request:message "assistant" (turns:written $group)) $before))
       (case (tools:own $kept)
         (((OwnAnswerV1 $message $calls $aside)
            (let* (($said (turns:aside $aside $out)) ($then (turns:told $said $told))) (turns:results $calls $group (cons-atom $message $then))))
          ($other
            (let* ((($calls $results) (turns:calls $group 0 () ())) ($thought (case $kept (((JsonString $text) $text) ($none "")))) ($written (tools:message $thought $calls (tools:card $kept))))
              (append $results (cons-atom $written $before)))))))))
; What was said without a call, each after what had been told before it.
(= (turns:aside $answers $out)
   (if (== $answers ()) $out
     (let* (($one (car-atom $answers)) ($before (turns:told $out (turns:aside-now $one))) ($message (json-object-get $one "message")) ($nobody (request:message "user" (tools:unheard))))
       (turns:aside (cdr-atom $answers) (cons-atom $nobody (cons-atom $message $before))))))
(= (turns:aside-now $one) (let (JsonString $now) (json-object-get $one "now") $now))
; What came of each call, in their order: of every command it held.
(= (turns:results $calls $group $out)
   (if (== $calls ()) $out
     (let* (((HoldsV1 $id $count) (car-atom $calls)) ($its (list:take $count $group))
            ($shown (if (== $count 0) "[result]\nThis call held no command, so nothing was done." (if (== $its ()) "[result]\nNothing came of this call: it did not run." (turns:came-of $its)))))
       (turns:results (cdr-atom $calls) (list:drop $count $group) (cons-atom (tools:result-of $id $shown) $out)))))
; What it was told of the moment closes the message before its answer, as it did
; then (request:joined).
(= (turns:told $out $told)
   (if (== $told "") $out
     (if (or (== $out ()) (get-state &request-note-apart)) (cons-atom (request:message "user" $told) $out)
       (cons-atom (request:closed (car-atom $out) $told) (cdr-atom $out)))))
(= (turns:calls $group $at $calls $results)
   (if (== $group ()) ((list:reverse $calls) $results)
     (let* (($did (car-atom $group)) ((Did $of $call $name $note $result $command $kept $told) $did) ($id (tools:call-id $of $at))
            ($one (tools:call $id $command $call)) ($came (turns:came $did)) ($answer (tools:result $id $came)))
       (turns:calls (cdr-atom $group) (+ $at 1) (cons-atom $one $calls) (cons-atom $answer $results)))))
; The messages of ITEMS after those of OUT, newest first. LAST are the items from
; the last answer on, and BEFORE the messages that stood before it.
(= (turns:walk $items $out $last $before)
   (if (== $items ()) (WalkedV1 $out $last $before)
     (let $item (car-atom $items)
       (case $item
         (((Heard $said) (turns:walk (cdr-atom $items) (cons-atom (request:message "user" $said) $out) $last $before))
          ((Did $answer $call $name $note $result $command $kept $told)
            (let (TurnGroup $group $others) (turns:same-answer $answer $items ())
              (turns:walk $others (turns:exchange $group $out) $items $out))))))))
; What stands in view grows at its end from one turn to the next. So what was made
; of the steps before the last answer is kept, and only what follows them is made:
; MadeV1 FORM ITEMS MESSAGES TOLD, for as long as the view begins with those very
; items. FORM is what else the messages hang on: the model, and what opens them.
!(bind! &turns-made (new-state (MadeV1 () () () ())))
(= (turns:made $form $items $opening)
   (let (MadeV1 $of $known $messages $told) (get-state &turns-made)
     (if (and (== $of $form) (== (list:take (size-atom $known) $items) $known)) (MadeV1 $form $known $messages $told) (MadeV1 $form () $opening ()))))
; What the steps in view were told, oldest first, for the next telling to say
; only what is new, and for how long a last word holds
; (src/standing_facts_cetta.metta).
!(bind! &turns-tellings (new-state (TellingsV1 () 50)))
(= (turns:asked? $items)
   (if (== $items ()) False (case (last $items) (((Heard $said) (heard:from-person? $said)) ($did False)))))
(= (turns:tellings $items $before)
   (if (== $items ()) $before (turns:tellings (cdr-atom $items) (append $before (turns:telling (car-atom $items))))))
(= (turns:telling $item)
   (case $item
     (((Did $of $call $name $note $result $command $kept $told)
        (let $aside (case (tools:own $kept) (((OwnAnswerV1 $message $calls $waited) $waited) ($other ()))) (append (turns:aside-told $aside) (if (== $told "") () ($told)))))
      ($heard ()))))
(= (turns:aside-told $answers) (filter-atom (map-atom $answers $one (turns:aside-now $one)) $now (!= $now "")))
; The request as it goes out: it begins as the conversation began, and of how
; things stand it says only what is new, which is kept to go with the step it
; leads to.
(= (turns:settled $request)
   (case $request
     (((RoleContext $messages $advertised $observations $history $facts $instructions)
        (let (RequestParts $standing $latest) (request:partition $messages () ())
          (if (!= (size-atom $latest) 1) $request
            (let* (($text (request:opening $standing $advertised $instructions)) ((OpeningV1 $key $opening $tools) (opening:in-use $history $text))
                   ($since (stands:matter "Changed in your instructions since this conversation began" (opening:changed $opening $text)))
                   ($new-tools (stands:matter "Changed in your tools since this conversation began" (opening:tools-changed $tools)))
                   ($now (request:with-facts $latest (request:paragraphs ($observations $facts $since $new-tools))))
                   ((TellingsV1 $told $holds) (get-state &turns-tellings))
                   ($new (stands:new (str:join "\n\n" (request:contents $now)) $told $holds))
                   ($kept (turn:put "now" $new)))
              (RoleContext (request:initial-messages $opening $new) "" "" $history "" "")))))
      ($plain $plain))))
; A conversation is opened by what came before it, when there is something;
; every provider wants it to begin with a user message.
(= (turns:conversation $earlier $items)
   (let* (($aside (tools:set-aside)) ($opening (turns:opening $earlier $items)) ($form ((get-state &tools-model) $opening))
          ((MadeV1 $_f $known $made $told) (turns:made $form $items $opening)) ($new (list:drop (size-atom $known) $items))
          ((WalkedV1 $out $last $before) (turns:walk $new $made $new $made))
          ($done (list:take (- (size-atom $new) (size-atom $last)) $new)) ($sealed (append $known $done)) ($since (turns:tellings $done $told))
          ($_m (change-state! &turns-made (MadeV1 $form $sealed $before $since)))
          ($tellings (append (turns:tellings $last $since) (turns:aside-told $aside)))
          ($holds (if (and (== $aside ()) (turns:asked? $items)) (stands:holds-when-asked) (stands:holds-for)))
          ($_t (change-state! &turns-tellings (TellingsV1 $tellings $holds))))
     (list:reverse (turns:aside $aside $out))))
(= (turns:opening $earlier $items)
   (if (!= $earlier "") ((request:message "user" $earlier))
     (if (== $items ()) ()
       (case (car-atom $items)
         (((Did $of $call $name $note $result $command $kept "") ((request:message "user" "[earlier]\nThis is where your record begins.")))
          ($opens ()))))))
