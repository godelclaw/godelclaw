; The ChatGPT subscription route end to end on the native HTTP peer
; (src/chatgpt_agent_cetta.metta, src/native_llm.metta). Sign-in is the
; engine's own (CeTTa's SIWC suite): here a session names a fixture
; credential and the peer plays the subscription API, so every request, the
; ledger's records and the guest's answers are this runtime's.
!(import! &self ../provider_native_qualification.metta)
!(import! &self ../../src/chatgpt_plan_cetta.metta)
!(import! &self (library fs))
!(import! &self (library path))
!(import! &self (library str))
!(import! &self (library json))

(= (cs:root) (nt:required-env "TEST_REPOSITORY"))
(= (cs:core) (nt:required-env "NATIVE_TEST_CORE"))
(= (cs:world $name)
   (nq:world (cs:root) (cs:core) (cs:core) (nt:required-env "HOME") (nt:required-env "NATIVE_TEST_HTTP_FIXTURE") $name))
(= (cs:token) "fixture-access-1")
; The credential the session names, scoped to the peer, and the agent's policy file.
(= (cs:extra $world $policy)
   (let* (($base (nq:base $world)) ($scope (str:concat $base "/")))
     (("CETTA_IO_AUTH_CHATGPT_FIXTURE_URL_PREFIX" $scope) ("CETTA_IO_AUTH_CHATGPT_FIXTURE_HEADER" "Authorization")
      ("CETTA_IO_AUTH_CHATGPT_FIXTURE_ENV" "CHATGPT_FIXTURE_TOKEN") ("CETTA_IO_AUTH_CHATGPT_FIXTURE_PREFIX" "Bearer ")
      ("CHATGPT_FIXTURE_TOKEN" (cs:token)) ("METTACLAW_CHATGPT_POLICY_PATH" (nq:path $world $policy)))))
; The guest's session: the account its policy selects, at the peer.
(= (cs:session-forms $world)
   (let* (($api (str:concat (nq:base $world) "/"))
          ($session (str:join "" ("{\"status\":\"ok\",\"value\":{\"credential_alias\":\"CHATGPT_FIXTURE\"},\"api_base\":" (repr $api) "}"))))
     (str:join "\n" ("!(match &self (= (chatgpt:session) $body) (remove-atom &self (= (chatgpt:session) $body)))"
                     (str:join "" ("(= (chatgpt:session) (if (== (chatgpt-policy \"account\") \"\") (ChatGPTUnavailable account-not-selected) (llm:v1:parse " (repr $session) ")))"))
                     ""))))
(= (cs:forms $world $select $body)
   (let* (($session (cs:session-forms $world))
          ($account (if $select "!(chatgpt-policy \"account\" \"fixture-account\")\n" "")))
     (str:join "" ($session $account $body))))
(= (cs:guest $world $model $policy $select $body)
   (nq:guest $world $model "petta" (cs:forms $world $select $body) (cs:extra $world $policy)))
(= (cs:run $world $model $select $body) (nq:output (cs:guest $world $model "chatgpt.json" $select $body)))
(= (cs:command $prompt)
   (str:join "" ("!(println! (RESULT (llm:command \"chatgpt:fixture-model\" 42 \"high\" " (repr $prompt) ")))\n")))
(= (cs:request $world $n) (preq:parse (fs:read-text (nq:path $world (format-args "request-{}.body" ($n))))))
(= (cs:headers $world $n) (str:lower (fs:read-text (nq:path $world (format-args "request-{}.headers" ($n))))))
(= (cs:field $value $key) (preq:get $value $key JsonNull))
(= (cs:same-json $value $text) (== (preq:canonical $value) (preq:canonical (preq:parse $text))))
(= (cs:keys $object) (case $object (((JsonObject $pairs) (map-atom $pairs $pair (let (JsonPair $key $value) $pair $key))) ($other ()))))
(= (cs:text $value) (case $value (((JsonString $text) $text) ($other $other))))
; A header's value, from the recorded request's lowercase headers.
(= (cs:header $headers $name)
   (let $lines (filter-atom (str:split "\r\n" $headers) $line (str:starts-with $line (str:concat $name ": ")))
     (if (== $lines ()) "" (str:char-slice (car-atom $lines) (+ (str:char-length $name) 2) (str:char-length (car-atom $lines))))))
