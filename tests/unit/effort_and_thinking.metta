!(import! &self ../native_test_support.metta)
!(import! &self ../../src/completion_effects_cetta.metta)
!(import! &self ../../src/provider_request_cetta.metta)
!(import! &self (library list))
!(import! &self ../../src/project_task_cetta.metta)

!(let* (($run (nt:required-env "HOME"))
        ($file (path:join $run "next-effort"))
        ($_ (fs:write $file "low\n"))
        ($_ (nt:require lower-one-decision (== (project:next-effort $run high) "low")))
        ($_ (nt:require resume-default-effort (== (project:next-effort $run high) high)))
        ($_ (fs:write $file "max"))
        ($_ (nt:require respect-effort-ceiling (== (project:next-effort $run "high") "high")))
        ($_ (fs:write $file "low")))
   (nt:require preserve-model-default (== (project:next-effort $run "default") "default")))

; The configured effort is a ceiling: each model is sent the strongest level it
; accepts that does not exceed it, so a model switch never sends a level the new
; model refuses.
(= (et:sent $provider $model)
   (map-atom ("default" "low" "medium" "high" "xhigh" "max") $level (effort:for $provider $model $level)))
(= (et:request $model $effort)
   (JsonObject ((JsonPair "model" (JsonString $model)) (JsonPair "reasoning" (JsonObject ((JsonPair "effort" (JsonString $effort))))))))
(= (et:effort $body) (case (preq:field (preq:field $body "reasoning") "effort") (((JsonString $text) $text) ($other $other))))
(= (et:flat $body $key) (case (preq:field $body $key) (((JsonString $text) $text) ($other $other))))
!(let* (($_ (nt:require current-claude-takes-every-level
              (== (et:sent "anthropic" "claude-opus-5-5") ("default" "low" "medium" "high" "xhigh" "max"))))
        ($_ (nt:require claude-4-6-has-no-xhigh
              (== (et:sent "anthropic" "claude-sonnet-4-6") ("default" "low" "medium" "high" "high" "max"))))
        ($_ (nt:require haiku-4-5-takes-none
              (== (et:sent "anthropic" "claude-haiku-4-5-20251001") ("default" "default" "default" "default" "default" "default"))))
        ($_ (nt:require kimi-takes-low-high-max
              (== (et:sent "kimi" "k3.1-pro") ("default" "low" "low" "high" "high" "max"))))
        ($_ (nt:require synthetic-stops-at-high
              (== (et:sent "synthetic" "hf:zai-org/GLM-5") ("default" "low" "medium" "high" "high" "high"))))
        ($_ (nt:require chatgpt-levels-pass
              (== (et:sent "chatgpt" "gpt-6.2-astra") ("default" "low" "medium" "high" "xhigh" "max"))))
        ($_ (nt:require unordered-levels-pass (== (effort:for "anthropic" "claude-opus-5-5" "none") "none")))
        ; A structured request: its reasoning.effort, before the engine moves it.
        ($_ (nt:require opus-max-stays
              (== (et:effort (preq:effort-ceiling (et:request "claude-opus-5-5" "max") "anthropic" "claude-opus-5-5")) "max")))
        ($_ (nt:require kimi-xhigh-becomes-high
              (== (et:effort (preq:effort-ceiling (et:request "k3.1-pro" "xhigh") "kimi" "k3.1-pro")) "high")))
        ($haiku (preq:effort-ceiling (et:request "claude-haiku-4-5-20251001" "max") "anthropic" "claude-haiku-4-5-20251001"))
        ($_ (nt:require haiku-is-sent-no-effort
              (== $haiku (JsonObject ((JsonPair "model" (JsonString "claude-haiku-4-5-20251001")))))))
        ($plain (JsonObject ((JsonPair "model" (JsonString "m")))))
        ($_ (nt:require no-effort-no-change (== (preq:effort-ceiling $plain "kimi" "m") $plain)))
        ; The synthetic route refused max before; through the ceiling it is sent high.
        ($synthetic (preq:synthetic (preq:effort-ceiling (et:request "hf:zai-org/GLM-5" "max") "synthetic" "hf:zai-org/GLM-5")))
        ($_ (nt:require synthetic-max-is-sent-high (== (et:flat $synthetic "reasoning_effort") "high"))))
   (println! UNIT_EFFORT_CEILING_OK))

