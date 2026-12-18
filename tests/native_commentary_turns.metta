; Commentary turns end to end, on the native HTTP fixture peer and a real
; public worklog. An accepted envelope's note is published and its text is
; never command text; the metta tool is the only command authority on the
; chat, Anthropic and subscription routes, each advertising it; prose that
; is not a command is kept, publishes nothing, and the next turn is told
; how to recover it, until a reply satisfies the contract; a fenced envelope
; and a Responses reply keep the same separation; replies the contract
; rejects fail the turn and publish nothing; a plain command reply still
; runs, unpublished; sharing off still completes the command; and with
; commentary off the reply comes back unchanged. Replies are the retired
; test's (tests/native_commentary_turns.metta keeps them as data).
!(import! &self ./native_commentary_cases.metta)
!(import! &self ../src/state_file_cetta.metta)
!(import! &self (library list))

(ct-reply "envelope" "{\"id\": \"fixture\", \"choices\": [{\"message\": {\"role\": \"assistant\", \"content\": \"{\\\"commentary\\\": \\\"Checking display layout.\\\", \\\"commands\\\": \\\"((nop))\\\"}\", \"reasoning_content\": \"PRIVATE REASONING\"}, \"finish_reason\": \"stop\"}], \"usage\": {\"prompt_tokens\": 10, \"completion_tokens\": 2}}")
(ct-reply "tool" "{\"id\": \"fixture\", \"choices\": [{\"message\": {\"role\": \"assistant\", \"content\": \"Checking the typed boundary.\", \"tool_calls\": [{\"id\": \"call-1\", \"type\": \"function\", \"function\": {\"name\": \"metta\", \"arguments\": \"{\\\"program\\\": \\\"((nop))\\\"}\"}}]}, \"finish_reason\": \"tool_calls\"}], \"usage\": {\"prompt_tokens\": 10, \"completion_tokens\": 2}}")
(ct-reply "anthropic" "{\"id\": \"a\", \"stop_reason\": \"tool_use\", \"content\": [{\"type\": \"text\", \"text\": \"Continuing with typed commands.\"}, {\"type\": \"tool_use\", \"id\": \"call-a\", \"name\": \"metta\", \"input\": {\"program\": \"((nop))\"}}], \"usage\": {\"input_tokens\": 10, \"output_tokens\": 2}}")
(ct-reply "subscription" "{\"id\": \"r\", \"status\": \"completed\", \"output\": [{\"type\": \"message\", \"role\": \"assistant\", \"content\": [{\"type\": \"output_text\", \"text\": \"Subscription command is typed.\"}]}, {\"type\": \"function_call\", \"call_id\": \"call-r\", \"name\": \"metta\", \"arguments\": \"{\\\"program\\\": \\\"((nop))\\\"}\"}], \"usage\": {\"input_tokens\": 10, \"output_tokens\": 2}}")
(ct-reply "prose" "{\"id\": \"fixture\", \"choices\": [{\"message\": {\"role\": \"assistant\", \"content\": \"A substantive review that has not been sent to its requester.\"}, \"finish_reason\": \"stop\"}], \"usage\": {\"prompt_tokens\": 10, \"completion_tokens\": 2}}")
(ct-reply "prose-then-valid" "{\"id\": \"fixture\", \"choices\": [{\"message\": {\"role\": \"assistant\", \"content\": \"{\\\"commentary\\\": \\\"\\\", \\\"commands\\\": \\\"((nop))\\\"}\"}, \"finish_reason\": \"stop\"}], \"usage\": {\"prompt_tokens\": 10, \"completion_tokens\": 2}}")
(ct-reply "fenced" "{\"id\": \"fixture\", \"choices\": [{\"message\": {\"role\": \"assistant\", \"content\": \"```json\\n{\\\"commentary\\\": \\\"Checked the source.\\\", \\\"commands\\\": \\\"((nop))\\\"}\\n```\"}, \"finish_reason\": \"stop\"}], \"usage\": {\"prompt_tokens\": 10, \"completion_tokens\": 2}}")
(ct-reply "responses" "{\"id\": \"resp_fixture\", \"status\": \"completed\", \"output\": [{\"type\": \"reasoning\", \"id\": \"reason_fixture\", \"summary\": [], \"encrypted_content\": \"opaque \\u2014 \\u03a9\"}, {\"type\": \"message\", \"role\": \"assistant\", \"status\": \"completed\", \"content\": [{\"type\": \"output_text\", \"text\": \"{\\\"commentary\\\": \\\"Checking Responses layout.\\\", \\\"commands\\\": \\\"((nop))\\\"}\", \"annotations\": []}]}], \"usage\": {\"input_tokens\": 10, \"output_tokens\": 2}}")
(ct-reply "malformed" "{\"id\": \"fixture\", \"choices\": [{\"message\": {\"role\": \"assistant\", \"content\": \"{\\\"commentary\\\":\\\"hello\\\",\\\"commands\\\":\\\"((shell\"}, \"finish_reason\": \"stop\"}], \"usage\": {\"prompt_tokens\": 10, \"completion_tokens\": 2}}")
(ct-reply "length" "{\"id\": \"fixture\", \"choices\": [{\"message\": {\"role\": \"assistant\", \"content\": \"{\\\"commentary\\\": \\\"unfinished\\\", \\\"commands\\\": \\\"((nop))\\\"}\"}, \"finish_reason\": \"length\"}], \"usage\": {\"prompt_tokens\": 10, \"completion_tokens\": 2}}")
(ct-reply "refused-field" "{\"id\": \"fixture\", \"choices\": [{\"message\": {\"role\": \"assistant\", \"content\": \"{\\\"commentary\\\": \\\"not accepted\\\", \\\"commands\\\": \\\"((nop))\\\"}\", \"refusal\": \"fixture refusal\"}, \"finish_reason\": \"stop\"}], \"usage\": {\"prompt_tokens\": 10, \"completion_tokens\": 2}}")
(ct-reply "trailing" "{\"id\": \"fixture\", \"choices\": [{\"message\": {\"role\": \"assistant\", \"content\": \"{\\\"commentary\\\": \\\"not accepted\\\", \\\"commands\\\": \\\"((nop))\\\"} trailing\"}, \"finish_reason\": \"stop\"}], \"usage\": {\"prompt_tokens\": 10, \"completion_tokens\": 2}}")
(ct-reply "filtered" "{\"id\": \"fixture\", \"choices\": [{\"message\": {\"role\": \"assistant\", \"content\": \"((nop))\"}, \"finish_reason\": \"content_filter\"}], \"usage\": {\"prompt_tokens\": 10, \"completion_tokens\": 2}}")
(ct-reply "legacy" "{\"id\": \"fixture\", \"choices\": [{\"message\": {\"role\": \"assistant\", \"content\": \"(nop)\"}, \"finish_reason\": \"stop\"}], \"usage\": {\"prompt_tokens\": 10, \"completion_tokens\": 2}}")
(ct-reply "display-off" "{\"id\": \"fixture\", \"choices\": [{\"message\": {\"role\": \"assistant\", \"content\": \"{\\\"commentary\\\": \\\"not retained\\\", \\\"commands\\\": \\\"((nop))\\\"}\"}, \"finish_reason\": \"stop\"}], \"usage\": {\"prompt_tokens\": 10, \"completion_tokens\": 2}}")
(ct-reply "wrong-tool" "{\"id\": \"fixture\", \"choices\": [{\"message\": {\"role\": \"assistant\", \"content\": \"not public\", \"tool_calls\": [{\"id\": \"call-1\", \"type\": \"function\", \"function\": {\"name\": \"other\", \"arguments\": \"{\\\"program\\\":\\\"((nop))\\\"}\"}}]}, \"finish_reason\": \"tool_calls\"}], \"usage\": {\"prompt_tokens\": 10, \"completion_tokens\": 2}}")
(ct-reply "disabled" "{\"id\": \"fixture\", \"choices\": [{\"message\": {\"role\": \"assistant\", \"content\": \"{\\\"commentary\\\":\\\"public\\\",\\\"commands\\\":\\\"((nop))\\\"}\"}, \"finish_reason\": \"stop\"}], \"usage\": {\"prompt_tokens\": 10, \"completion_tokens\": 2}}")
(ct-reply "disabled-source" "{\"commentary\":\"public\",\"commands\":\"((nop))\"}")

