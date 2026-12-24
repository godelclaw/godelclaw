; Turns of OpenAI's models in their own form (src/tool_turns_cetta.metta), by
; the real loop, on both routes: what they are sent, what runs, and what goes
; back. The world's HTTP peer says what each answer is; the agent is
; tests/gpt_turns_guest.metta, and a second guest on the same world is the
; agent started again. Every command appends a word to a file, so what ran, and
; how often, can be read there.
!(import! &self ../runtime_probes_native.metta)
!(import! &self (library fs))
!(import! &self (library json))
!(import! &self (library list))
!(import! &self (library llm))
!(import! &self (library math))
!(import! &self (library re))
!(import! &self (library str))

(= (gt:root) (nt:required-env "TEST_REPOSITORY"))
(= (gt:core) (nt:required-env "NATIVE_TEST_CORE"))
(= (gt:world $name)
   (nq:world (gt:root) (gt:core) (gt:core) (nt:required-env "HOME") (nt:required-env "NATIVE_TEST_HTTP_FIXTURE") $name))

; ------------------------------------------------- what the model says, as items
(= (gt:join $parts) (str:join "" $parts))
(= (gt:quoted $text) (json-stringify (JsonString $text)))
(= (gt:thought $n) (gt:join ("{\"id\":\"rs_" $n "\",\"type\":\"reasoning\",\"summary\":[],\"encrypted_content\":\"THOUGHT+" $n "/==\"}")))
(= (gt:message $n $status $content) (gt:join ("{\"id\":\"msg_" $n "\",\"type\":\"message\",\"status\":\"" $status "\",\"role\":\"assistant\",\"phase\":\"commentary\",\"content\":[" $content "]}")))
(= (gt:words $n $text) (gt:message $n "completed" (gt:join ("{\"type\":\"output_text\",\"text\":" (gt:quoted $text) ",\"annotations\":[],\"logprobs\":[]}"))))
(= (gt:refusal $n $text) (gt:message $n "completed" (gt:join ("{\"type\":\"refusal\",\"refusal\":" (gt:quoted $text) "}"))))
(= (gt:call $n $status $name $arguments)
   (gt:join ("{\"id\":\"fc_" $n "\",\"type\":\"function_call\",\"status\":\"" $status "\",\"call_id\":\"call_" $n "\",\"name\":\"" $name "\",\"arguments\":" (gt:quoted $arguments) "}")))
(= (gt:does $world $word) (gt:join ("echo " $word " >> " (nq:path $world "ran"))))
; The same, and then the agent is gone, before what came of it is recorded.
(= (gt:dies $world $word) (gt:join ((gt:does $world $word) "; kill -9 $(cat " (nq:path $world "pid") "); sleep 5")))
(= (gt:shell $n $line) (gt:call $n "completed" "shell" (gt:join ("{\"command\": " (gt:quoted $line) "}"))))
(= (gt:ran $world) (if (fs:is-file (nq:path $world "ran")) (filter-atom (str:split "\n" (fs:read-text (nq:path $world "ran"))) $word (!= $word "")) ()))

; An answer as each route streams it: OpenAI's API says all of it again at the
; end, the ChatGPT route leaves the items out there.
(= (gt:event $name $data) (gt:join ("event: " $name "\ndata: {\"type\":\"" $name "\"," $data "}\n\n")))
(= (gt:done $items $at)
   (if (== $items ()) ""
     (str:concat (gt:event "response.output_item.done" (gt:join ("\"output_index\":" (repr $at) ",\"item\":" (car-atom $items)))) (gt:done (cdr-atom $items) (+ $at 1)))))
(= (gt:answer $route $n $end $items)
   (let* ((($status $why) (if (== $end "completed") ("completed" "null") ("incomplete" (gt:join ("{\"reason\":\"" $end "\"}")))))
          ($output (if (== $route "openai:") (str:join "," $items) "")))
     (str:concat (gt:done $items 0)
       (gt:event (str:concat "response." $status)
         (gt:join ("\"response\":{\"id\":\"resp_" $n "\",\"object\":\"response\",\"model\":\"gpt-5.5\",\"status\":\"" $status "\",\"incomplete_details\":" $why
                   ",\"error\":null,\"output\":[" $output "],\"usage\":{\"input_tokens\":30,\"output_tokens\":20,\"total_tokens\":50}}"))))))
(= (gt:says $world $n $body) (fs:write (nq:path $world (gt:join ("answer-" $n ".body"))) $body))

; ------------------------------------------------------------ the agent's turns
(= (gt:session $world)
   (gt:join ("{\"status\":\"ok\",\"value\":{\"credential_alias\":\"CHATGPT_FIXTURE\"},\"api_base\":" (gt:quoted (str:concat (nq:base $world) "/")) "}")))
