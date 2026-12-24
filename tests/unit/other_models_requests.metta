; What Claude, Kimi and DeepSeek are sent in the tool form, and how their
; answers are read, byte for byte. A rule made for one provider's models must
; not reach the others: a changed request loses what they had cached, and may
; make their earlier thoughts invalid. And what OpenAI's models are asked
; outside this form, which they came to last: a turn in text, a summary, a step
; of a coding session. The digests below were taken before that. After a change
; that is meant for one of these, the run prints the new ones.
!(import! &self ../native_test_support.metta)
!(import! &self ../../src/native_llm.metta)
!(import! &self ../../src/task_context_views)
!(import! &self ../../src/llm_boundary.metta)
!(import! &self ../../src/conversation_view.metta)

; Two tools of our own, for the help pages may change.
(= (om:tools)
   (JsonArray ((tools:function "shell" "Runs it." ((tools:property (ArgV1 "command" text)) (tools:property (ArgV1 "timeout" number))) ((JsonString "command")))
               (tools:function "command" "Any other." ((tools:property (ArgV1 "text" text))) ((JsonString "text"))))))
!(let* (($tools (om:tools)) ($_ (change-state! &tool-list $tools)) ($text (json-stringify $tools))) (change-state! &tool-list-text $text))

; ---------------------------------------------------- answers, as their body
(= (om:quoted $text) (json-stringify (JsonString $text)))
(= (om:chat $finish $said) (str:join "" ("{\"id\":\"r1\",\"object\":\"chat.completion\",\"model\":\"m\",\"choices\":[{\"index\":0,\"finish_reason\":\"" $finish "\",\"message\":{\"role\":\"assistant\"," $said "}}],\"usage\":{\"prompt_tokens\":1,\"completion_tokens\":1}}")))
(= (om:claude $stop $content) (str:join "" ("{\"id\":\"msg_1\",\"type\":\"message\",\"role\":\"assistant\",\"model\":\"m\",\"stop_reason\":\"" $stop "\",\"content\":[" $content "],\"usage\":{\"input_tokens\":1,\"output_tokens\":1}}")))
(= (om:items $status $reason $output) (str:join "" ("{\"id\":\"resp_1\",\"object\":\"response\",\"model\":\"m\",\"status\":\"" $status "\",\"incomplete_details\":" $reason ",\"error\":null,\"output\":[" $output "],\"usage\":{\"input_tokens\":1,\"output_tokens\":1,\"total_tokens\":2}}")))
(= (om:call "chat-completions" $id $name $arguments) (str:join "" ("{\"id\":\"" $id "\",\"type\":\"function\",\"function\":{\"name\":\"" $name "\",\"arguments\":" (om:quoted $arguments) "}}")))
(= (om:call "anthropic" $id $name $arguments) (str:join "" ("{\"type\":\"tool_use\",\"id\":\"" $id "\",\"name\":\"" $name "\",\"input\":" $arguments "}")))
(= (om:call "responses" $id $name $arguments) (str:join "" ("{\"id\":\"fc_" $id "\",\"type\":\"function_call\",\"status\":\"completed\",\"call_id\":\"" $id "\",\"name\":\"" $name "\",\"arguments\":" (om:quoted $arguments) "}")))
(= (om:thought "chat-completions") "\"reasoning_content\":\"I think.\"")
(= (om:thought "anthropic") "{\"type\":\"thinking\",\"thinking\":\"\",\"signature\":\"SIG/one==\"}")
(= (om:thought "responses") "{\"id\":\"rs_1\",\"type\":\"reasoning\",\"summary\":[],\"encrypted_content\":\"ENC\"}")
(= (om:said "anthropic" $text) (str:join "" ("{\"type\":\"text\",\"text\":" (om:quoted $text) "}")))
(= (om:said "responses" $text) (str:join "" ("{\"id\":\"msg_1\",\"type\":\"message\",\"role\":\"assistant\",\"status\":\"completed\",\"content\":[{\"type\":\"output_text\",\"text\":" (om:quoted $text) ",\"annotations\":[]}]}")))
(= (om:ls) "{\"command\": \"ls\", \"timeout\": 60}")
; An answer of PROTOCOL that ENDS so, with these WORDS ("" for none) and CALLS.
(= (om:answer "chat-completions" $end $words $calls)
   (om:chat (case $end ((cut "length") (whole (if (== $calls ()) "stop" "tool_calls"))))
     (str:join "," (append ((str:concat "\"content\":" (if (== $words "") "null" (om:quoted $words))) (om:thought "chat-completions"))
                           (if (== $calls ()) () ((str:join "" ("\"tool_calls\":[" (str:join "," $calls) "]"))))))))
