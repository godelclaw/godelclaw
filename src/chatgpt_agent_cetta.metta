; SPDX-License-Identifier: MIT
; ChatGPT-plan policy and command-loop integration. OAuth and bearer bytes stay
; in CeTTa. Existing host callbacks retain normal call recovery and usage data.
!(import! &self ./src/chatgpt_plan_cetta.metta)
!(import! &self ./src/model_menu_cetta.metta)
!(import! &self ./src/api_registry.metta)
!(import! &self ./src/request_context)
!(import! &self ./src/commentary_contract_cetta.metta)
!(import! &self ./src/progress_receipt_cetta.metta)
!(import! &self io)
!(import! &self fs)
!(import! &self (library path))
!(import! &self system)
!(import! &self (library siwc))

(CommandSpec 1 "chatgpt" "chatgpt-policy" 0 2 "(chatgpt-policy [\"key\" [value]])" "Inspect/change account, deadlines and response size. Subscription use requires an SIWC-enabled CeTTa in godelclaw command mode; model ids use chatgpt:slug." "chatgpt")
(CommandSpec 1 "chatgpt" "chatgpt-login" 0 3 "(chatgpt-login [\"registration|new\" [port [deadline-ms]]])" "Start browser sign-in. Returns an owned handle; chatgpt-login-status shows the browser link or validated result. No credential bytes enter MeTTa." "")
(CommandSpec 1 "chatgpt" "chatgpt-login-status" 1 1 "(chatgpt-login-status id)" "Observe sign-in progress/completion; a successful login reports the registration id for chatgpt-policy account." "")
(CommandSpec 1 "chatgpt" "chatgpt-accounts" 0 0 "(chatgpt-accounts)" "List safe native account metadata, including expiry and renewal state." "")
(CommandSpec 1 "chatgpt" "chatgpt-models" 0 0 "(chatgpt-models)" "List account-visible model slugs and labels in provider order. No model is selected automatically." "")
(CommandSpec 1 "chatgpt" "chatgpt-logout" 1 1 "(chatgpt-logout \"registration\")" "Revoke and clear this native session; registration identity remains for reauthorization." "")
(CommandArgumentsV1 "chatgpt-login" ((ArgV1 "registration" text) (ArgV1 "port" number) (ArgV1 "deadline" number "a number of milliseconds")))
(CommandArgumentsV1 "chatgpt-logout" ((ArgV1 "registration" text)))
(SettingSpec 1 "chatgpt" "account" "" "registration id" Text "persistent" "Native registration used for chatgpt: model ids. Empty means unconfigured; no provider fallback." chatgpt-policy chatgpt-policy)
(SettingSpec 1 "chatgpt" "auth-deadline-ms" 300000 "milliseconds" (IntegerFrom 0) "persistent" "Default browser sign-in and renewal deadline; zero disables it. A sign-in call may override it." chatgpt-policy chatgpt-policy)
(SettingSpec 1 "chatgpt" "model-list-deadline-ms" 30000 "milliseconds" (IntegerFrom 0) "persistent" "Model discovery deadline; zero disables it." chatgpt-policy chatgpt-policy)
(SettingSpec 1 "chatgpt" "response-bytes" 67108864 "bytes" (IntegerFrom 1) "persistent" "Collected Responses SSE body allowance; raise it for larger reasoning/output streams." chatgpt-policy chatgpt-policy)

(= (chatgpt:available?) (let $providers (io:capabilities) (llm:v1:member? siwc $providers)))
!(if (chatgpt:available?) (import! &self siwc) True)
(= (chatgpt:model? $name) (str:starts-with $name "chatgpt:"))
(= (chatgpt:policy-path)
   (system:getenv-or-default "METTACLAW_CHATGPT_POLICY_PATH"
     (path:join (path:dirname (system:getenv-or-default "METTACLAW_ENGINE_STATE_PATH"
        (path:join (system:getenv-or-default "HOME" ".") ".local/state/godelclaw/engine"))) "chatgpt.json")))
