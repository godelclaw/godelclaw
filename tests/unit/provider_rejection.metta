; A rejected request waits for evidence of correction, independently of time
; (src/provider_rejection_cetta.metta). Neither time nor a restart authorizes
; it; a rejection that cannot be written is still known; each observed
; correction (model, configuration, operator input, release) releases it,
; while an observation that is new or unavailable does not; input that
; arrived during the request releases it at once, as does the first input
; after the inbox was unobserved; the real context follows the context
; policy and the checkpointed handoff; an inbox that cannot be read is not
; taken for removed input; transient and authorization failures keep their
; own recovery; size errors are recognised in each provider's shape; the
; blocked wait stays interruptible and attempts nothing; the notice has one
; durable outbox identity, kept across a failed store; and error receipts
; redact credentials and never show a body that is not JSON.
!(import! &self ../native_test_support.metta)
!(import! &self ../native_ledger_support.metta)
!(import! &self ../../src/runtime_support_cetta.metta)
!(import! &self ../../src/provider_rejection_cetta.metta)
!(import! &self (library json))

; The environment, per case.
!(bind! &prj-env (new-state ()))
(= (prj:lookup $rows $name)
   (if (== $rows ()) PrjUnset
     (let (($key $value) $rest) (decons-atom $rows) (if (== $key $name) $value (prj:lookup $rest $name)))))
!(match &self (= (system:getenv-or-default $name $default) $body)
   (remove-atom &self (= (system:getenv-or-default $name $default) $body)))
(= (system:getenv-or-default $name $default)
   (let $set (prj:lookup (get-state &prj-env) $name)
     (if (== $set PrjUnset) (__cetta_lib_system_getenv_or_default $name $default) $set)))

; The observed context: the real one, or a fixed object, as the Python
; suite fixed it.
!(bind! &prj-context (new-state RealContextV1))
!(match &self (= (rejection:context) $body) (add-atom &self (= (prj:real-context) $body)))
!(match &self (= (rejection:context) $body) (remove-atom &self (= (rejection:context) $body)))
(= (rejection:context)
   (case (get-state &prj-context) ((RealContextV1 (prj:real-context)) ($fixed $fixed))))

; The operator's lifecycle answers from a queue (then running); a sleep is
; counted, never waited, and a wait that sleeps fifty times has ignored its
; stop: it ends there without an answer; progress receipts are not this
; unit's subject.
!(bind! &prj-enabled (new-state ()))
!(match &self (= (lifecycle-native:enabled) $body) (remove-atom &self (= (lifecycle-native:enabled) $body)))
(= (lifecycle-native:enabled)
   (let $queue (get-state &prj-enabled)
     (if (== $queue ()) 1 (let $_ (change-state! &prj-enabled (cdr-atom $queue)) (car-atom $queue)))))
!(bind! &prj-sleeps (new-state 0))
!(match &self (= (sleep $seconds) $body) (remove-atom &self (= (sleep $seconds) $body)))
(= (sleep $seconds)
   (let $count (+ (get-state &prj-sleeps) 1)
     (if (> $count 50) (empty) (let $_ (change-state! &prj-sleeps $count) True))))
!(match &self (= (progress:phase $phase) $body) (remove-atom &self (= (progress:phase $phase) $body)))
!(match &self (= (progress:phase $phase $seconds) $body) (remove-atom &self (= (progress:phase $phase $seconds) $body)))
(= (progress:phase $phase) True)
(= (progress:phase $phase $seconds) True)

; The outbox store fails as many times as asked, then is the real one.
!(bind! &prj-store-fails (new-state 0))
!(match &self (= (tio:store-intent $key $intent) $body) (add-atom &self (= (prj:real-store-intent $key $intent) $body)))
!(match &self (= (tio:store-intent $key $intent) $body) (remove-atom &self (= (tio:store-intent $key $intent) $body)))
(= (tio:store-intent $key $intent)
   (let $fails (get-state &prj-store-fails)
     (if (> $fails 0) (let $_ (change-state! &prj-store-fails (- $fails 1)) (Error tio:store-intent "fixture failure"))
       (prj:real-store-intent $key $intent))))

