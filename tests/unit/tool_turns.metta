; The conversation in a model's own form: its commands as tool calls, with what
; it had thought beside them (src/tool_turns_cetta.metta).
!(import! &self ../native_test_support.metta)
!(import! &self ../../src/task_context_views.metta)
!(import! &self ../../src/provider_request_cetta.metta)

(= (tt:object $text) (json-parse $text))
(= (tt:at $object $keys) (if (== $keys ()) $object (let $inner (json-object-get $object (car-atom $keys)) (tt:at $inner (cdr-atom $keys)))))

!(nt:require only-a-model-that-takes-its-thoughts-back-gets-the-form
   (== (map-atom ("deepseek:deepseek-flash" deepseek:deepseek-v4-pro "kimi:k3.1-pro" "claude-opus-5-5" "chatgpt:gpt-5.5") $model (tools:for? $model))
       (True True False False False)))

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
!(nt:require a-gap-is-left-for-the-argument-check-to-name
   (tt:writes "query" "{\"phrase\": \"x\", \"selector\": \"similarity\"}" "(query \"x\" missing \"similarity\")"))
!(nt:require what-was-said-and-called-is-one-answer
   (let* (($chat "{\"choices\":[{\"message\":{\"content\":\"Looking at (2,1).\",\"tool_calls\":[{\"id\":\"1\",\"type\":\"function\",\"function\":{\"name\":\"shell\",\"arguments\":\"{\\\"command\\\":\\\"ls\\\"}\"}},{\"id\":\"2\",\"type\":\"function\",\"function\":{\"name\":\"nop\",\"arguments\":\"{}\"}}]}}]}")
          ($record "{\"items\":[{\"native\":{\"role\":\"assistant\",\"reasoning_content\":\"I am at (2,1).\"}}]}"))
     (and (== (tools:answered $chat $record) "Looking at (2,1).\n((shell \"ls\") (nop))")
          (== (turn:get "thought" "") "I am at (2,1)."))))
!(nt:require the-thought-is-kept-with-the-first-command-only
   (== ((turn:thought-pairs 1) (turn:thought-pairs 0) (turn:thought-pairs 0)) (() ((JsonPair "thought" (JsonString "I am at (2,1)."))) ())))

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
   (let* (($_ (tools:begin "kimi:k3.1-pro")) ($messages (tt:conversation)))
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
(= (tt:request)
   (let $base (RoleContext (coding-message-list (coding-message system "Who you are.") (coding-message-list (coding-message user "[now]\nFriday.") coding-messages-empty)) "" "" () "" "")
     (request:render (request:converse $base (tt:conversation)))))
!(nt:require how-things-stand-closes-the-last-result
   (let* (((JsonArray $messages) (json-object-get (tt:object (tt:request)) "messages")) ($last (last $messages)))
     (and (== (json-object-get $last "role") (JsonString "tool")) (== (json-object-get $last "content") (JsonString "[result, 2026-12-18 14:00]\nresting\n\n[now]\nFriday.")))))
!(nt:require the-request-carries-calls-thoughts-and-tools
   (case (preq:prepare-command "chat-completions" "deepseek-flash" 1000 "high" (tt:request) (json-parse (tools:list-text)) "5m")
     (((PreparedProviderCommandV1 $request $encoding $cache $profile)
        (case (preq:encode "chat-completions" $encoding $request)
          (((llm:v1:ok (llm:v1:wire $path $body))
             (let* (((JsonArray $messages) (json-object-get $body "messages")) ($step (index-atom $messages 2)))
               (and (== (json-object-get $step "reasoning_content") (JsonString "I look first."))
               (and (== (json-object-get $body "tools") (tools:list))
                    (== (size-atom $messages) 7)))))
           ($other (let $_ (println! (ENCODED $other)) False)))))
      ($refused (let $_ (println! (PREPARED $refused)) False)))))
!(nt:require a-call-without-its-parts-is-refused
   (== (map-atom ("{\"role\":\"assistant\",\"content\":\"\",\"reasoning_content\":\"\",\"tool_calls\":[]}" "{\"role\":\"tool\",\"content\":\"x\"}" "{\"role\":\"assistant\",\"content\":\"\",\"tool_calls\":[{}]}")
          $message (preq:role-items? ((preq:parse $message)))) (False False False)))
!(let* (($_ (tools:begin "kimi:k3.1-pro")) ($_ (nt:all-ran 16))) (println! UNIT_TOOL_TURNS_OK))