(= (chatgpt:policy-load)
   (if (fs:exists (chatgpt:policy-path))
     (case (fs:read-text-result (chatgpt:policy-path) 0 "raw")
       ((("ok" $text) (llm:v1:parse $text)) ($other (llm:v1:failure policy-read-error))))
     (JsonObject ())))
(= (chatgpt-policy) (settings "chatgpt"))
(= (chatgpt-policy $key)
   (let* (($policy (chatgpt:policy-load)) ($value (llm:v1:get $policy $key)))
     (case $value
       ((JsonNull (settings:default "chatgpt" $key))
        ((JsonString $text) $text) ((JsonNumber $text) (parse $text)) ($bad $bad)))))
(= (chatgpt-policy $key $raw)
   (let* (($value (if (== $key "account") $raw (if (== (get-type $raw) String) (parse $raw) $raw)))
          ($valid (settings:validate "chatgpt" $key $value)))
     (if (== $valid True)
       (let* (($json (if (== (get-type $value) String) (JsonString $value) (JsonNumber (repr $value))))
              ($policy (chatgpt:policy-load)) ($updated (llm:v1:with $policy $key $json))
              ($text (llm:v1:render $updated)))
         (case (fs:update-text (chatgpt:policy-path) "replace" $text "" "")
           ((("written" $path $bytes $hash $backup) (ChatGPTConfigured $key $value))
            ($error (ChatGPTPolicyError $error))))) $valid)))
(= (chatgpt:collect $pending)
   (case $pending
     (((io:pending $id) (chatgpt:collect-id $id)) ($other (ChatGPTUnavailable io-submit)))))
(= (chatgpt:collect-id $id)
   (let $event (siwc:observe $id 250)
    (case $event
     (((io:idle) (chatgpt:collect-id $id)) ($done $done)))))
(= (chatgpt-login) (chatgpt-login "new" 0 (chatgpt-policy "auth-deadline-ms")))
(= (chatgpt-login $registration) (chatgpt-login $registration 0 (chatgpt-policy "auth-deadline-ms")))
(= (chatgpt-login $registration $port) (chatgpt-login $registration $port (chatgpt-policy "auth-deadline-ms")))
(= (chatgpt-login $registration $port $deadline)
   (if (chatgpt:available?) (siwc:sign-in $registration $port $deadline) (ChatGPTUnavailable native-auth-not-built)))
(= (chatgpt-login-status $id)
   (if (chatgpt:available?)
     (let $event (siwc:observe $id 0)
       (case $event (((io:idle) (siwc:status $id)) ($done $done))))
     (ChatGPTUnavailable native-auth-not-built)))
(= (chatgpt-accounts)
   (if (chatgpt:available?) (let $pending (siwc:accounts) (chatgpt:collect $pending))
     (ChatGPTUnavailable native-auth-not-built)))
(= (chatgpt-logout $registration)
   (if (chatgpt:available?)
     (let* (($deadline (chatgpt-policy "auth-deadline-ms")) ($pending (siwc:sign-out $registration $deadline))
            ($_ (progress:provider-wait $deadline)))
       (chatgpt:collect $pending)) (ChatGPTUnavailable native-auth-not-built)))
(= (chatgpt:session)
   (if (chatgpt:available?)
     (let $account (chatgpt-policy "account")
       (if (== $account "") (ChatGPTUnavailable account-not-selected)
         (let* (($deadline (chatgpt-policy "auth-deadline-ms")) ($pending (siwc:ensure $account $deadline))
                ($_ (progress:provider-wait $deadline))
                ($result (chatgpt:collect $pending)))
           (if (== (llm:v1:get $result "status") (JsonString "ok")) $result
             (ChatGPTUnavailable (llm:v1:get $result "code"))))))
     (ChatGPTUnavailable native-auth-not-built)))
