; The conversation in a model's own form: its commands as tool calls, and its
; answers as it gave them (src/tool_turns_cetta.metta).
!(import! &self ../native_test_support.metta)
!(import! &self ../../src/task_context_views.metta)
!(import! &self ../../src/provider_request_cetta.metta)
!(import! &self ../../src/llm_boundary.metta)

(= (tt:object $text) (json-parse $text))
(= (tt:at $object $keys) (if (== $keys ()) $object (let $inner (json-object-get $object (car-atom $keys)) (tt:at $inner (cdr-atom $keys)))))

!(nt:require only-a-model-that-takes-its-thoughts-back-gets-the-form
   (== (map-atom ("deepseek:deepseek-flash" deepseek:deepseek-v4-pro "kimi:k3.1-pro" "claude-opus-5-5" "chatgpt:gpt-5.5") $model (tools:for? $model))
       (True True True True False)))

; ------------------------------------------------------------- the tools offered
!(nt:require a-command-is-a-tool-with-its-arguments-by-name
   (let* (($tool (tools:of-command "shell")) ($takes (tt:at $tool ("function" "parameters"))))
     (and (== (tt:at $tool ("function" "name")) (JsonString "shell"))
     (and (== (tt:at $takes ("properties" "command" "type")) (JsonString "string"))
     (and (== (tt:at $takes ("properties" "timeout" "type")) (JsonString "integer"))
          (== (tt:at $takes ("required")) (JsonArray ((JsonString "command")))))))))
!(nt:require an-about-text-tells-what-a-tool-does-not-how-a-command-is-written
   (== () (filter-atom (tools:named) $name (let (JsonString $about) (tt:at (tools:of-command $name) ("function" "description"))
       (or (== $about "") (nt:contains $about "usage:"))))))
!(nt:require the-rest-go-through-one-tool
   (let* (((JsonArray $tools) (tools:list)) ($names (map-atom $tools $tool (tt:at $tool ("function" "name")))))
     (and (== (last $names) (JsonString "command"))
     (and (== (size-atom (unique-atom $names)) (size-atom $names))
          (and (is-alpha-member (JsonString "rest") $names) (not (is-alpha-member (JsonString "goals") $names)))))))

; ------------------------------------------------- what the model called, in our words
(= (tt:writes $name $arguments $command) (let $got (tools:written $name $arguments) (if (== $got $command) True (let $_ (println! (WROTE $got)) False))))
!(nt:require a-call-is-written-as-its-command
   (and (tt:writes "shell" "{\"command\": \"echo \\\"a\\\" (b) \\\\ c\", \"timeout\": 60}" "(shell \"echo \\\"a\\\" (b) \\\\ c\" 60)")
   (and (tt:writes "nop" "{}" "(nop)")
   (and (tt:writes "nop" "" "(nop)")
   (and (tt:writes "command" "{\"text\": \"(topic-select \\\"garden\\\")\"}" "(topic-select \"garden\")")
        (tt:writes "memory-node" "{\"id\": \"a\", \"kind\": \"b\", \"title\": \"t\", \"text\": \"x\", \"children\": [\"c\", \"d\"]}" "(memory-node \"a\" \"b\" \"t\" \"x\" (\"c\" \"d\"))"))))))
!(nt:require names-a-model-makes-up-are-met-halfway
   (and (tt:writes "read_file" "{\"path\": \"/a b\"}" "(read-file \"/a b\")")
        (tt:writes "shell" "{\"command\": \"ls\", \"seconds\": \"60\"}" "(shell \"ls\" 60)")))
!(nt:require a-command-may-wait-for-the-end-of-a-rest
   (and (tt:writes "rest" "{\"duration\": 60, \"intention\": \"(shell \\\"date\\\")\"}" "(rest 60 (shell \"date\"))")
        (tt:writes "rest" "{\"duration\": 60, \"intention\": \"until the build ends\"}" "(rest 60 \"until the build ends\")")))
!(nt:require a-gap-takes-the-value-the-shorter-command-would
   (and (tt:writes "rest" "{\"intention\": \"until the next message\"}" "(rest 0 \"until the next message\")")
   (and (tt:writes "read-lines" "{\"path\": \"a\", \"count\": 5}" "(read-lines \"a\" 1 5)")
        (tt:writes "ls-tree" "{\"dir\": \"a\", \"offset\": 1000}" "(ls-tree \"a\" 2 1000 1000)"))))