; With other models in between, answers come whole, and public words beside the
; commands are asked for (src/commentary_contract_cetta.metta).
(= (gt:mixed? $turns) (nt:contains $turns "claude-"))
(= (gt:env $world $turns $window)
   (let* (($scope (str:concat (nq:base $world) "/")) ($none (nq:path $world "transformations")) ($_ (fs:make-directories $none 448)))
     (nq:overlay-env (nr:probe-env $world "tests/gpt_turns_guest.metta" (nt:required-env "HOME") none)
       (("OPENAI_API_KEY" "fixture-secret") ("KIMI_API_KEY" "fixture-secret") ("ANTHROPIC_API_KEY" "fixture-secret") ("SYNTHETIC_API_KEY" "fixture-secret")
        ("DEEPSEEK_API_KEY" "fixture-secret") ("DEEPSEEK_BASE_URL" (nq:base $world)) ("CETTA_IO_AUTH_LLM_DEEPSEEK_URL_PREFIX" $scope)
        ("CETTA_IO_AUTH_LLM_DEEPSEEK_ENV" "DEEPSEEK_API_KEY") ("CETTA_IO_AUTH_LLM_DEEPSEEK_HEADER" "Authorization") ("CETTA_IO_AUTH_LLM_DEEPSEEK_PREFIX" "Bearer ")
        ("CETTA_IO_AUTH_CHATGPT_FIXTURE_URL_PREFIX" $scope) ("CETTA_IO_AUTH_CHATGPT_FIXTURE_HEADER" "Authorization")
        ("CETTA_IO_AUTH_CHATGPT_FIXTURE_ENV" "CHATGPT_FIXTURE_TOKEN") ("CETTA_IO_AUTH_CHATGPT_FIXTURE_PREFIX" "Bearer ")
        ("CHATGPT_FIXTURE_TOKEN" "fixture-access-1") ("GPT_SESSION" (gt:session $world))
        ("METTACLAW_CONTEXT_WINDOW_TOKENS" $window) ("METTACLAW_OBSERVED_STRATEGY" "1") ("METTACLAW_COMMAND_BATCH_LIMIT" "1") ("METTACLAW_LLM_STREAM" (if (gt:mixed? $turns) "0" "1")) ("METTACLAW_MODEL_COMMENTARY" (if (gt:mixed? $turns) "1" "0"))
        ("METTACLAW_REASONING_EFFORT" (if (gt:mixed? $turns) "high" "default"))
        ("METTACLAW_STRATEGY_PATH" (nq:path $world "strategy.sqlite3")) ("METTACLAW_EFFECT_RECEIPT_PATH" (nq:path $world "effects.jsonl"))
        ; What a transformation adds is told apart, and not kept.
        ("METTACLAW_ITER_PROCESS_DIR" $none)
        ("SYNTHETIC_MODEL" "syn:large:text") ("GPT_TURNS" $turns)))))
; TURNS are taken one after the other, by a model that takes in WINDOW tokens:
; whether all of them were.
(= (gt:turns $world $turns) (gt:turns-within $world $turns "400000"))
(= (gt:turns-within $world $turns $window)
   (let* (($ran (proc:run ("./run.sh" "tests/gpt_turns_guest.metta") (gt:root) (gt:env $world $turns $window) 180000 4194304))
          ($_ (fs:write (nq:path $world "guest.out") (repr $ran))))
     (nt:contains (repr $ran) "GPT_TURNS_DONE")))
(= (gt:all $route $numbers) (str:join " " (map-atom $numbers $n (gt:join ($n "=" $route "gpt-5.5")))))
; The questions the model was asked, in their order; a list of models is no question.
(= (gt:asked $world) (gt:asked-from $world 1 (nq:posts $world)))
(= (gt:asked-from $world $n $all)
   (if (> $n $all) ()
     (let $rest (gt:asked-from $world (+ $n 1) $all)
       (if (str:starts-with (fs:read-text (nq:path $world (gt:join ("request-" (repr $n) ".headers")))) "POST ")
         (let $body (json-parse (fs:read-text (nq:path $world (gt:join ("request-" (repr $n) ".body"))))) (cons-atom $body $rest))
         $rest))))