(= (om:answer "anthropic" $end $words $calls)
   (om:claude (case $end ((cut "max_tokens") (whole (if (== $calls ()) "end_turn" "tool_use"))))
     (str:join "," (cons-atom (om:thought "anthropic") (append (if (== $words "") () ((om:said "anthropic" $words))) $calls)))))
(= (om:answer "responses" $end $words $calls)
   (om:items (case $end ((cut "incomplete") (whole "completed"))) (case $end ((cut "{\"reason\":\"max_output_tokens\"}") (whole "null")))
     (str:join "," (cons-atom (om:thought "responses") (append (if (== $words "") () ((om:said "responses" $words))) $calls)))))
(= (om:says $protocol calls)
   (om:answer $protocol whole "Looking. (goals)" ((om:call $protocol "c_1" "shell" (om:ls)) (om:call $protocol "c_2" "command" "{\"text\": \"((goals) (nop))\"}"))))
(= (om:says $protocol words) (om:answer $protocol whole "I wait. " ()))
(= (om:says $protocol thought) (om:answer $protocol whole "" ()))
(= (om:says $protocol cut) (om:answer $protocol cut "" ((om:call $protocol "c_1" "shell" (om:ls)))))
(= (om:says $protocol cut-words) (om:answer $protocol cut "I was going to" ()))
(= (om:says $protocol broken) (om:answer $protocol whole "" ((om:call $protocol "c_1" "shell" "\"{no") (om:call $protocol "c_2" "command" "{\"text\": \"(nop)\"}"))))
(= (om:says $protocol refused)
   (case $protocol
     (("chat-completions" (om:chat "stop" "\"content\":null,\"refusal\":\"I cannot.\""))
      ("anthropic" (om:claude "refusal" (om:said "anthropic" "I cannot.")))
      ("responses" (om:items "completed" "null" "{\"id\":\"msg_1\",\"type\":\"message\",\"role\":\"assistant\",\"status\":\"completed\",\"content\":[{\"type\":\"refusal\",\"refusal\":\"I cannot.\"}]}")))))

; ------------------------------------------------------- a turn, and the next
(= (om:row $id $command $call $result $more)
   (JsonObject (append ((tools:text "id" $id) (JsonPair "command" (json-parse $command)) (tools:text "call" $call) (tools:text "result" $result)
                        (tools:text "disposition" "returned") (tools:text "at" "2026-12-18 14:00")) $more)))
; The steps an answer that left KEPT with the turn led to.
(= (om:steps $turn $kept)
   ((om:row (str:join "" ("e:" $turn ":0")) "[\"shell\",\"ls\",60]" "(shell \"ls\" 60)" "a\nb"
      (append (if (== $kept JsonNull) () ((JsonPair "answer" $kept))) ((tools:text "now" (str:concat "[now]\nDay " $turn)))))
    (om:row (str:join "" ("e:" $turn ":1")) "[\"goals\"]" "(goals)" "none" ())
    (om:row (str:join "" ("e:" $turn ":2")) "[\"nop\"]" "(nop)" "idle" ())))
(= (om:plan $model $steps $now) (let $prompt (om:prompt $steps $now) (pcall:command-plan $model 32768 "high" $prompt)))
(= (om:prompt $steps $now)
   (let* (((RenderedStepsV1 $items $carried) (task:items-carried (new-space) $steps)) ($turns (turns:conversation "[earlier]\nWe began." $items))
          ($base (RoleContext (request:initial-messages "You are Ada.\n\nHow to act." $now) "(shell \"text\") runs it" "" () "The clock says ten." "Answer in one of these forms."))
          ($settled (turns:settled (request:format (request:converse $base $turns)))))
     (request:render $settled)))