(= (prj:default-context)
   (JsonObject ((JsonPair "model" "fixture") (JsonPair "configuration" "v1") (JsonPair "operator_input" (JsonArray (1 100 100))))))
; A fresh case: its own health record, mode state and operator chat, no
; remembered rejection, and the default context.
(= (prj:case $name)
   (let* (($home (nt:required-env "HOME")) ($root (path:join $home $name)) ($made (fs:make-directories $root 448))
          ($env (change-state! &prj-env (("METTACLAW_COGNITIVE_HEALTH_PATH" (path:join $root "health.json"))
                                         ("METTACLAW_MODE_STATE_ROOT" (path:join $root "modes"))
                                         ("METTACLAW_TELEGRAM_PRIMARY_CHAT_ID" "7"))))
          ($overlay (change-state! &rejection-overlay NoRejectionOverlayV1))
          ($context (change-state! &prj-context (prj:default-context))))
     $root))
(= (prj:health-at $path)
   (change-state! &prj-env (("METTACLAW_COGNITIVE_HEALTH_PATH" $path) ("METTACLAW_TELEGRAM_PRIMARY_CHAT_ID" "7"))))
; The suite's block: a turn expected at 1, a 400 rejection, its failure at 2.
(= (prj:block)
   (let* (($expected (health:write (health:expected (health:read) "godel" 0 1)))
          ($recorded (rejection:record 400 "invalid_input" "Field too long" (rejection:context)))
          ($failed (health:write (health:failed (health:read) "provider-rejected-400" 2 0 "e1"))))
     $recorded))
(= (prj:block-of) (sf:get (health:read) "provider_rejection" JsonNull))
(= (prj:same-number? $a $b) (let $d (- $a $b) (and (<= $d 0.000000001) (>= $d -0.000000001))))

!(let* (($root (prj:case "time"))
        ($blocked (prj:block))
        ($waits (map-atom (2 500 100000000000000000000.0) $now (gate:retry-wait-at (health:path) $now)))
        ($held (rejection:blocked?))
        ($restart (change-state! &rejection-overlay NoRejectionOverlayV1))
        ($after (rejection:blocked?))
        ($since (sf:get (health:read) "obligation_since" 0)))
   (nt:require time-and-restart-do-not-authorize-a-rejected-request
     (and (and (== $blocked True) (== $waits (1 1 1))) (and (and (== $held True) (== $after True)) (prj:same-number? $since 1)))))

!(let* (($root (prj:case "memory"))
        ($blocker (path:join $root "blocker"))
        ($placed (fs:write $blocker "not a directory"))
        ($unwritable (prj:health-at (path:join $blocker "health.json")))
        ($blocked (prj:block))
        ($in-memory (rejection:blocked?))
        ($removed (fs:remove $blocker))
        ($made (fs:make-directories $blocker 448))
        ($still (rejection:blocked?)))
   (nt:require an-unwritable-receipt-keeps-the-known-rejection-in-memory
     (and (and (== $in-memory True) (== $still True)) (!= (prj:block-of) JsonNull))))

(= (prj:released-by $name $field $new)
   (let* (($root (prj:case $name))
          ($base (sf:put (prj:default-context) "release" "old"))
          ($set (change-state! &prj-context $base))
          ($blocked (prj:block))
          ($changed (change-state! &prj-context (sf:put $base $field $new)))
          ($now (rejection:blocked?)))
     (and (== $now False) (== (prj:block-of) JsonNull))))
!(nt:require each-observed-correction-releases-the-gate
   (and (and (prj:released-by "c-model" "model" "other") (prj:released-by "c-configuration" "configuration" "v2"))
        (and (prj:released-by "c-input" "operator_input" (JsonArray (2 101 100))) (prj:released-by "c-release" "release" "new"))))

!(let* (($root (prj:case "observations"))
        ($saved (prj:default-context))
        ($blocked (prj:block))
        ($empty (change-state! &prj-context (JsonObject ())))
        ($unavailable (rejection:blocked?))
        ($new (change-state! &prj-context (sf:put $saved "release" "first-observation")))
        ($first (rejection:blocked?))
        ($later (change-state! &prj-context (sf:put $saved "release" "changed")))
        ($changed (rejection:blocked?)))
   (nt:require new-or-unavailable-observations-are-not-corrections
     (and (and (== $unavailable True) (== $first True)) (== $changed False))))