!(nt:require a-gap-is-left-for-the-argument-check-to-name
   (tt:writes "query" "{\"phrase\": \"x\", \"selector\": \"similarity\"}" "(query \"x\" missing \"similarity\")"))
; The form itself serves any provider, whichever models it is used for.
(= (tt:speak $model) (tools:speak $model))
; A provider's answer, read as the model call reads it: (commands, what is kept).
(= (tt:gave $protocol $body)
   (let* (((llm:v1:ok $decoded) (llm:v1:decode $protocol $body)) ($result (llm:v1:render $decoded)) ((llm:v1:ok $projected) (llm:v1:project-chat $result 0)) ($chat (llm:v1:render $projected))
          ($_ (turn:put "answer" JsonNull)) ($text (tools:answered $chat $result)))
     ($text (turn:get "answer" JsonNull))))
(= (tt:deepseek) "{\"id\":\"r1\",\"object\":\"chat.completion\",\"model\":\"deepseek-flash\",\"choices\":[{\"index\":0,\"finish_reason\":\"tool_calls\",\"message\":{\"role\":\"assistant\",\"content\":\"Looking at (2,1).\",\"reasoning_content\":\"I am at (2,1).\",\"tool_calls\":[{\"id\":\"call_00_aB\",\"type\":\"function\",\"function\":{\"name\":\"shell\",\"arguments\":\"{\\\"timeout\\\": 60, \\\"command\\\": \\\"ls\\\"}\"}},{\"id\":\"call_01_cD\",\"type\":\"function\",\"function\":{\"name\":\"nop\",\"arguments\":\"{}\"}}]}}],\"usage\":{\"prompt_tokens\":1,\"completion_tokens\":1}}")
(= (tt:claude) "{\"id\":\"msg_1\",\"type\":\"message\",\"role\":\"assistant\",\"model\":\"claude-opus-5-5\",\"stop_reason\":\"tool_use\",\"content\":[{\"type\":\"thinking\",\"thinking\":\"\",\"signature\":\"SIG/one==\"},{\"type\":\"text\",\"text\":\" Looking. \"},{\"type\":\"thinking\",\"thinking\":\"\",\"signature\":\"SIG/two==\"},{\"type\":\"tool_use\",\"id\":\"toolu_9\",\"name\":\"shell\",\"input\":{\"timeout\":60,\"command\":\"ls\"}}],\"usage\":{\"input_tokens\":1,\"output_tokens\":1}}")
!(nt:require what-was-said-and-called-is-one-answer
   (let* (($_ (tools:begin "deepseek:deepseek-flash")) (($text $kept) (tt:gave "chat-completions" (tt:deepseek))))
     (and (== $text "Looking at (2,1).\n((shell \"ls\" 60) (nop))")
     (and (== (json-object-get $kept "calls") (JsonArray ((JsonString "call_00_aB") (JsonString "call_01_cD"))))
          (== (tt:at $kept ("message" "reasoning_content")) (JsonString "I am at (2,1)."))))))
!(nt:require an-answer-cut-short-is-not-kept
   (let ($text $kept) (tt:gave "chat-completions" (str:join "\"finish_reason\":\"length\"" (str:split "\"finish_reason\":\"tool_calls\"" (tt:deepseek))))
     (and (== $text "Looking at (2,1).\n((shell \"ls\" 60) (nop))") (== $kept JsonNull))))
!(nt:require the-answer-is-kept-with-its-first-command-only
   (let* (($_ (tt:gave "chat-completions" (tt:deepseek))) ($kept (turn:get "answer" JsonNull)) ($_ (turn:put "now" "[now]\nFriday.")))
     (== ((turn:step-pairs 1) (turn:step-pairs 0) (turn:step-pairs 0))
         (() ((JsonPair "now" (JsonString "[now]\nFriday.")) (JsonPair "answer" $kept)) ()))))

; ------------------------------------------------------------- the conversation
(= (tt:row $id $command $call $result $thought)
   (JsonObject (append ((JsonPair "id" (JsonString $id)) (JsonPair "command" (tt:object $command)) (JsonPair "call" (JsonString $call))
     (JsonPair "result" (JsonString $result)) (JsonPair "disposition" (JsonString "returned")) (JsonPair "at" (JsonString "2026-12-18 14:00")))
     (if (== $thought "") () ((JsonPair "thought" (JsonString $thought)))))))
