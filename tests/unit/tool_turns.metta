; The conversation in a model's own form: its commands as tool calls, and its
; answers as it gave them (src/tool_turns_cetta.metta).
!(import! &self ../native_test_support.metta)
!(import! &self ../../src/task_context_views.metta)
!(import! &self ../../src/provider_request_cetta.metta)
!(import! &self ../../src/llm_boundary.metta)
!(import! &self ../../src/provider_host_cetta.metta)

(= (tt:object $text) (json-parse $text))
(= (tt:at $object $keys) (if (== $keys ()) $object (let $inner (json-object-get $object (car-atom $keys)) (tt:at $inner (cdr-atom $keys)))))

!(nt:require only-a-model-that-takes-its-thoughts-back-gets-the-form
   (== (map-atom ("deepseek:deepseek-flash" deepseek:deepseek-v4-pro "kimi:k3.1-pro" "claude-opus-5-5" "chatgpt:gpt-5.5" "openai:gpt-5.5" "syn:large:text") $model (tools:for? $model))
       (True True True True True True False)))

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
(= (tt:writes $name $arguments $command) (let ($got $count) (tools:written $name $arguments) (if (== $got $command) True (let $_ (println! (WROTE $got)) False))))
!(nt:require sending-and-replaying-keep-the-address-and-body
   (and (tt:writes "send" "{\"place\":\"mail:peer\",\"message\":\"body\"}" "(send \"mail:peer\" \"body\")")
     (case (tools:recorded (tt:object "[\"send\",\"mail:peer\",\"body\"]") "")
       (((ToolCallV1 "send" $args) (and (== (json-object-get $args "place") (JsonString "mail:peer"))
                                      (== (json-object-get $args "message") (JsonString "body"))))
        ($other False)))))
!(nt:require a-destination-cannot-substitute-for-a-message
   (tt:writes "send" "{\"place\":\"terminal\"}" "(send (refused \"send needs a message\"))"))
!(nt:require an-empty-optional-place-is-the-ordinary-reply
   (tt:writes "send" "{\"message\":\"body\",\"place\":\"\"}" "(send \"body\")"))
!(nt:require an-address-alone-is-never-inferred-to-be-a-message
   (tt:writes "send" "{\"to\":\"mail:peer\"}" "(send (refused \"send needs a message\"))"))
!(nt:require historical-tools-replay-as-commands
   (case (tools:recorded (tt:object "[\"mail-send\",\"a\",\"b\"]") "(mail-send \"a\" \"b\")")
     (((ToolCallV1 "command" $object) (== (json-object-get $object "text") (JsonString "(mail-send \"a\" \"b\")")))
      ($other False))))
!(nt:require a-watch-keeps-its-optional-route
   (tt:writes "watch" "{\"command\":\"cmd\",\"place\":\"reply\",\"name\":\"news\"}" "(watch \"news\" \"cmd\" \"reply\")"))
; Even a tool absent from the menu needs an answer. One unknown key
; used to drop the whole turn while looking up an arity it did not have.
!(nt:require an-unknown-call-reaches-command-validation
   (tt:writes "missing-tool" "{\"key\":\"sample\"}" "(missing-tool \"sample\")"))
!(nt:require change-a-blocker-without-rewriting-the-note
   (and (tt:writes "goal-edit" "{\"name\":\"review\",\"blocked-by\":\"draft\"}" "(goal-edit \"review\" () \"draft\")")
        (tt:writes "goal-edit" "{\"note\":\"(pins for this)\",\"name\":\"review\"}" "(goal-edit \"review\" \"(pins for this)\")")))

!(nt:require a-call-is-written-as-its-command
   (and (tt:writes "shell" "{\"command\": \"echo \\\"a\\\" (b) \\\\ c\", \"timeout\": 60}" "(shell \"echo \\\"a\\\" (b) \\\\ c\" 60)")
   (and (tt:writes "nop" "{}" "(nop)")
   (and (tt:writes "nop" "" "(nop)")
   (and (tt:writes "command" "{\"text\": \"(topic-select \\\"garden\\\")\"}" "(topic-select \"garden\")")
        (tt:writes "memory-node" "{\"id\": \"a\", \"kind\": \"b\", \"title\": \"t\", \"text\": \"x\", \"children\": [\"c\", \"d\"]}" "(memory-node \"a\" \"b\" \"t\" \"x\" (\"c\" \"d\"))"))))))
; A made-up name is understood where it can mean one argument only.
!(nt:require names-a-model-makes-up-are-met-halfway
   (and (tt:writes "read_file" "{\"path\": \"/a b\"}" "(read-file \"/a b\")")
   (and (tt:writes "shell" "{\"cmd\": \"ls\"}" "(shell \"ls\")")
   (and (tt:writes "shell" "{\"timeout\": 5, \"cmd\": \"ls\"}" "(shell \"ls\" 5)")
        (tt:writes "shell" "{\"command\": \"ls\", \"seconds\": \"60\"}" "(shell \"ls\" 60)")))))
