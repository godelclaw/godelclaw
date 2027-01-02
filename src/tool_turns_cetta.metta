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
;     every other command from there; what it says beside them is never one,
;     whatever it looks like;
;   - the answer itself is kept with the step it led to, and with it how many
;     commands each call held (src/turn_frame_cetta.metta).
!(import! &self (library json))
!(import! &self (library str))
!(import! &self (library list))
!(import! &self (library llm))
!(import! &self ./src/command_arity.metta)
!(import! &self ./src/model_menu_cetta.metta)
!(import! &self ./src/answer_reading_cetta.metta)
!(import! &self ./src/own_calls_cetta.metta)
!(import! &self ./src/request_context.metta)
!(import! &self ./src/skills_help.metta)
!(import! &self ./src/turn_frame_cetta.metta)

; The models that are spoken to in this form.
(= (tools:for? $model)
   (let $name (request:text $model)
     (or (or (model:local-tools? $name) (tools:openai? $name))
         (or (str:starts-with $name "kimi:") (or (str:starts-with $name "deepseek:") (str:starts-with $name "claude-"))))))
; OpenAI's, by API key or on a ChatGPT plan.
(= (tools:openai? $name) (or (str:starts-with $name "openai:") (str:starts-with $name "chatgpt:")))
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
   (let $lines (filter-atom (str:split "\n" (help:find-page $name (help:page-rows))) $line (not (str:starts-with $line "usage:")))
     (str:trim (str:join "\n" $lines))))
(= (tools:function $name $about $properties $required)
   (JsonObject ((tools:text "type" "function")
     (JsonPair "function" (JsonObject ((tools:text "name" $name) (tools:text "description" $about)
       (JsonPair "parameters" (JsonObject ((tools:text "type" "object") (JsonPair "properties" (JsonObject $properties))
         (JsonPair "required" (JsonArray $required)))))))))))
(= (tools:of-command $name)
   (let* (($specs (tools:specs $name)) ((ArityBoundsV1 $least $most) (arity:bounds $name)))
     (tools:function $name (tools:about $name) (map-atom $specs $spec (tools:property $spec))
       (map-atom (list:take $least $specs) $needed (let $key (tools:key (tools:spec-name $needed)) (JsonString $key))))))
(= (tools:legacy? $name) (is-alpha-member $name ("mail-send" "send-telegram-chat")))
(= (tools:named)
   (cons-atom "nop" (filter-atom (arity:names) $name
     (and (not (tools:legacy? $name)) (not (== (tools:specs $name) ()))))))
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
        (if (or (== $kind text) (== $kind words)) (repr $text)
          (if (tools:expression? $text) (str:trim $text)
            (if (and (!= (tools:type $kind) "string") (== (get-type (catch (str:string->number $text))) Number)) $text (repr $text)))))
      ((JsonArray $items) (str:join "" ("(" (str:join " " (map-atom $items $item (tools:value any $item))) ")")))
      ($object (let $written (json-stringify $object) (repr $written))))))
; One whole expression, as a list or a command given as an argument is.
(= (tools:expression? $text)
   (and (str:starts-with (str:trim $text) "(")
     (case (catch (sread (str:join "" ("(" $text ")")))) (((Error $call $why) False) ($read (== (size-atom $read) 1))))))
(= (tools:given $pairs $key)
   (if (== $pairs ()) JsonNull
     (let (JsonPair $name $value) (car-atom $pairs) (if (== $name $key) $value (tools:given (cdr-atom $pairs) $key)))))
; The arguments in the order the command takes them. A gap before a given one
; takes the value the shorter command would, or is written as missing, for the
; argument check to name.
(= (tools:ordered $command $specs $pairs)
   (if (== $specs ()) ()
     (let* (((TArgV1 $name $kind $about) (tools:spec (car-atom $specs))) ($key (tools:key $name)) ($value (tools:given $pairs $key))
            ($rest (tools:ordered $command (cdr-atom $specs) $pairs)))
       (if (== $value JsonNull) (if (== $rest ()) () (let $usual (tools:left-out $command $name) (cons-atom $usual $rest)))
         (let $written (tools:value $kind $value) (cons-atom $written $rest))))))