(= (tt:rows)
   ((tt:row "e:7:0" "[\"shell\",\"ls\",60]" "(shell \"ls\" 60)" "a\nb" "I look first.")
    (tt:row "e:7:1" "[\"goals\"]" "(goals)" "none yet" "")
    (tt:row "e:8:0" "[\"rest\",60,[\"quote\",[\"nop\"]]]" "(rest 60 (quote (nop)))" "(RESTING 60)" "")))
(= (tt:conversation)
   (let (RenderedStepsV1 $items $carried) (task:items-carried (new-space) (tt:rows)) (turns:conversation "[earlier]\nWe began." $items)))
(= (tt:roles $messages) (map-atom $messages $message (let (JsonString $role) (json-object-get $message "role") $role)))
!(nt:require without-the-form-the-conversation-stays-as-it-was
   (let* (($_ (tools:begin "syn:large:text")) ($messages (tt:conversation)))
     (and (== (tt:roles $messages) ("user" "assistant" "user" "assistant" "user"))
          (== (json-object-get (index-atom $messages 1) "content") (JsonString "((shell \"ls\" 60) (goals))")))))
!(nt:require every-call-has-its-result-and-the-thought-stands-beside-it
   (let* (($_ (tools:begin "deepseek:deepseek-flash")) ($messages (tt:conversation)) ($step (index-atom $messages 1))
          ((JsonArray ($ls $goals)) (json-object-get $step "tool_calls")))
     (and (== (tt:roles $messages) ("user" "assistant" "tool" "tool" "assistant" "tool"))
     (and (== (json-object-get $step "reasoning_content") (JsonString "I look first."))
     (and (== ((tt:at $ls ("function" "name")) (tt:at $ls ("function" "arguments"))) ((JsonString "shell") (JsonString "{\"command\":\"ls\",\"timeout\":60}")))
     (and (== ((tt:at $goals ("function" "name")) (tt:at $goals ("function" "arguments"))) ((JsonString "command") (JsonString "{\"text\":\"(goals)\"}")))
     (and (== (tt:at $ls ("id")) (json-object-get (index-atom $messages 2) "tool_call_id"))
     (and (== (tt:at $goals ("id")) (json-object-get (index-atom $messages 3) "tool_call_id"))
          (== (json-object-get (index-atom $messages 2) "content") (JsonString "[result, 2026-12-18 14:00]\na\nb"))))))))))
!(nt:require an-expression-keeps-the-words-it-was-written-in
   (let* (($messages (tt:conversation)) ((JsonArray ($rest)) (json-object-get (index-atom $messages 4) "tool_calls")))
     (== (tt:at $rest ("function" "arguments")) (JsonString "{\"text\":\"(rest 60 (quote (nop)))\"}"))))

; ------------------------------------------------------- the request it becomes
(= (tt:base) (RoleContext (coding-message-list (coding-message system "Who you are.") (coding-message-list (coding-message user "[now]\nFriday.") coding-messages-empty)) "" "" () "" ""))
(= (tt:request $items) (let $turns (turns:conversation "[earlier]\nWe began." $items) (request:render (request:converse (tt:base) $turns))))
(= (tt:items $rows) (let (RenderedStepsV1 $items $carried) (task:items-carried (new-space) $rows) $items))
!(nt:require how-things-stand-closes-the-last-result
   (let* (((JsonArray $messages) (json-object-get (tt:object (tt:request (tt:items (tt:rows)))) "messages")) ($last (last $messages)))
     (and (== (json-object-get $last "role") (JsonString "tool")) (== (json-object-get $last "content") (JsonString "[result, 2026-12-18 14:00]\nresting\n\n[now]\nFriday.")))))
; The body that goes to a provider, for steps whose first row KEEPS an answer.
(= (tt:provider $protocol) (if (== $protocol "anthropic") "anthropic" "deepseek"))
(= (tt:body $protocol $model $rows)
   (case (preq:prepare-command $protocol $model 1000 "high" (tt:request (tt:items $rows)) (json-parse (tools:list-text)) "5m")
     (((PreparedProviderCommandV1 $request $encoding $cache $profile)
        (case (preq:encode $protocol $encoding $request)
          (((llm:v1:ok (llm:v1:wire $path $body))
             (let (PreparedProviderWireV1 $wire $active $name $layout) (preq:wire $body (tt:provider $protocol) $protocol "tools" False False $cache) (tt:object $wire)))
           ($other (let $_ (println! (ENCODED $other)) (JsonObject ()))))))
      ($refused (let $_ (println! (PREPARED $refused)) (JsonObject ()))))))
