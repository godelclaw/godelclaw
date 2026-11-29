; The native call boundary on its ledger: a capacity refusal is not a replay
; of a claimed plan; an invalid activity is not capacity and settles its
; unsent request; a completed call records its usage, and a second delivery
; of the same plan answers nothing; a rate-limited failure fails the call and
; holds the provider's cooldown; a local write whose commit is unknown is read
; back before it is written again, without another request; and evidence the
; plan did not capture is refused and releases the call. A guest changes its
; environment and turn where the retired test's Python fixtures did.
!(import! &self ./provider_native_qualification.metta)
!(import! &self (library list))

; Guest prologue: the environment over a state, as a Python fixture set it.
(= (nb:prologue)
   (str:join "\n" (
     "!(bind! &nb-env (new-state ()))"
     "(= (nb:lookup $rows $name) (if (== $rows ()) NbUnset (let (($key $value) $rest) (decons-atom $rows) (if (== $key $name) $value (nb:lookup $rest $name)))))"
     "!(match &self (= (system:getenv-or-default $name $default) $body) (remove-atom &self (= (system:getenv-or-default $name $default) $body)))"
     "(= (system:getenv-or-default $name $default) (let $set (nb:lookup (get-state &nb-env) $name) (if (== $set NbUnset) (__cetta_lib_system_getenv_or_default $name $default) $set)))"
     "(= (nb:scope $name $lane) (change-state! &nb-env ((\"METTACLAW_ACTIVITY_CALL_SCOPE\" $name) (\"METTACLAW_ACTIVITY_CALL_LANE\" $lane))))"
     "")))
(= (nb:call-field $row $index)
   (case $row (((llm:call $id $e $pid $s $c $u $state $g $t $so $b $q $r $activity $lane $purpose $n)
                (index-atom ($id $e $pid $s $c $u $state $g $t $so $b $q $r $activity $lane $purpose $n) $index))
               ($other-row none))))
(= (nb:calls $world $index) (map-atom (nq:rows $world "calls") $row (nb:call-field $row $index)))
(= (nb:request-statuses $world)
   (map-atom (nq:rows $world "requests") $row (case $row (((llm:request $id $st $rv $status $o $p $m $f $ow $fp) $status) ($other-request none)))))
(= (nb:request-outputs $world)
   (map-atom (nq:rows $world "requests") $row (case $row (((llm:request $id $st $rv $status $output $p $m $f $ow $fp) $output) ($other-output none)))))
(= (nb:events $world)
   (map-atom (nq:rows $world "events") $row (case $row (((llm:event $n $call $event $time $detail) ($event $detail)) ($other-event none)))))
(= (nb:event-names $world) (map-atom (nb:events $world) $pair (car-atom $pair)))
(= (nb:event-detail $world $name)
   (let $found (filter-atom (nb:events $world) $pair (== (car-atom $pair) $name))
     (if (== $found ()) JsonNull (preq:parse (index-atom (car-atom $found) 1)))))
(= (nb:sorted $items) (sort-strings $items))

(= (nb:capacity $root $sdk $core $artifacts $fixture)
   (let* (($world (nq:world $root $sdk $core $artifacts $fixture "boundary-capacity"))
          ($result (nq:guest $world "fixture-model" "petta"
                     (str:join "" ((nb:prologue)
                       "!(let* (($held (nb:scope \"holder\" \"background\")) ($owner (pcall:command-plan \"fixture-model\" 42 \"low\" \"input\"))"
                       " ($owned (account:claim (llm:owner $owner))) ($contending (nb:scope \"contender\" \"background\"))"
                       " ($other (pcall:command-plan \"fixture-model\" 42 \"low\" \"input\")) ($refused (llm:run $other)))"
                       " (println! (REPLAY (llm:begin $owner))))"))
                     (("METTACLAW_ACTIVITY_CALL_CAPACITY" "2") ("METTACLAW_ACTIVITY_INTERACTIVE_RESERVE" "1"))))
          ($out (nq:output $result)) ($err (nq:stderr $result))
          ($_ (nt:require a-capacity-refusal-is-reported-as-admission-denied
                (and (nt:contains $err "; reason=native-call-capacity") (nt:contains $err "failed provider turn: AdmissionDenied;"))))
          ($_ (nt:require a-claimed-plan-replays-as-a-duplicate-not-as-capacity
                (and (nt:contains $out "(REPLAY (llm:v1:failed duplicate duplicate duplicate-plan not-started))")
                     (and (nt:equal (nb:calls $world 13) ("holder")) (nt:equal (nb:calls $world 6) ("claimed"))))))
          ($_ (nt:require the-refused-request-fails-and-the-held-one-waits-and-nothing-is-sent
                (and (nt:equal (nb:sorted (nb:request-statuses $world)) ("failed" "pending")) (nt:equal (nq:posts $world) 0))))
          ($_ (nq:close $world)))
     True))

(= (nb:invalid-activity $root $sdk $core $artifacts $fixture $name $scope $lane)
   (let* (($world (nq:world $root $sdk $core $artifacts $fixture $name))
          ($result (nq:guest $world "fixture-model" "petta"
                     (str:join "" ((nb:prologue)
                       "!(let* (($set (nb:scope " (preq:repr $scope) " " (preq:repr $lane) ")) ($plan (pcall:command-plan \"fixture-model\" 42 \"low\" \"input\")))"
                       " (println! (REFUSED (llm:run $plan))))"))
                     ()))
          ($text (str:concat (nq:output $result) (nq:stderr $result)))
          ($held (and (and (not (nt:contains $text "native-call-capacity")) (not (nt:contains $text "duplicate native plan")))
                      (and (nt:equal (nb:request-statuses $world) ("failed"))
                           (and (nt:equal (nq:rows $world "calls") ()) (nt:equal (nq:posts $world) 0)))))
          ($_ (nq:close $world)))
     $held))