!(let* (($root (prj:case "during-http"))
        ($captured (prj:default-context))
        ($arrived (change-state! &prj-context (sf:put $captured "operator_input" (JsonArray (2 101 100)))))
        ($recorded (rejection:record 400 "" "" $captured))
        ($now (rejection:blocked?)))
   (nt:require input-arriving-during-the-request-releases-it
     (and (== $recorded True) (== $now False))))

!(let* (($root (prj:case "first-input"))
        ($without (sf:drop (prj:default-context) "operator_input"))
        ($set (change-state! &prj-context $without))
        ($blocked (prj:block))
        ($arrived (change-state! &prj-context (sf:put $without "operator_input" (JsonArray (1 101 101)))))
        ($now (rejection:blocked?)))
   (nt:require the-first-input-recovers-after-the-inbox-was-unobserved (== $now False)))

!(bind! &prj-ledger (new-state none))
(= (prj:handoff $value) (state:ledger "meta-put" ("task_window:conversation:fixture" $value (state:request-id))))
!(let* (($root (prj:case "real-context"))
        ($real (change-state! &prj-context RealContextV1))
        ($ledger (nls:start))
        ($kept (change-state! &prj-ledger $ledger))
        ($before (rejection:context))
        ($policy-written (fs:write (path:join $root "context-policy.json") "{\"mode\":\"full\"}"))
        ($policy (rejection:context))
        ($old (prj:handoff "old"))
        ($captured (rejection:context))
        ($recorded (rejection:record 400 "" "" $captured))
        ($held (rejection:blocked?))
        ($new (prj:handoff "new checked handoff"))
        ($now (rejection:blocked?))
        ($stopped (nls:stop $ledger)))
   (nt:require the-real-context-follows-the-policy-and-the-checkpointed-handoff
     (and (and (nls:up? $ledger) (not (rejection:equal (sf:get $before "configuration" JsonNull) (sf:get $policy "configuration" JsonNull))))
          (and (and (== $recorded True) (== $held True)) (== $now False)))))

!(let* (($root (prj:case "inbox"))
        ($real (change-state! &prj-context RealContextV1))
        ($modes (path:join $root "modes")) ($made (fs:make-directories $modes 448))
        ($control (path:join $modes "control-status.json"))
        ($one (fs:write $control "{\"operator_inbox\": {\"pending\": 1, \"newestMessageAt\": 100}}"))
        ($recorded (rejection:record 400 "" "" (rejection:context)))
        ($removed (fs:remove $control))
        ($absent (rejection:context))
        ($held (rejection:blocked?))
        ($two (fs:write $control "{\"operator_inbox\": {\"pending\": 2, \"newestMessageAt\": 101}}"))
        ($now (rejection:blocked?)))
   (nt:require an-unreadable-inbox-is-not-taken-for-removed-input
     (and (and (== $recorded True) (== (sf:get $absent "operator_input" Missing) Missing))
          (and (== $held True) (== $now False)))))

!(let* (($root (prj:case "transient"))
        ($answers (map-atom (401 403 408 409 425 429 500 503) $status (rejection:record $status "" "" (rejection:context)))))
   (nt:require transient-and-authorization-failures-keep-their-own-recovery
     (and (== $answers (False False False False False False False False)) (== (prj:block-of) JsonNull))))

!(let* (($bodies ("{\"error\": {\"type\": \"invalid_request_error\", \"message\": \"prompt is too long: 50 tokens > 40 maximum\"}}"
                  "{\"error\": {\"code\": null, \"message\": \"maximum context length is 40 tokens\"}}"
                  "{\"detail\": \"context window exceeded\"}"))
        ($fields (map-atom $bodies $body (rejection:error-fields $body)))
        ($kinds (map-atom $fields $pair (let ($code $message) $pair (rejection:reason 400 $code $message)))))
   (nt:require size-errors-are-recognised-in-each-providers-shape
     (and (== $kinds ("context-size" "context-size" "context-size"))
          (and (== (map-atom $fields $pair (car-atom $pair)) ("invalid_request_error" "" ""))
               (== (rejection:reason 400 "invalid_input" "bad field") "invalid-request")))))