(= (cs:uuid? $text)
   (and (== (str:char-length $text) 36)
        (and (== (size-atom (str:split "-" $text)) 5) (== (str:char-slice $text 8 9) "-"))))
(= (cs:results $world)
   (map-atom (nq:rows $world "results") $row (case $row (((llm:result $id $canonical) (preq:parse $canonical)) ($other JsonNull)))))

; One command: the subscription's own wire, and the provider's reply kept.
!(let* (($world (cs:world "chatgpt-command"))
        ($_ (fs:write (nq:path $world "response.body") (nq:rs-text "http-complete")))
        ($out (cs:run $world "chatgpt:fixture-model" True
                (cs:command "stable_cache_boundary_prefix_cache_boundary_api_cache_boundary_user _cache_boundary_ literal")))
        ($posts (nq:posts $world))
        ($headers (if (== $posts 1) (cs:headers $world 1) ""))
        ($sent (if (== $posts 1) (cs:request $world 1) JsonNull))
        ($fields (sort-strings (cs:keys $sent)))
        ($states (nq:call-states $world))
        ($kept (case (cs:results $world) ((($result) (cs:field $result "native")) ($other JsonNull))))
        ($_ (nq:close $world)))
   (nt:require a-subscription-command-posts-its-own-shape-without-an-api-key
     (and (and (and (nt:contains $out "(RESULT \"(nop)\")") (== $posts 1))
               (and (nt:contains $headers "post /v1/responses") (== (cs:header $headers "authorization") "bearer fixture-access-1")))
          (and (and (and (== $fields ("input" "model" "prompt_cache_key" "reasoning" "store" "stream"))
                         (cs:same-json (cs:field $sent "input")
                           "[{\"role\":\"system\",\"content\":\"stable\"},{\"role\":\"system\",\"content\":\"prefix\"},{\"role\":\"system\",\"content\":\"api\"},{\"role\":\"user\",\"content\":\"user _cache_boundary_ literal\"}]"))
                    (and (cs:same-json (cs:field $sent "reasoning") "{\"effort\":\"high\"}")
                         (and (cs:same-json (cs:field $sent "stream") "true") (cs:same-json (cs:field $sent "store") "false"))))
               (and (== $states ("completed"))
                    (cs:same-json (cs:field $kept "usage") (preq:canonical (cs:field (preq:parse (nq:rs-text "http-native-expected")) "usage"))))))))

; With streaming on, as the agents run, a long answer shows that it is coming:
; the provider is asked for its progress, so that the wait for a next sign of
; life does not cut it off.
!(let* (($world (cs:world "chatgpt-streamed"))
        ($_ (fs:write (nq:path $world "response.body") (nq:rs-text "http-complete")))
        ($extra (cons-atom ("METTACLAW_LLM_STREAM" "1") (cs:extra $world "chatgpt.json")))
        ($_ (nq:guest $world "chatgpt:fixture-model" "petta" (cs:forms $world True (cs:command "prompt")) $extra))
        ($sent (cs:request $world 1))
        ($_ (nq:close $world)))
   (nt:require a-long-answer-shows-that-it-is-coming
     (cs:same-json (cs:field $sent "reasoning") "{\"effort\":\"high\",\"summary\":\"auto\"}")))