(= (chatgpt:wait-http $id)
   (let $event (io:try-wait $id 250)
    (case $event
     (((io:idle) (chatgpt:wait-http $id))
      ((io:event $id (http:response 200 $body)) (llm:v1:parse $body))
      ($other (ChatGPTUnavailable model-list-http-error))))))
(= (chatgpt:visible-models $items)
   (if (== $items ()) ()
     (let* (($item (car-atom $items)) ($tail (chatgpt:visible-models (cdr-atom $items))))
       (if (== (llm:v1:get $item "visibility") (JsonString "list"))
         (let* (($slug (llm:v1:get $item "slug")) ($label (llm:v1:get $item "display_name")))
           (cons-atom (ChatGPTModel $slug $label) $tail)) $tail))))
(= (chatgpt-models)
   (let $key (model:subscription-key)
     (case (chatgpt:model-list)
       (((ChatGPTModelList $items)
         (let* (($visible (chatgpt:visible-models $items))
                ($_ (collapse (catch (chatgpt:save-catalog $key $visible $items)))))
           (ChatGPTModels $visible)))
        ($unavailable $unavailable)))))
; Explicit discovery refreshes the menu. Store only usable IDs and window
; sizes. Discovery still returns its answer when a local write fails.
(= (chatgpt:menu-slug $row)
   (case $row
     (((ChatGPTModel (JsonString $slug) $_)
       (if (and (model:valid-id? $slug) (not (str:starts-with $slug "chatgpt:"))) $slug (empty)))
      ($other (empty)))))
(= (chatgpt:save-catalog $key $visible $items)
   (if (or (== $key "") (!= $key (model:subscription-key))) False
     (let* (($ids (unique-atom (collapse (let $row (superpose $visible) (chatgpt:menu-slug $row)))))
            ($rows (map-atom $ids $slug
              (JsonObject ((JsonPair "id" (str:concat "chatgpt:" $slug))
                           (JsonPair "context" (chatgpt:window $slug $items)))))))
       (model:update "chatgpt-models"
         (("account_hash" $key) ("observed_at" (system:wall-time)) ("value" (JsonArray $rows))) True))))
(= (chatgpt:model-list)
   (let $session-value (chatgpt:session)
    (case $session-value
     (((ChatGPTUnavailable $why) (ChatGPTUnavailable $why))
      ($session
       (chatgpt:models-session $session))))))
(= (chatgpt:models-session $session)
       (let* (($account (llm:v1:get $session "value"))
              ($alias-json (llm:v1:get $account "credential_alias")) ($alias (llm:v1:text $alias-json))
              ($base-json (llm:v1:get $session "api_base")) ($base (llm:v1:text $base-json))
              ($url (str:concat $base "models"))
              ($deadline (chatgpt-policy "model-list-deadline-ms")) ($cap (chatgpt-policy "response-bytes"))
              ($pending (io:try-submit (http:request "GET" $url ((http:credential $alias)) "" $deadline $cap))))
         (chatgpt:models-submitted $pending)))
; A failed reply keeps its own reason: an HTTP refusal is not an invalid list.
(= (chatgpt:models-submitted $pending)
   (case $pending
     (((io:pending $id)
       (let $reply (chatgpt:wait-http $id)
         (case $reply
           (((ChatGPTUnavailable $why) $reply)
            ($listed (let $models (llm:v1:get $listed "models")
                       (case $models
                         (((JsonArray $items) (ChatGPTModelList $items))
                          ($shape (ChatGPTUnavailable model-list-invalid))))))))))
      ($refused (ChatGPTUnavailable model-list-submit-error)))))

; The list reports each model's default window and the largest it accepts.
; Requests may fill the largest, as Codex does when configured to.
(= (chatgpt:window $slug $items)
   (if (== $items ()) 0
     (let $item (car-atom $items)
       (if (== (llm:v1:get $item "slug") (JsonString $slug))
         (case (llm:v1:get $item "max_context_window")
           (((JsonNumber $largest) (parse $largest))
            ($absent (case (llm:v1:get $item "context_window")
                       (((JsonNumber $default) (parse $default)) ($none 0))))))
         (chatgpt:window $slug (cdr-atom $items))))))
