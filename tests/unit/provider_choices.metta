; Provider choices the menu tests do not make (src/provider_host_cetta.metta,
; src/model_menu_cetta.metta): a ChatGPT model's window is read once per
; interval, an unavailable route keeps its reason in its failure code, Kimi
; Code and OpenAI keep their own credentials, the Kimi Code catalog request
; uses its own endpoint and agent, the current Claude models are known
; without a configured list, and a ChatGPT selection shows the Synthetic
; plan's quota. No provider is contacted.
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

; The quota the menu shows beside a ChatGPT subscription is the Synthetic
; plan's (54.25 rounds half to even), never a field it does not know.
!(let* (($_ (pch:select "chatgpt:fixture-model"))
        ($now (json:stringify-python (system:wall-time)))
        ($_ (pch:observations (str:join "" (", \"quota\": {\"observed_at\": " $now ", \"attempted_at\": " $now
                                           ", \"value\": {\"planWeeklyLimit\": {\"percentRemaining\": 54.25, \"nextRegenAt\": \"2026-10-24T14:00:00Z\", \"nextRegenPercent\": 2}, \"private\": \"private quota sentinel\"}}"))))
        ($shown (model:quota)))
   (nt:require a-chatgpt-selection-shows-the-synthetic-plan-quota
     (and (and (nt:contains $shown "ChatGPT subscription") (nt:contains $shown "synthetic_weekly=54.2% remaining"))
          (not (nt:contains $shown "private quota sentinel")))))

!(let $_ (nt:all-ran 8) (println! UNIT_PROVIDER_CHOICES_OK))