(= (tt:kept-row $kept $id $command $call $result)
   (let (JsonObject $pairs) (tt:row $id $command $call $result "") (JsonObject (append $pairs ((JsonPair "answer" $kept))))))
(= (tt:step $kept)
   ((tt:kept-row $kept "e:7:0" "[\"shell\",\"ls\",60]" "(shell \"ls\" 60)" "a\nb") (tt:row "e:7:1" "[\"nop\"]" "(nop)" "idle" "")))
(= (tt:messages $body) (let (JsonArray $messages) (json-object-get $body "messages") $messages))
!(nt:require an-answer-goes-back-word-for-word-with-a-result-for-each-call
   (let* (($_ (tools:begin "deepseek:deepseek-flash")) (($text $kept) (tt:gave "chat-completions" (tt:deepseek)))
          ($body (tt:body "chat-completions" "deepseek-flash" (tt:step $kept))) ($messages (tt:messages $body))
          ($gave (json-object-get (index-atom (let (JsonArray $choices) (json-object-get (tt:object (tt:deepseek)) "choices") $choices) 0) "message")))
     (and (== (json-stringify (index-atom $messages 2)) (json-stringify $gave))
     (and (== (json-object-get (index-atom $messages 3) "tool_call_id") (JsonString "call_00_aB"))
     (and (== (json-object-get (index-atom $messages 4) "tool_call_id") (JsonString "call_01_cD"))
     (and (== (json-object-get (index-atom $messages 3) "content") (JsonString "[result, 2026-12-18 14:00]\na\nb"))
          (== (json-object-get $body "tools") (tools:list))))))))
!(nt:require so-does-one-with-signed-thoughts
   (let* (($_ (tt:speak "claude-opus-5-5")) (($text $kept) (tt:gave "anthropic" (tt:claude)))
          ($body (tt:body "anthropic" "claude-opus-5-5" ((tt:kept-row $kept "e:7:0" "[\"shell\",\"ls\",60]" "(shell \"ls\" 60)" "a")))) ($messages (tt:messages $body))
          ((JsonArray ($result)) (json-object-get (index-atom $messages 2) "content")) ($note (last $messages)))
     (and (== $text " Looking. \n((shell \"ls\" 60))")
     (and (== (json-stringify (json-object-get (index-atom $messages 1) "content")) (json-stringify (json-object-get (tt:object (tt:claude)) "content")))
     (and (== (json-object-get $result "tool_use_id") (JsonString "toolu_9"))
     ; What a tool gave and what the program says of the moment stand apart, and
     ; the end of the turn is marked for the next request.
     (and (== (json-object-get $result "content") (JsonString "[result, 2026-12-18 14:00]\na"))
     (and (!= (json-object-get $result "cache_control") JsonNull)
          (== $note (JsonObject ((JsonPair "role" (JsonString "system")) (JsonPair "content" (JsonString "[now]\nFriday."))))))))))))
!(nt:require another-models-answer-is-written-from-its-commands
   (let* (($_ (tt:speak "claude-opus-5-5")) (($text $theirs) (tt:gave "anthropic" (tt:claude))) ($_ (tools:begin "deepseek:deepseek-flash"))
          ($messages (tt:messages (tt:body "chat-completions" "deepseek-flash" (tt:step $theirs)))) ($step (index-atom $messages 2)))
     (and (== (json-object-get $step "reasoning_content") (JsonString ""))
          (let (JsonArray $calls) (json-object-get $step "tool_calls") (== (map-atom $calls $call (tt:at $call ("function" "name"))) ((JsonString "shell") (JsonString "nop")))))))