; The commentary route keeps each stable part a system item, however long
; (the route caps instructions at 1,048,576 characters).
!(let* (($world (cs:world "chatgpt-commentary"))
        ($_ (fs:write (nq:path $world "response.body") (nq:rs-text "http-complete")))
        ($stable (nq:repeat "transcript " 100000))
        ($prompt-file (nq:path $world "prompt.txt"))
        ($_ (fs:write $prompt-file (str:concat $stable "_cache_boundary_policy_cache_boundary_frame_cache_boundary_user turn")))
        ($result (nq:guest $world "chatgpt:fixture-model" "petta"
                   (cs:forms $world True (str:join "" ("!(import! &self (library fs))\n!(let $prompt (fs:read-text " (repr $prompt-file)
                                                     ")\n   (println! (RESULT (llm:command \"chatgpt:fixture-model\" 42 \"high\" $prompt))))\n")))
                   (cons-atom ("METTACLAW_MODEL_COMMENTARY" "1") (cs:extra $world "chatgpt.json"))))
        ($out (nq:output $result))
        ($posts (nq:posts $world))
        ($sent (if (== $posts 1) (cs:request $world 1) JsonNull))
        ($items (case (cs:field $sent "input") (((JsonArray $all) $all) ($other ()))))
        ($first (if (== $items ()) "" (cs:field (car-atom $items) "content")))
        ($_ (nq:close $world)))
   (nt:require the-commentary-route-keeps-each-stable-part-a-system-item
     (and (and (nt:contains $out "(RESULT ") (== $posts 1))
          (and (and (== (cs:field $sent "instructions") JsonNull) (== (size-atom $items) 4))
               (and (== (str:char-length (cs:text $first)) (str:char-length $stable))
                    (and (cs:same-json (cs:field $sent "tool_choice") "\"auto\"") (not (== (cs:field $sent "prompt_cache_key") JsonNull))))))))

; The catalogue keeps the server's order and lists only visible models.
!(let* (($world (cs:world "chatgpt-models"))
        ($_ (fs:write (nq:path $world "response.body")
              "{\"models\":[{\"slug\":\"fixture-model\",\"display_name\":\"Fixture\",\"visibility\":\"list\"},{\"slug\":\"hidden-fixture\",\"display_name\":\"Hidden\",\"visibility\":\"hide\"},{\"slug\":\"fixture-second\",\"display_name\":\"Second\",\"visibility\":\"list\"}]}"))
        ($out (cs:run $world "chatgpt:fixture-model" True "!(println! (settings \"chatgpt\"))\n!(println! (chatgpt-models))\n!(println! (DISCOVERY (model:subscription-ids (model:observations))))\n"))
        ($posts (nq:posts $world))
        ($headers (if (== $posts 1) (cs:headers $world 1) ""))
        ($first (str:find $out "fixture-model")) ($second (str:find $out "fixture-second"))
        ($_ (nq:close $world))
        ($_ (nt:require discovered-models-feed-the-menu-in-provider-order
              (nt:contains $out "(DISCOVERY (\"chatgpt:fixture-model\" \"chatgpt:fixture-second\"))"))))
   (nt:require the-catalogue-keeps-the-servers-order-and-lists-only-visible-models
     (and (and (and (nt:contains $out "auth-deadline-ms") (nt:contains $out "response-bytes"))
               (and (nt:contains $out "ChatGPTModels") (not (nt:contains $out "hidden-fixture"))))
          (and (and (== $posts 1) (nt:contains $headers "get /v1/models"))
               (case ($first $second)
                 ((((StrFound $a) (StrFound $b)) (< $a $b)) (($x $y) (and (== (get-type $x) Number) (and (== (get-type $y) Number) (< $x $y))))))))))

; The skills name the subscription's commands without any request.
!(let* (($world (cs:world "chatgpt-skills"))
        ($skills (repr (path:join (cs:root) "src/skills.metta")))
        ($out (cs:run $world "chatgpt:fixture-model" False
                (str:join "" ("!(import! &self " $skills ")\n!(println! (help \"chatgpt-login\"))\n!(println! (getSkills))\n!(println! (check \"(chatgpt-models)\"))\n"))))
        ($posts (nq:posts $world))
        ($_ (nq:close $world)))
   (nt:require the-skills-name-the-subscription-without-a-request
     (and (and (and (nt:contains $out "CommandHelp \"chatgpt\" \"chatgpt-login\"")
                    (not (nt:contains $out "no help for 'chatgpt-login'"))) (nt:contains $out "chatgpt-policy"))
          (and (nt:contains $out "valid call, not executed") (== $posts 0)))))