; A name the command does not have is understood where it can mean one argument
; only: the one needed that is missing, or else the one left. An argument that
; takes any words counts as left only when no other is. Anywhere else the call
; is refused and told what the command takes. So the order in which a model
; writes the names never decides anything.
(= (tools:placed $command $pairs)
   (let* (($specs (tools:specs $command)) ($keys (map-atom $specs $spec (let $declared (tools:spec-name $spec) (tools:key $declared))))
          ($given (filter-atom $pairs $pair
                    (let (JsonPair $name $value) $pair
                      (and (!= $value JsonNull)
                           (!= ($command $name $value) ("send" "place" (JsonString "")))))))
          ($strange (tools:strange $given $keys)))
     (if (and (== $command "send") (== (tools:given $given "message") JsonNull))
       (tools:refused "send needs a message")
     (if (== $strange ()) (tools:ordered $command $specs $given)
       (let* (((JsonPair $named $meant) (car-atom $strange))
              ($place (if (or (> (size-atom $strange) 1) (is-alpha-member $named $keys)) "" (tools:only-place $command $keys $given))))
         (if (!= $place "") (tools:ordered $command $specs (cons-atom (JsonPair $place $meant) $given))
           (if (and (== $specs ()) (== (size-atom $given) 1)) (let $alone (tools:value any $meant) ($alone))
             (tools:refused (tools:takes $command $keys $given)))))))))
; The given ones with a name the command does not have, or has only once.
(= (tools:strange $given $keys)
   (if (== $given ()) ()
     (let* (($pair (car-atom $given)) ((JsonPair $name $value) $pair) ($rest (tools:strange (cdr-atom $given) (filter-atom $keys $key (!= $key $name)))))
       (if (is-alpha-member $name $keys) $rest (cons-atom $pair $rest)))))
(= (tools:only-place $command $keys $given)
   (case (arity:bounds $command)
     (((ArityBoundsV1 $least $_)
       (let* (($free (filter-atom $keys $key (== (tools:given $given $key) JsonNull)))
              ($needed (filter-atom (list:take $least $keys) $key (is-alpha-member $key $free)))
              ($loose (tools:any-words $command)) ($firm (filter-atom $free $key (not (is-alpha-member $key $loose))))
              ($left (if (!= $needed ()) $needed (if (!= $firm ()) $firm $free))))
         (if (== (size-atom $left) 1) (car-atom $left) "")))
      ($unknown ""))))
(= (tools:any-words $command)
   (map-atom (filter-atom (tools:specs $command) $spec (let (TArgV1 $name $kind $about) (tools:spec $spec) (== $kind words)))
     $spec (let $declared (tools:spec-name $spec) (tools:key $declared))))
(= (tools:takes $command $keys $given)
   (let $names (str:join ", " (map-atom $given $pair (let (JsonPair $name $value) $pair $name)))
     (if (== $keys ()) (str:join "" ($command " has no names for its arguments (" $names "): write it as it stands in your list, with the tool named command"))
       (str:join "" ($command " takes " (str:join ", " $keys) ", each by its own name and once; this call had " $names)))))
; What stands in place of the arguments of a call that cannot be read: why. The
; argument check gives that as its result (cargs:refused, src/command_arguments.metta).
(= (tools:refused $why) (let $reason (str:join "" ("(refused " (repr $why) ")")) ($reason)))
(= (tools:left-out $command $name)
   (case (collapse (once (match &self (ArgumentLeftOutV1 $command $name $value) $value))) ((($value) $value) ($none "missing"))))
; Native send keeps message required. The two-argument text form names the place first.
(= (tools:command $name $given)
   (let $ordered (arity:text-order $name (size-atom $given) $given)
     (str:join "" ("(" (str:join " " (cons-atom $name $ordered)) ")"))))