; An answer of words alone leads to no step. It stands in the conversation all
; the same, so that the next answer is not the same again, and goes with the step
; that follows.
(= (tt:words) "{\"id\":\"r2\",\"object\":\"chat.completion\",\"model\":\"deepseek-flash\",\"choices\":[{\"index\":0,\"finish_reason\":\"stop\",\"message\":{\"role\":\"assistant\",\"content\":\"I wait for you.\",\"reasoning_content\":\"Nothing to do.\"}}],\"usage\":{\"prompt_tokens\":1,\"completion_tokens\":1}}")
(= (tt:claude-words) "{\"id\":\"msg_2\",\"type\":\"message\",\"role\":\"assistant\",\"model\":\"claude-opus-5-5\",\"stop_reason\":\"end_turn\",\"content\":[{\"type\":\"thinking\",\"thinking\":\"\",\"signature\":\"SIG/three==\"},{\"type\":\"text\",\"text\":\"Done. \"}],\"usage\":{\"input_tokens\":1,\"output_tokens\":1}}")
(= (tt:unmarked $messages) (map-atom $messages $message (str:join "" (str:split ", \"cache_control\": {\"type\": \"ephemeral\"}" (preq:render $message)))))
(= (tt:text-of $message) (let (JsonString $said) (json-object-get $message "content") $said))
(= (tt:speaks $model $protocol $wire-model $answer $words)
   (let* (($_ (tt:speak $model)) ($_ (turn:put "aside" ())) (($text $kept) (tt:gave $protocol $answer)) ($steps (tt:step $kept))
          ($_ (turn:put "now" "[now]\nThursday.")) (($said $none) (tt:gave $protocol $words))
          ($waiting (tt:messages (tt:body $protocol $wire-model $steps)))
          (($again $next) (tt:gave $protocol $answer)) ($_ (turn:put "now" "[now]\nFriday.")) ($pairs (turn:step-pairs 0))
          ((JsonObject $row) (tt:row "e:8:0" "[\"shell\",\"ls\",60]" "(shell \"ls\" 60)" "c" ""))
          ($after (tt:messages (tt:body $protocol $wire-model (append $steps ((JsonObject (append $row $pairs)) (tt:row "e:8:1" "[\"nop\"]" "(nop)" "idle" "")))))))
     ($said $none $waiting $after)))
!(nt:require words-without-a-call-are-heard-back-and-kept
   (let* ((($said $none $waiting $after) (tt:speaks "deepseek:deepseek-flash" "chat-completions" "deepseek-flash" (tt:deepseek) (tt:words))) ($end (last $waiting)) ($own (index-atom $waiting (- (size-atom $waiting) 2))))
     (and (and (== $said "I wait for you.") (== $none JsonNull))
     (and (and (== (json-object-get $own "content") (JsonString "I wait for you.")) (== (json-object-get $own "reasoning_content") (JsonString "Nothing to do.")))
     (and (== (tt:text-of $end) (str:concat (tools:unheard) "\n\n[now]\nFriday."))
     (and (str:ends-with (tt:text-of (index-atom $waiting (- (size-atom $waiting) 3))) "idle\n\n[now]\nThursday.")
     (and (== (list:take (size-atom $waiting) $after) $waiting) (== (turn:get "aside" ()) ()))))))))
!(nt:require so-they-are-with-signed-thoughts
   (let* ((($said $none $waiting $after) (tt:speaks "claude-opus-5-5" "anthropic" "claude-opus-5-5" (tt:claude) (tt:claude-words))))
     (and (== $said "Done. ") (== (tt:unmarked (list:take (size-atom $waiting) $after)) (tt:unmarked $waiting)))))
; A call can hold several commands, or none that ran.
(= (tt:shown $ids $group) (map-atom (list:reverse (turns:results $ids $group ())) $message (let (JsonString $said) (json-object-get $message "content") $said)))
!(nt:require calls-and-commands-need-not-be-as-many
   (let* (($did (tt:items (tt:step JsonNull))) ($one (tt:shown ((JsonString "a")) $did)) ($three (tt:shown ((JsonString "a") (JsonString "b") (JsonString "c")) $did)))
     (and (== $one ("[result 1 of 2: shell, 2026-12-18 14:00]\na\nb\n\n[result 2 of 2: nop, 2026-12-18 14:00]\nidle"))
          (== $three ("[result, 2026-12-18 14:00]\na\nb" "[result, 2026-12-18 14:00]\nidle" "[result]\nNothing came of this call: it did not run.")))))
!(nt:require a-call-without-its-parts-is-refused
   (== (map-atom ("{\"role\":\"assistant\",\"content\":\"\",\"reasoning_content\":\"\",\"tool_calls\":[]}" "{\"role\":\"tool\",\"content\":\"x\"}" "{\"role\":\"assistant\",\"reasoning_content\":\"x\"}" "{\"role\":\"user\",\"tool_calls\":[{}]}")
          $message (preq:role-items? ((preq:parse $message)))) (False False False False)))
!(let* (($_ (tools:begin "syn:large:text")) ($_ (nt:all-ran 23))) (println! UNIT_TOOL_TURNS_OK))