; What a rest says of the work never stands in the way of the rest: a made-up
; name is taken for it only when everything else is named.
!(nt:require a-made-up-name-in-a-rest-is-its-report-only-when-nothing-else-is-left
   (and (tt:writes "rest" "{\"duration\": 60, \"note\": \"waiting\"}" "(rest 60 \"waiting\")")
   (and (tt:writes "rest" "{\"seconds\": 60, \"intention\": \"later\"}" "(rest 60 \"later\")")
   (and (tt:writes "rest" "{\"duration\": 60, \"helped\": \"a: yes\", \"why\": \"later\"}" "(rest 60 \"later\" \"a: yes\")")
   (and (tt:writes "rest" "{\"duration\": 60, \"intention\": \"later\", \"result\": \"a: yes\"}" "(rest 60 \"later\" \"a: yes\")")
        (tt:writes "rest" "{\"duration\": 60, \"helped\": \"a: yes\"}" "(rest 60 \"\" \"a: yes\")"))))))
!(nt:require every-argument-a-command-takes-has-a-name
   (== () (filter-atom (tools:named) $name (let (ArityBoundsV1 $least $most) (arity:bounds $name) (!= $most (size-atom (tools:specs $name)))))))
; The same names in any order are the same call.
(= (tt:any-order $name $one $other $command) (and (tt:writes $name $one $command) (tt:writes $name $other $command)))
(= (tt:refuses $name $why) (str:join "" ("(" $name " (refused " (repr $why) "))")))
!(nt:require the-order-of-the-names-decides-nothing
   (and (tt:any-order "work" "{\"task\":\"doc\",\"workdir\":\"folder\",\"model\":\"a\",\"effort\":\"b\"}" "{\"effort\":\"b\",\"task\":\"doc\",\"model\":\"a\",\"workdir\":\"folder\"}" "(work \"doc\" \"folder\" \"a\" \"b\")")
   (and (tt:any-order "work" "{\"task\":\"doc\",\"effort\":\"max\"}" "{\"effort\":\"max\",\"task\":\"doc\"}" "(work \"doc\" \"\" \"\" \"max\")")
   (and (tt:writes "read-lines" "{\"path\":\"chapter\",\"first_line\":2,\"size\":8}" (tt:refuses "read-lines" "read-lines takes path, start, count, each by its own name and once; this call had path, first_line, size"))
   (and (tt:writes "read-lines" "{\"path\":\"chapter\",\"size\":8,\"first_line\":2}" (tt:refuses "read-lines" "read-lines takes path, start, count, each by its own name and once; this call had path, size, first_line"))
        (tt:writes "read-lines" "{\"path\":\"chapter\",\"size\":8}" (tt:refuses "read-lines" "read-lines takes path, start, count, each by its own name and once; this call had path, size")))))))
!(nt:require what-cannot-be-placed-is-refused-and-nothing-is-left-out
   (and (tt:writes "write-file" "{\"path\":\"a\",\"content\":\"x\",\"append\":true}" (tt:refuses "write-file" "write-file takes path, content, each by its own name and once; this call had path, content, append"))
   (and (tt:writes "read-file" "{\"path\":\"a\",\"path\":\"b\"}" (tt:refuses "read-file" "read-file takes path, max-bytes, each by its own name and once; this call had path, path"))
   (and (tt:writes "send" "{\"message\": \"Hel" (tt:refuses "send" "the arguments of send are no JSON object, so nothing of them could be read"))
   (and (tt:writes "memory-link" "{\"from\":\"a\",\"to\":\"b\"}" (tt:refuses "memory-link" "memory-link has no names for its arguments (from, to): write it as it stands in your list, with the tool named command"))
   (and (tt:writes "topic-select" "{\"name\":\"garden\"}" "(topic-select \"garden\")")
        (tt:writes "read-lines" "{\"path\":\"a\",\"start\":null,\"count\":null}" "(read-lines \"a\")")))))))
; Text that only looks like the beginning of a list stays text.
!(nt:require a-text-in-parentheses-does-no-harm
   (and (tt:writes "pin" "{\"note\": \"(draft\"}" "(pin \"(draft\")")
   (and (tt:writes "memory-node" "{\"id\":\"a\",\"kind\":\"b\",\"title\":\"(draft\",\"text\":\"(x) y\"}" "(memory-node \"a\" \"b\" \"(draft\" \"(x) y\")")
        (tt:writes "mail-send" "{\"message\":\"hi\",\"name\":\"(a b)\"}" "(mail-send (a b) \"hi\")"))))
; The tool named command: how many commands its text holds is known, and none of
; them runs by being counted.
(= (tt:asks $text) (tools:written "command" (json-stringify (JsonObject ((JsonPair "text" (JsonString $text)))))))
(= (tt:touched) (path:join (nt:required-env "HOME") "touched"))
!(nt:require a-call-says-how-many-commands-it-holds
   (and (== (tt:asks "((goals) (nop))") ("(goals) (nop)" 2))
   (and (== (tt:asks "(goals)") ("(goals)" 1))
   (and (== (tt:asks "goals") ("(goals)" 1))
   (and (== (tt:asks "topic-select \"garden\"") ("(topic-select \"garden\")" 1))
   (and (== (tt:asks "") ("" 0))
   (and (== (tt:asks "(pin \"a \"b\" c") ((tt:refuses "command" "this could not be read (a quote inside a text needs a backslash before it): (pin \"a \"b\" c") 1))
        (let $asked (tt:asks (str:join "" ("((write-file \"" (tt:touched) "\" \"x\") (nop))"))) (and (== (index-atom $asked 1) 2) (not (fs:exists (tt:touched))))))))))))