; One cache key and session id across calls of one stable part; across a
; restart the session holds while the key follows the stable part; another
; model or another agent's policy is another session.
!(let* (($world (cs:world "chatgpt-cache"))
        ($_ (fs:write (nq:path $world "response.body") (nq:rs-text "http-complete")))
        ($_ (cs:run $world "chatgpt:fixture-model" True
              (str:concat (cs:command "stable_cache_boundary_one") (cs:command "stable_cache_boundary_two"))))
        ($_ (cs:run $world "chatgpt:fixture-model" True (cs:command "first instructions_cache_boundary_one")))
        ($_ (cs:run $world "chatgpt:fixture-model" True (cs:command "revised instructions_cache_boundary_two")))
        ($_ (cs:run $world "chatgpt:fixture-second" True
              "!(println! (RESULT (llm:command \"chatgpt:fixture-second\" 42 \"high\" \"hello\")))\n"))
        ($_ (nq:output (cs:guest $world "chatgpt:fixture-model" "other-agent.json" True (cs:command "hello"))))
        ($posts (nq:posts $world))
        ($ids (map-atom (1 2 3 4 5 6) $n (if (<= $n $posts) (cs:header (cs:headers $world $n) "session_id") "")))
        ($keys (map-atom (1 2 3 4) $k (if (<= $k $posts) (preq:canonical (cs:field (cs:request $world $k) "prompt_cache_key")) "")))
        ($_ (nq:close $world)))
   (nt:require a-session-holds-across-calls-and-restarts-and-separates-models-and-agents
     (and (and (== $posts 6) (and (cs:uuid? (index-atom $ids 0)) (== (index-atom $ids 0) (index-atom $ids 1))))
          (and (and (== (index-atom $keys 0) (index-atom $keys 1)) (== (index-atom $ids 2) (index-atom $ids 0)))
               (and (and (== (index-atom $ids 3) (index-atom $ids 0)) (not (== (index-atom $keys 2) (index-atom $keys 3))))
                    (and (not (== (index-atom $ids 4) (index-atom $ids 0))) (not (== (index-atom $ids 5) (index-atom $ids 0)))))))))

!(let* (($world (cs:world "chatgpt-no-account"))
        ($out (cs:run $world "chatgpt:fixture-model" False (cs:command "hello")))
        ($posts (nq:posts $world))
        ($_ (nq:close $world)))
   (nt:require a-missing-account-never-falls-back-to-another-provider
     (and (nt:contains $out "(RESULT ") (and (not (nt:contains $out "(nop)")) (== $posts 0)))))

!(let* (($world (cs:world "chatgpt-structured"))
        ($out (cs:run $world "chatgpt:fixture-model" False "!(println! (catch (llm:structured-plan (json-parse \"{}\") \"turn\")))\n"))
        ($posts (nq:posts $world))
        ($_ (nq:close $world)))
   (nt:require the-structured-profile-is-refused-before-any-request
     (and (nt:contains $out "chatgpt-command-mode-only") (== $posts 0))))