(= (nb:success $root $sdk $core $artifacts $fixture)
   (let* (($world (nq:world $root $sdk $core $artifacts $fixture "boundary-success"))
          ($_ (fs:write (nq:path $world "response.body")
                "{\"id\":\"fixture\",\"choices\":[{\"message\":{\"role\":\"assistant\",\"content\":\"(nop)\"},\"finish_reason\":\"stop\"}],\"usage\":{\"prompt_tokens\":10,\"completion_tokens\":2,\"prompt_tokens_details\":{\"cached_tokens\":4}}}"))
          ($out (nq:output (nq:guest $world "fixture-model" "petta"
                  (str:join "" ("!(let* (($a (turn:put \"turn\" \"wake-7\")) ($b (turn:put \"trigger\" \"heartbeat-event\"))"
                    " ($plan (pcall:command-plan \"fixture-model\" 42 \"low\" \"input\"))"
                    " ($c (turn:put \"turn\" \"wake-8\")) ($d (turn:put \"trigger\" \"operator-event\")))"
                    " (progn (println! (FIRST (llm:run $plan))) (println! (SECOND (llm:run $plan)))))"))
                  ())))
          ($usage (nb:event-detail $world "usage"))
          ($request (nb:event-detail $world "request"))
          ($_ (nt:require a-completed-call-answers-once-and-a-second-delivery-nothing
                (and (and (nt:contains $out "(FIRST \"(nop)\")") (nt:contains $out "(SECOND \"()\")"))
                     (and (nt:equal (nq:posts $world) 1)
                          (and (nt:equal (nb:request-statuses $world) ("completed")) (nt:equal (nb:calls $world 6) ("completed")))))))
          ($_ (nt:require the-call-records-every-event-its-usage-and-the-plans-origin
                (and (nt:equal (nb:sorted (nb:event-names $world)) (nb:sorted ("recording-started" "admitted" "claimed" "request" "submitted" "usage" "completed")))
                     (and (nt:equal (preq:canonical (preq:get $usage "counts" JsonNull)) "{\"cached_tokens\":4,\"input_tokens\":10,\"output_tokens\":2}")
                          (and (nt:equal (preq:get $request "trigger" JsonNull) (preq:string "heartbeat-event"))
                               (nt:equal (preq:get $request "turn_id" JsonNull) (preq:string "wake-7")))))))
          ($_ (nq:close $world)))
     True))

(= (nb:cooldown $root $sdk $core $artifacts $fixture)
   (let* (($world (nq:world $root $sdk $core $artifacts $fixture "boundary-cooldown"))
          ($_ (fs:write (nq:path $world "status") "429"))
          ($_ (fs:write (nq:path $world "response.body") "{\"error\":{\"message\":\"rate limited\"}}"))
          ($out (nq:output (nq:guest $world "fixture-model" "petta"
                  "!(println! (FIRST (llm:command \"fixture-model\" 42 \"low\" \"input\")))\n!(println! (AGAIN (llm:command \"fixture-model\" 42 \"low\" \"again\")))"
                  ())))
          ($_ (nt:require a-rate-limited-call-fails-and-holds-the-providers-cooldown
                (and (and (not (nt:contains $out "(nop)")) (nt:equal (nq:posts $world) 1))
                     (and (and (nt:equal (nb:request-statuses $world) ("failed")) (nt:equal (nb:calls $world 6) ("failed")))
                          (and (nt:contains (repr (nq:rows $world "cooldowns")) "\"synthetic\"")
                               (and (nt:equal (size-atom (filter-atom (nb:event-names $world) $e (== $e "admitted"))) 1)
                                    (nt:equal (filter-atom (nb:event-names $world) $e (== $e "usage")) ())))))))
          ($_ (nq:close $world)))
     True))

(= (nb:unknown-commit $root $sdk $core $artifacts $fixture)
   (let* (($world (nq:world $root $sdk $core $artifacts $fixture "boundary-unknown-commit"))
          ($legacy (preq:repr "{\"id\":\"fixture\",\"choices\":[{\"message\":{\"role\":\"assistant\",\"content\":\"(nop)\"},\"finish_reason\":\"stop\"}],\"usage\":{\"prompt_tokens\":10,\"completion_tokens\":2}}"))
          ($out (nq:output (nq:guest $world "fixture-model" "petta"
                  (str:join "" ("!(let* (($plan (llm:owner (pcall:command-plan \"fixture-model\" 42 \"low\" \"input\")))"
                    " ($claim (account:claim $plan)) ($epoch (call:fact $plan \"epoch\" \"\")) ($id (call:correlation $plan)))"
                    " (println! (RESULT (account:finished $plan (account:metadata $plan) $epoch $id " $legacy " \"{}\""
                    " (JsonObject ((JsonPair \"prompt_tokens\" 10) (JsonPair \"completion_tokens\" 2))) CommentaryNotAppliedV1"
                    " (LedgerError (Error ledger-client:call uncertain))))))"))
                  ())))
          ($usage (nb:event-detail $world "usage"))
          ($_ (nt:require an-unknown-commit-is-read-back-before-it-is-written-again
                (and (and (nt:contains $out "(nop)") (nt:equal (nq:posts $world) 0))
                     (and (and (nt:equal (nb:request-statuses $world) ("completed")) (nt:equal (nb:calls $world 6) ("completed")))
                          (and (nt:equal (size-atom (filter-atom (nb:event-names $world) $e (== $e "usage"))) 1)
                               (and (nt:equal (preq:get (preq:get $usage "counts" JsonNull) "input_tokens" JsonNull) (preq:number "10"))
                                    (nt:equal (preq:get (preq:get $usage "counts" JsonNull) "output_tokens" JsonNull) (preq:number "2"))))))))
          ($_ (nq:close $world)))
     True))

(= (nb:precommit $root $sdk $core $artifacts $fixture)
   (let* (($world (nq:world $root $sdk $core $artifacts $fixture "boundary-precommit"))
          ($out (nq:output (nq:guest $world "fixture-model" "petta"
                  (str:join "" ("(= (fixture:capped $pairs) (if (== $pairs ()) () (let (JsonPair $k $v) (car-atom $pairs) (cons-atom (if (== $k \"cap\") (JsonPair \"cap\" 1) (JsonPair $k $v)) (fixture:capped (cdr-atom $pairs))))))\n"
                    "!(let* (($plan (pcall:command-plan \"fixture-model\" 42 \"low\" \"input\")) ($pending (llm:begin $plan))"
                    " ((NativeCallOwnerV1 $host (JsonObject $facts) $seal) (llm:owner $plan))"
                    " ($injected (NativeCallOwnerV1 $host (JsonObject (fixture:capped $facts)) $seal)))"
                    " (println! (RESULT (llm:after-submit $injected $pending))))"))
                  ())))
          ($_ (nt:require evidence-the-plan-did-not-capture-is-refused-and-releases-the-call
                (and (nt:contains $out "(RESULT \"()\")")
                     (and (nt:equal (nb:request-statuses $world) ("failed")) (nt:equal (nb:calls $world 6) ("failed"))))))
          ($_ (nq:close $world)))
     True))

!(import! &self ./fixtures/llm_boundary_reference.metta)
(= (nb:recorded-command $protocol)
   (case (collapse (match &self (lb-command $protocol $path $model $body) ($path $model $body))) ((($row) $row) ($none-recorded ()))))
(= (nb:recorded-cache) (case (collapse (match &self (lb-anthropic-cache $prompt $body $observation) ($prompt $body $observation))) ((($row) $row) ($none-cached ()))))
(= (nb:recorded-decoded) (collapse (match &self (lb-decoded $protocol $wire $expected) ($protocol $wire $expected))))
(= (nb:headers $world) (str:lower (fs:read-text (nq:path $world "request-1.headers"))))
(= (nb:body $world $n) (preq:parse (fs:read-text (nq:path $world (str:concat "request-" (str:concat (repr $n) ".body"))))))
(= (nb:texts $items) (case $items (((JsonArray $all) (map-atom $all $item (preq:get $item "text" JsonNull))) ($not-texts ()))))
(= (nb:marked $items) (case $items (((JsonArray $all) (filter-atom (map-atom (list:range 0 (size-atom $all)) $i ($i (index-atom $all $i))) $pair (preq:has (index-atom $pair 1) "cache_control"))) ($not-marked ()))))

