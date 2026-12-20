; Provider choices the menu tests do not make (src/provider_host_cetta.metta,
; src/model_menu_cetta.metta): a ChatGPT model's window is read once per
; interval, an unavailable route keeps its reason in its failure code, Kimi
; Code and OpenAI keep their own credentials, the Kimi Code catalog request
; uses its own endpoint and agent, the current Claude models are known
; without a configured list, and every observation belongs to its provider.
!(import! &self ../native_test_support.metta)
!(import! &self ../../src/provider_host_cetta.metta)
!(import! &self ../../src/model_menu_cetta.metta)
!(import! &self ../../src/provider_request_cetta.metta)
!(import! &self ../../src/effort_ceiling_cetta.metta)
!(import! &self (library fs))
!(import! &self (library path))
!(import! &self (library json))
!(import! &self (library str))

(= (pch:write $path $text) (let $_ (fs:make-directories (path:dirname $path) 448) (fs:write $path $text)))
(= (pch:select $model) (pch:write (model:state-path) (str:concat "(active-model " (str:concat $model ")\n"))))
(= (pch:observations $records) (pch:write (model:observation-path) (str:join "" ("{\"schema\": 1" $records "}"))))
(= (pch:window) (model:record (model:observations) "model-window"))
(= (pch:window-field $key) (json:get (json:get (pch:window) "value") $key))

; Due once per interval: a fresh window or a recent attempt for this model is
; not due; an older one is. A failed read keeps the last window and waits an
; interval; another provider's model, or none, is never observed.
!(let* (($_ (pch:observations ""))
        ($_ (pch:select "chatgpt:fixture"))
        ($first-due (model:window-due))
        ($observed (model:observe-window "chatgpt:fixture" 872000 "chatgpt-models"))
        ($kept (map-atom ("id" "context" "source") $key (pch:window-field $key)))
        ($fresh-due (model:window-due))
        ($old (json:stringify-python (- (system:wall-time) 301)))
        ($_ (pch:observations (str:join "" (", \"model-window\": {\"observed_at\": " $old ", \"attempted_at\": " $old
                                           ", \"value\": {\"id\": \"chatgpt:fixture\", \"context\": 872000, \"source\": \"chatgpt-models\"}}"))))
        ($stale-due (model:window-due))
        ($_ (pch:select "chatgpt:other"))
        ($other-due (model:window-due))
        ($failed (model:observe-window "chatgpt:other" 0 "(model-list-invalid)"))
        ($after-failure (model:window-due))
        ($still (pch:window-field "id"))
        ($_ (pch:select "claude-fixture"))
        ($claude-due (model:window-due))
        ($before (repr (pch:window)))
        ($nameless (model:observe-window "" 0 "chatgpt-models"))
        ($foreign (model:observe-window "claude-fixture" 900000 "chatgpt-models"))
        ($unchanged (== (repr (pch:window)) $before)))
   (nt:require a-chatgpt-window-is-read-once-per-interval
     (and (and (and (== $first-due "chatgpt:fixture") (== $observed 1))
               (and (== $kept ("chatgpt:fixture" 872000 "chatgpt-models")) (== $fresh-due "")))
          (and (and (and (== $stale-due "chatgpt:fixture") (== $other-due "chatgpt:other"))
                    (and (== $failed 0) (and (== $after-failure "") (== $still "chatgpt:fixture"))))
               (and (and (== $claude-due "") (== $nameless 0)) (and (== $foreign 0) $unchanged))))))

; The reason as the provider gave it, JSON text included, in a code the
; health record can carry.
!(let $codes (map-atom ((JsonString "account_deactivated") native-auth-not-built "{\"body\": \"x y\"}") $reason
               (index-atom (host-native:unavailable-action $reason) 1))
   (nt:require an-unavailable-route-keeps-its-reason-in-the-failure-code
     (== $codes ("provider-unavailable:account_deactivated" "provider-unavailable:native-auth-not-built"
                 "provider-unavailable:--body-:--x-y--"))))

!(let* (($kimi (host-native:route "kimi:k3.1-pro")) ($openai (host-native:route "openai:gpt-fixture"))
        ($deepseek (host-native:route "deepseek:deepseek-flash")))
   (nt:require each-provider-keeps-its-own-address-and-key
     (and (and (== $kimi (ProviderRouteV1 "kimi" "responses" "k3.1-pro" "KIMI_BASE_URL" "https://api.kimi.ai/coding/v1" "KIMI_API_KEY"))
               (== $openai (ProviderRouteV1 "openai" "responses" "gpt-fixture" "OPENAI_BASE_URL" "https://api.openai.com/v1" "OPENAI_API_KEY")))
          (and (== $deepseek (ProviderRouteV1 "deepseek" "chat-completions" "deepseek-flash" "DEEPSEEK_BASE_URL" "https://api.deepseek.com" "DEEPSEEK_API_KEY"))
               (== (host-native:credential-alias "deepseek") "LLM_DEEPSEEK")))))