(= (chatgpt:observe-window $model)
   (case (chatgpt:model-list)
     (((ChatGPTModelList $items)
       (let $slug (str:byte-slice $model 8 (str:byte-length $model))
         (model:observe-window $model (chatgpt:window $slug $items) "chatgpt-models")))
      ((ChatGPTUnavailable $why) (model:observe-window $model 0 (repr $why))))))

; Controlled subscription-route repeats reused cache with session_id; the
; body's cache key alone did not reliably produce repeat hits. Keep this
; empirical routing hint local to this transport. One identifier per agent,
; account and model remains stable as the prompt changes.
(= (chatgpt:session-id $model)
   (let* (($seed (str:concat (chatgpt:policy-path)
                   (str:concat ":" (str:concat (chatgpt-policy "account") (str:concat ":" $model)))))
          ($hex (str:sha256 $seed)))
     (str:concat (str:byte-slice $hex 0 8)
       (str:concat "-" (str:concat (str:byte-slice $hex 8 12)
         (str:concat "-" (str:concat (str:byte-slice $hex 12 16)
           (str:concat "-" (str:concat (str:byte-slice $hex 16 20)
             (str:concat "-" (str:byte-slice $hex 20 32)))))))))))

; Each completed chunk keeps its message ending when later chunks arrive.
; The cache key still follows the first, unchanging stable part.
(= (chatgpt:text-parts $texts)
   (if (== $texts ()) ()
     (let* (($text (car-atom $texts)) ($rest (chatgpt:text-parts (cdr-atom $texts))))
       (if (== (str:trim $text) "") $rest (cons-atom (JsonString $text) $rest)))))
(= (chatgpt:chunk-parts $parts)
   (if (== $parts ()) ()
     (let* (((JsonString $text) (car-atom $parts))
            ($pieces (str:split "\n_cache_chunk_\n" $text))
            ($prefix (chatgpt:text-parts $pieces))
            ($tail (chatgpt:chunk-parts (cdr-atom $parts))))
       (llm:v1:append $prefix $tail))))
; Only three layout markers have structural meaning. Later occurrences remain
; literal user text, matching the existing command-loop prompt contract.
(= (chatgpt:split $text $remaining $stable)
   (if (== $remaining 0) (ChatGPTPrompt $stable $text)
     (case (str:find $text "_cache_boundary_")
       (((TextNotFound $needle) (ChatGPTPrompt $stable $text))
        ($at
         (let* (($before (str:byte-slice $text 0 $at))
                ($after (str:byte-slice $text (+ $at 16) (str:byte-length $text)))
                ($next (llm:v1:append $stable ((JsonString $before)))))
           (chatgpt:split $after (- $remaining 1) $next)))))))
(= (chatgpt:system-messages $parts)
   (if (== $parts ()) ()
     (let (JsonString $text) (car-atom $parts)
       (cons-atom
         (JsonObject ((JsonPair "role" (JsonString "system"))
                      (JsonPair "content" (JsonString $text))))
         (chatgpt:system-messages (cdr-atom $parts))))))
; This route reuses a cached prefix at the boundaries of system and developer
; items, but reuses user or assistant items only when a request extends the
; previous one whole. Evidence changes near its end every turn: as assistant
; items, consecutive 550k-token turns reused 0.6% of their input; as developer
; items, one per chunk, 97%. Evidence before the first user message therefore
; travels as developer here. It never becomes system, and the conversation
; keeps its roles. A marked reference is a fallible note on every route.
(= (chatgpt:evidence-roles $messages $conversation)
   (chatgpt:evidence-roles $messages $conversation -1))