; What a call asks for: (TEXT COUNT), the commands it holds as they are written,
; and how many. A tool of its own is one command; the tool named command has
; those that stand in its text.
(= (tools:written $called $arguments)
   (let $name (own-calls:name $called)
     (case (if (== (str:trim $arguments) "") (JsonObject ()) (catch (json-parse $arguments)))
       (((JsonObject $pairs)
          (if (!= $name "command") (let $given (tools:placed $name $pairs) ((tools:command $name $given) 1))
            (case (tools:given $pairs "text")
              (((JsonString $text) (tools:held $text))
               ($none ((tools:command $name (tools:refused "command takes text, the command as it stands in your list")) 1))))))
        ($unread ((tools:command $name (tools:refused (str:join "" ("the arguments of " $name " are no JSON object, so nothing of them could be read")))) 1))))))
; A misplaced marker or an unmatched delimiter left by the prefix reader
; must not expose a candidate command to recovery from prose.
!(bind! &answer-quoted (new-state (re:compile "(?s)\"(?:[^\"\\\\]++|\\\\.)*+\"")))
!(bind! &answer-marker (new-state (re:compile "[ΨΔ]⟨|\\A\\s*(?:⋄⟨|⟩)")))
(= (tools:program $text)
   (if (re:is-match (get-state &answer-marker) $text)
     (let $outside (re:replace-literal (get-state &answer-quoted) $text "")
       (if (re:is-match (get-state &answer-marker) $outside) (AnswerV1 "()" UnreadableMetadataV1) (answer:read $text)))
     (answer:read $text)))
(= (tools:held $text)
   (let* (($bare (str:trim $text)) ($list (if (str:starts-with $bare "(") $bare (str:join "" ("(" $bare ")")))) ((AnswerV1 $commands $words) (tools:program $list)))
     (case (catch (sread $commands))
       (((Error $call $why) ((tools:command "command" (tools:refused (str:concat "this could not be read (a quote inside a text needs a backslash before it): " $text))) 1))
        ($read ((str:byte-slice $commands 1 (- (str:byte-length $commands) 1)) (size-atom $read)))))))

; The answer to a call made in this form: the commands of its calls, in order, as
; one list. What it said beside them stands apart (tools:beside), and the answer
; itself, as RESULT has it, goes with the step that is recorded next.
(= (tools:answered $chat $result)
   (let* (($choice (case (json-object-get (json-parse $chat) "choices") (((JsonArray ($first)) $first) ($none (JsonObject ((JsonPair "message" (JsonObject ()))))))))
          ($message (json-object-get $choice "message"))
          ($calls (case (json-object-get $message "tool_calls") (((JsonArray $items) $items) ($no-call ()))))
          ($asks (map-atom $calls $call
             (let* (($function (json-object-get $call "function")) ((JsonString $name) (json-object-get $function "name"))
                    ((JsonString $arguments) (json-object-get $function "arguments"))) (tools:written $name $arguments))))
          ($said (case (json-object-get $message "content") (((JsonString $words) $words) ($silent ""))))
          (($card $beside) (tools:records $said))
          ($_ (turn:put "beside" $beside))
          ($cut (and (== (json-object-get $choice "finish_reason") (JsonString "length")) (tools:openai? (get-state &tools-model))))
          ($stands (if (and $cut (!= $calls ())) (tools:ended-text $result) $result))
          ($kept (tools:keep $stands (map-atom $calls $call (json-object-get $call "id")) (map-atom $asks $ask (let ($text $count) $ask (JsonNumber (repr $count)))) $card)))
     (str:join "" ("(" (str:join " " (map-atom $asks $ask (let ($text $count) $ask $text))) ")"))))