; DeepSeek says with its catalog how much a model may take in and put out, and
; takes three levels of effort in its own field.
!(nt:require deepseeks-catalog-gives-the-window-and-the-output
   (== (model:value "deepseek-models" (json:parse-python "{\"data\":[{\"id\":\"deepseek-flash\",\"context_window\":1048576,\"max_output_tokens\":393216}]}"))
       (JsonArray ((JsonObject ((JsonPair "id" "deepseek:deepseek-flash") (JsonPair "context" 1048576) (JsonPair "output" 393216)))))))
!(nt:require deepseek-takes-low-high-and-max
   (and (== (map-atom ("low" "medium" "high" "xhigh" "max") $level (effort:for "deepseek" "deepseek-flash" $level)) ("low" "low" "high" "high" "max"))
        (== (preq:chat-adapted "deepseek" (preq:parse "{\"reasoning\":{\"effort\":\"max\"}}")) (preq:parse "{\"reasoning_effort\":\"max\"}"))))

!(nt:require the-kimi-code-catalog-uses-its-own-endpoint-key-and-agent
   (== (model:request "kimi-models")
       ("https://kimi.example.invalid/v1/models"
        ((http:credential "OBSERVE_KIMI") (http:header "User-Agent" "godelclaw/1.0") (http:header "Accept" "application/json"))
        "KIMI_API_KEY")))

; No ANTHROPIC_MODELS list is configured here: the built-in one names the
; current models, and a name outside it is refused.
!(let* (($_ (pch:observations ""))
        ($replies (map-atom ("claude-opus-5-5" "claude-fable-5-2" "claude-haiku-5-5") $name (model:set $name)))
        ((ModelMenuV1 $ids $current $unavailable $status) (model:menu-state))
        ($unknown (model:set "claude-nonexistent")))
   (nt:require the-current-claude-models-are-known-without-a-configured-list
     (and (and (== $replies ("model set to 'claude-opus-5-5' (anthropic); persists across restarts"
                             "model set to 'claude-fable-5-2' (anthropic); persists across restarts"
                             "model set to 'claude-haiku-5-5' (anthropic); persists across restarts"))
               (and (is-alpha-member "claude-opus-5-5" $ids) (is-alpha-member "claude-fable-5-2" $ids)))
          (and (== $current "claude-haiku-5-5") (nt:contains $unknown "unknown anthropic model")))))

; A cached Synthetic observation must never pass for a subscription limit.
!(let* (($_ (pch:select "chatgpt:fixture-model"))
        ($now (json:stringify-python (system:wall-time)))
        ($_ (pch:observations (str:join "" (", \"quota\": {\"observed_at\": " $now ", \"attempted_at\": " $now
                                           ", \"value\": {\"planWeeklyLimit\": {\"percentRemaining\": 54.25, \"nextRegenAt\": \"2026-10-24T14:00:00Z\", \"nextRegenPercent\": 2}, \"private\": \"unrelated plan data\"}}, \"kimi-quota\": {\"attempted_at\": " $now "}"))))
        ($shown (model:quota)))
   (nt:require chatgpt-does-not-inherit-an-unconfigured-synthetic-quota
     (and (nt:contains $shown "ChatGPT subscription")
          (and (not (nt:contains $shown "synthetic_weekly")) (not (nt:contains $shown "unrelated plan data"))))))

!(nt:require balances-use-the-providers-own-scopes
   (and (== (model:request "deepseek-balance")
            ("https://api.deepseek.com/user/balance"
             ((http:credential "OBSERVE_DEEPSEEK") (http:header "User-Agent" "godelclaw/1.0") (http:header "Accept" "application/json"))
             "DEEPSEEK_API_KEY"))
        (and (== (car-atom (model:request "kimi-quota")) "https://kimi.example.invalid/v1/usages")
             (and (== (model:credential-env "kimi-quota") (model:credential-env "kimi-models"))
                  (== (model:credential-env "deepseek-balance") (model:credential-env "deepseek-models"))))))
!(nt:require the-selected-provider-comes-first
   (== (map-atom ("syn:demo" "kimi:x" "deepseek:x" "claude-x" "openai:x" "chatgpt:x") $m (model:quota-kind $m))
       ("quota" "kimi-quota" "deepseek-balance" "anthropic" "openai" "chatgpt")))