(= (chatgpt:evidence-roles $messages $conversation $reference)
   (if (== $messages ()) ()
     (let* (($message (car-atom $messages)) ($rest (cdr-atom $messages))
            ($role (llm:v1:get $message "role"))
            ($started (or $conversation (== $role (JsonString "user"))))
            ($tail (chatgpt:evidence-roles $rest $started (- $reference 1))))
       (cons-atom
         (if (and (!= $reference 0) (and (not $started) (== $role (JsonString "assistant"))))
           (llm:v1:with $message "role" (JsonString "developer")) $message)
         $tail))))
; A subscription call is prepared natively and owned like an API-key call.
; The account's session supplies the base, the credential alias and the
; session id; the host keeps only the effects handle of the call.
(= (chatgpt:command-plan $selected $tokens $effort $prompt $session)
   (chatgpt:command-plan-purpose $selected $tokens $effort $prompt $session "turn"))
(= (chatgpt:command-plan-purpose $selected $tokens $effort $prompt $session $purpose)
   (let* (($model (str:byte-slice $selected 8 (str:byte-length $selected)))
          ($effort-text (str:concat "" $effort))
          ($frame (request:decode $prompt))
          ((ChatGPTPrompt $parts $user)
            (if (== $frame LegacyPrompt) (chatgpt:split $prompt 3 ()) (ChatGPTPrompt () "")))
          ($stable (chatgpt:chunk-parts $parts))
          ; Only a command turn carries the command tool; a compaction never does.
          ($native (and (commentary:enabled?) (== $purpose "turn")))
          ($tool (json-parse (commentary:tool-schema-text)))
          ($system-messages (chatgpt:system-messages $stable))
          ($messages (case $frame
             (((RoleMessages $explicit $_) (chatgpt:evidence-roles $explicit False))
              ((RoleMessagesWithNotes $explicit $_ $at) (chatgpt:evidence-roles $explicit False $at))
              ($legacy (llm:v1:append $system-messages
                ((JsonObject ((JsonPair "role" (JsonString "user"))
                              (JsonPair "content" (JsonString $user))))))))))
          ($cache (str:sha256 (repr ($model (if (== $messages ()) () (car-atom $messages))))))
          ; The route rejects `instructions` longer than 1,048,576 characters,
          ; so context remains ordered input items, with the roles above.
          ($base-request
            (if $native
              (JsonObject ((JsonPair "model" (JsonString $model))
                 (JsonPair "max_tokens" (JsonNumber (repr $tokens)))
                 (JsonPair "messages" (JsonArray $messages))
                 (JsonPair "role_policy" (JsonString "preserve"))
                 (JsonPair "tools" (JsonArray ($tool)))
                 (JsonPair "tool_choice" (JsonString "auto"))))
              (JsonObject ((JsonPair "model" (JsonString $model))
                 (JsonPair "max_tokens" (JsonNumber (repr $tokens)))
                 (JsonPair "messages" (JsonArray $messages))
                 (JsonPair "role_policy" (JsonString "preserve"))))))
          ($reasoned-request (if (or (== $effort-text "default") (or (== $effort-text "") (== $effort-text "None"))) $base-request
             (llm:v1:with $base-request "reasoning" (JsonObject ((JsonPair "effort" (JsonString $effort-text)))))))
          ($request (llm:v1:with $reasoned-request "extensions"
             (JsonObject ((JsonPair "prompt_cache_key" (JsonString $cache))))))
          ($profile (chatgpt:prompt-profile $prompt)))
     (chatgpt:prepared $selected $tokens "command" $purpose $session $request
       (CommandMetadataV1 $request "messages" $profile $prompt))))
; Only sizes and digests of the prompt, as an API-key command observes them.
(= (chatgpt:prompt-profile $prompt)
   (let $frame (preq:frame $prompt)
     (case $frame
       (((ProviderPreparationRefusedV1 $why) (preq:observation $prompt LegacyPrompt))
        ($valid (preq:observation $prompt $valid))))))

; Structured sessions use the same authenticated subscription route. Only the
; request and its purpose change; admission, peer-owned credentials and
; recovery are identical to ordinary agent calls.
(= (chatgpt:structured-plan $selected $request $session)
   (chatgpt:structured-plan-purpose $selected $request $session "turn"))