; An API key's cooldown is its provider's; the subscription is another.
!(let* (($world (cs:world "chatgpt-cooldown"))
        ($_ (fs:write (nq:path $world "response.body") (nq:rs-text "http-complete")))
        ($out (cs:run $world "chatgpt:fixture-model" True
                (str:concat "!(let* (($now (system:wall-time)) ($_ (lp:admit \"openai-ticket\" \"openai\" 42 \"\" $now)) ($_ (lp:fail \"openai-ticket\" False 429 60 $now))) True)\n"
                            (cs:command "hello"))))
        ($posts (nq:posts $world))
        ($requests (nq:rows $world "requests"))
        ($providers (map-atom (sort-atom (map-atom $requests $row (case $row (((llm:request $id $started $r $s $o $p $m $f $ow $fp) ($started $p)) ($other (0 none)))))) $pair (index-atom $pair 1)))
        ($cooldowns (nq:rows $world "cooldowns"))
        ($_ (nq:close $world)))
   (nt:require an-api-key-cooldown-does-not-block-the-subscription
     (and (and (nt:contains $out "(RESULT \"(nop)\")") (== $posts 1))
          (and (== $providers ("openai" "chatgpt")) (not (== $cooldowns ()))))))

!(let* (($world (cs:world "chatgpt-quota"))
        ($_ (fs:write (nq:path $world "response.body") (nq:rs-text "http-failed")))
        ($out (cs:run $world "chatgpt:fixture-model" True (cs:command "hello")))
        ($posts (nq:posts $world))
        ($states (nq:call-states $world))
        ($_ (nq:close $world)))
   (nt:require a-failure-after-deltas-is-neither-a-success-nor-a-replayed-call
     (and (and (nt:contains $out "(RESULT ") (not (nt:contains $out "(RESULT \"(nop)\")")))
          (and (== $posts 1) (== $states ("failed"))))))

; A plan or app limit may be reported before the stream or after a delta.
; The turn owns the interruptible delay: a second, generic ledger cooldown
; would still refuse a request after the operator changed models or wrote.
(= (cs:limit $name $status $body)
   (cs:refusal $name $status $body "chatgpt-usage-limit" False))
(= (cs:refusal $name $status $body $expected $cooldown)
   (let* (($world (cs:world $name))
          ($_ (fs:write (nq:path $world "status") $status))
          ($_ (fs:write (nq:path $world "response.body") $body))
          ($extra (preq:append (("SYNTHETIC_EMPTY_BACKOFF" "15") ("METTACLAW_LLM_POLICY" "managed")
                                ("METTACLAW_LLM_QUOTA_COOLDOWN_SECONDS" "300")) (cs:extra $world "chatgpt.json")))
          ($forms (cs:forms $world True (cs:command "hello")))
          ($guest (nq:guest $world "chatgpt:fixture-model" "petta" $forms $extra))
          ($posts (nq:posts $world)) ($states (nq:call-states $world))
          ($cooldowns (nq:rows $world "cooldowns"))
          ($_ (nq:close $world))
          ($out (nq:output $guest))
          ($record (json:parse-python (fs:read-text (nq:path $world "health.json"))))
          ($kind (json:get $record "last_failure_type"))
          ($delay (- (json:get $record "retry_at") (json:get $record "last_failed_at")))
          ($empty (nt:contains $out "(RESULT \"()\")")))
     (and (and $empty (and (== $posts 1) (== $states ("failed"))))
          (and (== $kind $expected)
               (and (== (!= $cooldowns ()) $cooldown)
                    (and (== $delay 15) (== (preq:get $record "provider_rejection" JsonNull) JsonNull)))))))

!(let* (($http (cs:limit "usage-limit-http" "429"
                  "{\"error\":{\"code\":\"subscription_sharing_usage_limit_exceeded\",\"message\":\"fixture usage error\"}}"))
        ($stream (cs:limit "usage-limit-stream" "200" (nq:rs-text "failed-after-delta"))))
   (nt:require subscription-exhaustion-is-interruptible-on-both-paths (and $http $stream)))