; A usage count that is not a number fails the call cleanly, on the chat and
; the Anthropic route, and strands nothing.
(= (nb:malformed-usage $root $sdk $core $artifacts $fixture $name $model $reply)
   (let* (($world (nq:world $root $sdk $core $artifacts $fixture $name))
          ($_ (fs:write (nq:path $world "response.body") $reply))
          ($out (nq:output (nq:guest $world $model "petta" (str:join "" ("!(println! (RESULT (llm:command " (preq:repr $model) " 42 \"low\" \"input\")))")) ())))
          ($held (and (and (not (nt:contains $out "(nop)")) (nt:equal (nq:posts $world) 1))
                      (and (nt:equal (nb:request-statuses $world) ("failed"))
                           (and (nt:equal (nb:request-outputs $world) (none)) (nt:equal (nb:calls $world 6) ("failed"))))))
          ($_ (nq:close $world)))
     $held))

; A description the ledger refuses releases the claim before any request.
(= (nb:describe-fault $root $sdk $core $artifacts $fixture)
   (let* (($world (nq:world $root $sdk $core $artifacts $fixture "boundary-describe-fault"))
          ($out (nq:output (nq:guest $world "fixture-model" "petta"
                  (str:join "\n" (
                    "!(bind! &nb-refusals (new-state 0))"
                    "!(match &self (= (lp:native $verb $arguments) $body) (add-atom &self (= (nb:real-native $verb $arguments) $body)))"
                    "!(match &self (= (lp:native $verb $arguments) $body) (remove-atom &self (= (lp:native $verb $arguments) $body)))"
                    "(= (lp:native $verb $arguments) (if (== $verb \"llm-describe\") (let $n (change-state! &nb-refusals (+ (get-state &nb-refusals) 1)) (LedgerError (Error ledger-client:call refused))) (nb:real-native $verb $arguments)))"
                    "!(println! (RESULT (llm:command \"fixture-model\" 42 \"low\" \"input\")))"
                    "!(println! (REFUSALS (get-state &nb-refusals)))"))
                  ())))
          ($_ (nt:require a-refused-description-releases-the-claim-before-any-request
                (and (and (not (nt:contains $out "(nop)")) (and (nt:equal (nq:posts $world) 0) (not (nt:contains $out "(REFUSALS 0)"))))
                     (and (nt:equal (nb:request-statuses $world) ("failed"))
                          (and (nt:equal (nb:request-outputs $world) (0)) (nt:equal (nb:calls $world 6) ("failed")))))))
          ($_ (nq:close $world)))
     True))

; A coding and a compaction call keep their purposes in the ledger and in
; their request events.
(= (nb:purposes $root $sdk $core $artifacts $fixture)
   (let* (($world (nq:world $root $sdk $core $artifacts $fixture "boundary-purposes"))
          ($out (nq:output (nq:guest $world "fixture-model" "petta"
                  (str:join "\n" (
                    "!(llm:run (llm:structured-plan (json-parse \"{\\\"model\\\": \\\"fixture-model\\\", \\\"max_tokens\\\": 42, \\\"messages\\\": [{\\\"role\\\": \\\"user\\\", \\\"content\\\": \\\"input\\\"}]}\") \"coding\"))"
                    "!(llm:run (pcall:command-plan-purpose \"fixture-model\" 42 \"low\" \"input\" \"compaction\"))"
                    "!(println! NATIVE_PURPOSES_OK)"))
                  ())))
          ($pairs (map-atom (nq:rows $world "calls") $row ((nb:call-field $row 15) (nb:call-field $row 6))))
          ($purposes (map-atom (filter-atom (nb:events $world) $pair (== (car-atom $pair) "request")) $pair
                       (preq:get (preq:parse (index-atom $pair 1)) "purpose" JsonNull)))
          ($_ (nt:require coding-and-compaction-keep-their-purposes
                (and (and (nt:contains $out "NATIVE_PURPOSES_OK") (nt:equal (nq:posts $world) 2))
                     (and (and (== (size-atom $pairs) 2) (and (nb:member? ("coding" "completed") $pairs) (nb:member? ("compaction" "completed") $pairs)))
                          (and (== (size-atom $purposes) 2)
                               (and (nb:member? (preq:string "coding") $purposes) (nb:member? (preq:string "compaction") $purposes)))))))
          ($_ (nq:close $world)))
     True))
(= (nb:member? $x $items) (if (== $items ()) False (if (== (car-atom $items) $x) True (nb:member? $x (cdr-atom $items)))))