; ------------------------------------------------------ what the API would refuse
(= (gt:text $value) (case $value (((JsonString $text) $text) ($other ""))))
(= (gt:list $value) (case $value (((JsonArray $items) $items) ($other ()))))
(= (gt:input $body) (gt:list (json-object-get $body "input")))
(= (gt:kind $item) (let $type (gt:text (json-object-get $item "type")) (if (== $type "") (gt:text (json-object-get $item "role")) $type)))
(= (gt:of $items $kind) (filter-atom $items $item (== (gt:kind $item) $kind)))
(= (gt:ids $items $kind) (map-atom (gt:of $items $kind) $item (gt:text (json-object-get $item "call_id"))))
; What is wrong with a request, () for nothing. Sources: OpenAI's specification
; (OpenAPI 2.3.0: FunctionTool, FunctionCallOutputItemParam, ReasoningItem,
; FunctionObject, CreateResponse) and what Codex holds its own requests to
; (core/src/context_manager/normalize.rs, core/tests/common/responses.rs
; validate_request_body_invariants, core/src/guardian/tests.rs). The ChatGPT
; plan takes functions in a namespace or as an item of the input
; (developers.openai.com/siwc/token-sharing-open-source/preview-limitations),
; and Codex sends that item before all others (core/src/client.rs).
(= (gt:faults $body)
   (let* (($input (gt:input $body)) ($tools (gt:offered $body)))
     (append (gt:walk $input ())
       (append (if (== (gt:ids $input "function_call") (gt:ids $input "function_call_output")) () (every-call-has-one-result-and-in-their-order))
         (append (if (and (== (json-object-get $body "store") (JsonBool False)) (== (gt:asks-for-thoughts? $body) (or (gt:plan? $body) (gt:effort? $body)))) ()
                   (nothing-is-stored-and-thoughts-are-asked-for-where-they-must-be))
           (append (if (== (gt:plan? $body) (== (json-object-get $body "tools") JsonNull)) () (the-plan-is-offered-functions-as-an-item-and-the-api-is-not))
             (if (and (!= $tools ()) (== () (filter-atom $tools $tool (gt:bad-tool? $tool)))) () (a-tool-has-a-name-and-says-strict-or-not))))))))
; The API gives thoughts encrypted without being asked where nothing is stored
; (developers.openai.com/api/docs/guides/reasoning), and refuses the question for
; some models that do not think. Those take no effort either: a request with one
; may ask. Codex asks the plan every time (core/src/client.rs).
(= (gt:asks-for-thoughts? $body) (== (json-object-get $body "include") (JsonArray ((JsonString "reasoning.encrypted_content")))))
(= (gt:effort? $body) (!= (preq:get (preq:get $body "reasoning" JsonNull) "effort" JsonNull) JsonNull))
; Only a request to the plan names the key of its cache.
(= (gt:plan? $body) (!= (json-object-get $body "prompt_cache_key") JsonNull))
; The functions a request offers: its tools, or the one group of its first item.
(= (gt:offered $body)
   (let $first (car-atom (gt:input $body))
     (if (== (gt:kind $first) "additional_tools") (gt:grouped (gt:list (json-object-get $first "tools"))) (gt:list (json-object-get $body "tools")))))
(= (gt:grouped $groups)
   (case $groups
     ((($group) (if (== (map-atom ("type" "name" "description") $key (json-object-get $group $key)) ((JsonString "namespace") (JsonString "functions") (JsonString "")))
                  (gt:list (json-object-get $group "tools")) ()))
      ($other ()))))
(= (gt:bad-tool? $tool)
   (or (!= (json-object-get $tool "type") (JsonString "function"))
     (or (!= (json-object-get $tool "strict") (JsonBool False))
       (or (== (json-object-get $tool "parameters") JsonNull) (not (gt:name? (gt:text (json-object-get $tool "name"))))))))
(= (gt:name? $name) (re:is-match (re:compile "\\A[A-Za-z0-9_-]{1,64}\\z") $name))
; The kind of an item the model gave, "" of one that we made: that has no id.
(= (gt:own-kind $item) (if (== (json-object-get $item "id") JsonNull) "" (gt:kind $item)))
; Item by item: CALLED are the calls so far.
(= (gt:walk $items $called)
   (if (== $items ()) ()
     (let* ((($item $rest) (decons-atom $items)) ($kind (gt:kind $item)) ($id (gt:text (json-object-get $item "call_id"))) ($status (json-object-get $item "status"))
            ($next (if (== $rest ()) "" (gt:own-kind (car-atom $rest)))) ($after (gt:walk $rest (if (== $kind "function_call") (cons-atom $id $called) $called)))
            ($more (if (and (== $kind "function_call_output") (not (is-alpha-member $id $called))) (cons-atom (a-result-follows-its-call $id) $after) $after))
            ($stated (if (or (== $status JsonNull) (== $status (JsonString "completed"))) $more (cons-atom (an-item-that-is-not-finished $kind) $more)))
            ($named (if (or (== $id "") (<= (str:char-length $id) 64)) $stated (cons-atom (a-call-id-of-more-than-64-characters $id) $stated))))
       (if (and (== $kind "reasoning") (not (is-alpha-member $next ("reasoning" "function_call" "message")))) (cons-atom a-thought-is-followed-by-what-it-led-to $named) $named))))