(= (ct:reply $name) (case (collapse (match &self (ct-reply $name $text) $text)) ((($text) $text) ($other ""))))
(= (ct:world $root $sdk $core $artifacts $fixture $name $reply)
   (let* (($world (nq:world $root $sdk $core $artifacts $fixture (str:concat "turn-" $name)))
          ($_ (fs:write (nq:path $world "response.body") (ct:reply $reply)))
          ($worklog (nq:path $world "public"))
          ($_ (pw:transact $worklog "on" "" JsonNull)))
     (CommentaryWorld $world $worklog)))
(= (ct:env $worklog $commentary $extra)
   (list:append (("METTACLAW_MODEL_COMMENTARY" $commentary) ("METTACLAW_LLM_STREAM" "0")
                 ("METTACLAW_PUBLIC_WORK_DIR" $worklog) ("METTACLAW_PUBLIC_WORK_LIB" "")) $extra))
(= (ct:command $model) (str:join "" ("!(println! (RESULT (llm:command " (repr $model) " 42 \"low\" \"input\")))")))
(= (ct:run $world $worklog $model $forms $commentary $extra)
   (nq:output (nq:guest $world $model "petta" $forms (ct:env $worklog $commentary $extra))))
(= (ct:health $world) (sf:get (sf:native-object (nq:path $world "health.json")) "last_outcome" ""))
(= (ct:tools $world) (preq:get (nq:request-body $world) "tools" JsonNull))
(= (ct:first-tool $world) (case (ct:tools $world) (((JsonArray $items) (if (== $items ()) JsonNull (car-atom $items))) ($other JsonNull))))
(= (ct:posted-path $world) (str:lower (fs:read-text (nq:path $world "request-1.headers"))))
; The turn publishes exactly $notes and answers $answer.
(= (ct:simple $root $sdk $core $artifacts $fixture $name $model $answer $notes)
   (let* (((CommentaryWorld $world $worklog) (ct:world $root $sdk $core $artifacts $fixture $name $name))
          ($out (ct:run $world $worklog $model (ct:command $model) "1" ()))
          ($held (and (nt:contains $out (str:join "" ("(RESULT " (repr $answer) ")")))
                      (and (== (cm:notes $worklog) $notes) (nt:equal (nq:posts $world) 1))))
          ($_ (nq:close $world)))
     ($held $out)))