; A subscription structured call returns its tool call and reasoning, and the
; next call sends them back with the tool's result.
(= (nb:subscription-structured $root $sdk $core $artifacts $fixture)
   (let* (($world (nq:world $root $sdk $core $artifacts $fixture "boundary-subscription-structured"))
          ($_ (fs:write (nq:path $world "response.body")
                "{\"id\":\"r\",\"status\":\"completed\",\"output\":[{\"id\":\"reason\",\"type\":\"reasoning\",\"encrypted_content\":\"opaque-fixture\"},{\"id\":\"item\",\"type\":\"function_call\",\"call_id\":\"c17\",\"name\":\"inspect\",\"arguments\":\"{}\"}],\"usage\":{\"input_tokens\":10,\"output_tokens\":2}}"))
          ($base (nq:base $world))
          ($session (preq:repr (str:join "" ("{\"value\": {\"credential_alias\": \"STRUCTURED_FIXTURE\"}, \"api_base\": \"" $base "/\"}"))))
          ($head "{\"model\": \"session\", \"max_tokens\": 256, \"cache_messages\": true, \"tools\": [{\"type\": \"function\", \"function\": {\"name\": \"inspect\", \"description\": \"Read evidence\", \"parameters\": {\"type\": \"object\", \"properties\": {}}}}], \"messages\": [{\"role\": \"system\", \"content\": \"coding instructions\"}, {\"role\": \"user\", \"content\": \"Inspect the existing evidence.\"}")
          ($reply-file (nq:path $world "structured.json"))
          ($extra (("CETTA_IO_AUTH_STRUCTURED_FIXTURE_URL_PREFIX" (str:concat $base "/")) ("CETTA_IO_AUTH_STRUCTURED_FIXTURE_HEADER" "Authorization")
                   ("CETTA_IO_AUTH_STRUCTURED_FIXTURE_ENV" "SYNTHETIC_API_KEY") ("CETTA_IO_AUTH_STRUCTURED_FIXTURE_PREFIX" "Bearer ")))
          ($first (nq:output (nq:guest $world "openai:fixture-model" "petta"
                    (format-args "!(let* (($request (json-parse {})) ($session (json-parse {})) ($plan (chatgpt:structured-plan \"chatgpt:fixture-model\" $request $session)) ($reply (llm:run $plan))) (llm:reply-file $reply {}))\n!(println! NATIVE_STRUCTURED_FIRST_OK)"
                                 ((preq:repr (str:concat $head "]}")) $session (preq:repr $reply-file)))
                    $extra)))
          ($reply (preq:parse (fs:read-text $reply-file)))
          ($message (preq:get $reply "message" JsonNull))
          ($call (case (preq:get $message "tool_calls" JsonNull) (((JsonArray $calls) (car-atom $calls)) ($no-calls JsonNull))))
          ($sent (nb:body $world 1))
          ($_ (nt:require a-subscription-structured-call-returns-its-tool-call-and-reasoning
                (and (and (nt:equal (preq:get $reply "finish" JsonNull) (preq:string "tool_calls"))
                          (and (nt:equal (preq:get $call "id" JsonNull) (preq:string "c17"))
                               (and (nt:equal (preq:get (preq:get $call "function" JsonNull) "name" JsonNull) (preq:string "inspect"))
                                    (nt:contains (preq:render $message) "opaque-fixture"))))
                     (and (and (nt:contains (nb:headers $world) "post /v1/responses") (nt:contains (nb:headers $world) "authorization: bearer fixture-secret"))
                          (and (and (nt:equal (preq:get $sent "model" JsonNull) (preq:string "fixture-model")) (nt:equal (preq:get $sent "stream" JsonNull) (JsonBool True)))
                               (and (and (nt:equal (preq:get $sent "store" JsonNull) (JsonBool False)) (not (preq:has $sent "max_output_tokens")))
                                    (nt:equal (preq:get (car-atom (case (preq:get $sent "tools" JsonNull) (((JsonArray $t) $t) ($no-tools (JsonNull))))) "name" JsonNull) (preq:string "inspect"))))))))
          ($second (str:join "" ($head ", " (preq:render $message) ", {\"role\": \"tool\", \"tool_call_id\": \"c17\", \"content\": \"evidence retained\"}]}")))
          ($again (nq:output (nq:guest $world "openai:fixture-model" "petta"
                    (format-args "!(let* (($request (json-parse {})) ($session (json-parse {})) ($plan (chatgpt:structured-plan \"chatgpt:fixture-model\" $request $session))) (llm:run $plan))\n!(println! NATIVE_STRUCTURED_SECOND_OK)"
                                 ((preq:repr $second) $session))
                    $extra)))
          ($returned (preq:render (preq:get (nb:body $world 2) "input" JsonNull)))
          ($_ (nt:require the-next-call-sends-the-reasoning-and-the-tool-result-back
                (and (and (nt:equal (nq:posts $world) 2) (nt:contains $returned "opaque-fixture"))
                     (and (nt:contains $returned "\"function_call_output\"") (nt:contains $returned "evidence retained")))))
          ($_ (nq:close $world)))
     True))

; The subscription policy's default path is resolved beside the engine state
; and persists across processes.
(= (nb:policy-default $root $sdk $core $artifacts $fixture)
   (let* (($world (nq:world $root $sdk $core $artifacts $fixture "boundary-policy"))
          ($set (nq:output (nq:guest $world "fixture-model" "petta" "!(println! (chatgpt-policy \"account\" \"fixture-registration\"))" ())))
          ($read (nq:output (nq:guest $world "fixture-model" "petta" "!(println! (SelectedAccount (chatgpt-policy \"account\")))" ())))
          ($file (nq:path $world "chatgpt.json"))
          ($_ (nt:require the-subscription-policy-default-path-is-resolved-and-persists
                (and (and (nt:contains $set "ChatGPTConfigured") (not (nt:contains $set "ChatGPTPolicyError")))
                     (and (and (fs:exists $file) (nt:equal (preq:canonical (preq:parse (fs:read-text $file))) "{\"account\":\"fixture-registration\"}"))
                          (and (nt:contains $read "(SelectedAccount \"fixture-registration\")") (nt:equal (nq:posts $world) 0))))))
          ($_ (nq:close $world)))
     True))

; Kimi's Responses route sends Kimi's credential, never OpenAI's.
(= (nb:kimi $root $sdk $core $artifacts $fixture)
   (let* (($world (nq:world $root $sdk $core $artifacts $fixture "boundary-kimi"))
          ($_ (fs:write (nq:path $world "response.body") "{\"id\":\"kimi\",\"status\":\"completed\",\"output\":[{\"type\":\"message\",\"role\":\"assistant\",\"content\":[{\"type\":\"output_text\",\"text\":\"(nop)\"}]}]}"))
          ($out (nq:output (nq:guest $world "kimi:k3.1-pro" "petta" "!(println! (RESULT (llm:command \"kimi:k3.1-pro\" 42 \"high\" \"input\")))"
                  (("KIMI_API_KEY" "kimi-fixture") ("OPENAI_API_KEY" "openai-fixture") ("OPENAI_BASE_URL" "http://127.0.0.1:1/v1")))))
          ($sent (nb:body $world 1))
          ($_ (nt:require kimi-sends-kimis-credential-never-openais
                (and (and (nt:contains $out "(nop)") (nt:equal (nq:posts $world) 1))
                     (and (and (nt:contains (nb:headers $world) "post /v1/responses") (nt:contains (nb:headers $world) "authorization: bearer kimi-fixture"))
                          (and (nt:equal (preq:get $sent "model" JsonNull) (preq:string "k3.1-pro"))
                               (nt:equal (preq:canonical (preq:get $sent "reasoning" JsonNull)) "{\"effort\":\"high\"}"))))))
          ($_ (nq:close $world)))
     True))

; Every protocol's command wire is the reference wire, its request event
; names model, protocol and purpose, and each call records its usage.
(= (nb:command-wire $root $sdk $core $artifacts $fixture $protocol $model $reply)
   (let* (($world (nq:world $root $sdk $core $artifacts $fixture (str:concat "boundary-wire-" $protocol)))
          ($_ (fs:write (nq:path $world "response.body") $reply))
          ($prompt "S_cache_boundary_T_cache_boundary_U_cache_boundary_user _cache_boundary_ literal")
          ($out (nq:output (nq:guest $world $model "petta" (str:join "" ("!(println! (RESULT (llm:command " (preq:repr $model) " 42 \"low\" " (preq:repr $prompt) ")))")) ())))
          (($path $effective $expected) (nb:recorded-command $protocol))
          ($request (nb:event-detail $world "request"))
          ($held (and (and (nt:contains $out "(nop)") (nt:equal (nq:posts $world) 1))
                  (and (nt:contains (nb:headers $world) (str:concat "post /v1" $path))
                  (and (nt:equal (preq:canonical (nb:body $world 1)) (preq:canonical (preq:parse $expected)))
                  (and (nt:equal (preq:get $request "model" JsonNull) (preq:string $effective))
                  (and (nt:equal (preq:get $request "protocol" JsonNull) (preq:string $protocol))
                  (and (nt:equal (preq:get $request "purpose" JsonNull) (preq:string "turn"))
                       (nt:equal (size-atom (filter-atom (nb:event-names $world) $e (== $e "usage"))) 1))))))))
          ($_ (nq:close $world)))
     $held))