!(let* (($ds (json:parse-python "{\"is_available\":false,\"balance_infos\":[{\"currency\":\"USD\",\"total_balance\":\"0.00\"},{\"currency\":\"CNY\",\"total_balance\":\"1.23\"}],\"owner\":\"sentinel\"}"))
        ($kimi (json:parse-python "{\"usages\":{\"limit_5h\":{\"used_ratio\":0,\"reset_time\":\"2027-01-02T03:04:05Z\"},\"limit_month_total\":{\"used_ratio\":0.875},\"limit_month_code\":{\"used_ratio\":1}},\"booster_wallet\":{\"id\":\"sentinel\"}}"))
        ($_ (model:record-result "kimi-quota" 900 $kimi))
        ($_ (model:record-result "deepseek-balance" 900 $ds))
        ($_ (model:record-result "deepseek-balance" 990 (ModelObservationFailed "HTTP 429")))
        ($first (model:observations))
        ($balance (model:cached-budget "deepseek-balance" (model:record $first "deepseek-balance") 991))
        ($_ (nt:require stale-balance-survives-a-rate-limit
              (== $balance "USD 0.00 prepaid (insufficient credit) | CNY 1.23 prepaid (insufficient credit) (last known, 1m31s ago, refresh failed: HTTP 429)")))
        ($_ (nt:require independent-kimi-windows-and-resets
              (== (model:cached-budget "kimi-quota" (model:record $first "kimi-quota") 901)
                  "5h 0.0% used (resets 2027-01-02 03:04 UTC) | monthly 87.5% used | monthly code 100.0% used")))
        ($_ (model:record-result "kimi-quota" 990 (JsonObject ())))
        ($_ (model:record-result "deepseek-balance" 993 (ModelObservationFailed "sentinel")))
        ($last (model:observations))
        ($_ (nt:require only-display-fields-persist (not (nt:contains (repr $last) "sentinel"))))
        ($_ (nt:require bad-json-shape-keeps-a-good-window
              (and (== (json:get (model:record $last "kimi-quota") "observed_at") 900)
                   (== (json:get (model:record $last "kimi-quota") "last_error") "invalid quota response"))))
        ($_ (model:record-result "deepseek-balance" 997
              (json:parse-python "{\"is_available\":true,\"balance_infos\":[{\"currency\":\"USD\",\"total_balance\":\"12.57\"}]}")))
        ($good (model:record (model:observations) "deepseek-balance")))
   (nt:require successful-read-clears-errors
     (and (== (model:cached-budget "deepseek-balance" $good 998) "USD 12.57 prepaid")
          (== (json:get $good "last_error") JsonNull))))
!(nt:require search-is-distinct-from-a-model-subscription
   (== (model:limits (model:value "quota" (json:parse-python "{\"subscription\":{\"limit\":135,\"requests\":9},\"search\":{\"hourly\":{\"limit\":250,\"requests\":0}}}")))
       ("subscription 9/135 used" "search/hour 0/250 used")))
!(nt:require local-totals-ignore-other-providers
   (let* (($rows ("{\"provider\":\"chatgpt\",\"model\":\"openai\",\"observed_at\":300,\"input_tokens\":99,\"output_tokens\":33}"
                  "{\"provider\":\"openai\",\"observed_at\":200,\"input_tokens\":12,\"output_tokens\":5}"))
          ($day (system:format-time "%Y-%m-%d" 200 "local")) ($none (ModelCountV1 0 0 0 0)))
     (and (== (model:counted "openai" $day $rows $none) "today 1 call: 12 new in, 0 from cache, 5 out (own count)")
          (and (nt:contains (model:counted "openai" "another day" $rows $none) (str:concat "no calls today, the last one " $day))
               (== (model:counted "anthropic" $day $rows $none) "no calls recorded")))))
; The answer waits for a refresh that has not written yet, and only so long.
!(nt:require an-answer-waits-only-for-what-has-not-come
   (let* (($come (model:landed ("kimi-quota") 5 1000000)) ($from (system:wall-time)) ($late (model:landed ("kimi-quota") 990 2)))
     (and (== (model:record $come "kimi-quota") (model:record $late "kimi-quota")) (>= (- (system:wall-time) $from) 0.2))))
; The plan's limits come with its answers and show with /quota; an answer that
; says nothing of them leaves the names of its x- headers to look at.
!(let* (($_ (model:note-plan-head ((http:header "X-Codex-Primary-Used-Percent" "12.5") (http:header "x-codex-primary-window-minutes" "300")
                                     (http:header "x-codex-primary-reset-at" "1797720000") (http:header "x-codex-secondary-used-percent" "40")
                                     (http:header "x-codex-secondary-window-minutes" "10080") (http:header "content-type" "text/event-stream")) 1797710000))
        ($shown (model:plan-note (model:observations)))
        ($_ (model:note-plan-head ((http:header "x-request-id" "abc") (http:header "X-Ratelimit-Remaining-Requests" "9")) 1797710100))
        ($quiet (model:plan-note (model:observations)))
        ($names (json:get (model:record (model:observations) "chatgpt-plan") "headers")))
   (nt:require the-plans-limits-come-from-its-answer
     (and (== $shown (str:join "" (" | plan 5h 12.5% used (resets " (system:format-time "%m-%d %H:%M" 1797720000 "local")
                                   ") | week 40.0% used (with the answer of " (system:format-time "%m-%d %H:%M" 1797710000 "local") ")")))
          (and (== $quiet " | plan limits not reported") (== $names (JsonArray ("x-ratelimit-remaining-requests" "x-request-id")))))))
!(let $_ (nt:all-ran 19) (println! UNIT_PROVIDER_CHOICES_OK))