; Address, headers and body of the request, whole.
(= (om:sent $plan)
   (case $plan
     (((PreparedProviderCallV1 $owner (PreparedProviderTransportV1 $epoch $correlation $protocol $url $headers $wire $timeout $cap $connect $first $idle)) (str:join "\n" ($url $headers $wire)))
      ((RefusedProviderCallV1 $host (CallRefusalV1 $facts $why)) (repr $why)))))
; BODY read as the model call reads it: the program, and what the turn keeps.
(= (om:read $plan $protocol $body)
   (let* (($_ (turn:put "answer" JsonNull)) ((PreparedProviderCallV1 $owner $transport) $plan))
     (case (llm:decode-body $owner "e" "c" $protocol $body)
       (((llm:v1:completed $epoch $correlation $result)
          (case (llm:v1:project-chat-value $result 0)
            (((llm:v1:ok $chat) (let* (((llm:v1:ok $told) (llm:v1:render-outcome $chat)) ((llm:v1:ok $whole) (llm:v1:render-outcome $result)) ((CommentaryAcceptedV1 $program $shown) (llm:decided $owner $told $whole))) ($program (turn:get "answer" JsonNull))))
             ($why ((repr $why) JsonNull)))))
        ((llm:v1:failed $epoch $correlation $reason $certainty) ((repr $reason) JsonNull))))))
(= (om:fresh $model) (let* (($_ (tools:begin $model)) ($_ (turn:put "aside" ()))) (turn:put "now" "[now]\nDay 7")))
(= (om:protocol $model) (let (ProviderRouteV1 $provider $protocol $wire $base $default $key) (host-native:route $model) $protocol))
; An answer, the request after it, and the one after that.
(= (om:after $model $kind)
   (let* (($_ (om:fresh $model)) ($protocol (om:protocol $model)) ($first (om:plan $model () "[now]\nDay 7"))
          (($program $kept) (om:read $first $protocol (om:says $protocol $kind))) ($next (om:sent (om:plan $model (om:steps "7" $kept) "[now]\nDay 8")))
          (($again $also) (om:read $first $protocol (om:says $protocol calls))) ($steps (append (om:steps "7" $kept) (om:steps "8" $also))))
     (str:join "\n" ($program (json-stringify $kept) $next (om:sent (om:plan $model $steps "[now]\nDay 9"))))))
; The first request, steps with only a thought or a card, and steps of OTHERS.
(= (om:plain $model)
   (let* (($_ (om:fresh $model)) ($first (om:sent (om:plan $model () "[now]\nDay 7"))) ($card (JsonObject ((tools:text "appraisal" "Ψ⟨look | Co:.9⟩")))))
     (str:join "\n" ($first (om:sent (om:plan $model (om:steps "7" $card) "[now]\nDay 8")) (om:sent (om:plan $model (om:steps "7" JsonNull) "[now]\nDay 8"))))))
(= (om:foreign $model)
   (str:join "\n" (map-atom (filter-atom (append (om:models) ("openai:gpt-5.5")) $one (!= $one $model)) $other
     (let* (($_ (om:fresh $other)) ($_ (tools:speak $other)) ($protocol (om:protocol $other)) ($from (om:plan $other () "[now]\nDay 7"))
            (($program $kept) (om:read $from $protocol (om:says $protocol calls))) ($_ (om:fresh $model)))
       (om:sent (om:plan $model (om:steps "7" $kept) "[now]\nDay 8"))))))

; ------------------------------- OpenAI's models, asked outside the tool form
; On a ChatGPT plan the session of the account says where, and with what.
(= (om:account) (llm:v1:parse "{\"status\":\"ok\",\"value\":{\"credential_alias\":\"FIXTURE\"},\"api_base\":\"http://127.0.0.1:1/\"}"))
(= (om:command $model $prompt $purpose)
   (if (str:starts-with $model "chatgpt:") (let $session (om:account) (chatgpt:command-plan-purpose $model 32768 "high" $prompt $session $purpose))
     (pcall:command-plan-purpose $model 32768 "high" $prompt $purpose)))