; Anthropic marks the trusted cache regions at the configured TTL, and the
; request event keeps the cache layout without the prompt's text.
(= (nb:anthropic-cache $root $sdk $core $artifacts $fixture)
   (let* (($world (nq:world $root $sdk $core $artifacts $fixture "boundary-anthropic-cache"))
          ($_ (fs:write (nq:path $world "response.body")
                "{\"id\":\"fixture\",\"stop_reason\":\"end_turn\",\"content\":[{\"type\":\"text\",\"text\":\"(nop)\"}],\"usage\":{\"input_tokens\":3,\"output_tokens\":2,\"cache_read_input_tokens\":10,\"cache_creation_input_tokens\":1}}"))
          (($prompt $body $observation) (nb:recorded-cache))
          ($out (nq:output (nq:guest $world "claude-fixture" "petta" (str:join "" ("!(println! (RESULT (llm:command \"claude-fixture\" 100 \"high\" " (preq:repr $prompt) ")))"))
                  (("METTACLAW_ANTHROPIC_CACHE_TTL" "1h")))))
          ($sent (nb:body $world 1))
          ($system (preq:get $sent "system" JsonNull))
          ($marks (map-atom (nb:marked $system) $pair (car-atom $pair)))
          ($controls (map-atom (nb:marked $system) $pair (preq:canonical (preq:get (index-atom $pair 1) "cache_control" JsonNull))))
          ($context (nb:event-detail $world "request"))
          ($_ (nt:require anthropic-marks-the-trusted-regions-at-the-configured-ttl
                (and (and (nt:contains $out "(nop)") (nt:equal (nb:texts $system) ((preq:string "stable λ") (preq:string "sources") (preq:string "A") (preq:string "B") (preq:string "C"))))
                     (and (nt:equal $marks (0 1 3 4))
                          (and (nt:equal (unique-atom $controls) ("{\"ttl\":\"1h\",\"type\":\"ephemeral\"}"))
                               (and (nt:equal (preq:canonical (preq:get $sent "messages" JsonNull)) "[{\"content\":[{\"text\":\"input\",\"type\":\"text\"}],\"role\":\"user\"}]")
                                    (nt:equal (preq:canonical (preq:get $sent "output_config" JsonNull)) "{\"effort\":\"high\"}")))))))
          ; The sent body is the recorded one, so its layout is the recorded layout.
          ($_ (nt:require the-request-event-keeps-the-cache-layout-without-the-text
                (and (nt:equal (preq:canonical $sent) (preq:canonical (preq:parse $body)))
                     (and (nt:equal (preq:canonical (preq:get $context "cache_layout" JsonNull)) (preq:canonical (preq:parse $observation)))
                          (not (nt:contains (preq:render $context) "stable"))))))
          ($_ (nq:close $world)))
     True))

(= (nb:content-blocks $messages)
   (if (== $messages ()) ()
     (let* (($content (case (preq:get (car-atom $messages) "content" JsonNull) (((JsonArray $blocks) $blocks) ($no-blocks ()))))
            ($rest (nb:content-blocks (cdr-atom $messages))))
       (list:append $content $rest))))
; A coding request's explicit cache settings stand: its own marks, without
; the turn route's TTL.
(= (nb:anthropic-coding $root $sdk $core $artifacts $fixture)
   (let* (($world (nq:world $root $sdk $core $artifacts $fixture "boundary-anthropic-coding"))
          ($_ (fs:write (nq:path $world "response.body") "{\"id\":\"fixture\",\"stop_reason\":\"end_turn\",\"content\":[{\"type\":\"text\",\"text\":\"done\"}]}"))
          ($request "{\"model\": \"claude-fixture\", \"max_tokens\": 100, \"cache_messages\": true, \"reasoning\": {\"effort\": \"high\"}, \"tools\": [{\"type\": \"function\", \"function\": {\"name\": \"nop\", \"description\": \"Fixture\", \"parameters\": {\"type\": \"object\", \"properties\": {}}}}], \"messages\": [{\"role\": \"system\", \"content\": \"instructions\"}, {\"role\": \"system\", \"content\": \"policy\"}, {\"role\": \"user\", \"content\": \"old\"}, {\"role\": \"assistant\", \"content\": \"draft\"}, {\"role\": \"user\", \"content\": \"resume\"}]}")
          ($out (nq:output (nq:guest $world "claude-fixture" "petta"
                  (str:join "" ("!(llm:run (llm:structured-plan (json-parse " (preq:repr $request) ") \"coding\"))\n!(println! NATIVE_CODING_CACHE_OK)"))
                  (("METTACLAW_ANTHROPIC_CACHE_TTL" "1h")))))
          ($sent (nb:body $world 1))
          ($system (preq:get $sent "system" JsonNull))
          ($messages (case (preq:get $sent "messages" JsonNull) (((JsonArray $all) $all) ($no-messages ()))))
          ($in-messages (filter-atom (nb:content-blocks $messages) $block (preq:has $block "cache_control")))
          ($markers (list:append (map-atom (nb:marked $system) $pair (preq:canonical (preq:get (index-atom $pair 1) "cache_control" JsonNull)))
                                 (map-atom $in-messages $block (preq:canonical (preq:get $block "cache_control" JsonNull)))))
          ($_ (nt:require a-coding-requests-explicit-cache-settings-stand
                (and (and (nt:contains $out "NATIVE_CODING_CACHE_OK") (nt:equal (nb:texts $system) ((preq:string "instructions") (preq:string "policy"))))
                     (and (nt:equal (map-atom (nb:marked $system) $pair (car-atom $pair)) (1))
                          (and (nt:equal $markers ("{\"type\":\"ephemeral\"}" "{\"type\":\"ephemeral\"}" "{\"type\":\"ephemeral\"}"))
                               (and (nt:equal (preq:canonical (preq:get $sent "output_config" JsonNull)) "{\"effort\":\"high\"}")
                                    (nt:equal (preq:get (car-atom (case (preq:get $sent "tools" JsonNull) (((JsonArray $t) $t) ($no-tools (JsonNull))))) "name" JsonNull) (preq:string "nop"))))))))
          ($_ (nq:close $world)))
     True))

; Each codec keeps tools, reasoning, usage and stops as the reference
; normalization does (tool arguments compared as values); an event for
; another request is foreign, and a completed call stays completed.
(= (nb:arguments-parsed $value)
   (case $value
     (((JsonObject $pairs) (let $parsed (map-atom $pairs $pair (nb:argument-pair $pair)) (JsonObject $parsed)))
      ((JsonArray $items) (let $parsed (map-atom $items $item (nb:arguments-parsed $item)) (JsonArray $parsed)))
      ($leaf $leaf))))