; A field that is null, false, zero or empty falls through: an empty code to
; the type, a null message to the body's detail, then to the default; a
; value that is not text is shown as JSON, and an error that is not an
; object names nothing.
!(nt:require empty-fields-fall-through-and-values-show-as-json
   (and (and (and (== (rejection:error-fields "{\"error\": {\"code\": \"\", \"type\": \"invalid_request_error\", \"message\": null}, \"detail\": \"too long\"}")
                      ("invalid_request_error" "too long"))
                  (== (rejection:error-fields "{\"error\": {\"code\": \"invalid_value\", \"type\": \"invalid_request_error\", \"message\": \"m\"}}")
                      ("invalid_value" "m")))
             (== (rejection:error-fields "{\"error\": {\"code\": 0, \"message\": \"\"}}") ("" "Provider rejected the request")))
        (and (== (rejection:error-fields "{\"error\": {\"code\": 400, \"message\": [\"a\", 1]}}") ("400" "[\"a\", 1]"))
             (== (rejection:error-fields "{\"error\": \"plain\", \"detail\": \"ignored\"}") ("" "Provider rejected the request")))))

!(let* (($root (prj:case "wait"))
        ($blocked (prj:block))
        ($queued (change-state! &prj-enabled (1 1 0)))
        ($reset (change-state! &prj-sleeps 0))
        ($answer (runtime-support:wait-for-retry 0))
        ($sleeps (get-state &prj-sleeps))
        ($running (change-state! &prj-enabled ()))
        ($now (rejection:blocked?)))
   (nt:require the-blocked-wait-stays-interruptible-and-attempts-nothing
     (and (and (== $answer "stopped while waiting for the provider") (== $sleeps 2)) (== $now True))))

!(let* (($root (prj:case "notice"))
        ($fails (change-state! &prj-store-fails 1))
        ($blocked (prj:block))
        ($key (sf:get (prj:block-of) "alert_key" ""))
        ($first (rejection:notify))
        ($second (rejection:notify))
        ($again (rejection:record 400 "invalid_input" "Field too long" (rejection:context)))
        ($outbox (path:join $root "modes/channel-outbox"))
        ($intents (filter-atom (fs:entries $outbox) $name (str:ends-with $name ".json")))
        ($text (fs:read-text (path:join $outbox (str:concat $key ".json")))))
   (nt:require the-notice-has-one-durable-outbox-identity-kept-across-a-failed-store
     (and (and (!= $key "") (and (== $first 1) (== $second 0)))
          (and (== $intents ((str:concat $key ".json")))
               (and (== (sf:get (prj:block-of) "alert_queued" False) True) (nt:contains $text "HTTP 400"))))))

!(nt:require error-receipts-redact-credentials-and-never-show-a-body-that-is-not-json
   (and (== (rejection:error-fields "{\"error\": {\"code\": \"bad_request\", \"message\": \"bad fixture-private-token\\nfield\"}}")
            ("bad_request" "bad [redacted] field"))
        (== (rejection:error-fields "<html>private text</html>") ("" "Non-JSON provider rejection"))))

; The host's stated error, in each provider's shape; a body that is not JSON
; (markup, control bytes, a long run, nothing) is named, never shown.
(= (prj:repeat $text $n) (if (== $n 0) "" (str:concat $text (prj:repeat $text (- $n 1)))))
!(nt:require the-stated-error-reads-each-providers-shape
   (and (and (== (host-native:stated-error "{\"error\": {\"message\": \"too long\", \"type\": \"invalid_request_error\", \"code\": \"string_above_max_length\"}}")
                 ("string_above_max_length" "too long"))
             (== (host-native:stated-error "{\"type\": \"error\", \"error\": {\"type\": \"overloaded_error\", \"message\": \"Overloaded\"}}")
                 ("overloaded_error" "Overloaded")))
        (== (host-native:stated-error "{\"detail\": \"Unsupported model\"}") ("" "Unsupported model"))))
!(let* (($markup (str:join "" ("<html>\n<body>Bad\tGateway</body>" (str:from-python-codepoints (0)) "</html>")))
        ($long (prj:repeat "xxxxxxxxxx" 500)))
   (nt:require a-body-that-is-not-json-is-named-never-shown
     (and (== (host-native:stated-error $markup) ("" "Non-JSON provider rejection"))
          (and (== (index-atom (host-native:stated-error $long) 1) "Non-JSON provider rejection")
               (== (host-native:stated-error "") ("" "Non-JSON provider rejection"))))))