(= (om:asked $model text) (let* (($_ (om:fresh "syn:large:text")) ($prompt (om:prompt (om:steps "7" JsonNull) "[now]\nDay 8"))) (om:command $model $prompt "turn")))
; In the middle of a turn, but of the record alone.
(= (om:asked $model summary) (let $_ (om:fresh $model) (om:command $model "Sum up what happened." "compaction")))
(= (om:asked $model session)
   (let* (($tool (tools:function "exec_command" "Runs it." ((tools:property (ArgV1 "cmd" text)) (tools:property (ArgV1 "timeout" number))) ((JsonString "cmd"))))
          ($request (json-parse (str:join "" ("{\"model\":\"session\",\"max_tokens\":32768,\"cache_messages\":true,\"reasoning\":{\"effort\":\"high\"},\"tools\":[" (json-stringify $tool) "],\"messages\":["
             "{\"role\":\"system\",\"content\":\"You are a coder.\"},{\"role\":\"user\",\"content\":\"List them.\"},{\"role\":\"assistant\",\"content\":\"\",\"tool_calls\":["
             (om:call "chat-completions" "c_1" "exec_command" "{\"cmd\":\"ls\"}") "]},{\"role\":\"tool\",\"tool_call_id\":\"c_1\",\"content\":\"a\"}]}")))) ($tagged (preq:tag $request)))
     (if (str:starts-with $model "chatgpt:") (let $session (om:account) (chatgpt:structured-plan-purpose $model $tagged $session "coding")) (pcall:structured-plan $model $tagged "coding"))))
; An answer that was broken off, as it is streamed: its items first.
(= (om:streamed $body)
   (let* (($response (json-parse $body)) ((JsonArray $items) (json-object-get $response "output")))
     (str:join "" (append (map-atom $items $item (str:join "" ("data: {\"type\":\"response.output_item.done\",\"output_index\":" (if (== $item (car-atom $items)) "0" "1") ",\"item\":" (json-stringify $item) "}\n\n")))
                          ((str:join "" ("data: {\"type\":\"response.incomplete\",\"response\":" (json-stringify (llm:v1:with $response "output" (JsonArray ()))) "}\n\n")))))))
; What the model is asked, and how each kind of answer to it is read.
(= (om:outside $model $question)
   (let* (($plan (om:asked $model $question)) ($sent (om:sent $plan)) ($bodies (append (map-atom (om:kinds) $kind (om:says "responses" $kind)) ((om:streamed (om:says "responses" cut))))))
     (str:join "\n" (cons-atom $sent (map-atom $bodies $body (repr (om:received $plan $question $body)))))))
(= (om:received $plan $question $body)
   (let (PreparedProviderCallV1 $owner $transport) $plan
     (case (llm:decode-body $owner "e" "c" "responses" $body)
       (((llm:v1:completed $epoch $correlation $result)
          (case (llm:v1:project-chat-value $result 0)
            (((llm:v1:ok $chat) (if (!= $question text) $chat (let* (((llm:v1:ok $told) (llm:v1:render-outcome $chat)) ((llm:v1:ok $whole) (llm:v1:render-outcome $result))) (llm:decided $owner $told $whole))))
             ($why $why))))
        ($failed $failed)))))
(= (om:questions) (text summary session))
(= (om:pinned-outside "0" "openai:gpt-5.5") ("afb2d7ec06ce" "d6b841c233eb" "ab0f211a444d"))
(= (om:pinned-outside "0" "chatgpt:gpt-5.5") ("c1511e9b499a" "c966c2867550" "726f1743c31a"))
(= (om:pinned-outside "1" "openai:gpt-5.5") ("804ccdad2b6d" "d6b841c233eb" "ab0f211a444d"))
(= (om:pinned-outside "1" "chatgpt:gpt-5.5") ("e6234e7b5e5a" "c966c2867550" "726f1743c31a"))