!(nt:require a-command-may-wait-for-the-end-of-a-rest
   (and (tt:writes "rest" "{\"duration\": 60, \"intention\": \"(shell \\\"date\\\")\"}" "(rest 60 (shell \"date\"))")
        (tt:writes "rest" "{\"duration\": 60, \"intention\": \"until the build ends\"}" "(rest 60 \"until the build ends\")")))
!(nt:require a-gap-takes-the-value-the-shorter-command-would
   (and (tt:writes "rest" "{\"intention\": \"until the next message\"}" "(rest 0 \"until the next message\")")
   (and (tt:writes "rest" "{\"duration\": 600, \"helped\": \"care: yes\"}" "(rest 600 \"\" \"care: yes\")")
   (and (tt:writes "read-lines" "{\"path\": \"a\", \"count\": 5}" "(read-lines \"a\" 1 5)")
        (tt:writes "ls-tree" "{\"dir\": \"a\", \"offset\": 1000}" "(ls-tree \"a\" 2 1000 1000)")))))
; What a rest says of the work is words, also where it looks like a command.
!(nt:require what-a-rest-says-of-the-work-is-never-a-command
   (and (tt:writes "rest" "{\"helped\": \"care: yes\", \"duration\": 600, \"intention\": \"later\"}" "(rest 600 \"later\" \"care: yes\")")
        (tt:writes "rest" "{\"duration\": 60, \"intention\": \"(shell \\\"date\\\")\", \"helped\": \"(shell \\\"date\\\")\"}" "(rest 60 (shell \"date\") \"(shell \\\"date\\\")\")")))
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
!(nt:require what-was-called-and-what-was-said-stand-apart
   (let* (($_ (tools:begin "deepseek:deepseek-flash")) (($text $kept) (tt:gave "chat-completions" (tt:deepseek))))
     (and (== $text "((shell \"ls\" 60) (nop))")
     (and (== (tools:beside) "Looking at (2,1).")
     (and (== (json-object-get $kept "calls") (JsonArray ((JsonString "call_00_aB") (JsonString "call_01_cD"))))
     (and (== (json-object-get $kept "commands") (JsonArray ((JsonNumber "1") (JsonNumber "1"))))
          (== (tt:at $kept ("message" "reasoning_content")) (JsonString "I am at (2,1)."))))))))
; The loop's own reading of an answer that SAID something beside its calls.
(= (tt:read-with $said)
   (let* ((($text $kept) (tt:gave "chat-completions" (str:join $said (str:split "Looking at (2,1)." (tt:deepseek))))) ($answer (tools:read $text)))
     ((answer:commands $answer) (answer:notice $answer ((nop)) True))))
!(nt:require what-is-said-beside-a-call-is-never-a-command
   (let $runs (str:string->symbol "((shell \"ls\" 60) (nop))")
     (and (== (tt:read-with "Example only:\\n(goals)") ($runs "What you said beside your calls reached nobody."))
     (and (== (tt:read-with "(goals)") ($runs "What you said beside your calls reached nobody."))
          (== (tt:read-with "") ($runs ""))))))