; The same request with one thing wrong in its INPUT, or in FIELD.
(= (gt:refuses? $body $fault $input) (let* (($items (JsonArray $input)) ($wrong (llm:v1:with $body "input" $items))) (is-alpha-member $fault (gt:faults $wrong))))
(= (gt:refuses-field? $body $fault $field $value) (let $wrong (llm:v1:with $body $field $value) (is-alpha-member $fault (gt:faults $wrong))))
(= (gt:without $items $kind $id) (filter-atom $items $item (or (!= (gt:kind $item) $kind) (!= (json-object-get $item "call_id") (JsonString $id)))))
(= (gt:changed $items $id $field $value) (map-atom $items $item (if (== (json-object-get $item "id") (JsonString $id)) (llm:v1:with $item $field $value) $item)))
(= (gt:says-strict $body $how) (JsonArray (map-atom (gt:offered $body) $tool (llm:v1:with $tool "strict" $how))))
; The input of a request to the plan, offering TOOLS in its first item instead.
(= (gt:offering $body $tools)
   (let (($first $rest) $named) ((decons-atom (gt:input $body)) $tools) (cons-atom (llm:v1:with $first "tools" $named) $rest)))
(= (gt:group $tools) (JsonArray ((JsonObject ((JsonPair "type" (JsonString "namespace")) (JsonPair "name" (JsonString "functions")) (JsonPair "description" (JsonString "")) (JsonPair "tools" $tools))))))

; ------------------------------------------------------------------ comparisons
(= (gt:first $n $items) (list:take $n $items))
; Each as one text, whatever the order of its keys.
(= (gt:texts $items) (map-atom $items $item (preq:canonical $item)))
; ITEMS, as they were said, stand together in INPUT.
(= (gt:stand? $items $input)
   (let* (($read (map-atom $items $item (json-parse $item))) ($said (gt:texts $read)) ($sent (gt:texts $input))) (gt:stand-in? $said (size-atom $said) $sent)))
(= (gt:stand-in? $said $size $input)
   (if (> $size (size-atom $input)) False
     (if (== $said (gt:first $size $input)) True (gt:stand-in? $said $size (cdr-atom $input)))))
; Whether LATER is EARLIER, whole, with more behind it.
(= (gt:goes-on? $earlier $later)
   (let* (($was (gt:texts (gt:input $earlier))) ($is (gt:texts (gt:input $later))))
     (and (== (gt:besides $earlier) (gt:besides $later)) (and (> (size-atom $is) (size-atom $was)) (== $was (gt:first (size-atom $was) $is))))))
; All but its last message, where the moment is told anew after a call that failed.
(= (gt:asks-again? $earlier $later)
   (let* (($was (gt:texts (gt:input $earlier))) ($is (gt:texts (gt:input $later))) ($n (- (size-atom $was) 1)))
     (and (== (gt:besides $earlier) (gt:besides $later)) (and (== (size-atom $is) (size-atom $was)) (== (gt:first $n $was) (gt:first $n $is))))))
(= (gt:besides (JsonObject $pairs)) (filter-atom $pairs $pair (let (JsonPair $name $value) $pair (!= $name "input"))))
(= (gt:result $body $id)
   (case (filter-atom (gt:of (gt:input $body) "function_call_output") $item (== (json-object-get $item "call_id") (JsonString $id)))
     ((($one) (gt:text (json-object-get $one "output"))) ($other ""))))
(= (gt:said-last $body) (let $said (gt:text (json-object-get (last (gt:input $body)) "content")) (if (== $said "") (gt:text (json-object-get (last (gt:input $body)) "output")) $said)))
(= (gt:has $text $words) (nt:contains $text $words))
(= (gt:every $answers) (== () (filter-atom $answers $answer (!= $answer True))))

; ------------------------------------------------------------- one conversation
; What the model says in each turn, and how that answer ends.
(= (gt:script $world)
   (let* (($one (gt:shell "1" (gt:does $world "one"))) ($four (gt:shell "4" (gt:does $world "four"))) ($five (gt:shell "5" (gt:does $world "five")))
          ($beside (gt:join ("Looking. (shell " (repr (gt:does $world "beside")) ")"))) ($alone (gt:join ("I wait. (shell " (repr (gt:does $world "alone")) ")")))
          ($two (gt:call "2" "completed" "command" (gt:join ("{\"text\": " (gt:quoted (gt:join ("((shell " (repr (gt:does $world "two")) ") (shell " (repr (gt:does $world "three")) "))"))) "}")))))
     (("1" "completed" ((gt:thought "1") (gt:words "1" $beside) $one (gt:thought "2") $two))
      ("2" "completed" ((gt:thought "3") (gt:words "2" $alone)))
      ("3" "completed" ((gt:call "3" "completed" "shell" "{\"command\": \"echo") $four (gt:call "10" "completed" "jobs" "")))
      ("4" "max_output_tokens" ((gt:thought "4") $five (gt:call "6" "incomplete" "shell" (gt:join ("{\"command\": \"" (gt:does $world "unfinished"))))))
      ("5" "max_output_tokens" ((gt:words "3" "I begin to") (gt:call "7" "incomplete" "shell" "{\"comm")))
      ("6" "completed" ((gt:thought "5") (gt:refusal "4" "I cannot help with that.")))
      ("7" "completed" ((gt:thought "6")))
      ("8" "content_filter" ((gt:thought "7") (gt:words "5" "This much I can say.")))
      ("9" "content_filter" ((gt:shell "8" (gt:does $world "six")) (gt:message "6" "incomplete" "")))
      ("10" "completed" ((gt:refusal "7" "Not that, but this.") (gt:shell "9" (gt:does $world "seven"))))
      ("11" "completed" ((gt:thought "8") (gt:shell "11" (gt:does $world "eight")) (gt:shell "12" (gt:dies $world "nine")) (gt:shell "13" (gt:does $world "never"))))
      ("12" "completed" ((gt:thought "9") (gt:shell "14" (gt:dies $world "ten"))))
      ("13" "completed" ((gt:call "15" "completed" "nop" "{}"))))))