; Nothing beside those calls can run, so nothing there is refused: it is the
; records of the turn, and words around them. A record ends at the ⟩ that closes
; it, or at a further one on its line that closes nothing, for it may quote one.
; One left open ends where the next begins on a line of its own, at an empty
; line, or with the text.
(= (tools:pair $within)
   (str:join "" ("⟨(?:[^⟨⟩]" (if (== $within 0) "" (str:concat "|" (tools:pair (- $within 1)))) ")*⟩")))
!(bind! &answer-record (new-state (let $pair (tools:pair 3) (re:compile
   (str:join "" ("[ΔΨ⋄](?:" $pair "(?:(?:[^⟨⟩\\n]|" $pair ")*⟩)*|⟨(?:[^\\n]|\\n(?![ \\t]*(?:\\n|[ΔΨ⋄]⟨)))*)"))))))
(= (tools:records $text)
   (let (re:matches $found) (re:find-all (get-state &answer-record) $text)
     ((str:join "\n" (tools:each $text $found)) (re:replace-literal (get-state &answer-record) $text ""))))
(= (tools:each $text $found)
   (case $found
     ((LNil ())
      ((LCons (re:match $at $after $_) $rest)
        (let $others (tools:each $text $rest) (cons-atom (str:trim (str:byte-slice $text $at $after)) $others))))))

; In an answer whose commands stand in its text the records come first, and
; END advances only when an outer record closes. An unfinished record
; stays in the remainder for the misplaced-marker check above.
!(bind! &answer-brackets (new-state (re:compile "[ΔΨ⋄]?⟨|⟩")))
(= (tools:metadata-end $text $marks $end $depth)
   (case $marks
     ((LNil $end)
      ((LCons (re:match $at $after $_) $rest)
        (let $mark (str:byte-slice $text $at $after)
          (if (== $depth 0)
            (if (and (is-alpha-member $mark ("Δ⟨" "Ψ⟨" "⋄⟨")) (answer:blank? $text $end $at))
              (tools:metadata-end $text $rest $end 1) $end)
            (if (== $mark "⟩")
              (tools:metadata-end $text $rest (if (== $depth 1) $after $end) (- $depth 1))
              (tools:metadata-end $text $rest $end (+ $depth 1)))))))))
(= (tools:split-appraisal $text)
   (let* (((re:matches $marks) (re:find-all (get-state &answer-brackets) $text))
          ($end (tools:metadata-end $text $marks 0 0)))
     (if (== $end 0) ("" $text)
       ((str:trim (str:byte-slice $text 0 $end)) (str:byte-slice $text $end (str:byte-length $text))))))
(= (tools:beside) (answer:words (turn:get "beside" "")))
(= (tools:read $raw)
   (if (tools:on?)
     (let (AnswerV1 $commands $words) (answer:read $raw) (AnswerV1 $commands (tools:beside)))
     (case (answer:text $raw)
       ((AnswerNoTextV1 (AnswerV1 "()" ""))
        ($text (let* ((($card $commands) (tools:split-appraisal $text))
                      ($_ (if (== $card "") _ (turn:put "answer" (JsonObject ((tools:text "appraisal" $card)))))))
                 (tools:program $commands)))))))
; Only the explicitly shared appraisal travels with reconstructed calls.
; An original provider message, when available, still goes back verbatim.
(= (tools:card $kept)
   (case $kept
     (((JsonObject $pairs) (case (json-object-get $kept "appraisal") (((JsonString $text) $text) ($absent ""))))
      ($other ""))))