; Thinking: the output tokens a call spent reasoning, from whichever field its
; provider reports them in; unknown when none does.
(= (et:usage $text) (json:parse $text))
!(let* (($_ (nt:require anthropic-thinking
              (== (ue:thinking (et:usage "{\"output_tokens\": 275, \"output_tokens_details\": {\"thinking_tokens\": 83}}")) 83)))
        ($_ (nt:require responses-reasoning
              (== (ue:thinking (et:usage "{\"output_tokens\": 206, \"output_tokens_details\": {\"reasoning_tokens\": 155}}")) 155)))
        ($_ (nt:require chat-reasoning
              (== (ue:thinking (et:usage "{\"completion_tokens\": 9, \"completion_tokens_details\": {\"reasoning_tokens\": 4}}")) 4)))
        ($_ (nt:require none-reported (== (ue:thinking (et:usage "{\"output_tokens\": 2}")) JsonNull)))
        ; The ledger's usage evidence keeps Anthropic's spelling, so its usage
        ; event and the usage report can count it.
        ($kept (json:get (json:get (ue:evidence (et:usage "{\"output_tokens\": 275, \"output_tokens_details\": {\"thinking_tokens\": 83}}"))
                                   "reported_usage") "output_tokens_details"))
        ($_ (nt:require evidence-keeps-thinking (== (json:get $kept "thinking_tokens") 83))))
   (println! UNIT_THINKING_COUNT_OK))

; The usage line carries the thinking and the effort the call was sent (from its
; owner's facts); the agent's own view shows them, under the configured effort.
(= (et:run $calls)
   (let* (($home (nt:required-env "HOME")) ($program (path:join $home "line.metta"))
          ($_ (fs:write $program (str:join "" (cons-atom
                (str:join "" ("!(import! &self " (path:join (system:getcwd) "src/completion_effects_cetta.metta") ")\n"))
                (map-atom $calls $call (str:join "" ("!(println! (OUT " $call "))\n"))))))))
     (case (proc:run ((system:executable) "--lang" "petta" "--import-mode" "ancestor-walk" $program) (system:getcwd)
                     (list:append (nt:environment $home)
                                  (("METTACLAW_REASONING_EFFORT" "max")
                                   ("METTACLAW_LLM_COMPLETION_PATH" (path:join $home "state/llm-completion.json"))))
                     60000 1048576)
       (((proc:exited 0 $out $err) (filter-atom (str:split "\n" $out) $line (str:starts-with $line "(OUT ")))
        ($bad (($bad)))))))
!(let* (($result "(json:parse \"{\\\"usage\\\": {\\\"input_tokens\\\": 10, \\\"output_tokens\\\": 275, \\\"output_tokens_details\\\": {\\\"thinking_tokens\\\": 83}}, \\\"provider_stop\\\": \\\"tool_use\\\"}\")")
        ($context "(JsonObject ((JsonPair \"call_id\" \"c\") (JsonPair \"provider\" \"anthropic\") (JsonPair \"model\" \"claude-opus-5-5\") (JsonPair \"purpose\" \"turn\") (JsonPair \"effort\" \"max\")))")
        ($evidence "(json:parse \"{\\\"counts\\\": {\\\"input_tokens\\\": 10, \\\"cached_tokens\\\": 0, \\\"output_tokens\\\": 275}}\")")
        ($write (str:join "" ("(effects:completion " $result " JsonNull " $context " " $evidence ")")))
        (($wrote $view) (et:run ($write "(str:join \" | \" (str:split \"\\n\" (effects:usage-view 5)))")))
        ($line (fs:read-text (path:join (nt:required-env "HOME") "state/llm-usage.jsonl")))
        ($_ (nt:require line-has-thinking-and-effort
              (and (nt:contains $line "\"thinking_tokens\": 83") (nt:contains $line "\"effort\": \"max\""))))
        ($_ (nt:require view-shows-the-call
              (and (nt:contains $view "configured effort: max")
                   (and (nt:contains $view "claude-opus-5-5 · effort max")
                        (nt:contains $view "output 275 · thinking 83 · turn"))))))
   (println! UNIT_USAGE_LINE_AND_VIEW_OK))