; What of an answer can go back: how many of its first items.
(= (gt:stands) (5 2 3 2 0 2 0 2 1 2 4))
(= (gt:whole $script $n) (let (($number $end $items) $count) ((index-atom $script (- $n 1)) (index-atom (gt:stands) (- $n 1))) (gt:first $count $items)))
(= (gt:script-of $script $n) (let ($number $end $items) (index-atom $script (- $n 1)) $items))
(= (gt:numbers $n) (if (== $n 0) () (append (gt:numbers (- $n 1)) ($n))))
; The items of the first N answers that cannot go back, by their ids.
(= (gt:dropped $script $n)
   (if (== $n 0) ()
     (append (gt:dropped $script (- $n 1))
       (map-atom (list:drop (index-atom (gt:stands) (- $n 1)) (gt:script-of $script $n)) $item (let $read (json-parse $item) (json-object-get $read "id"))))))

(= (gt:conversation $route)
   (let* (($_ (println! (ROUTE $route))) ($world (gt:world "gpt")) ($script (gt:script $world))
          ($_ (map-atom $script $one (let ($n $end $items) $one (gt:says $world $n (gt:answer $route $n $end $items)))))
          ($killed (gt:turns $world (gt:all $route ("1" "2" "3" "4" "5" "6" "7" "8" "9" "10" "11")))) ($again (gt:turns $world (gt:all $route ("12")))) ($done (gt:turns $world (gt:all $route ("13"))))
          ($asked (gt:asked $world)) ($ran (gt:ran $world)) ($_ (nq:close $world))
          ($_ (nt:require every-turn-was-taken-and-two-were-stopped (and (== ($killed $again $done) (False False True)) (== (size-atom $asked) 13))))
          ; Every command that was called whole ran once and in its order, also
          ; when the agent was gone before it could record what came of it;
          ; nothing that stood in words did, and nothing unfinished.
          ($_ (nt:require each-command-ran-once-and-in-its-order (== $ran ("one" "two" "three" "four" "five" "six" "seven" "eight" "nine" "ten"))))
          ($_ (nt:require nothing-is-asked-that-the-api-refuses (== (map-atom $asked $body (gt:faults $body)) (map-atom $asked $body ()))))
          (($first $second $third $fourth $fifth $sixth $seventh $eighth $ninth $tenth $eleventh $twelfth $last) $asked)
          ($two (gt:result $second "call_2"))
          ($_ (nt:require each-result-goes-back-under-its-call
                (and (gt:has (gt:result $second "call_1") "SHELL_OK") (and (gt:has $two "[result 1 of 2: shell") (gt:has $two "[result 2 of 2: shell")))))
          ($input (gt:input $last)) ($numbers (gt:numbers 11))
          ($_ (nt:require an-answer-goes-back-as-it-came-with-its-thoughts-in-their-places
                (gt:every (map-atom $numbers $n (gt:stand? (gt:whole $script $n) $input)))))
          ($dropped (gt:dropped $script 11))
          ($_ (nt:require what-was-not-finished-or-led-to-nothing-does-not
                (and (== (size-atom $dropped) 5) (== () (filter-atom $input $item (is-alpha-member (json-object-get $item "id") $dropped))))))
          ($_ (nt:require every-request-begins-with-the-whole-one-before-it
                (gt:every (map-atom (($first $second) ($second $third) ($third $fourth) ($fourth $fifth) ($sixth $seventh) ($seventh $eighth) ($eighth $ninth) ($ninth $tenth) ($tenth $eleventh) ($eleventh $twelfth))
                            $pair (let ($was $is) $pair (gt:goes-on? $was $is))))))
          ; Where there is nothing to go on from, the same is asked again, with
          ; what happened; the turn has not taken what it was given.
          ($_ (nt:require an-answer-cut-off-before-its-first-command-is-told-so-and-nothing-else-changes
                (and (gt:asks-again? $fifth $sixth) (gt:has (gt:said-last $sixth) "before its first command was complete: nothing in it ran"))))
          ($_ (nt:require one-cut-off-later-is-told-what-ran (gt:has (gt:said-last $fifth) "its complete commands ran, the unfinished last one did not")))
          ($_ (nt:require arguments-that-cannot-be-read-are-the-result-of-that-call-alone
                (and (gt:has (gt:result $fourth "call_3") "the arguments of shell are no JSON object") (and (gt:has (gt:result $fourth "call_4") "SHELL_OK") (!= (gt:result $fourth "call_10") "")))))
          ($_ (nt:require words-a-refusal-a-thought-or-a-filter-alone-are-told-that-nobody-heard
                (gt:every (map-atom ($third $seventh $eighth $ninth) $body (str:starts-with (gt:said-last $body) (tools:unheard))))))
          ; Stopped in its second command: each call is told what became of it.
          ($_ (nt:require started-again-each-call-is-told-what-became-of-it
                (and (gt:has (gt:result $twelfth "call_11") "SHELL_OK")
                     (and (str:starts-with (gt:result $twelfth "call_12") "[result, outcome unknown]") (str:starts-with (gt:result $twelfth "call_13") "[result, not run]")))))
          ; Stopped in its first, nothing of the answer was kept: it is told as a
          ; call of ours, without the thought.
          ($calls (filter-atom $input $item (and (== (gt:kind $item) "function_call") (gt:has (gt:text (json-object-get $item "arguments")) "echo ten"))))
          ($_ (nt:require a-step-whose-answer-was-lost-is-told-as-a-call-of-ours
                (and (== (map-atom $calls $call (json-object-get $call "id")) (JsonNull)) (== () (filter-atom $input $item (== (json-object-get $item "id") (JsonString "rs_9"))))))))
     $last))