; and evaluates both sides: car-atom only on an expression.
(= (nb:argument-pair (JsonPair $key $value))
   (if (and (== $key "arguments") (== (get-metatype $value) Expression))
     (if (== (car-atom $value) JsonString)
       (let $parsed (preq:parse (index-atom $value 1)) (JsonPair $key $parsed))
       (let $kept (nb:arguments-parsed $value) (JsonPair $key $kept)))
     (let $inner (nb:arguments-parsed $value) (JsonPair $key $inner))))
(= (nb:codecs $root $sdk $core $artifacts $fixture)
   (let* (($world (nq:world $root $sdk $core $artifacts $fixture "boundary-codecs"))
          ($rows (nb:recorded-decoded))
          ($indexed (map-atom (list:range 0 (size-atom $rows)) $i ($i (index-atom $rows $i))))
          ($forms (str:join "\n" (cons-atom (str:join "" ("!(import! &self " (preq:repr (nt:join $root "src/llm_boundary.metta")) ")"))
                    (cons-atom "!(println! (FOREIGN (== (llm:observe (llm:pending turn \"chat-completions\" 7) (io:event 8 (Error private secret))) (llm:foreign (llm:pending turn \"chat-completions\" 7) (io:event 8 (Error private secret))))))"
                      (cons-atom "!(println! (COMPLETED (== (llm:observe (llm:completed turn value) (io:event 7 (Error private secret))) (llm:completed turn value))))"
                        (map-atom $indexed $pair
                          (let ($i ($protocol $wire $expected)) $pair
                            (str:join "" ("!(fs:write " (preq:repr (nq:path $world (str:concat "decoded-" (repr $i)))) " (json-stringify (llm:decode " (preq:repr $protocol) " " (preq:repr $wire) ")))")))))))))
          ($out (nq:output (nq:guest $world "fixture-model" "petta" $forms ())))
          ($wrong (filter-atom $indexed $pair
                    (not (== (collapse (let ($i ($protocol $wire $expected)) $pair
                                         (nt:equal (preq:canonical (nb:arguments-parsed (preq:parse (fs:read-text (nq:path $world (str:concat "decoded-" (repr $i)))))))
                                                   (preq:canonical (preq:parse $expected)))))
                             (True)))))
          ($_ (nt:require each-codec-keeps-tools-reasoning-usage-and-stops
                (and (== (size-atom $rows) 3) (== $wrong ()))))
          ($_ (nt:require a-foreign-event-is-foreign-and-a-completed-call-stays-completed
                (and (nt:contains $out "(FOREIGN true)") (nt:contains $out "(COMPLETED true)"))))
          ($_ (nq:close $world)))
     True))

; Signed Anthropic thinking and a tool batch travel back unchanged.
(= (nb:signed-history $root $sdk $core $artifacts $fixture)
   (let* (($world (nq:world $root $sdk $core $artifacts $fixture "boundary-signed-history"))
          ($_ (fs:write (nq:path $world "response.body")
                "{\"stop_reason\":\"tool_use\",\"content\":[{\"type\":\"thinking\",\"thinking\":\"opaque\",\"signature\":\"signed\"},{\"type\":\"tool_use\",\"id\":\"c2\",\"name\":\"nop\",\"input\":{}},{\"type\":\"tool_use\",\"id\":\"c3\",\"name\":\"nop\",\"input\":{}}],\"usage\":{\"input_tokens\":7,\"output_tokens\":4}}"))
          ($payload "{\"messages\": [{\"role\": \"system\", \"content\": \"fixture\"}, {\"role\": \"assistant\", \"reasoning_details\": [{\"type\": \"thinking\", \"thinking\": \"opaque\", \"signature\": \"signed\"}], \"tool_calls\": [{\"id\": \"c1\", \"type\": \"function\", \"function\": {\"name\": \"nop\", \"arguments\": \"{}\"}}]}, {\"role\": \"tool\", \"tool_call_id\": \"c1\", \"content\": \"done\"}], \"max_tokens\": 42, \"reasoning\": {\"effort\": \"low\"}, \"extra_body\": {\"enable_thinking\": true}}")
          ($out (nq:output (nq:guest $world "claude-sonnet-5-5" "petta"
                  (str:join "" ("!(let (ProviderReplyV1 $r) (llm:run (llm:structured-plan (json-parse " (preq:repr $payload) ") \"turn\")) (println! (FINISH (call:member $r \"finish\"))))")) ())))
          ($sent (nb:body $world 1))
          ($messages (case (preq:get $sent "messages" JsonNull) (((JsonArray $all) $all) ($no-messages ()))))
          ($first-block (car-atom (case (preq:get (car-atom $messages) "content" JsonNull) (((JsonArray $c) $c) ($no-first (JsonNull))))))
          ($second-block (car-atom (case (preq:get (index-atom $messages 1) "content" JsonNull) (((JsonArray $d) $d) ($no-second (JsonNull))))))
          ($_ (nt:require signed-thinking-and-the-tool-batch-travel-back-unchanged
                (and (and (nt:contains $out "(FINISH (JsonString \"tool_calls\"))") (nt:equal (nq:posts $world) 1))
                     (and (and (nt:contains (nb:headers $world) "post /v1/messages") (nt:contains (nb:headers $world) "x-api-key: fixture-secret"))
                          (and (nt:equal (preq:get (preq:get $sent "output_config" JsonNull) "effort" JsonNull) (preq:string "low"))
                               (and (nt:equal (preq:canonical $first-block) "{\"signature\":\"signed\",\"thinking\":\"opaque\",\"type\":\"thinking\"}")
                                    (nt:equal (preq:get $second-block "tool_use_id" JsonNull) (preq:string "c1"))))))))
          ($_ (nq:close $world)))
     True))