; A structured call's failure ends its caller with its class: a rejection for
; a deterministic 4xx, otherwise the failure's type.
!(nt:require a-structured-failure-ends-its-caller-with-its-class
   (== (map-atom ((400 "RuntimeError") (422 "OSError") (408 "TimeoutError") (429 "RuntimeError") (503 "RuntimeError") (0 "OSError")) $pair
         (let ($status $type) $pair (host-native:structured-failed $status $type)))
       ((Error provider (Fault "native provider rejected the request: HTTP 400"))
        (Error provider (Fault "native provider rejected the request: HTTP 422"))
        (Error provider (Fault "native provider failed: TimeoutError"))
        (Error provider (Fault "native provider failed: RuntimeError"))
        (Error provider (Fault "native provider failed: RuntimeError"))
        (Error provider (Fault "native provider failed: OSError")))))

; A rejection the host reports is retained with the state its plan captured.
!(let* (($root (prj:case "captured"))
        ($captured "{\"model\": \"fixture-model\", \"operator_input\": [1, 1794600000.25, null]}")
        ($answer (host-native:rejected 400 "invalid_request" "bad field" $captured))
        ($block (prj:block-of)))
   (nt:require a-reported-rejection-keeps-the-state-its-plan-captured
     (and (== $answer 1)
          (and (== (sf:get $block "code" "") "invalid_request")
               (== (json:stringify-python-with (sf:get $block "context" JsonNull) ((sort-keys True)))
                   (json:stringify-python-with (json:parse $captured) ((sort-keys True))))))))

; While a subscription is exhausted the loop may observe arrivals, but must
; not take the pending batch. Simulate a fresh delivery on a given tick and
; use the actual selection file, including a change during the failed call.
!(bind! &prj-arrival (new-state -1))
(= (channel:retry-human?)
   (let $tick (get-state &prj-arrival)
     (and (>= $tick 0) (>= (get-state &prj-sleeps) $tick))))
(= (prj:subscription-wait $name $code $choice $tick)
   (let* (($root (prj:case $name)) ($file (path:join $root "selection"))
          ($_ (change-state! &prj-env (cons-atom ("METTACLAW_MODEL_STATE_PATH" $file) (get-state &prj-env))))
          ($_ (fs:write $file (str:join "" ("(active-model " $choice ")\n"))))
          ($started (health:started (JsonObject ()) "chatgpt" "fixture" 99))
          ($_ (health:write (health:failed $started $code 100 3600 "episode")))
          ($delay (gate:retry-wait-at (health:path) 100))
          ($_ (change-state! &prj-arrival $tick)) ($_ (change-state! &prj-sleeps 0))
          ($_ (change-state! &prj-enabled (1 1 0)))
          ($result (runtime-support:wait-for-retry $delay))
          ($ticks (get-state &prj-sleeps)) ($_ (change-state! &prj-enabled ()))
          ($_ (change-state! &prj-arrival -1))
          ($kept (health:set? (health:read) "obligation_since")))
     ($ticks (== $result "stopped while waiting for the provider") $kept)))
!(let* (($limit "chatgpt-usage-limit") ($same "chatgpt:fixture")
        ($old (prj:subscription-wait "retained" $limit $same -1))
        ($during (prj:subscription-wait "during" $limit $same 0))
        ($later (prj:subscription-wait "later" $limit $same 1))
        ($switch (prj:subscription-wait "switch" $limit "chatgpt:other" -1))
        ($ordinary (prj:subscription-wait "ordinary" "provider-rate-limited-429" "chatgpt:other" 0))
        ($temporary (prj:subscription-wait "temporary" "chatgpt-usage-unavailable" $same 0)))
   (nt:require only-a-fresh-message-or-model-change-ends-the-subscription-wait-early
     (nt:equal ($old $during $later $switch $ordinary $temporary)
               ((2 True True) (0 False True) (1 False True) (0 False True) (2 True True) (2 True True)))))

!(println! UNIT_PROVIDER_REJECTION_OK)
