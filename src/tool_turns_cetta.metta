; The conversation in a model's own form: its commands are tool calls, what came
; of them are tool results, and each answer goes back to the model that gave it
; word for word, with what it had thought.
;
; A model that reasons between its steps is given its earlier reasoning back
; only in this form. Without it every step starts from nothing: one model needed
; four times the words and the time for the same tasks. And an answer told in
; other words is read anew from the first changed one on, and can make the
; thoughts after it invalid. So:
;   - the commands whose arguments are declared (src/command_arity.metta) are
;     tools of their own; every other one goes through the tool named command,
;     written as it stands in the list;
;   - an answer's calls are read as the commands they name, and go the way of
;     every other command from there;
;   - the answer itself is kept with the step it led to (src/turn_frame_cetta.metta).
!(import! &self (library json))
!(import! &self (library str))
!(import! &self (library list))
!(import! &self (library llm))
!(import! &self ./src/command_arity.metta)
!(import! &self ./src/own_calls_cetta.metta)
!(import! &self ./src/request_context.metta)
!(import! &self ./src/skills_help.metta)
!(import! &self ./src/turn_frame_cetta.metta)

; The models that are spoken to in this form.
(= (tools:for? $model)
   (let $name (request:text $model) (or (str:starts-with $name "kimi:") (or (str:starts-with $name "deepseek:") (str:starts-with $name "claude-")))))
; The model of the turn being prepared, when it is one of them; the loop says it
; once. A coding session, a summary or another program of ours never is.
!(bind! &tools-model (new-state ""))
(= (tools:begin $model) (let $name (request:text $model) (tools:speak (if (tools:for? $model) $name ""))))
(= (tools:speak $name)
   (let* (($apart (str:starts-with $name "claude-")) ($_ (change-state! &request-note-apart $apart))) (change-state! &tools-model $name)))
(= (tools:on?) (!= (get-state &tools-model) ""))

; Whether a call for PURPOSE is made in this form: a turn is, and so is a question
; asked inside its conversation (context:inside).
!(bind! &tools-inside (new-state False))
(= (tools:asked? $purpose) (and (tools:on?) (or (== $purpose "turn") (get-state &tools-inside))))

; ------------------------------------------------------------- the tools offered
(= (tools:key $name) (str:join "_" (str:split " " $name)))
(= (tools:type $kind)
   (case $kind
     ((number "number") (count "integer") (spelled-number "integer") (quoted-number "integer")
      (parsed-number "integer") (python-int "integer") ($other "string"))))
(= (tools:text $name $value) (JsonPair $name (JsonString $value)))
(= (tools:property $spec)
   (let (TArgV1 $name $kind $about) (tools:spec $spec)
     (JsonPair (tools:key $name)
       (JsonObject (cons-atom (tools:text "type" (tools:type $kind))
         (if (== $kind list) ((tools:text "description" "a list in parentheses, such as (a b)"))
           (if (== $about "") () ((tools:text "description" $about)))))))))
(= (tools:spec $spec)
   (case $spec (((ArgV1 $name $kind) (TArgV1 $name $kind "")) ((ArgV1 $named $of $about) (TArgV1 $named $of $about)))))
(= (tools:spec-name $spec) (let (TArgV1 $name $kind $about) (tools:spec $spec) $name))
(= (tools:specs $name)
   (case (collapse (once (match &self (CommandArgumentsV1 $name $declared) (TSpecsV1 $declared))))
     ((((TSpecsV1 $specs)) $specs) ($none ()))))
; A help page says how to write the command first; a tool needs what follows.
(= (tools:about $name)
   (let $page (help:find-page $name (help:page-rows))
     (if (== $page "") (str:join "" ("The command " $name ", as in your list."))
       (let $lines (filter-atom (str:split "\n" $page) $line (not (str:starts-with $line "usage:"))) (str:trim (str:join "\n" $lines))))))
(= (tools:function $name $about $properties $required)
   (JsonObject ((tools:text "type" "function")
     (JsonPair "function" (JsonObject ((tools:text "name" $name) (tools:text "description" $about)
       (JsonPair "parameters" (JsonObject ((tools:text "type" "object") (JsonPair "properties" (JsonObject $properties))
         (JsonPair "required" (JsonArray $required)))))))))))
(= (tools:of-command $name)
   (let* (($specs (tools:specs $name)) ((ArityBoundsV1 $least $most) (arity:bounds $name)))
     (tools:function $name (tools:about $name) (map-atom $specs $spec (tools:property $spec))
       (map-atom (list:take $least $specs) $needed (let $key (tools:key (tools:spec-name $needed)) (JsonString $key))))))
(= (tools:named)
   (cons-atom "nop" (filter-atom (arity:names) $name (not (== (tools:specs $name) ())))))