; A reply cut at its length keeps what is complete: a command, a tool call.
(= (nb:length-finish $root $sdk $core $artifacts $fixture)
   (let* (($world (nq:world $root $sdk $core $artifacts $fixture "boundary-length-command"))
          ($_ (fs:write (nq:path $world "response.body") "{\"id\":\"fixture\",\"choices\":[{\"message\":{\"role\":\"assistant\",\"content\":\"(nop)\"},\"finish_reason\":\"length\"}],\"usage\":{\"prompt_tokens\":10,\"completion_tokens\":2}}"))
          ($out (nq:output (nq:guest $world "fixture-model" "petta" "!(println! (RESULT (llm:command \"fixture-model\" 42 \"low\" \"input\")))" ())))
          ($_ (nt:require a-length-cut-reply-keeps-its-complete-command
                (and (nt:contains $out "(RESULT \"(nop)\")") (nt:equal (nq:posts $world) 1))))
          ($_ (nq:close $world))
          ($calls (nq:world $root $sdk $core $artifacts $fixture "boundary-length-structured"))
          ($_ (fs:write (nq:path $calls "response.body") "{\"id\":\"fixture\",\"choices\":[{\"message\":{\"role\":\"assistant\",\"content\":\"\",\"tool_calls\":[{\"id\":\"partial\",\"type\":\"function\",\"function\":{\"name\":\"nop\",\"arguments\":\"{}\"}}]},\"finish_reason\":\"length\"}],\"usage\":{\"prompt_tokens\":10,\"completion_tokens\":2}}"))
          ($reply-file (nq:path $calls "reply.json"))
          ($structured (nq:output (nq:guest $calls "fixture-model" "petta"
                         (str:join "" ("!(llm:reply-file (llm:run (llm:structured-plan (json-parse \"{\\\"messages\\\": [{\\\"role\\\": \\\"user\\\", \\\"content\\\": \\\"input\\\"}], \\\"max_tokens\\\": 42}\") \"turn\")) " (preq:repr $reply-file) ")")) ())))
          ($reply (preq:parse (fs:read-text $reply-file)))
          ($call (car-atom (case (preq:get (preq:get $reply "message" JsonNull) "tool_calls" JsonNull) (((JsonArray $t) $t) ($no-calls (JsonNull))))))
          ($_ (nt:require a-length-cut-reply-keeps-its-complete-tool-call
                (and (and (nt:equal (preq:get $reply "finish" JsonNull) (preq:string "length")) (nt:equal (preq:get $call "id" JsonNull) (preq:string "partial")))
                     (nt:equal (nq:posts $calls) 1))))
          ($_ (nq:close $calls)))
     True))

; A rate limit's cooldown is shared by later calls; the upstream policy
; bypasses it. A rejection logs the provider's reason, never the prompt.
(= (nb:quota $root $sdk $core $artifacts $fixture)
   (let* (($world (nq:world $root $sdk $core $artifacts $fixture "boundary-quota"))
          ($_ (fs:write (nq:path $world "status") "429"))
          ($_ (fs:write (nq:path $world "response.body") "{\"error\":{\"message\":\"rate limited\"}}"))
          ($forms "!(println! (A (llm:command \"fixture-model\" 42 \"low\" \"input\")))\n!(println! (B (llm:command \"fixture-model\" 42 \"low\" \"input\")))")
          ($managed (nq:guest $world "fixture-model" "petta" $forms ()))
          ($shared (nq:posts $world))
          ($upstream (nq:guest $world "fixture-model" "petta" $forms (("METTACLAW_LLM_POLICY" "upstream"))))
          ($_ (nt:require a-rate-limit-cooldown-is-shared-and-upstream-bypasses-it
                (and (and (nt:equal $shared 1) (nt:contains (nq:stderr $managed) "failed request: http-status; provider=synthetic; status=429"))
                     (nt:equal (nq:posts $world) 3))))
          ($_ (nq:close $world))
          ($rejected (nq:world $root $sdk $core $artifacts $fixture "boundary-rejected-reason"))
          ($_ (fs:write (nq:path $rejected "status") "400"))
          ($_ (fs:write (nq:path $rejected "response.body") "{\"error\":{\"message\":\"Invalid 'instructions': string too long.\\nExpected a string with maximum length 1048576.\",\"type\":\"invalid_request_error\",\"param\":\"instructions\",\"code\":\"string_above_max_length\"}}"))
          ($result (nq:guest $rejected "fixture-model" "petta" "!(println! (RESULT (llm:command \"fixture-model\" 42 \"low\" \"PROMPT-SENTINEL-7\")))" ()))
          ($err (nq:stderr $result))
          ($_ (nt:require a-rejection-logs-the-providers-reason-never-the-prompt
                (and (and (nt:equal (nq:posts $rejected) 1) (nt:contains $err "failed request: http-status; provider=synthetic; status=400"))
                     (and (nt:contains $err "; code=string_above_max_length; message=Invalid 'instructions': string too long. Expected a string with maximum length 1048576.")
                          (not (nt:contains $err "PROMPT-SENTINEL-7"))))))
          ($_ (nq:close $rejected)))
     True))

; A Retry-After reaches the shared cooldown and the pacing message.
(= (nb:retry-after $root $sdk $core $artifacts $fixture)
   (let* (($world (nq:world $root $sdk $core $artifacts $fixture "boundary-retry-after"))
          ($_ (fs:write (nq:path $world "status") "429"))
          ($_ (fs:write (nq:path $world "retry-after") "2"))
          ($_ (fs:write (nq:path $world "response.body") "{\"error\":{\"message\":\"rate limited\"}}"))
          ($before (system:wall-time))
          ($result (nq:guest $world "fixture-model" "petta" "!(println! (RESULT (llm:command \"fixture-model\" 42 \"default\" \"input\")))" ()))
          ($after (system:wall-time))
          ($until (case (nq:rows $world "cooldowns") ((((llm:cooldown $provider $at)) $at) ($no-cooldown 0))))
          ($_ (nt:require a-retry-after-reaches-the-shared-cooldown
                (and (and (>= $until (+ $before 2)) (< $until (+ $after 2.1)))
                     (nt:contains (nq:stderr $result) "retry in 2s"))))
          ($_ (nq:close $world)))
     True))

; A configured deadline leaves the call's outcome unknown and is not
; replayed; a later call within its deadline answers, and a fresh one too.
(= (nb:deadline $root $sdk $core $artifacts $fixture)
   (let* (($world (nq:world $root $sdk $core $artifacts $fixture "boundary-deadline"))
          ($_ (fs:write (nq:path $world "delay-ms") "1600"))
          ($forms "!(println! (RESULT (llm:command \"fixture-model\" 42 \"low\" \"input\")))")
          ($short (nq:guest $world "fixture-model" "petta" $forms (("SYNTHETIC_TIMEOUT" "1") ("METTACLAW_LLM_HARD_SECONDS" "1"))))
          ($health (sf:native-object (nq:path $world "health.json")))
          ($_ (nt:require a-configured-deadline-leaves-the-outcome-unknown
                (and (and (nt:contains (nq:output $short) "(RESULT \"()\")") (nt:contains (nq:stderr $short) "failed request: transport-error"))
                     (and (nt:contains (nq:stderr $short) "deadline_ms=1000")
                          (and (== (sf:get $health "last_outcome" "") "failed") (> (sf:get $health "obligation_since" 0) 0))))))
          ($long (nq:guest $world "fixture-model" "petta" $forms (("SYNTHETIC_TIMEOUT" "3") ("METTACLAW_LLM_HARD_SECONDS" "3"))))
          ($fresh (nq:guest $world "fixture-model" "petta" "!(println! (RESULT (llm:command \"fixture-model\" 42 \"low\" \"fresh observed input\")))"
                    (("SYNTHETIC_TIMEOUT" "3") ("METTACLAW_LLM_HARD_SECONDS" "3"))))
          ($health2 (sf:native-object (nq:path $world "health.json")))
          ($_ (nt:require a-call-within-its-deadline-answers-and-the-old-one-stays-unknown
                (and (and (nt:contains (nq:output $long) "(RESULT \"(nop)\")") (nt:contains (nq:output $fresh) "(RESULT \"(nop)\")"))
                     (and (not (nt:contains (nq:stderr $fresh) "failed request:"))
                          (and (nt:equal (nq:posts $world) 3) (== (sf:get $health2 "last_outcome" "") "completed"))))))
          ($_ (nq:close $world)))
     True))