; The check is worth something: it finds what is wrong with a request, to the
; PLAN or by key (BODY).
(= (gt:checked $plan $body)
   (let* (($input (gt:input $body)) ($one-call-one-result every-call-has-one-result-and-in-their-order) ($asked nothing-is-stored-and-thoughts-are-asked-for-where-they-must-be)
          ($placed the-plan-is-offered-functions-as-an-item-and-the-api-is-not) ($shaped a-tool-has-a-name-and-says-strict-or-not) ($offered (JsonArray (gt:offered $plan)))
          ($late (filter-atom $input $item (and (== (gt:kind $item) "function_call_output") (== (json-object-get $item "call_id") (JsonString "call_1"))))) ($gone (gt:without $input "function_call_output" "call_1"))
          ($long (str:join "" (map-atom (gt:numbers 65) $n "x"))))
     (nt:require what-the-api-refuses-is-found
       (and (== ((gt:faults $plan) (gt:faults $body)) (() ()))
            (gt:every ((gt:refuses? $body $one-call-one-result $gone)
                       (gt:refuses? $body $one-call-one-result (append $gone $late))
                       (gt:refuses? $body (a-result-follows-its-call "call_1") (gt:without $input "function_call" "call_1"))
                       (gt:refuses? $body a-thought-is-followed-by-what-it-led-to (gt:without $input "function_call" "call_2"))
                       (gt:refuses? $body (an-item-that-is-not-finished "function_call") (gt:changed $input "fc_1" "status" (JsonString "in_progress")))
                       (gt:refuses? $body (a-call-id-of-more-than-64-characters $long) (gt:changed $input "fc_1" "call_id" (JsonString $long)))
                       (gt:refuses-field? $body $asked "store" (JsonBool True)) (gt:refuses-field? $plan $asked "include" (JsonArray ()))
                       (gt:refuses-field? $body $asked "include" (json-object-get $plan "include"))
                       (gt:refuses-field? $body $asked "reasoning" (JsonObject ((JsonPair "effort" (JsonString "high")))))
                       (gt:refuses-field? $body $shaped "tools" (gt:says-strict $body JsonNull)) (gt:refuses-field? $body $shaped "tools" (gt:says-strict $body (JsonBool True)))
                       (gt:refuses? $plan $shaped (gt:offering $plan (gt:group (gt:says-strict $plan JsonNull)))) (not (gt:refuses? $plan $shaped (gt:offering $plan (gt:group $offered))))
                       (gt:refuses-field? $plan $placed "tools" $offered) (gt:refuses-field? $body $placed "prompt_cache_key" (JsonString "k")) (gt:refuses? $plan $shaped (cdr-atom (gt:input $plan)))))))))