(= (chatgpt:structured-plan-purpose $selected $request $session $purpose)
   (let* (($model (str:byte-slice $selected 8 (str:byte-length $selected)))
          ((JsonObject $fields) $request)
          ($uncached (llm:v1:without $fields "cache_messages"))
          ($remaining (llm:v1:without $uncached "cache_ttl"))
          ($portable (JsonObject $remaining))
          ($named (llm:v1:with $portable "model" (JsonString $model)))
          ($canonical (llm:v1:with $named "role_policy" (JsonString "preserve"))))
     (chatgpt:prepared $selected (pcall:offered-tokens $request) "structured" $purpose $session $canonical
       (StructuredMetadataV1 $canonical))))

; The seed, wire and binding of a subscription call: the Responses encoding,
; the display and command options of an API-key call, then this route's
; profile (stream, store false, no output limit field).
(= (chatgpt:prepared $selected $tokens $kind $purpose $session $request $spec)
   (let* ((($plan $text) (host-native:subscription-seed $selected $tokens $kind $purpose
                                    (chatgpt-policy "response-bytes")))
          ($seed (preq:parse $text)))
     (if (not (preq:truthy (preq:field $seed "ready"))) (pcall:seed-refused $plan $seed)
       ; The llm:v1 codec takes syntax: bind each value before it crosses.
       (let* (($account (llm:v1:get $session "value"))
              ($alias-json (llm:v1:get $account "credential_alias")) ($alias (llm:v1:text $alias-json))
              ($api-json (llm:v1:get $session "api_base")) ($api (llm:v1:text $api-json))
              ($base (str:char-slice $api 0 (- (str:char-length $api) 1)))
              ($session-id (chatgpt:session-id (pcall:fact $seed "wire_model")))
              ($header-rows (JsonArray ((JsonArray ((JsonString "http:header") (JsonString "Content-Type") (JsonString "application/json")))
                              (JsonArray ((JsonString "http:header") (JsonString "session_id") (JsonString $session-id)))
                              (JsonArray ((JsonString "http:credential") (JsonString $alias))))))
              ($headers (llm:v1:render $header-rows))
              ($facts (preq:put (preq:put $seed "base" (preq:string $base)) "headers" (preq:string $headers)))
              ($encoded (preq:encode "responses" "messages" $request)))
         (chatgpt:encoded $plan $facts $kind $spec $encoded)))))
; The codec answers the wire with its body still a value: rendered once, by
; preq:wire, as on the API-key route.
(= (chatgpt:encoded $plan $facts $kind $spec $encoded)
   (case $encoded
     (((llm:v1:ok (llm:v1:wire $path $body))
       (let $visible (preq:truthy (preq:field $facts "visible"))
         (case (preq:wire $body "chatgpt" "responses" $kind False $visible ProviderCacheNoneV1)
           (((PreparedProviderWireV1 $wire $active $model $layout)
             (let $profiled (chatgpt:wire $wire)
               (if (== (get-type $profiled) String)
                 (pcall:bound $plan $facts $path $spec (PreparedProviderWireV1 $profiled $active $model $layout))
                 (pcall:refused $plan $facts chatgpt-profile-refused))))
            ($refused (pcall:refused $plan $facts chatgpt-wire-refused))))))
      ($invalid (pcall:refused $plan $facts $invalid)))))
(= (chatgpt:command $selected $tokens $effort $prompt)
   (let $session-value (chatgpt:session)
    (case $session-value
     (((ChatGPTUnavailable $why) (health:paced (host-native:unavailable-action $why)))
      ($session
       (let $planned (catch (chatgpt:command-plan $selected $tokens $effort $prompt $session))
        (case $planned
         (((Error $source $reason) (health:paced (host-native:unavailable-action chatgpt-plan-error)))
          ($plan (llm:run $plan))))))))))