(= (om:models) ("claude-opus-5-5" "kimi:k3.1-pro" "deepseek:deepseek-flash"))
(= (om:kinds) (calls words thought cut cut-words broken refused))
(= (om:digests $model)
   (let $texts (append ((om:plain $model) (om:foreign $model)) (map-atom (om:kinds) $kind (om:after $model $kind)))
     (map-atom $texts $text (str:byte-slice (str:sha256 $text) 0 12))))
; First plain and foreign, then the kinds in their order; with the commentary
; setting off and on.
(= (om:pinned "0" "claude-opus-5-5") ("eca852884f3f" "d1f47ebc4060" "d2107d24a22a" "b13412f09a34" "ba9a7a961dea" "b0a295c386e7" "b166190816b5" "0b4c2e76a0d0" "b166190816b5"))
(= (om:pinned "0" "kimi:k3.1-pro") ("bfc509d0e29e" "4d19f406cda7" "278b3fb1842f" "2c66a6c2e87a" "da45a9dd8508" "45a93d05384e" "c34bc62222ed" "aa6f3a922160" "02845ec302cc"))
(= (om:pinned "0" "deepseek:deepseek-flash") ("09a4514908cc" "7e33b029c61e" "06880c85a393" "f433fd96fd53" "5444681e9eec" "81f4d9c5498e" "c3596420e766" "256bf617b14a" "5444681e9eec"))
(= (om:pinned "1" "claude-opus-5-5") ("425048e348a5" "d6d7808c7d4d" "d91b00efba7d" "078ea63022f9" "7b56e7955150" "dd40bd0e57b1" "9355f1707be4" "00a8bb422b2e" "9355f1707be4"))
(= (om:pinned "1" "kimi:k3.1-pro") ("54e62b1cd791" "1f8eeee0bca0" "4b7a3c8a8156" "b7e9d9842e1a" "b1414c36c203" "da711ca8b276" "4fb2db29b6f6" "db0f85045643" "f00d2d42f934"))
(= (om:pinned "1" "deepseek:deepseek-flash") ("2ba51e989c58" "a76572f5d7a2" "25e2a008dd10" "887143376529" "5444681e9eec" "a398cf97c3c3" "33a049585435" "0ad5b7276ebd" "5444681e9eec"))
!(let* (($commentary (nt:required-env "METTACLAW_MODEL_COMMENTARY"))
        ($same (map-atom (om:models) $model
           (let $now (om:digests $model) (if (== $now (om:pinned $commentary $model)) True (let $_ (println! (NOW $commentary $model $now)) False))))))
   (nt:require the-other-models-are-sent-what-they-were (== $same (True True True))))
!(let* (($commentary (nt:required-env "METTACLAW_MODEL_COMMENTARY"))
        ($same (map-atom ("openai:gpt-5.5" "chatgpt:gpt-5.5") $model
           (let $now (map-atom (om:questions) $question (let $text (om:outside $model $question) (str:byte-slice (str:sha256 $text) 0 12)))
             (if (== $now (om:pinned-outside $commentary $model)) True (let $_ (println! (NOW $commentary $model $now)) False))))))
   (nt:require openais-models-are-asked-as-before-outside-the-tool-form (== $same (True True))))

; An answer that does not list what it holds is none, in this form as well.
!(let* (($_ (om:fresh "openai:gpt-5.5")) ($plan (om:plan "openai:gpt-5.5" () "[now]\nDay 7")))
   (nt:require openais-answer-without-a-list-of-items-is-none
     (== (map-atom ("" ",\"output\":null" ",\"output\":\"text\"") $output
            (let ($program $kept) (om:read $plan "responses" (str:join "" ("{\"id\":\"resp_1\",\"status\":\"completed\"" $output "}"))) $program))
         (map-atom (1 2 3) $n (repr (llm:v1:error unsupported-legacy-item))))))
!(let $_ (nt:all-ran 3) (println! UNIT_OTHER_MODELS_REQUESTS_OK))