; A rejected reply: the turn fails and nothing is published.
(= (ct:rejected $root $sdk $core $artifacts $fixture $name)
   (let* (((CommentaryWorld $world $worklog) (ct:world $root $sdk $core $artifacts $fixture $name $name))
          ($out (ct:run $world $worklog "fixture-model" (ct:command "fixture-model") "1" ()))
          ($held (and (nt:contains $out "(RESULT \"()\")") (and (== (ct:health $world) "failed") (== (cm:notes $worklog) ()))))
          ($_ (nq:close $world)))
     $held))

(= (ct:run-all $root $sdk $core $artifacts $fixture)
   (let* ((($envelope $envelope-out) (ct:simple $root $sdk $core $artifacts $fixture "envelope" "fixture-model" "((nop))" ("Checking display layout.")))
          ($_ (nt:require an-accepted-envelope-publishes-its-note-and-never-runs-it
                (and $envelope (and (not (nt:contains $envelope-out "Checking display")) (not (nt:contains $envelope-out "PRIVATE REASONING"))))))
          ((CommentaryWorld $tool $tool-log) (ct:world $root $sdk $core $artifacts $fixture "tool" "tool"))
          ($tool-out (ct:run $tool $tool-log "fixture-model" (ct:command "fixture-model") "1" ()))
          ($function (preq:get (ct:first-tool $tool) "function" JsonNull))
          ($_ (nt:require the-metta-tool-is-the-only-command-authority-on-chat
                (and (and (nt:contains $tool-out "(RESULT \"((nop))\")") (== (cm:notes $tool-log) ("Checking the typed boundary.")))
                     (and (nt:equal (preq:get $function "name" JsonNull) (preq:string "metta"))
                          (nt:equal (preq:get (preq:get (preq:get (preq:get $function "parameters" JsonNull) "properties" JsonNull) "program" JsonNull) "type" JsonNull)
                                    (preq:string "string"))))))
          ($_ (nq:close $tool))
          ((CommentaryWorld $anthropic $anthropic-log) (ct:world $root $sdk $core $artifacts $fixture "anthropic" "anthropic"))
          ($anthropic-out (ct:run $anthropic $anthropic-log "claude-sonnet-5-5" (ct:command "claude-sonnet-5-5") "1" ()))
          ($_ (nt:require the-metta-tool-roundtrips-on-anthropic
                (and (and (nt:contains $anthropic-out "(RESULT \"((nop))\")") (== (cm:notes $anthropic-log) ("Continuing with typed commands.")))
                     (and (nt:contains (ct:posted-path $anthropic) "post /v1/messages")
                          (and (nt:equal (preq:get (ct:first-tool $anthropic) "name" JsonNull) (preq:string "metta"))
                               (nt:equal (preq:canonical (preq:get (nq:request-body $anthropic) "tool_choice" JsonNull)) "{\"type\":\"auto\"}"))))))
          ($_ (nq:close $anthropic))
          ((CommentaryWorld $sub $sub-log) (ct:world $root $sdk $core $artifacts $fixture "subscription" "subscription"))
          ($base (nq:base $sub))
          ($session (preq:repr (str:join "" ("{\"value\": {\"credential_alias\": \"COMMENTARY_FIXTURE\"}, \"api_base\": \"" $base "/\"}"))))
          ($sub-out (ct:run $sub $sub-log "openai:fixture-model"
                      (format-args "!(let* (($session (json-parse {})) ($plan (chatgpt:command-plan \"chatgpt:fixture-model\" 42 \"low\" \"system_cache_boundary_user\" $session))) (println! (RESULT (llm:run $plan))))" ($session))
                      "1" (("CETTA_IO_AUTH_COMMENTARY_FIXTURE_URL_PREFIX" (str:concat $base "/")) ("CETTA_IO_AUTH_COMMENTARY_FIXTURE_HEADER" "Authorization")
                           ("CETTA_IO_AUTH_COMMENTARY_FIXTURE_ENV" "SYNTHETIC_API_KEY") ("CETTA_IO_AUTH_COMMENTARY_FIXTURE_PREFIX" "Bearer "))))
          ($_ (nt:require the-metta-tool-roundtrips-on-the-subscription-route
                (and (and (nt:contains $sub-out "(RESULT \"((nop))\")") (== (cm:notes $sub-log) ("Subscription command is typed.")))
                     (and (and (nt:contains (ct:posted-path $sub) "post /v1/responses") (nt:contains (ct:posted-path $sub) "authorization: bearer fixture-secret"))
                          (and (nt:equal (preq:get (ct:first-tool $sub) "name" JsonNull) (preq:string "metta"))
                               (nt:equal (preq:get (nq:request-body $sub) "tool_choice" JsonNull) (preq:string "auto")))))))
          ($_ (nq:close $sub))
          ((CommentaryWorld $prose $prose-log) (ct:world $root $sdk $core $artifacts $fixture "prose" "prose"))
          ($prose-out (ct:run $prose $prose-log "fixture-model" (ct:command "fixture-model") "1" ()))
          ($calls (nq:rows $prose "calls"))
          ($call-id (case $calls ((((llm:call $id $e $pid $s $c $u $st $g $t $so $b $q $r $a $l $pu $n)) $id) ($other ""))))
          ($receipts (preq:repr (nt:join $root "src/model_receipts_cetta.metta")))
          ($feedback (ct:run $prose $prose-log "fixture-model"
                       (format-args "!(import! &self {})\n!(println! (FEEDBACK (turn:lifetime-context)))\n!(println! (KEPT (model-receipts:result {})))" ($receipts (preq:repr $call-id)))
                       "1" ()))
          ($_ (nt:require prose-is-kept-publishes-nothing-and-the-next-turn-is-told
                (and (and (nt:contains $prose-out "(RESULT \"()\")") (== (cm:notes $prose-log) ()))
                     (and (and (nt:contains (repr $calls) "command-output:invalid-envelope") (nt:contains (repr $calls) "\"completed\""))
                          (and (nt:contains $feedback "Your last answer could not be read as commands")
                               (and (nt:contains $feedback "A substantive review that has not been sent to its requester.")
                                    (nt:contains $feedback "so nothing in it ran")))))))
          ($_ (fs:write (nq:path $prose "response.body") (ct:reply "prose-then-valid")))
          ($valid-out (ct:run $prose $prose-log "fixture-model" (ct:command "fixture-model") "1" ()))
          ($cleared (ct:run $prose $prose-log "fixture-model" (format-args "!(import! &self {})\n!(println! (FEEDBACK (turn:lifetime-context)))" ($receipts)) "1" ()))
          ($_ (nt:require a-reply-that-satisfies-the-contract-ends-the-notice
                (and (nt:contains $valid-out "(RESULT \"((nop))\")") (not (nt:contains $cleared "could not be read as commands")))))
          ($_ (nq:close $prose))
          ($_ (nt:require a-fenced-envelope-keeps-the-separation
                (car-atom (ct:simple $root $sdk $core $artifacts $fixture "fenced" "fixture-model" "((nop))" ("Checked the source.")))))
          ((CommentaryWorld $responses $responses-log) (ct:world $root $sdk $core $artifacts $fixture "responses" "responses"))
          ($responses-out (ct:run $responses $responses-log "openai:fixture-model" (ct:command "openai:fixture-model") "1" ()))
          ($_ (nt:require a-responses-reply-keeps-the-separation
                (and (and (nt:contains $responses-out "(RESULT \"((nop))\")") (== (cm:notes $responses-log) ("Checking Responses layout.")))
                     (nt:equal (nq:posts $responses) 1))))
          ($_ (nq:close $responses))
          ($_ (nt:require rejected-replies-fail-the-turn-and-publish-nothing
                (and (and (ct:rejected $root $sdk $core $artifacts $fixture "malformed") (ct:rejected $root $sdk $core $artifacts $fixture "length"))
                     (and (and (ct:rejected $root $sdk $core $artifacts $fixture "refused-field") (ct:rejected $root $sdk $core $artifacts $fixture "trailing"))
                          (and (ct:rejected $root $sdk $core $artifacts $fixture "filtered") (ct:rejected $root $sdk $core $artifacts $fixture "wrong-tool"))))))
          ($_ (nt:require a-plain-command-reply-still-runs-unpublished
                (car-atom (ct:simple $root $sdk $core $artifacts $fixture "legacy" "fixture-model" "(nop)" ()))))
          ((CommentaryWorld $off $off-log) (ct:world $root $sdk $core $artifacts $fixture "display-off" "display-off"))
          ($_ (pw:transact $off-log "off" "" JsonNull))
          ($off-out (ct:run $off $off-log "fixture-model" (ct:command "fixture-model") "1" ()))
          ($_ (nt:require sharing-off-still-completes-the-command
                (and (nt:contains $off-out "(RESULT \"((nop))\")") (not (fs:exists (nt:join $off-log "notes.jsonl"))))))
          ($_ (nq:close $off))
          ((CommentaryWorld $disabled $disabled-log) (ct:world $root $sdk $core $artifacts $fixture "disabled" "disabled"))
          ($disabled-out (ct:run $disabled $disabled-log "fixture-model" (ct:command "fixture-model") "0" ()))
          ($_ (nt:require with-commentary-off-the-reply-comes-back-unchanged
                (and (nt:contains $disabled-out (str:join "" ("(RESULT " (repr (ct:reply "disabled-source")) ")"))) (== (cm:notes $disabled-log) ()))))
          ($_ (nq:close $disabled)))
     NativeCommentaryTurnsPassedV1))