!(bind! &tool-list (new-state ToolsUnbuiltV1))
(= (tools:list)
   (let $built (get-state &tool-list)
     (if (!= $built ToolsUnbuiltV1) $built
       (let* (($own (map-atom (tools:named) $name (tools:of-command $name)))
              ($other (tools:function "command" "Any other command of your list, written as it stands there."
                        ((JsonPair "text" (JsonObject ((tools:text "type" "string") (tools:text "description" "such as (goals) or (topic-select \"garden\")")))))
                        ((JsonString "text"))))
              ($all (JsonArray (append $own ($other)))) ($kept (change-state! &tool-list $all)))
         $all))))

!(bind! &tool-list-text (new-state ""))
(= (tools:list-text)
   (let $built (get-state &tool-list-text)
     (if (!= $built "") $built
       (let* (($list (tools:list)) ($text (json-stringify $list)) ($kept (change-state! &tool-list-text $text))) $text))))

; ------------------------------------------------- what the model called, in our words
(= (tools:value $kind $value)
   (case $value
     (((JsonNumber $digits) $digits)
      ((JsonBool $truth) (if $truth "true" "false"))
      ((JsonString $text)
        (if (== $kind text) (repr $text)
          (if (str:starts-with (str:trim $text) "(") (str:trim $text)
            (if (and (!= (tools:type $kind) "string") (== (get-type (catch (str:string->number $text))) Number)) $text (repr $text)))))
      ((JsonArray $items) (str:join "" ("(" (str:join " " (map-atom $items $item (tools:value any $item))) ")")))
      ($object (let $written (json-stringify $object) (repr $written))))))
(= (tools:given $pairs $key)
   (if (== $pairs ()) JsonNull
     (let (JsonPair $name $value) (car-atom $pairs) (if (== $name $key) $value (tools:given (cdr-atom $pairs) $key)))))
; The arguments in the order the command takes them. A name that is not the
; declared one stands for the next argument without a value; a gap before a
; given one takes the value the shorter command would, or is written as missing,
; for the argument check to name.
(= (tools:ordered $command $specs $pairs $strays)
   (if (== $specs ()) (map-atom $strays $stray (tools:value any $stray))
     (let* (((TArgV1 $name $kind $about) (tools:spec (car-atom $specs))) ($key (tools:key $name)) ($found (tools:given $pairs $key))
            (($value $left) (if (and (== $found JsonNull) (!= $strays ())) ((car-atom $strays) (cdr-atom $strays)) ($found $strays)))
            ($rest (tools:ordered $command (cdr-atom $specs) $pairs $left)))
       (if (== $value JsonNull) (if (== $rest ()) () (let $usual (tools:left-out $command $name) (cons-atom $usual $rest)))
         (let $written (tools:value $kind $value) (cons-atom $written $rest))))))
(= (tools:left-out $command $name)
   (case (collapse (once (match &self (ArgumentLeftOutV1 $command $name $value) $value))) ((($value) $value) ($none "missing"))))
(= (tools:strays $specs $pairs)
   (let $keys (map-atom $specs $spec (let $declared (tools:spec-name $spec) (tools:key $declared)))
     (filter-atom (map-atom $pairs $pair (let (JsonPair $name $value) $pair (if (is-alpha-member $name $keys) JsonNull $value)))
       $one (not (== $one JsonNull)))))
(= (tools:written $called $arguments)
   (let $name (own-calls:name $called)
     (case (catch (json-parse $arguments))
       (((JsonObject $pairs)
          (if (== $name "command") (tools:through $pairs $arguments)
            (let* (($specs (tools:specs $name)) ($strays (tools:strays $specs $pairs)) ($given (tools:ordered $name $specs $pairs $strays)))
              (str:join "" ("(" (str:join " " (cons-atom $name $given)) ")")))))
        ($unread (if (== (str:trim $arguments) "") (str:join "" ("(" $name ")"))
                   (str:join "" ("(" $name " " (repr $arguments) ")"))))))))
(= (tools:through $pairs $arguments)
   (case (tools:given $pairs "text")
     (((JsonString $text) $text) ($other $arguments))))
; An answer as text: what it said, and the commands it called, in order.
(= (tools:answer $said $calls)
   (if (== $calls ()) $said
     (let $written (map-atom $calls $call
              (let* (($function (json-object-get $call "function")) ((JsonString $name) (json-object-get $function "name"))
                     ((JsonString $arguments) (json-object-get $function "arguments")))
                (tools:written $name $arguments)))
       (str:join "" ($said "\n(" (str:join " " $written) ")")))))

; The answer to a call made in this form: what it said and what it called, as one
; text of ours. The answer itself, as RESULT has it, goes with the step that is
; recorded next.
(= (tools:answered $chat $result)
   (let* (($message (case (json-object-get (json-parse $chat) "choices") (((JsonArray ($first)) (json-object-get $first "message")) ($none (JsonObject ())))))
          ($calls (case (json-object-get $message "tool_calls") (((JsonArray $items) $items) ($no-call ()))))
          ($kept (tools:keep $result (map-atom $calls $call (json-object-get $call "id")))))
     (tools:answer (case (json-object-get $message "content") (((JsonString $words) $words) ($silent ""))) $calls)))