!(nt:require an-answer-cut-short-is-not-kept
   (let ($text $kept) (tt:gave "chat-completions" (str:join "\"finish_reason\":\"length\"" (str:split "\"finish_reason\":\"tool_calls\"" (tt:deepseek))))
     (and (== $text "((shell \"ls\" 60) (nop))") (== $kept JsonNull))))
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
     (and (and (== $text "((shell \"ls\" 60))") (== (tools:beside) "Looking."))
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
; What only looks like a command is not run: the model is told that it called
; nothing, and that is so.
!(nt:require what-is-said-without-a-call-is-no-command-either
   (let ($text $kept) (tt:gave "chat-completions" (str:join "((goals) (nop))" (str:split "I wait for you." (tt:words)))) (and (== $text "()") (== $kept JsonNull))))
!(nt:require words-without-a-call-are-heard-back-and-kept
   (let* ((($said $none $waiting $after) (tt:speaks "deepseek:deepseek-flash" "chat-completions" "deepseek-flash" (tt:deepseek) (tt:words))) ($end (last $waiting)) ($own (index-atom $waiting (- (size-atom $waiting) 2))))
     (and (and (== $said "()") (== $none JsonNull))
     (and (and (== (json-object-get $own "content") (JsonString "I wait for you.")) (== (json-object-get $own "reasoning_content") (JsonString "Nothing to do.")))
     (and (== (tt:text-of $end) (str:concat (tools:unheard) "\n\n[now]\nFriday."))
     (and (str:ends-with (tt:text-of (index-atom $waiting (- (size-atom $waiting) 3))) "idle\n\n[now]\nThursday.")
     (and (== (list:take (size-atom $waiting) $after) $waiting) (== (turn:get "aside" ()) ()))))))))
!(nt:require so-they-are-with-signed-thoughts
   (let* ((($said $none $waiting $after) (tt:speaks "claude-opus-5-5" "anthropic" "claude-opus-5-5" (tt:claude) (tt:claude-words))))
     (and (== $said "()") (== (tt:unmarked (list:take (size-atom $waiting) $after)) (tt:unmarked $waiting)))))
; A call can hold several commands, one, or none, and each is shown what came of
; its own: COUNTS say how many each of them held, or nothing for an old answer.
(= (tt:shown $counts $names $group)
   (let $calls (tools:holds (map-atom $names $name (JsonString $name)) $counts)
     (map-atom (list:reverse (turns:results $calls $group ())) $message (let (JsonString $said) (json-object-get $message "content") $said))))
(= (tt:three) (tt:items ((tt:row "e:7:0" "[\"goals\"]" "(goals)" "one" "") (tt:row "e:7:1" "[\"nop\"]" "(nop)" "two" "") (tt:row "e:7:2" "[\"pins\"]" "(pins)" "three" ""))))
(= (tt:both $first $second) (str:join "" ("[result 1 of 2: " $first "\n\n[result 2 of 2: " $second)))
!(nt:require every-result-stands-under-the-call-that-asked-for-it
   (and (== (tt:shown (JsonArray ((JsonNumber "2") (JsonNumber "1"))) ("a" "b") (tt:three))
            ((tt:both "goals, 2026-12-18 14:00]\none" "nop, 2026-12-18 14:00]\ntwo") "[result, 2026-12-18 14:00]\nthree"))
   (and (== (tt:shown (JsonArray ((JsonNumber "1") (JsonNumber "2"))) ("a" "b") (tt:three))
            ("[result, 2026-12-18 14:00]\none" (tt:both "nop, 2026-12-18 14:00]\ntwo" "pins, 2026-12-18 14:00]\nthree")))
        (== (tt:shown (JsonArray ((JsonNumber "0") (JsonNumber "3") (JsonNumber "1"))) ("a" "b" "c") (list:take 2 (tt:three)))
            ("[result]\nThis call held no command, so nothing was done." (tt:both "goals, 2026-12-18 14:00]\none" "nop, 2026-12-18 14:00]\ntwo") "[result]\nNothing came of this call: it did not run.")))))
!(nt:require an-answer-of-before-shows-them-as-it-did
   (let* (($did (tt:items (tt:step JsonNull))) ($one (tt:shown JsonNull ("a") $did)) ($three (tt:shown JsonNull ("a" "b" "c") $did)))
     (and (== $one ("[result 1 of 2: shell, 2026-12-18 14:00]\na\nb\n\n[result 2 of 2: nop, 2026-12-18 14:00]\nidle"))
          (== $three ("[result, 2026-12-18 14:00]\na\nb" "[result, 2026-12-18 14:00]\nidle" "[result]\nNothing came of this call: it did not run.")))))
!(nt:require a-call-without-its-parts-is-refused
   (== (map-atom ("{\"role\":\"assistant\",\"content\":\"\",\"reasoning_content\":\"\",\"tool_calls\":[]}" "{\"role\":\"tool\",\"content\":\"x\"}" "{\"role\":\"assistant\",\"reasoning_content\":\"x\"}" "{\"role\":\"user\",\"tool_calls\":[{}]}")
          $message (preq:role-items? ((preq:parse $message)))) (False False False False)))

; A move description is output metadata. Only the call after it has an effect.
(= (tt:card) "Δ⟨The lookup missed the older note.⟩\nΨ⟨check both lists | Co:.7\n(goals)\nwait | A:.6⟩")
!(nt:require descriptions-beside-tools-dont-trigger-a-prose-notice
   (let* (($_ (tools:begin "deepseek:deepseek-flash"))
          ($card (str:join "\\n" (str:split "\n" (tt:card))))
          ($runs (str:string->symbol "((shell \"ls\" 60) (nop))")))
     (and (== (tt:read-with $card) ($runs ""))
          (== (tt:read-with (str:concat $card " A real aside")) ($runs "What you said beside your calls reached nobody.")))))
!(nt:require only-a-text-command-after-the-card-runs
   (let* (($_ (tools:begin "syn:large:text")) ($_ (turn:put "answer" JsonNull))
          ($got (tools:read (str:concat (tt:card) "\n((nop))"))))
     (and (== $got (AnswerV1 "((nop))" ""))
          (== (json-object-get (turn:get "answer" JsonNull) "appraisal") (JsonString (tt:card))))))
!(nt:require replay-an-appraisal-once-on-the-assistant-message
   (let* (($_ (tools:begin "syn:large:text")) ($_ (turn:put "answer" JsonNull))
          ($_ (tools:read (str:concat (tt:card) "\n((shell \"ls\" 60) (nop))")))
          ($kept (turn:get "answer" JsonNull)) ($items (tt:items (tt:step $kept)))
          ($text (json-object-get (index-atom (turns:conversation "" $items) 1) "content")))
     (== $text (JsonString (str:concat (tt:card) "\n((shell \"ls\" 60) (nop))")))))
!(nt:require a-truncated-forecast-reports-the-problem-without-running-its-text
   (let $got (tools:read "Δ⟨That check worked.⟩\nΨ⟨\n(goals)\n")
     (and (== (answer:commands $got) (str:string->symbol "()"))
          (== (answer:notice $got ()) "Incomplete or misplaced turn metadata. No commands ran."))))
!(nt:require an-incomplete-observation-is-also-inert
   (let $got (tools:read "Δ⟨\n(goals)\n")
     (and (== (answer:commands $got) (str:string->symbol "()"))
          (!= (answer:notice $got ()) ""))))
!(nt:require one-forecast-needs-neither-a-second-option-nor-feedback
   (let* (($text "Ψ⟨rest | J:.5⟩") ($got (tools:read (str:concat $text "\n((rest))"))))
     (and (== $got (AnswerV1 "((rest))" "")) (== (tools:card (turn:get "answer" JsonNull)) $text))))
!(nt:require a-silent-step-can-keep-its-affect-with-the-forecast
   (let* (($text "⋄⟨Cn:.3 C:.4 Ct:.1 I:.9 J:.3 A:.6 S:.7 Co:.8 Sp:.5⟩\nΨ⟨look up the date | Co:.9⟩")
          ($got (tools:read (str:concat $text "\n((nop))"))))
     (and (== $got (AnswerV1 "((nop))" "")) (== (tools:card (turn:get "answer" JsonNull)) $text))))
; Beside calls that came as JSON nothing can run, so nothing is refused: each
; record is kept, also one left open or one that quotes a bracket, and only the
; words around them are said to have reached nobody. (SAID RECORDS WORDS)
(= (tt:beside-calls)
   (("Δ⟨It held.⟩\nΨ⟨check in | Cn:.9 Ct:.8" "Δ⟨It held.⟩\nΨ⟨check in | Cn:.9 Ct:.8" "")
    ("Ψ⟨check\n(goals)" "Ψ⟨check\n(goals)" "")
    ("Δ⟨The last ⟩ was missing.⟩\nΨ⟨read the log | Ct:.9⟩" "Δ⟨The last ⟩ was missing.⟩\nΨ⟨read the log | Ct:.9⟩" "")
    ("Δ⟨The last ⟩ was missing.⟩\nΨ⟨read the log | Ct:.9" "Δ⟨The last ⟩ was missing.⟩\nΨ⟨read the log | Ct:.9" "")
    ("Δ⟨It lost a ⟩ here; ⋄⟨Cn:.9⟩ stayed.⟩ Ψ⟨read the log | Ct:.9⟩" "Δ⟨It lost a ⟩ here; ⋄⟨Cn:.9⟩ stayed.⟩\nΨ⟨read the log | Ct:.9⟩" "")
    ("Δ⟨She left Ψ⟨ open.⟩\nΨ⟨wait | J:.4⟩" "Δ⟨She left Ψ⟨ open.⟩\nΨ⟨wait | J:.4⟩" "")
    ("Ψ⟨tell her | Cn:.9⟩\nGood morning!\n⋄⟨Cn:.9 C:.8⟩" "Ψ⟨tell her | Cn:.9⟩\n⋄⟨Cn:.9 C:.8⟩" "Good morning!")
    ("Ψ⟨check in | Cn:.9\n\nGood morning!" "Ψ⟨check in | Cn:.9" "Good morning!")
    ("Ψ⟨rest | J:.5\n⋄⟨Cn:.3⟩\nGood night." "Ψ⟨rest | J:.5\n⋄⟨Cn:.3⟩" "Good night.")
    ("Ψ⟨see why | Ct:.9⟩\nIt stopped at the closing ⟩" "Ψ⟨see why | Ct:.9⟩" "It stopped at the closing ⟩")
    ("I will look. Ψ⟨look | Ct:.6⟩" "Ψ⟨look | Ct:.6⟩" "I will look.")))
!(nt:require records-beside-native-calls-are-kept-and-words-are-told
   (let* (($_ (tools:begin "deepseek:deepseek-flash"))
          ($got (map-atom (tt:beside-calls) $case
             (let* ((($said $records $words) $case) (($runs $notice) (tt:read-with (str:join "\\n" (str:split "\n" $said)))))
               (if (and (and (== $runs (str:string->symbol "((shell \"ls\" 60) (nop))")) (== (tools:card (turn:get "answer" JsonNull)) $records))
                        (== $notice (if (== $words "") "" "What you said beside your calls reached nobody.")))
                 (== (tools:beside) $words) (Wrong $said (tools:card (turn:get "answer" JsonNull)) $notice)))))
          ($_ (tools:begin "syn:large:text")))
     (== $got (map-atom (tt:beside-calls) $case True))))
!(nt:require leave-an-ordinary-quoted-example-intact
   (let $literal "((send \"Here is Ψ⟨text⟩ as a literal.\"))"
      (== (tools:read $literal) (AnswerV1 $literal ""))))

!(nt:require the-next-model-gets-only-the-explicit-appraisal-with-the-calls
   (let* (($_ (tools:begin "deepseek:deepseek-flash"))
          ($card "Ψ⟨check reports | C:.7⟩")
          ($answer (str:join (str:concat $card " A separate remark.") (str:split "Looking at (2,1)." (tt:deepseek))))
          (($text $kept) (tt:gave "chat-completions" $answer))
          ($_ (tools:begin "kimi:k3.1-pro"))
          ($other (index-atom (turns:conversation "" (tt:items (tt:step $kept))) 1))
          ($_ (tools:begin "syn:large:text"))
          ($plain (index-atom (turns:conversation "" (tt:items (tt:step $kept))) 1)))
     (and (== (json-object-get $other "content") (JsonString $card))
     (and (== (json-object-get $other "reasoning_content") (JsonString ""))
          (== (json-object-get $plain "content") (JsonString (str:concat $card "\n((shell \"ls\" 60) (nop))")))))))
; A misplaced block must never turn a candidate into a call.
!(nt:require an-appraisal-after-a-preface-does-not-run
   (let* (($_ (tools:begin "syn:large:text")) ($text (str:concat "A note\n" (tt:card))))
     (== (answer:commands (tools:read $text)) (str:string->symbol "()"))))
!(nt:require a-second-block-is-still-not-executable
   (== (answer:commands (tools:read (str:join "\n" ((tt:card) (tt:card))))) (str:string->symbol "()")))
!(nt:require a-block-in-the-generic-command-tool-is-not-a-call
   (let $body (str:join "\n" ("((nop)" (tt:card) ")"))
     (== (tt:asks $body) ("" 0))))
!(nt:require the-text-form-survives-a-return-to-tools
   (let* (($_ (tools:begin "syn:large:text")) ($_ (tools:read (str:concat (tt:card) "\n((nop))")))
          ($kept (turn:get "answer" JsonNull))
          ($_ (tools:begin "deepseek:deepseek-flash"))
          ($step (index-atom (turns:conversation "" (tt:items (tt:step $kept))) 1)))
     (== (json-object-get $step "content") (JsonString (tt:card)))))

; A quoted forecast can contain another forecast, a trace or a math pair.
(= (tt:nested)
   "Δ⟨Earlier Ψ⟨read ⟨u, ⟨v, w⟩⟩ | Co:.9⟩ met ⋄⟨Co:.3⟩.⟩\nΨ⟨compare ⟨α, β⟩\n(goals)\n | Ct:.8⟩")
!(nt:require nested-records-are-one-prefix-with-verbatim-replay
   (let* (($_ (tools:begin "syn:large:text"))
          ($got (tools:read (str:join "\n" ((tt:nested) "((nop))"))))
          ($kept (turn:get "answer" JsonNull)))
     (and (== $got (AnswerV1 "((nop))" ""))
          (== (tools:card $kept) (tt:nested)))))
!(nt:require a-closed-inner-pair-does-not-close-the-record
   (let $bad (tools:read "Ψ⟨recall ⋄⟨Co:.6⟩\n((goals))")
     (and (== (answer:commands $bad) (str:string->symbol "()"))
          (!= (answer:notice $bad ()) ""))))
!(nt:require partial-trace-after-a-forecast-does-not-run
   (let $bad (tools:read "Ψ⟨read | Ct:.7⟩\n⋄⟨Cn:.4\n(goals)")
     (== $bad (AnswerV1 "()" UnreadableMetadataV1))))
!(nt:require native-calls-can-carry-nested-records
   (let* (($_ (tools:begin "deepseek:deepseek-flash"))
          ($escaped (str:join "\\n" (str:split "\n" (tt:nested))))
          (($runs $notice) (tt:read-with $escaped)))
     (and (== $notice "")
     (and (== $runs (str:string->symbol "((shell \"ls\" 60) (nop))"))
          (== (tools:card (turn:get "answer" JsonNull)) (tt:nested))))))

; An empty list is a valid reply at a normal stop. At the output limit,
; however, no tool call means the turn has not handled the input.
(= (tt:local-release $host $body)
   (let ($program $_) (tt:gave "chat-completions" $body)
     (case (host-native:finish $host $body "accepted" $program "")
       ((("completed" $text $bytes) (Released $text))
        (("failed" $why $_ $_ $_ $_ $_) (NotReleased $why))
        ($unexpected $unexpected)))))
(= (tt:call-of $provider $offered)
   (HostCallV1 (JsonObject ((JsonPair "kind" "command") (JsonPair "purpose" "turn") (JsonPair "provider" $provider) (JsonPair "tool" $offered)))))
(= (tt:cut $body $stop)
   (str:join "\"finish_reason\":\"length\"" (str:split (str:join "" ("\"finish_reason\":\"" $stop "\"")) $body)))
!(let* (($_ (tt:speak "local:fixture")) ($_ (turn:put "aside" ()))
        ($offered (json:parse (tools:list-text)))
        ($host (tt:call-of "local" $offered))
        ($normal (tt:local-release $host (tt:words)))
        ($aside (size-atom (tools:set-aside))) ($_ (turn:put "aside" ()))
        ($complete (tt:local-release $host (tt:cut (tt:deepseek) "tool_calls")))
        ($cut (tt:cut (tt:words) "stop"))
        ($empty (tt:local-release $host (str:join "" (str:split "I wait for you." $cut))))
        ($prose (tt:local-release $host $cut))
        ($looks (tt:local-release $host (str:join "((nop))" (str:split "I wait for you." $cut))))
        ($_ (nt:require local-normal-aside-and-usable-tool-prefix-survive
              (and (case $offered (((JsonArray $items) (!= $items ())) ($other False)))
              (and (== ($normal $aside) ((Released "()") 1))
                   (== $complete (Released "((shell \"ls\" 60) (nop))"))))))
        ($expected (NotReleased "output-limit")))
   (let* (($_ (nt:require local-length-without-a-tool-does-not-complete-the-turn
                (nt:equal ($empty $prose $looks) ($expected $expected $expected))))
          ; So it is for OpenAI's models; the others' turns end as they did.
          ($others (map-atom ("openai" "chatgpt" "kimi" "deepseek" "anthropic") $provider (tt:local-release (tt:call-of $provider $offered) $cut))))
     (nt:require openais-models-too-keep-what-an-answer-cut-off-before-its-first-command-was-given
       (nt:equal $others ($expected $expected (Released "()") (Released "()") (Released "()"))))))

; A call on a ChatGPT plan says with it which tools it offers: the commands in a
; turn of this form; none in a turn in text, a summary or a coding session.
(= (tt:offers ($model $kind $purpose))
   (let* (($_ (tools:begin $model)) (($call $text) (host-native:subscription-seed "chatgpt:gpt-5.5" 1000 $kind $purpose 67108864)))
     (host-native:field $call "tool" JsonNull)))
!(let* (($asked (("chatgpt:gpt-5.5" "command" "turn") ("syn:large:text" "command" "turn") ("chatgpt:gpt-5.5" "command" "compaction") ("chatgpt:gpt-5.5" "structured" "coding")))
        ($offers (map-atom $asked $one (tt:offers $one))) ($commands (json:parse (tools:list-text))))
   (nt:require a-call-on-a-plan-says-which-tools-it-offers (nt:equal $offers ($commands JsonNull JsonNull JsonNull))))

; What stands of an answer of OpenAI's models that broke off ends before its
; first item that is not finished, and not on a thought.
(= (tt:item ($id $type $status)) (JsonObject ((JsonPair "id" (JsonString $id)) (JsonPair "type" (JsonString $type)) (JsonPair "status" (JsonString $status)))))
(= (tt:stands $broken)
   (let* (($rows (("1" "reasoning" "completed") ("2" "function_call" "completed") ("3" "reasoning" "completed") ("4" "function_call" $broken) ("5" "function_call" "completed")))
          ($items (map-atom $rows $row (tt:item $row))) ($left (tools:finished $items)))
     (map-atom $left $item (json-object-get $item "id"))))
!(let* (($first (JsonString "1")) ($second (JsonString "2")) ($each (map-atom ("in_progress" "incomplete") $broken (tt:stands $broken))))
   (nt:require an-answer-that-broke-off-stands-up-to-its-first-unfinished-item (nt:equal $each (($first $second) ($first $second)))))

; A conversation is measured by what is told of it (tools:size). Counted too small, one
; near its limit is told larger than its room before a summary is due, and no request
; of it goes out any more. Counted too large, it is summed up too early.
(= (tt:words-of $count) (str:join "" (list:repeat $count "word ")))
(= (tt:json $text) (json-stringify (JsonString $text)))
; One answer with three commands, two of them in one call, as each provider gives it.
(= (tt:protocol)
   (let $model (get-state &tools-model)
     (if (tools:openai? $model) "responses" (let (ProviderRouteV1 $_ $protocol $_ $_ $_ $_) (host-native:remote-route $model) $protocol))))
(= (tt:three $protocol $command)
   (let* (($shell (str:join "" ("(shell " (tt:json $command) " 60)"))) ($list (str:join "" ("(" $shell " " $shell ")")))
          ($one (json-stringify (JsonObject ((JsonPair "command" (JsonString $command)))))) ($two (json-stringify (JsonObject ((JsonPair "text" (JsonString $list))))))
          ($one-said (tt:json $one)) ($two-said (tt:json $two)) ($thought (tt:json (tt:words-of 200))))
     (str:join "" (case $protocol
       (("responses" ("{\"id\":\"resp_1\",\"object\":\"response\",\"model\":\"gpt-5.5\",\"status\":\"completed\",\"incomplete_details\":null,\"error\":null,\"output\":[{\"id\":\"rs_1\",\"type\":\"reasoning\",\"summary\":[],\"encrypted_content\":" $thought
           "},{\"id\":\"fc_1\",\"type\":\"function_call\",\"status\":\"completed\",\"call_id\":\"call_1\",\"name\":\"shell\",\"arguments\":" $one-said
           "},{\"id\":\"fc_2\",\"type\":\"function_call\",\"status\":\"completed\",\"call_id\":\"call_2\",\"name\":\"command\",\"arguments\":" $two-said "}],\"usage\":{\"input_tokens\":1,\"output_tokens\":1,\"total_tokens\":2}}"))
        ("chat-completions" ("{\"id\":\"r1\",\"object\":\"chat.completion\",\"model\":\"m\",\"choices\":[{\"index\":0,\"finish_reason\":\"tool_calls\",\"message\":{\"role\":\"assistant\",\"content\":\"\",\"reasoning_content\":" $thought
           ",\"tool_calls\":[{\"id\":\"call_1\",\"type\":\"function\",\"function\":{\"name\":\"shell\",\"arguments\":" $one-said
           "}},{\"id\":\"call_2\",\"type\":\"function\",\"function\":{\"name\":\"command\",\"arguments\":" $two-said "}}]}}],\"usage\":{\"prompt_tokens\":1,\"completion_tokens\":1,\"total_tokens\":2}}"))
        ("anthropic" ("{\"id\":\"msg_1\",\"type\":\"message\",\"role\":\"assistant\",\"model\":\"m\",\"stop_reason\":\"tool_use\",\"content\":[{\"type\":\"thinking\",\"thinking\":\"\",\"signature\":" $thought
           "},{\"type\":\"tool_use\",\"id\":\"toolu_1\",\"name\":\"shell\",\"input\":" $one "},{\"type\":\"tool_use\",\"id\":\"toolu_2\",\"name\":\"command\",\"input\":" $two "}],\"usage\":{\"input_tokens\":1,\"output_tokens\":1}}")))))))
; What is kept of an answer: nothing, before 2026-12-18; then only its thought; the
; whole of another model's, with its card; the whole of this one's, and at first
; without saying how many commands its calls held.
(= (tt:keeps $kind $command)
   (let $long (tt:words-of 500)
     (case $kind
       ((nothing JsonNull)
        (thought (JsonString $long))
        (another (tt:object (str:join "" ("{\"appraisal\": \"" $long "\", \"model\": \"kimi:k2\", \"calls\": [\"c1\"], \"commands\": [3], \"message\": {\"role\": \"assistant\", \"content\": null, \"reasoning_content\": \"" $long $long "\"}, \"aside\": []}"))))
        (own (let* (($protocol (tt:protocol)) (($runs $kept) (tt:gave $protocol (tt:three $protocol $command)))) $kept))
        (uncounted (let (JsonObject $pairs) (tt:keeps own $command) (JsonObject (filter-atom $pairs $pair (let (JsonPair $key $value) $pair (!= $key "commands"))))))))))
(= (tt:three-steps $kept $command $n)
   (let* (($id (str:join "" ("e:an-answer-with-an-identity-as-long-as-real-" (repr $n) ":"))) ($of (tt:json $command)) ($list (str:join "" ("[\"shell\"," $of ",60]"))) ($call (str:join "" ("(shell " $of " 60)"))))
     ((tt:kept-row $kept (str:concat $id "0") $list $call "done") (tt:row (str:concat $id "1") $list $call "done" "") (tt:row (str:concat $id "2") $list $call "done" ""))))
(= (tt:answers $kept $command $count)
   (if (== $count 0) ()
     (let* (($rest (tt:answers $kept $command (- $count 1))) ($steps (tt:three-steps $kept $command $count))) (append $steps $rest))))
; Counted / told of ten such answers, whose commands are COUNT words long.
(= (tt:measured $model ($kind $count))
   (let* (($_ (tools:begin $model)) ($command (tt:words-of $count)) ($kept (tt:keeps $kind $command)) ($rows (tt:answers $kept $command 10)) ($items (tt:items $rows))
          ($told (str:byte-length (json-stringify (JsonArray (turns:conversation "" $items)))))) (/ (task:sum-tokens $rows 1.0 0) $told)))
; Kind, words of a command, and the most it may count: an answer that does not say
; how many commands its calls held counts 200 too much for each that it cannot know.
(= (tt:kinds) ((nothing 1 1.25) (nothing 100 1.25) (thought 1 1.25) (thought 100 1.25) (another 1 1.25) (another 100 1.25) (own 1 1.25) (own 100 1.25) (uncounted 1 1.4) (uncounted 100 1.25)))
(= (tt:counted-right $model ($kind $count $most))
   (let $ratio (tt:measured $model ($kind $count)) (if (and (> $ratio 0.95) (< $ratio $most)) right ($model $kind $count $ratio))))
!(let* (($each (map-atom ("chatgpt:gpt-5.5" "openai:gpt-5.5" "kimi:k3.1-pro" "deepseek:deepseek-flash" "claude-opus-5-5") $model (map-atom (tt:kinds) $kind (tt:counted-right $model $kind))))
        ($all (list:repeat 10 right)))
   (nt:require a-conversation-counts-as-much-as-is-told-of-it-to-every-model (nt:equal $each (list:repeat 5 $all))))
; In text nothing is told of it but the card, which stands beside.
!(let* (($_ (tools:begin "kimi:k3.1-pro")) ($each (map-atom (thought another own) $kind (tt:keeps $kind "ls"))) ($_text (tools:begin "syn:large:text")))
   (nt:require in-text-nothing-of-what-is-kept-counts (nt:equal (map-atom $each $kept (tools:size $kept)) (0 0 0))))

!(let* (($_ (tools:begin "syn:large:text")) ($_ (nt:all-ran 66))) (println! UNIT_TOOL_TURNS_OK))