; ----------------------------------------------------- other models in between
; What another model says in turn N: a thought of its own, and one command.
(= (gt:of-another $model $n $line)
   (let* (($asks (gt:join ("{\"command\": " (gt:quoted $line) "}"))) ($thought (str:concat "ANOTHERS+" $n)))
     (case $model
       (("claude-opus-5-5"
          (gt:join ("{\"id\":\"msg_" $n "\",\"type\":\"message\",\"role\":\"assistant\",\"model\":\"m\",\"stop_reason\":\"tool_use\",\"usage\":{\"input_tokens\":1,\"output_tokens\":1},\"content\":["
                    "{\"type\":\"thinking\",\"thinking\":\"\",\"signature\":\"" $thought "\"},{\"type\":\"tool_use\",\"id\":\"toolu_" $n "\",\"name\":\"shell\",\"input\":" $asks "}]}")))
        ("kimi:k3.1-pro"
          (gt:answer "kimi:" $n "completed" ((gt:join ("{\"id\":\"rs_" $n "\",\"type\":\"reasoning\",\"summary\":[],\"encrypted_content\":\"" $thought "\"}")) (gt:shell $n $line))))
        ("deepseek:deepseek-flash"
          (gt:chat "tool_calls" (gt:join ("\"content\":null,\"reasoning_content\":\"" $thought "\",\"tool_calls\":[{\"id\":\"call_" $n "\",\"type\":\"function\",\"function\":{\"name\":\"shell\",\"arguments\":" (gt:quoted $asks) "}}]"))))
        ; This one writes its commands, as OpenAI's did before.
        ($writes (gt:chat "stop" (gt:join ("\"content\":" (gt:quoted (gt:join ("((shell " (repr $line) "))"))) ",\"reasoning_content\":\"" $thought "\""))))))))
(= (gt:chat $end $says)
   (gt:join ("{\"id\":\"r\",\"object\":\"chat.completion\",\"model\":\"m\",\"choices\":[{\"index\":0,\"finish_reason\":\"" $end "\",\"message\":{\"role\":\"assistant\"," $says "}}],\"usage\":{\"prompt_tokens\":1,\"completion_tokens\":1}}")))
(= (gt:own $world $n $word) ((gt:thought $n) (gt:words $n "On to it.") (gt:shell $n (gt:does $world $word))))
; Both routes in one conversation: the thoughts of the one are not the other's.
(= (gt:changing)
   (let* (($world (gt:world "models")) ($key "openai:gpt-5.5") ($plan "chatgpt:gpt-5.5") ($kimi "kimi:k3.1-pro") ($claude "claude-opus-5-5") ($deepseek "deepseek:deepseek-flash")
          ($models ("syn:large:text" $key $kimi $plan $claude $deepseek $key $plan $plan $kimi $claude $deepseek $key))
          ($words ("one" "two" "three" "four" "five" "six" "seven" "eight" "nine" "ten" "eleven" "twelve"))
          ($_ (map-atom (gt:numbers 12) $i
             (let* (($n (repr $i)) ($word (index-atom $words (- $i 1))) ($model (index-atom $models (- $i 1))))
               (gt:says $world $n (if (== $model $key) (gt:answer "openai:" $n "completed" (gt:own $world $n $word))
                                    (if (== $model $plan) (gt:answer "chatgpt:" $n "completed" (gt:own $world $n $word)) (gt:of-another $model $n (gt:does $world $word))))))))
          ($_ (gt:says $world "13" (gt:answer "openai:" "13" "completed" ((gt:call "13" "completed" "nop" "{}")))))
          ($done (gt:turns $world (str:join " " (map-atom (gt:numbers 13) $i (gt:join ((repr $i) "=" (index-atom $models (- $i 1))))))))
          ($asked (gt:asked $world)) ($ran (gt:ran $world)) ($_ (nq:close $world))
          ($_ (nt:require each-model-took-its-turn-and-its-command-ran-once (and $done (and (== (size-atom $asked) 13) (== $ran $words)))))
          (($first $second $third $fourth $fifth $sixth $seventh $eighth $ninth $tenth $eleventh $twelfth $last) $asked) ($ours ($second $fourth $seventh $eighth $ninth $last))
          ($by-key (gt:input $last)) ($by-plan (gt:input $ninth)) ($calls (gt:of $by-key "function_call")) ($told (gt:of $by-key "function_call_output"))
          ($_ (nt:require nothing-is-asked-that-the-api-refuses-after-another-model (== (map-atom $ours $body (gt:faults $body)) (map-atom $ours $body ()))))
          ($_ (nt:require its-own-answers-go-back-as-they-came
                (gt:every ((gt:stand? (gt:own $world "2" "two") $by-key) (gt:stand? (gt:own $world "7" "seven") $by-key)
                           (gt:stand? (gt:own $world "4" "four") $by-plan) (gt:stand? (gt:own $world "8" "eight") $by-plan)))))
          ($_ (nt:require a-step-of-another-model-is-a-call-with-its-result
                (and (gt:every (map-atom $words $word (== 1 (size-atom (filter-atom $calls $call (gt:has (gt:text (json-object-get $call "arguments")) (gt:join ("echo " $word " "))))))))
                     (== (map-atom $told $one (gt:has (gt:text (json-object-get $one "output")) "SHELL_OK")) (map-atom $words $word True)))))
          ($_ (nt:require no-model-is-given-the-thoughts-of-another
                (and (and (== (gt:thoughts $by-key) ("rs_2" "rs_7")) (== (gt:thoughts $by-plan) ("rs_4" "rs_8")))
                     (and (== () (filter-atom $ours $body (gt:has (json-stringify $body) "ANOTHERS+")))
                          (== () (filter-atom ($first $third $fifth $sixth $tenth $eleventh $twelfth) $body (gt:has (json-stringify $body) "THOUGHT+")))))))
          ; They have no tool named metta, and are not told how to do without it.
          ($_ (nt:require openais-models-are-not-told-of-a-tool-they-do-not-have
                (== (map-atom ($second $third $fourth) $body (gt:has (json-stringify $body) "If there is no metta tool")) (False True False))))
          ($_ (nt:require each-of-the-others-is-given-its-own
                (gt:every (map-atom (($tenth "3") ($eleventh "5") ($twelfth "6")) $pair (let ($body $n) $pair (gt:has (json-stringify $body) (str:concat "ANOTHERS+" $n))))))))
     (nt:require the-same-model-goes-on-from-its-last-request (gt:goes-on? $eighth $ninth))))