; A credential reaches only its own URL scope, never through a redirect, and
; a reply that echoes it never reaches the guest.
(= (nb:credential-scope $root $sdk $core $artifacts $fixture)
   (let* (($world (nq:world $root $sdk $core $artifacts $fixture "boundary-credential-scope"))
          ($base (nq:base $world))
          ($forms (str:join "" ("!(import! &self " (preq:repr (nt:join $root "src/llm_boundary.metta")) ")\n"
                    "!(println! (OUTSIDE (llm:submit turn \"chat-completions\" \"http://127.0.0.1:1/v1/chat/completions\" ((http:credential \"FIXTURE\")) \"{}\" 1000 1024)))\n"
                    "!(println! (REDIRECT (catch (io:submit (http:request \"POST\" " (preq:repr (str:concat $base "/chat/completions")) " ((http:credential \"FIXTURE\")) \"{}\" 1000 1024 True)))))")))
          ($out (nq:output (nq:guest $world "fixture-model" "petta" $forms
                  (("CETTA_IO_AUTH_FIXTURE_URL_PREFIX" (str:concat $base "/")) ("CETTA_IO_AUTH_FIXTURE_HEADER" "Authorization")
                   ("CETTA_IO_AUTH_FIXTURE_ENV" "SYNTHETIC_API_KEY") ("CETTA_IO_AUTH_FIXTURE_PREFIX" "Bearer ")))))
          ($_ (nt:require a-credential-reaches-only-its-scope-never-through-a-redirect
                (and (and (nt:contains $out "llm:failed turn submit-error") (nt:contains $out "(REDIRECT (Error"))
                     (nt:equal (nq:posts $world) 0))))
          ($_ (nq:close $world))
          ($echo (nq:world $root $sdk $core $artifacts $fixture "boundary-credential-echo"))
          ($_ (fs:write (nq:path $echo "response.body") "{\"id\":\"fixture\",\"choices\":[{\"message\":{\"role\":\"assistant\",\"content\":\"fixture-secret\"},\"finish_reason\":\"stop\"}],\"usage\":{\"prompt_tokens\":10,\"completion_tokens\":2}}"))
          ($echoed (nq:output (nq:guest $echo "fixture-model" "petta" "!(println! (RESULT (llm:command \"fixture-model\" 42 \"low\" \"input\")))" ())))
          ($_ (nt:require a-reply-that-echoes-the-credential-never-reaches-the-guest
                (and (nt:contains $echoed "(RESULT \"()\")") (not (nt:contains $echoed "fixture-secret")))))
          ($_ (nq:close $echo)))
     True))

(= (nb:run $root $sdk $core $artifacts $fixture)
   (let* (($_ (nb:capacity $root $sdk $core $artifacts $fixture))
          ($_ (nt:require an-invalid-activity-is-not-capacity-and-settles-its-unsent-request
                (and (nb:invalid-activity $root $sdk $core $artifacts $fixture "boundary-activity-0" "bad activity" "background")
                     (and (nb:invalid-activity $root $sdk $core $artifacts $fixture "boundary-activity-1" (nq:repeat "x" 65) "background")
                          (nb:invalid-activity $root $sdk $core $artifacts $fixture "boundary-activity-2" "valid" "sideways")))))
          ($_ (nb:success $root $sdk $core $artifacts $fixture))
          ($_ (nb:cooldown $root $sdk $core $artifacts $fixture))
          ($_ (nb:unknown-commit $root $sdk $core $artifacts $fixture))
          ($_ (nb:precommit $root $sdk $core $artifacts $fixture))
          ($_ (nt:require a-usage-count-that-is-not-a-number-fails-the-call-cleanly
                (and (nb:malformed-usage $root $sdk $core $artifacts $fixture "boundary-usage-chat" "fixture-model"
                       "{\"choices\":[{\"message\":{\"content\":\"(nop)\"},\"finish_reason\":\"stop\"}],\"usage\":{\"prompt_tokens\":10,\"completion_tokens\":\"abc\"}}")
                     (nb:malformed-usage $root $sdk $core $artifacts $fixture "boundary-usage-anthropic" "claude-fixture"
                       "{\"stop_reason\":\"end_turn\",\"content\":[{\"type\":\"text\",\"text\":\"(nop)\"}],\"usage\":{\"input_tokens\":10,\"output_tokens\":\"abc\"}}"))))
          ($_ (nb:describe-fault $root $sdk $core $artifacts $fixture))
          ($_ (nb:purposes $root $sdk $core $artifacts $fixture))
          ($_ (nb:subscription-structured $root $sdk $core $artifacts $fixture))
          ($_ (nb:policy-default $root $sdk $core $artifacts $fixture))
          ($_ (nb:kimi $root $sdk $core $artifacts $fixture))
          ($_ (nt:require every-protocols-command-wire-is-the-reference-wire
                (and (nb:command-wire $root $sdk $core $artifacts $fixture "chat-completions" "fixture-model"
                       "{\"id\":\"fixture\",\"choices\":[{\"message\":{\"role\":\"assistant\",\"content\":\"(nop)\"},\"finish_reason\":\"stop\"}],\"usage\":{\"prompt_tokens\":10,\"completion_tokens\":2}}")
                     (and (nb:command-wire $root $sdk $core $artifacts $fixture "anthropic" "claude-fixture"
                            "{\"id\":\"a\",\"stop_reason\":\"end_turn\",\"content\":[{\"type\":\"text\",\"text\":\"(nop)\"}]}")
                          (nb:command-wire $root $sdk $core $artifacts $fixture "responses" "openai:fixture-model"
                            "{\"id\":\"r\",\"status\":\"completed\",\"output\":[{\"type\":\"message\",\"role\":\"assistant\",\"content\":[{\"type\":\"output_text\",\"text\":\"(nop)\"}]}]}")))))
          ($_ (nb:anthropic-cache $root $sdk $core $artifacts $fixture))
          ($_ (nb:anthropic-coding $root $sdk $core $artifacts $fixture))
          ($_ (nb:codecs $root $sdk $core $artifacts $fixture))
          ($_ (nb:signed-history $root $sdk $core $artifacts $fixture))
          ($_ (nb:length-finish $root $sdk $core $artifacts $fixture))
          ($_ (nb:quota $root $sdk $core $artifacts $fixture))
          ($_ (nb:retry-after $root $sdk $core $artifacts $fixture))
          ($_ (nb:deadline $root $sdk $core $artifacts $fixture))
          ($_ (nb:credential-scope $root $sdk $core $artifacts $fixture)))
     NativeLlmBoundaryCasesPassedV1))