; Only the exact code changes retry policy. A display fallback to type is
; not a code, and a real limit is not a request waiting for correction.
!(let* (($type (cs:refusal "usage-type-only" "429" "{\"error\":{\"type\":\"subscription_sharing_usage_limit_exceeded\"}}" "provider-rate-limited-429" True))
        ($empty (cs:refusal "usage-empty-code" "429" "{\"error\":{\"code\":\"\",\"type\":\"subscription_sharing_usage_limit_exceeded\"}}" "provider-rate-limited-429" True))
        ($explicit (cs:limit "usage-limit-400" "400" "{\"error\":{\"code\":\"subscription_sharing_usage_limit_exceeded\"}}")))
   (nt:require subscription-recovery-follows-the-code-not-the-type-or-status
     (and $type (and $empty $explicit))))

; The same unresolved limit crosses a guest restart. No waiting in the
; fixture: each fresh call probes ledger admission and the recorded pause.
(= (cs:series $world $steps)
   (let* (($extra (preq:append (("SYNTHETIC_EMPTY_BACKOFF" "15") ("SYNTHETIC_EMPTY_BACKOFF_CAP" "300")
                                ("METTACLAW_LLM_POLICY" "managed")) (cs:extra $world "chatgpt.json")))
          ($form (str:join "" ("!(println! (DELAYS (map-atom " (repr $steps) " $step "
                "(let* (($_ (llm:command \"chatgpt:fixture-model\" 42 \"high\" (repr $step))) ($r (health:read))) "
                "(math:trunc (- (health:stamp $r \"retry_at\") (health:stamp $r \"last_failed_at\")))))))\n"))))
     (nq:output (nq:guest $world "chatgpt:fixture-model" "petta" (cs:forms $world True $form) $extra))))
!(let* (($world (cs:world "usage-limit-series"))
        ($_ (fs:write (nq:path $world "status") "429"))
        ($_ (fs:write (nq:path $world "response.body") "{\"error\":{\"code\":\"subscription_sharing_usage_limit_exceeded\"}}"))
        ($first (cs:series $world (1 2)))
        ($again (cs:series $world (3 4 5 6 7 8 9 10)))
        ($posts (nq:posts $world)) ($_ (nq:close $world)))
   (nt:require subscription-pauses-grow-across-restart-and-stop-at-one-hour
     (and (== $posts 10) (and (nt:contains $first "(DELAYS (15 30))")
                              (nt:contains $again "(DELAYS (60 120 240 480 960 1920 3600 3600))")))))

; A reply that reflects the credential never shows it, in answers or diagnostics.
!(let* (($world (cs:world "chatgpt-reflected"))
        ($_ (fs:write (nq:path $world "status") "401"))
        ($_ (fs:write (nq:path $world "response.body") (str:concat "{\"error\":{\"message\":\"rejected Bearer " (str:concat (cs:token) "\"}}"))))
        ($result (cs:guest $world "chatgpt:fixture-model" "chatgpt.json" True "!(println! (chatgpt-models))\n"))
        ($out (nq:output $result)) ($err (nq:stderr $result))
        ($posts (nq:posts $world))
        ($_ (nq:close $world)))
   (nt:require a-reflected-credential-never-reaches-answers-or-diagnostics
     (and (and (nt:contains $out "(ChatGPTUnavailable model-list-http-error)") (== $posts 1))
          (and (not (nt:contains $out (cs:token))) (not (nt:contains $err (cs:token)))))))

; The subscription profile sets its own fields whatever the request held.
!(let* (($wire (chatgpt:wire "{\"model\":\"m\",\"input\":\"hi\",\"store\":true,\"stream\":false,\"max_output_tokens\":9}"))
        ($body (preq:parse $wire)))
   (nt:require the-subscription-profile-sets-its-own-fields
     (and (and (cs:same-json (cs:field $body "store") "false") (cs:same-json (cs:field $body "stream") "true"))
          (and (== (cs:field $body "max_output_tokens") JsonNull)
               (cs:same-json (cs:field $body "input") "[{\"role\":\"user\",\"content\":\"hi\"}]")))))

!(let $_ (nt:all-ran 16) (println! UNIT_CHATGPT_SUBSCRIPTION_OK))