(= (gt:thoughts $input) (map-atom (gt:of $input "reasoning") $item (gt:text (json-object-get $item "id"))))

; ------------------------------------------------- a summary, asked in between
; When a conversation grows too long, the model is asked to sum up its older
; part, as the next message of it (src/context_compaction.metta). Here it does,
; or it calls something INSTEAD; then that is not run, and the record alone is
; asked about.
(= (gt:thinks-long $n)
   (let $much (gt:join (map-atom (gt:numbers 400) $i "Every+line+of+this+thought+is+a+hundred+bytes+long+and+as+opaque+as+any+other+that+the+model+gives+away/"))
     (gt:join ("{\"id\":\"rs_" $n "\",\"type\":\"reasoning\",\"summary\":[],\"encrypted_content\":\"" $much "\"}"))))
(= (gt:next $world $after $body) (fs:write (nq:path $world (gt:join ("response-" (repr (+ (nq:posts $world) $after)) ".body"))) $body))
(= (gt:summary $route $instead)
   (let* (($_ (println! (SUMMARY $route $instead))) ($world (gt:world "summary")) ($thoughts (map-atom ("1" "2" "3") $n (gt:thinks-long $n)))
          ($_ (map-atom ("1" "2" "3") $n (gt:says $world $n (gt:answer $route $n "completed" ((gt:thinks-long $n) (gt:shell $n (gt:does $world $n)))))))
          ($_ (gt:says $world "4" (gt:answer $route "4" "completed" ((gt:shell "4" (gt:does $world "4"))))))
          ($grown (gt:turns $world (gt:all $route ("1" "2" "3"))))
          ($handoff (gt:answer $route "5" "completed" ((gt:thought "5") (gt:words "5" "{\"kind\": \"godelclaw-handoff-v1\", \"summary\": \"SUMMED-UP\", \"claims\": []}"))))
          ($_ (if $instead (let $_ (gt:next $world 1 (gt:answer $route "6" "completed" ((gt:shell "6" (gt:does $world "instead"))))) (gt:next $world 2 $handoff)) (gt:next $world 1 $handoff)))
          ; Room for what stands in every request and, tight, for those three
          ; steps, beside the longest answer. The peer's answers state made-up
          ; sizes; so 2.5 bytes count as a token, as before any was measured.
          ($_ (fs:write (nq:path $world "context-token-calibration.json") "{}"))
          ($first (json-stringify (car-atom (gt:asked $world)))) ($window (+ 32768 (math:ceil (/ (+ (str:byte-length $first) 132000) 2.5))))
          ($done (gt:turns-within $world (gt:all $route ("4")) (repr $window)))
          ($asked (gt:asked $world)) ($ran (gt:ran $world)) ($_ (nq:close $world))
          ($question (index-atom $asked 3)) ($next (last $asked)))
     (nt:require a-summary-is-asked-for-in-the-conversation-and-stands-in-it-then
       (gt:every ($grown $done (== $ran ("1" "2" "3" "4")) (== (size-atom $asked) (if $instead 6 5))
                  (== (gt:faults $question) ()) (gt:goes-on? (index-atom $asked 2) $question) (gt:has (gt:said-last $question) "Write the summary that will stand in its place")
                  (== (gt:offered (index-atom $asked (if $instead 4 2))) (if $instead () (gt:offered $question)))
                  (== (gt:faults $next) ()) (gt:has (json-stringify $next) "SUMMED-UP") (== (gt:thoughts (gt:input $next)) ("rs_3")))))))

!(gt:summary "chatgpt:" False)
!(gt:summary "openai:" True)
!(let* (($plan (gt:conversation "chatgpt:")) ($_ (println! CHATGPT_ROUTE_READ)) ($key (gt:conversation "openai:")) ($_ (println! OPENAI_ROUTE_READ))) (gt:checked $plan $key))
!(gt:changing)
!(let $_ (nt:all-ran 37) (println! UNIT_GPT_TOOL_TURNS_OK))