; An answer that was cut off cannot go back as it is. One that calls nothing
; leads to no step: it waits, with what had been told before it, for the next
; step and is kept with that. COMMANDS says how many each call holds.
(= (tools:keep $result $ids $commands $card)
   (case (llm:v1:replay $result 0)
     (((llm:v1:ok $message)
        (let* (($whole (tools:with-thought $message)) ($aside (tools:set-aside)) ($model (get-state &tools-model)))
          (if (== $ids ())
            (let $now (turn:get "now" "")
              (turn:put "aside" (append $aside ((JsonObject ((tools:text "model" $model) (tools:text "now" $now) (JsonPair "message" $whole)))))))
            (turn:put "answer" (JsonObject (append (if (== $card "") () ((tools:text "appraisal" $card)))
                                  ((tools:text "model" $model) (JsonPair "calls" (JsonArray $ids)) (JsonPair "commands" (JsonArray $commands)) (JsonPair "message" $whole)
                                            (JsonPair "aside" (JsonArray $aside)))))))))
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

; -------------------------------------------------- how OpenAI's models answer
; Every item of such an answer says whether it is finished. So of one that was
; broken off, what is finished stands: its calls run and it goes back, as Codex
; has it (codex-rs/core/src/session/turn.rs). A thought that led to nothing does
; not: the API refuses one without the item that followed it.
(= (tools:finished $items)
   (if (== $items ()) ()
     (let* ((($item $others) (decons-atom $items)) ($status (json-object-get $item "status")))
       (if (is-alpha-member $status ((JsonString "in_progress") (JsonString "incomplete"))) ()
         (let $rest (tools:finished $others)
           (if (and (== $rest ()) (== (json-object-get $item "type") (JsonString "reasoning"))) () (cons-atom $item $rest)))))))
; An answer is read whole or not at all, and not at all where the arguments of a
; call are no JSON object. So it is read with none in their place, and then says
; again what it said: that call is told so (tools:written), and the others run.
(= (tools:readable $item)
   (if (== (json-object-get $item "type") (JsonString "function_call"))
     (case (json-object-get $item "arguments")
       (((JsonString $text) (case (llm:v1:parse $text) (((JsonObject $pairs) $item) ($other (llm:v1:with $item "arguments" (JsonString "{}"))))))
        ($no-text $item)))
     $item))
; RESULT, read from ITEMS, in their own words. What it refuses is said like the
; rest: the calls beside it are the model's own as well. Wherever it was broken
; off, it ends there; only that it ran out of length is told ([now]).
(= (tools:as-said $result $items)
   (let* (((JsonArray $read) (json-object-get $result "items")) ($each (tools:each-as-said $read $items))
          ($response (json-object-get $result "native")) ($whole (llm:v1:with $response "output" (JsonArray $items)))
          ($again (llm:v1:with $result "items" (JsonArray $each))) ($said (llm:v1:with $again "native" $whole))
          ($ending (json-object-get $result "termination")))
     (if (and (== (json-object-get $ending "raw") (JsonString "incomplete")) (!= (json-object-get $ending "normalized") (JsonString "length")))
       (tools:ended $said) $said)))
(= (tools:each-as-said $read $items)
   (if (== $read ()) ()
     (let* ((($one $read-left) (decons-atom $read)) (($item $items-left) (decons-atom $items)) ($rest (tools:each-as-said $read-left $items-left))
            ($said (case (json-object-get $one "kind")
                     (((JsonString "tool-call") (let* (($arguments (json-object-get $item "arguments")) ($call (llm:v1:with $one "arguments" $arguments))) (llm:v1:with $call "native" $item)))
                      ((JsonString "message") (let* (((JsonArray $parts) (json-object-get $one "parts")) ($words (map-atom $parts $part (tools:as-words $part)))) (llm:v1:with $one "parts" (JsonArray $words))))
                      ($other $one)))))
       (cons-atom $said $rest))))
(= (tools:as-words $part) (if (== (json-object-get $part "kind") (JsonString "refusal")) (llm:v1:with $part "kind" (JsonString "text")) $part))
(= (tools:ended $result)
   (let* (($ending (json-object-get $result "termination")) ($here (llm:v1:with $ending "normalized" (JsonString "stop")))) (llm:v1:with $result "termination" $here)))
(= (tools:ended-text $text) (let* (($result (llm:v1:parse $text)) ($ended (tools:ended $result))) (llm:v1:render $ended)))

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
                 (if (and (and (and (not (tools:legacy? $name)) (or (== $name "nop") (!= $specs ()))) (<= (size-atom $given) (size-atom $specs))) (tools:plain? $given))
                   (ToolCallV1 $name (JsonObject (tools:named-arguments $specs (arity:text-order $name (size-atom $given) $given))))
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
(= (tools:message $thought $calls) (tools:message $thought $calls ""))
(= (tools:message $thought $calls $card)
   (JsonObject ((tools:text "role" "assistant") (tools:text "content" $card) (tools:text "reasoning_content" $thought) (JsonPair "tool_calls" (JsonArray $calls)))))
; The answer KEPT with a step, if it is this model's own, with those that waited
; for it: (OwnAnswerV1 MESSAGE CALLS ASIDE), each call as (HoldsV1 ID COUNT).
(= (tools:own $kept)
   (case $kept
     (((JsonObject $pairs)
        (if (!= (json-object-get $kept "model") (JsonString (get-state &tools-model))) NotOwnV1
          (let* (((JsonArray $ids) (json-object-get $kept "calls")) ($message (json-object-get $kept "message"))
                 ($aside (case (json-object-get $kept "aside") (((JsonArray $waited) $waited) ($none ())))))
            (OwnAnswerV1 $message (tools:holds $ids (json-object-get $kept "commands")) $aside))))
      ($none NotOwnV1))))
; What a step takes in this form beside its record, in bytes, where a conversation
; is measured (task:pair-size). KEPT is what is kept with it of its answer. Of a step
; told anew that is a call and its result, whose identities and frames take about 200
; bytes, and the card of its answer or a bare thought. Of an answer of the model's own
; it is all but the words of its calls, which the records of its commands hold, and
; less the 200 that each further command of it counts.
(= (tools:size $kept)
   (if (not (tools:on?)) 0
     (case (tools:own $kept)
       (((OwnAnswerV1 $message $calls $aside)
          (let $others (foldl-atom $calls -1 $sum $call (let (HoldsV1 $id $count) $call (+ $sum (if (== $count (tools:all-left)) 1 $count))))
            (- (str:byte-length (json-stringify $kept)) (+ (tools:words-of $message) (* 200 $others)))))
        ($other (+ 200 (str:byte-length (case $kept (((JsonString $thought) $thought) ($none (tools:card $kept)))))))))))
; What the calls of MESSAGE say, in bytes, wherever its provider writes it.
(= (tools:words-of $message)
   (let* (($calls (tools:listed $message "tool_calls")) ($blocks (tools:listed (json-object-get $message "native_content") "value"))
          ($items (tools:listed (json-object-get $message "native_items") "value"))
          ($said (append (map-atom $calls $call (json-object-get (json-object-get $call "function") "arguments"))
                         (append (map-atom $blocks $block (json-object-get $block "input")) (map-atom $items $item (json-object-get $item "arguments"))))))
     (foldl-atom $said 0 $sum $words
       (+ $sum (case $words ((JsonNull 0) ((JsonString $text) (str:byte-length $text)) ($object (str:byte-length (json-stringify $object)))))))))
(= (tools:listed $holder $key) (case (json-object-get $holder $key) (((JsonArray $items) $items) ($none ()))))
; Answers kept before 2026-12-19 do not say how many commands a call held: each
; counts as one, and the last as all that are left.
(= (tools:all-left) 1000000)
(= (tools:holds $ids $counts)
   (if (== $ids ()) ()
     (let* ((($id $others) (decons-atom $ids))
            (($count $left) (case $counts (((JsonArray $numbers) (let* ((((JsonNumber $digits) $rest) (decons-atom $numbers)) ($number (str:string->number $digits))) ($number (JsonArray $rest))))
                                           ($unknown ((if (== $others ()) (tools:all-left) 1) $unknown)))))
            ($tail (tools:holds $others $left)))
       (cons-atom (HoldsV1 $id $count) $tail))))