; An answer that was cut off cannot go back as it is. One that calls nothing
; leads to no step: it waits, with what had been told before it, for the next
; step and is kept with that.
(= (tools:keep $result $ids)
   (case (llm:v1:replay $result 0)
     (((llm:v1:ok $message)
        (let* (($whole (tools:with-thought $message)) ($aside (tools:set-aside)) ($model (get-state &tools-model)))
          (if (== $ids ())
            (let $now (turn:get "now" "")
              (turn:put "aside" (append $aside ((JsonObject ((tools:text "model" $model) (tools:text "now" $now) (JsonPair "message" $whole)))))))
            (turn:put "answer" (JsonObject ((tools:text "model" $model) (JsonPair "calls" (JsonArray $ids)) (JsonPair "message" $whole)
                                            (JsonPair "aside" (JsonArray $aside))))))))
      ($unfinished JsonNull))))
; The answers of this model that wait for a step.
(= (tools:set-aside)
   (let $model (get-state &tools-model) (filter-atom (turn:get "aside" ()) $one (== (json-object-get $one "model") (JsonString $model)))))
(= (tools:unheard)
   "[result]\nYou called no tool, so nothing was done, and nobody heard this. To speak to somebody, use a command that does; to wait, use rest.")
; Where thoughts are plain text, every answer says what was thought, if only
; that it was nothing.
(= (tools:with-thought $message)
   (case $message
     (((JsonObject $pairs)
        (if (or (== (json-object-get $message "content") JsonNull) (!= (json-object-get $message "reasoning_content") JsonNull)) $message
          (JsonObject (append $pairs ((tools:text "reasoning_content" ""))))))
      ($other $other))))

; ------------------------------------------------------- the conversation so far
(= (tools:call-id $answer $at) (str:join "" ("call-" (str:join "-" (str:split ":" $answer)) "-" (repr $at))))
; A recorded command as a call: its own tool with its arguments by name. One
; with an expression among them, or without a tool, goes through the tool named
; command with the words it was written in.
(= (tools:recorded $command $words)
   (case $command
     (((JsonArray $items)
        (if (== $items ()) (tools:as-command $words)
          (case (car-atom $items)
            (((JsonString $name)
               (let* (($specs (tools:specs $name)) ($given (cdr-atom $items)))
                 (if (and (and (or (== $name "nop") (!= $specs ())) (<= (size-atom $given) (size-atom $specs))) (tools:plain? $given))
                   (ToolCallV1 $name (JsonObject (tools:named-arguments $specs $given)))
                   (tools:as-command $words))))
             ($computed (tools:as-command $words))))))
      ($other (tools:as-command $words)))))
(= (tools:plain? $items)
   (== () (filter-atom $items $item (case $item (((JsonArray $inner) True) ((JsonObject $pairs) True) ($plain False))))))
(= (tools:as-command $words) (ToolCallV1 "command" (JsonObject ((tools:text "text" $words)))))
(= (tools:named-arguments $specs $items)
   (if (== $items ()) ()
     (let* ((($spec $specs-left) (decons-atom $specs)) (($item $items-left) (decons-atom $items))
            ($name (tools:spec-name $spec)) ($key (tools:key $name)) ($rest (tools:named-arguments $specs-left $items-left)))
       (cons-atom (JsonPair $key $item) $rest))))
(= (tools:call $id $command $words)
   (let* (((ToolCallV1 $name $arguments) (tools:recorded $command $words)) ($written (json-stringify $arguments)))
     (JsonObject ((tools:text "id" $id) (tools:text "type" "function")
       (JsonPair "function" (JsonObject ((tools:text "name" $name) (tools:text "arguments" $written))))))))
(= (tools:result $id $content) (tools:result-of (JsonString $id) $content))
(= (tools:result-of $id $content)
   (JsonObject ((tools:text "role" "tool") (JsonPair "tool_call_id" $id) (tools:text "content" $content))))
; An answer written from its commands.
(= (tools:message $thought $calls)
   (JsonObject ((tools:text "role" "assistant") (tools:text "content" "") (tools:text "reasoning_content" $thought) (JsonPair "tool_calls" (JsonArray $calls)))))
; The answer KEPT with a step, if it is this model's own, with those that waited
; for it: (OwnAnswerV1 MESSAGE IDS ASIDE).
(= (tools:own $kept)
   (case $kept
     (((JsonObject $pairs)
        (if (!= (json-object-get $kept "model") (JsonString (get-state &tools-model))) NotOwnV1
          (let* (((JsonArray $ids) (json-object-get $kept "calls")) ($message (json-object-get $kept "message"))
                 ($aside (case (json-object-get $kept "aside") (((JsonArray $waited) $waited) ($none ())))))
            (OwnAnswerV1 $message $ids $aside))))
      ($none NotOwnV1))))
