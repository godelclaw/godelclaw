; The model controls of the operator's menus and the agent's skills, read from
; local durable state only: the provider catalogs and quota last observed (the
; provider observations file), and the selected model (src/model_selection_cetta.metta).
; A control never waits on a provider. A stale observation is refreshed by a
; background child (src/provider_observation_main.metta), started at most once
; in its retry interval, whose own request runs to its deadline.
;
;   (model:menu-state)  (ModelMenuV1 ids current unavailable status)
;   (model:set NAME)    the reply, after validation and persistence
;   (model:quota)       the quota line
;   (model:models)      the catalog as a list of (id ctx N provider P) items
;   (model:session-problem NAME)  why NAME cannot serve a coding session, or ""
!(import! &self (library fs))
!(import! &self (library io))
!(import! &self (library json))
!(import! &self (library math))
!(import! &self (library path))
!(import! &self (library proc))
!(import! &self (library re))
!(import! &self (library str))
!(import! &self (library system))
!(import! &self ./model_selection_cetta.metta)
!(import! &self ./state_file_cetta.metta)
!(import! &self ./uri_cetta.metta)
!(import! &self ./text_cetta.metta)

;; ------------------------------------------------------------ lists
; Catalogs can be long: lists are built by the engine's own concatenation,
; collapse and filter, never by consing one item at a time (each cons-atom
; copies the list it extends).

(= (model:append $front $back) (union-atom $front $back))
; ITEMS, then each of EXTRA not already there, in order (unique-atom keeps
; first occurrences, in linear time).
(= (model:add-new $items $extra) (unique-atom (model:append $items $extra)))

;; ------------------------------------------------------------ values

(= (model:env-set? $name) (system:env-nonempty? $name))
; Python's truth of a JSON value.
(= (model:truthy? $value)
   (case $value
     ((JsonNull False) ("" False) (0 False) (0.0 False) ((JsonArray ()) False) ((JsonObject ()) False)
      ($other (if (== (get-type $other) Bool) $other True)))))
; Python's str() of a JSON value.
(= (model:python-str $value)
   (case $value
     ((JsonNull "None")
      ($other (if (== (get-type $other) String) $other
                (if (== (get-type $other) Bool) (if $other "True" "False") (json:stringify-python $other)))))))
(= (model:object $value) (case $value (((JsonObject $pairs) (JsonObject $pairs)) ($other (JsonObject ())))))
(= (model:number $value $default) (if (== (get-type $value) Number) $value $default))
; KEY's value, or "?" when the object has no such key.
(= (model:shown $object $key)
   (case (json:get-first $object $key) (((JsonFoundV1 $index $value) (model:python-str $value)) ($missing "?"))))

;; ------------------------------------------------------------ models

; The providers, besides Synthetic, that list their own models:
;   (ListedProviderV1 PREFIX KIND PROVIDER API LABEL KEY BASE-NAME BASE)
; the prefix their models carry in a name, the catalog's kind, the provider's
; own name, what its API and its catalog are called, the variable with its key,
; and the variable for its address with the address itself.
(= (model:listed-providers)
   ((ListedProviderV1 "kimi:" "kimi-models" "kimi" "Kimi Code API" "Kimi Code" "KIMI_API_KEY" "KIMI_BASE_URL" "https://api.kimi.ai/coding/v1")
    (ListedProviderV1 "deepseek:" "deepseek-models" "deepseek" "DeepSeek API" "DeepSeek" "DEEPSEEK_API_KEY" "DEEPSEEK_BASE_URL" "https://api.deepseek.com")))
(= (model:listed-where $test $value $providers)
   (if (== $providers ()) NotListed
     (let (ListedProviderV1 $prefix $kind $provider $api $label $key $base $url) (car-atom $providers)
       (if (if (== $test of-kind) (== $kind $value) (str:starts-with $value $prefix)) (car-atom $providers)
         (model:listed-where $test $value (cdr-atom $providers))))))
(= (model:listed-of-kind $kind) (model:listed-where of-kind $kind (model:listed-providers)))
(= (model:listed-for $name) (model:listed-where by-name $name (model:listed-providers)))
; The catalog that lists NAME.
(= (model:catalog-kind $name)
   (if (model:local? $name) "local-models" (model:remote-kind $name)))
(= (model:remote-kind $name)
   (case (model:listed-for $name)
     (((ListedProviderV1 $prefix $kind $provider $api $label $key $base $url) $kind) ($other "models"))))
(= (model:listed-kinds)
   (map-atom (model:listed-providers) $row
     (let (ListedProviderV1 $prefix $kind $provider $api $label $key $base $url) $row $kind)))

(= (model:anthropic? $name) (str:starts-with (str:strip-python $name) "claude-"))
(= (model:anthropic-default)
   "claude-fable-5-2,claude-fable-5,claude-opus-5-5,claude-opus-5,claude-opus-4-8,claude-sonnet-5-5,claude-sonnet-5,claude-haiku-5-5,claude-haiku-4-5-20251001")
(= (model:anthropic-models)
   (model:nonblank (str:split "," (system:getenv-or-default "ANTHROPIC_MODELS" (model:anthropic-default)))))
(= (model:nonblank $items)
   (if (== $items ()) ()
     (let* (($item (str:strip-python (car-atom $items))) ($rest (model:nonblank (cdr-atom $items))))
       (if (== $item "") $rest (cons-atom $item $rest)))))
; Offline choices until this account supplies a catalog.
(= (model:chatgpt-choices)
   ("chatgpt:gpt-5.6-sol" "chatgpt:gpt-6-sol" "chatgpt:gpt-6.1-sol"
    "chatgpt:gpt-6-astra" "chatgpt:gpt-6.2-sol" "chatgpt:gpt-6.2-astra" "chatgpt:gpt-6.3-astra"))
(= (model:chatgpt-policy-path)
   (let $configured (system:getenv-or-default "METTACLAW_CHATGPT_POLICY_PATH" "")
     (if (== $configured "")
       (path:join (path:dirname (system:getenv-or-default "METTACLAW_ENGINE_STATE_PATH"
                                  (system:expanduser "~/.local/state/godelclaw/engine"))) "chatgpt.json")
       $configured)))
; Catalogs belong to the registration that observed them. The menu and
; llm-models share this local view and never wait for account discovery.
(= (model:subscription-key)
   (case (fs:read-text-result (model:chatgpt-policy-path) 0 "raw")
     ((("ok" $text)
       (let $name (json:get (model:object (json:parse-python $text)) "account")
         (if (and (== (get-type $name) String) (!= $name "")) (str:sha256 $name) "")))
      ($unreadable ""))))
(= (model:subscription $observations)
   (let $key (model:subscription-key)
     (if (== $key "") NoSubscription
       (let $record (model:record $observations "chatgpt-models")
         (if (== $key (json:get $record "account_hash"))
           (case (json:get $record "value")
             (((JsonArray $rows) (SubscriptionRows $rows)) ($other SubscriptionFallback)))
           SubscriptionFallback)))))
(= (model:subscription-ids $observations)
   (case (model:subscription $observations)
     ((NoSubscription ()) (SubscriptionFallback (model:chatgpt-choices))
      ((SubscriptionRows $rows) (model:row-ids $rows)))))
(= (model:subscription-items $observations)
   (case (model:subscription $observations)
     (((SubscriptionRows $rows) (model:catalog-items $rows "chatgpt"))
      ($other ()))))
!(bind! &model-id (new-state (re:compile "[A-Za-z0-9][A-Za-z0-9._:/+@-]*")))
(= (model:valid-id? $name)
   (if (> (str:byte-length $name) 200) False
     (case (re:full-match (get-state &model-id) $name) ((re:no-match False) ($match True)))))
; Local models and display preferences belong to the instance. The menu and
; the provider both read this small file, including after a model switch.
(= (model:preferences)
   (sf:native-object
     (system:getenv-or-default "METTACLAW_MODEL_MENU_PATH"
       (path:join (system:getenv-or-default "METTACLAW_RUNTIME_ROOT" (system:cwd)) "config/model-menu.json"))))
(= (model:local? $name) (str:starts-with $name "local:"))
(= (model:hide-synthetic?) (== (sf:get (model:preferences) "hide_synthetic" False) True))
(= (model:synthetic? $name)
   (and (== (model:catalog-kind $name) "models")
     (not (or (model:anthropic? $name)
              (or (str:starts-with $name "chatgpt:") (str:starts-with $name "openai:"))))))
(= (model:local-rows)
   (case (sf:get (model:preferences) "local_models" JsonNull)
     (((JsonArray $rows)
       (let $valid (filter-atom $rows $row (model:local-valid? $row))
         (filter-atom $valid $row
           (== (size-atom (filter-atom $valid $item (== (json:get $item "id") (json:get $row "id")))) 1))))
      ($other ()))))
; Only loopback ports are configurable. The local protocol uses no cloud key.
(= (model:positive $row $key)
   (let $n (model:number (sf:get $row $key 0) 0)
     (if (and (> $n 0) (== $n (math:floor $n))) (math:floor $n) 0)))
(= (model:local-valid? $row)
   (let* (($name (sf:get $row "id" "")) ($port (model:positive $row "port"))
          ($context (model:positive $row "context")) ($output (model:positive $row "output"))
          ($effort (sf:get $row "reasoning_effort" "default")))
     (if (or (!= (get-type $name) String) (not (is-alpha-member $effort ("default" "low" "high" "xhigh")))) False
       (and (and (model:valid-id? $name) (and (model:local? $name) (> (str:byte-length $name) 6)))
         (and (and (> $port 0) (<= $port 65535)) (and (> $output 0) (< $output $context)))))))
(= (model:local-row $name)
   (case (filter-atom (model:local-rows) $row (== (sf:get $row "id" "") $name))
     ((($only) $only) ($other JsonNull))))
(= (model:local-tools? $name)
   (if (model:local? $name) (== (sf:get (model:local-row $name) "tools" False) True) False))
; Whether NAME can be selected: ModelUsable, or (ModelUnusable text unchanged),
; where unchanged says that a switch adds "; model unchanged".
(= (model:problem $name)
   (if (model:local? $name)
     (if (== (model:local-row $name) JsonNull)
       (ModelUnusable "local model is not configured" True) ModelUsable)
     (if (and (model:synthetic? $name) (model:hide-synthetic?))
       (ModelUnusable "provider disabled in model settings" True) (model:remote-problem $name))))
(= (model:remote-problem $name)
   (if (model:anthropic? $name)
     (if (not (model:env-set? "ANTHROPIC_API_KEY"))
       (ModelUnusable "anthropic provider not configured (ANTHROPIC_API_KEY missing)" True)
       (let $known (model:anthropic-models)
         (if (is-alpha-member $name $known) ModelUsable
           (ModelUnusable (str:join "" ("unknown anthropic model '" $name "'; available: " (str:join ", " $known))) False))))
     (if (model:valid-id? $name) ModelUsable
       (ModelUnusable (str:join "" ("invalid model id '" $name "'")) True))))
(= (model:session-problem $requested)
   (case (model:problem (str:strip-python (format-args "{}" (cons-atom $requested ()))))
     ((ModelUsable "") ((ModelUnusable $text $unchanged) $text))))

;; ------------------------------------------------------------ observations

(= (model:observation-path)
   (let $configured (system:getenv-or-default "METTACLAW_PROVIDER_OBSERVATION_PATH" "")
     (if (== $configured "")
       (path:join (system:getenv-or-default "XDG_STATE_HOME" (system:expanduser "~/.local/state"))
                  (path:join "pettaclaw" (path:join (system:getenv-or-default "METTACLAW_INSTANCE" "default")
                                                    "provider-observations.json")))
       $configured)))
; The observations object, or an empty one for a missing, unreadable or
; malformed file, or one of another schema.
(= (model:observations)
   (case (fs:read-text-result (model:observation-path) 0 "raw")
     ((("ok" $text)
       (let $value (model:object (json:parse-python $text))
         (if (== (json:get $value "schema") 1) $value (JsonObject ()))))
      ($unreadable (JsonObject ())))))
(= (model:record $observations $kind) (model:object (json:get $observations $kind)))
(= (model:stamp $record $key) (model:number (json:get $record $key) 0))
(= (model:rows $observations $kind)
   (if (== $kind "local-models") (model:local-rows)
     (if (== $kind "models")
       (if (model:hide-synthetic?) () (model:remote-rows $observations $kind))
       (model:remote-rows $observations $kind))))
(= (model:remote-rows $observations $kind)
   (case (json:get (model:record $observations $kind) "value") (((JsonArray $rows) $rows) ($other ()))))
; The ids a catalog lists, each once, in order.
(= (model:catalog-ids $observations $kind) (unique-atom (model:row-ids (model:rows $observations $kind))))
(= (model:row-ids $rows) (collapse (let $row (superpose $rows) (model:row-id $row))))
(= (model:row-id $row)
   (case $row
     (((JsonObject $pairs) (let $id (json:get $row "id") (if (model:truthy? $id) (model:python-str $id) (empty))))
      ($other (empty)))))

;; ------------------------------------------------------------ the menu

; Include an unlisted current cloud model unless its provider is hidden.
; A local choice must still have a destination in this instance. Never
; invent a Synthetic account from the built-in default model name.
(= (model:ids $observations $selected)
   (let* (($catalogs (model:kinds-ids $observations (cons-atom "models" (model:listed-kinds)) ()))
          ($remote (model:add-new $catalogs (model:subscription-ids $observations)))
          ($offered (model:add-new $remote (model:catalog-ids $observations "local-models")))
          ($omit (or (model:local? $selected) (or (model:anthropic? $selected)
                   (and (model:synthetic? $selected) (or (model:hide-synthetic?)
                     (and (== $selected "syn:large:text") (not (model:env-set? "SYNTHETIC_API_KEY"))))))))
          ($chosen (if $omit $offered (model:add-new $offered ($selected)))))
     (if (model:env-set? "ANTHROPIC_API_KEY") (model:add-new $chosen (model:anthropic-models)) $chosen)))
; Each catalog's ids as a set, read once for a menu: (ModelCatalogsV1
; synthetic listed anthropic), LISTED the (prefix set) of each provider with a
; list of its own, a set None when the catalog lists nothing, anthropic the
; configured models, or () without a credential.
(= (model:catalogs $observations)
   (ModelCatalogsV1 (model:id-set (model:catalog-ids $observations "models"))
                    (map-atom (model:listed-providers) $row
                      (let (ListedProviderV1 $prefix $kind $provider $api $label $key $base $url) $row
                        (let $set (model:id-set (model:catalog-ids $observations $kind)) ($prefix $set))))
                    (if (model:env-set? "ANTHROPIC_API_KEY") (model:anthropic-models) ())))
(= (model:id-set $ids) (if (== $ids ()) None (str:set $ids)))
; True, False, or None when no observation can establish it: a catalog
; observes only its own provider's models.
(= (model:set-for $listed $name $otherwise)
   (if (== $listed ()) $otherwise
     (let ($prefix $set) (car-atom $listed)
       (if (str:starts-with $name $prefix) $set (model:set-for (cdr-atom $listed) $name $otherwise)))))
(= (model:available (ModelCatalogsV1 $synthetic $listed $anthropic) $name)
   (if (or (model:local? $name) (or (str:starts-with $name "chatgpt:") (str:starts-with $name "openai:"))) None
     (if (model:anthropic? $name) (is-alpha-member $name $anthropic)
       (let $set (model:set-for $listed $name $synthetic)
         (if (== $set None) None (str:is-set-member $set $name))))))
(= (model:in-catalog $observations $name) (model:available (model:catalogs $observations) $name))
(= (model:unavailable $observations $ids) (model:unavailable-in (model:catalogs $observations) $ids))
(= (model:unavailable-in $catalogs $ids) (filter-atom $ids $id (== (model:available $catalogs $id) False)))
(= (model:age $s)
   (if (< $s 300) (str:concat (repr $s) "s")
     (if (< $s 3600) (str:concat (repr (math:floor (/ $s 60))) "m")
       (if (< $s 86400) (str:concat (repr (math:floor (/ $s 3600))) "h")
         (str:concat (repr (math:floor (/ $s 86400))) "d")))))
(= (model:catalog-note $observations $kind $provider $now)
   (let $observed (model:stamp (model:record $observations $kind) "observed_at")
     (if (== $observed 0) (str:concat $provider " catalog refreshing")
       (str:join "" ($provider " catalog observed " (model:age (max 0 (math:floor (- $now $observed)))) " ago")))))
; Where the choices come from, and how old each catalog is.
(= (model:catalog-status $observations)
   (let* (($now (system:wall-time))
          ($listed (model:listed-notes $observations (model:listed-providers) $now))
          ($subscription (case (model:subscription $observations)
             ((NoSubscription ())
              (SubscriptionFallback ("pinned ChatGPT subscription choices (availability unverified)"))
              ((SubscriptionRows $_) ((model:catalog-note $observations "chatgpt-models" "ChatGPT" $now)))))))
     (let* (($syn (if (or (model:hide-synthetic?) (and (not (model:env-set? "SYNTHETIC_API_KEY"))
                        (== (model:rows $observations "models") ()))) ()
                      ((model:catalog-note $observations "models" "Synthetic" $now))))
            ($notes (model:append $syn (model:append $listed $subscription))))
       (str:join "; " $notes))))
(= (model:listed-notes $observations $providers $now)
   (if (== $providers ()) ()
     (let* (((ListedProviderV1 $prefix $kind $provider $api $label $key $base $url) (car-atom $providers))
            ($rest (model:listed-notes $observations (cdr-atom $providers) $now)))
       (if (and (== (model:record $observations $kind) (JsonObject ())) (not (model:env-set? $key))) $rest
         (cons-atom (model:catalog-note $observations $kind $label $now) $rest)))))
(= (model:kinds-ids $observations $kinds $ids)
   (if (== $kinds ()) $ids
     (model:kinds-ids $observations (cdr-atom $kinds) (model:add-new $ids (model:catalog-ids $observations (car-atom $kinds))))))
(= (model:menu-state)
   (let* (($observations (model:observations))
          ($current (model:current syn:large:text))
          ($ids (model:ids $observations $current))
          ($state (ModelMenuV1 $ids $current (model:unavailable $observations $ids) (model:catalog-status $observations)))
          ($refreshed (model:refresh ("models"))))
     $state))
; The catalogs as the agent's skill lists them.
(= (model:models)
   (let* (($refreshed (model:refresh ("models")))
          ($observations (model:observations))
          ($items (model:append (model:catalog-items (model:rows $observations "models") "synthetic")
                    (model:append (model:listed-items $observations (model:listed-providers))
                      (model:append (model:subscription-items $observations)
                        (if (model:env-set? "ANTHROPIC_API_KEY") (model:anthropic-items (model:anthropic-models)) ()))))))
     (let $all (model:append $items (model:catalog-items (model:local-rows) "local"))
       (if (== $all ()) "(catalog refreshing)" (str:join "" ("(" (str:join " " $all) ")"))))))
(= (model:listed-items $observations $providers)
   (if (== $providers ()) ()
     (let* (((ListedProviderV1 $prefix $kind $provider $api $label $key $base $url) (car-atom $providers))
            ($rest (model:listed-items $observations (cdr-atom $providers))))
       (model:append (model:catalog-items (model:rows $observations $kind) $provider) $rest))))
(= (model:catalog-items $rows $provider) (collapse (let $row (superpose $rows) (model:catalog-item $row $provider))))
(= (model:catalog-item $row $provider)
   (case $row
     (((JsonObject $pairs)
       (let $context (json:get $row "context")
         (str:join "" ("(" (model:shown $row "id") " ctx " (if (model:truthy? $context) (model:python-str $context) "?")
                       " provider " $provider ")"))))
      ($other (empty)))))
(= (model:anthropic-items $models) (map-atom $models $model (str:join "" ("(" $model " provider anthropic)"))))

;; ------------------------------------------------------------ the switch

; The choice as the state file's one (active-model NAME) line, after the
; file's other lines, written to a sibling, synced and renamed into place.
; A new file takes the process's default mode. True when it landed.
!(bind! &model-choice-line (new-state (re:compile "\\s*\\(active-model\\s")))
(= (model:persist $name)
   (let* (($path (model:state-path))
          ($kept (case (fs:read-text-result $path 0 "raw") ((("ok" $text) (model:other-lines (model:lines $text))) ($missing ()))))
          ($written (str:concat (str:join "\n" (model:append $kept ((str:join "" ("(active-model " $name ")"))))) "\n")))
     (model:replace $path $written)))
; Python's lines of a text written with \n or \r\n endings.
(= (model:lines $text)
   (if (== $text "") ()
     (let $pieces (str:split "\n" $text)
       (model:unterminated (if (str:ends-with $text "\n") (model:without-last $pieces) $pieces)))))
(= (model:without-last $items)
   (if (== (cdr-atom $items) ()) () (cons-atom (car-atom $items) (model:without-last (cdr-atom $items)))))
(= (model:unterminated $lines)
   (if (== $lines ()) ()
     (let $line (car-atom $lines)
       (cons-atom (if (str:ends-with $line "\r") (str:byte-slice $line 0 (- (str:byte-length $line) 1)) $line)
                  (model:unterminated (cdr-atom $lines))))))
(= (model:other-lines $lines)
   (if (== $lines ()) ()
     (let $rest (model:other-lines (cdr-atom $lines))
       (case (re:find (get-state &model-choice-line) (car-atom $lines))
         (((re:match 0 $end $groups) $rest) ($other (cons-atom (car-atom $lines) $rest)))))))
(= (model:replace $path $text)
   (let* (($temporary (str:concat $path ".tmp"))
          ($writer (fs:open-write $temporary ("create" "truncate") 438)))
     (if (sf:failed? $writer) False
       (let* (($wrote (fs:write-all $writer $text))
              ($synced (if (sf:failed? $wrote) $wrote (fs:sync $writer)))
              ($closed (fs:close $writer)))
         (if (sf:failed? $synced) (let $removed (fs:remove $temporary) False)
           (not (sf:failed? (fs:rename $temporary $path))))))))
(= (model:provider-label $name)
   (if (model:local? $name) "Local" (model:remote-label $name)))
(= (model:remote-label $name)
   (case (model:listed-for $name)
     (((ListedProviderV1 $prefix $kind $provider $api $label $key $base $url) $api)
      ($other (if (str:starts-with $name "openai:") "OpenAI API"
                (if (str:starts-with $name "chatgpt:") "ChatGPT subscription" "Synthetic"))))))
; Switch the model of later provider calls: validated, then durably persisted.
; A switch that cannot be persisted is not applied; one that is survives
; restarts, since every process reads the state file.
(= (model:set $requested)
   (let $name (str:strip-python (format-args "{}" (cons-atom $requested ())))
     (case (model:problem $name)
       (((ModelUnusable $text True) (str:concat $text "; model unchanged"))
        ((ModelUnusable $text False) $text)
        (ModelUsable
         (if (not (model:persist $name))
           (str:join "" ("switch to '" $name "' NOT applied: could not durably persist the choice"))
           (if (model:anthropic? $name)
             (let $_ (model:refresh ("model-window"))
               (str:join "" ("model set to '" $name "' (anthropic); persists across restarts")))
             (let* (($refreshed (model:refresh ("models")))
                    ($absent (if (== (model:in-catalog (model:observations) $name) False)
                               "; warning: absent from the latest provider catalog, so the provider may reject it" ""))
                    ($keyless (case (model:listed-for $name)
                       (((ListedProviderV1 $prefix $kind $provider $api $label $key $base $url)
                          (if (model:env-set? $key) "" (str:join "" ("; " $label " credential is not configured")))) ($other "")))))
               (str:join "" ("model set to '" $name "' (" (model:provider-label $name) "); persists across restarts"
                             $absent $keyless))))))))))

;; ------------------------------------------------------------ quota

(= (model:tokens $value)
   (let $n (math:floor (model:number $value 0))
     (if (>= $n 1000000) (str:concat (str:format-fixed (/ $n 1000000.0) 1) "M")
       (if (>= $n 1000) (str:concat (repr (math:floor (/ $n 1000))) "k") (repr $n)))))
; float(value) rounded to one decimal, or "?".
(= (model:percent $value)
   (if (== (get-type $value) Number) (str:format-fixed $value 1)
     (if (== (get-type $value) Bool) (if $value "1.0" "0.0")
       (if (== (get-type $value) String)
         (case (catch (str:string->number (str:strip-python $value)))
           (((Error $call $why) "?") ($number (if (== (get-type $number) Number) (str:format-fixed $number 1) "?"))))
         "?"))))
(= (model:limits $data)
   (let* (($plan (model:object (json:get $data "planWeeklyLimit")))
          ($week (model:object (json:get $data "weeklyTokenLimit")))
          ($five (model:object (json:get $data "rollingFiveHourLimit")))
          ($planned (if (== $plan (JsonObject ())) ()
                      ((str:join "" ("synthetic_weekly=" (model:percent (json:get $plan "percentRemaining")) "% remaining")))))
          ($weekly (if (or (== $week (JsonObject ())) (not (== $plan (JsonObject ())))) ()
                     ((str:join "" ("synthetic_weekly=" (model:shown $week "remainingCredits") " of " (model:shown $week "maxCredits")
                                    " (" (model:percent (json:get $week "percentRemaining")) "%)")))))
          ($window (if (== $five (JsonObject ())) ()
                     ((str:join "" ("5h=" (model:shown $five "remaining") "/" (model:shown $five "max")
                                    (if (model:truthy? (json:get $five "limited")) " LIMITED" "")))))))
     (let $other (filter-atom
           ((model:request-limit $data "subscription" "subscription")
            (model:request-limit $data "searchHourly" "search/hour")) $row (!= $row ""))
       (model:append $planned (model:append $weekly (model:append $window $other))))))
(= (model:reset $reset)
   (if (== (get-type $reset) String)
     (if (re:is-match (re:compile "\\A[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}(?:\\.[0-9]+)?Z\\z") $reset)
       (str:join "" (" (resets " (str:byte-slice $reset 0 10) " " (str:byte-slice $reset 11 16) " UTC)")) "")
     ""))
(= (model:request-limit $data $key $label)
   (let* (($item (model:object (json:get $data $key)))
          ($requests (model:number (json:get $item "requests") -1))
          ($limit (model:number (json:get $item "limit") -1)))
     (if (and (>= $requests 0) (>= $limit 0))
       (str:join "" ($label " " (repr $requests) "/" (repr $limit) " used" (model:reset (json:get $item "renewsAt"))))
       "")))
; A balance, a plan window and locally observed tokens are different quantities.
; The default view is the provider in use; the expanded view adds configured peers.
(= (model:quota-kind $name)
   (if (model:anthropic? $name) "anthropic"
     (if (str:starts-with $name "chatgpt:") "chatgpt"
       (if (str:starts-with $name "openai:") "openai"
         (case (model:catalog-kind $name)
           (("local-models" "local") ("deepseek-models" "deepseek-balance") ("kimi-models" "kimi-quota") ($other "quota")))))))
(= (model:quota-key $kind)
   (case $kind
     (("anthropic" "ANTHROPIC_API_KEY") ("openai" "OPENAI_API_KEY")
      ("deepseek-balance" "DEEPSEEK_API_KEY") ("kimi-quota" "KIMI_API_KEY")
      ("quota" "SYNTHETIC_API_KEY"))))
(= (model:configured? $kind)
   (if (== $kind "chatgpt") (!= (model:subscription-key) "") (model:env-set? (model:quota-key $kind))))
(= (model:quota-label $kind)
   (case $kind
     (("quota" "Synthetic") ("deepseek-balance" "DeepSeek") ("kimi-quota" "Kimi Code")
      ("anthropic" "Anthropic API") ("chatgpt" "ChatGPT subscription") ("openai" "OpenAI API"))))
(= (model:remote-quota? $kind) (is-alpha-member $kind ("quota" "deepseek-balance" "kimi-quota")))
(= (model:quota) (model:quota-view False))
(= (model:quota $scope)
   (case (str:trim (format-args "{}" ($scope)))
     (("" (model:quota))
      ("all" (model:quota-view True))
      ($invalid "Expected no argument or 'all'."))))

; Scope the refresh and the display together. The Synthetic observation kind
; remains available to other callers, but neither quota view requests it.
(= (model:quota-kinds $first $all)
   (let $other (if $all
                 (filter-atom ("deepseek-balance" "kimi-quota" "anthropic" "openai" "chatgpt")
                   $k (and (!= $k $first) (model:configured? $k))) ())
     (if (is-alpha-member $first ("quota" "local")) $other (cons-atom $first $other))))
(= (model:quota-view $all)
   (let* (($name (model:current syn:large:text)) ($first (model:quota-kind $name))
          ($kinds (model:quota-kinds $first $all)))
     (if (== $kinds ())
       (if $all "No supported quota providers configured."
           (if (model:local? $name) (str:concat $name " runs locally without a provider quota.")
             "Quota unavailable for the selected provider."))
       (let* (($now (system:wall-time))
              ($remote (filter-atom $kinds $k (and (model:remote-quota? $k) (model:configured? $k))))
              ($started (model:refresh-each $remote $now))
              ($records (model:landed $started $now 20)))
         (str:join "\n" (map-atom $kinds $k (model:quota-line $name $first $k $records $now)))))))
(= (model:quota-line $name $first $kind $records $now)
   (let* (($label (model:quota-label $kind))
          ($prefix (if (== $kind $first) (str:join "" ("model=" $name " (" $label ")")) $label)))
     (str:join "" ($prefix " | " (model:budget $kind $records $now)))))
; The observations once the refreshes STARTED at NOW have written theirs, each
; at a time of its own, or after TRIES tenths of a second as they are then.
(= (model:landed $started $now $tries)
   (let $records (model:observations)
     (if (or (== $tries 0) (== () (filter-atom $started $kind (== (model:stamp (model:record $records $kind) "attempted_at") $now)))) $records
       (let $_ (io:sleep 100) (model:landed $started $now (- $tries 1))))))
(= (model:budget $kind $records $now)
   (if (not (model:configured? $kind)) "not configured"
     (if (model:remote-quota? $kind)
       (model:cached-budget $kind (model:record $records $kind) $now)
       (str:concat (model:own-count $kind)
         (case $kind
           (("anthropic" " | balance in the Claude Console")
            ("openai" " | balance in OpenAI billing")
            ("chatgpt" " | Manage usage (plan and app limits): https://chatgpt.com/settings/usage")
            ($other " | plan limits not reported")))))))
(= (model:cached-budget $kind $record $now)
   (let* (($value (model:object (json:get $record "value")))
          ($at (model:stamp $record "observed_at"))
          ($age (max 0 (math:floor (- $now $at))))
          ($error (json:get $record "last_error"))
          ($failure (if (== (get-type $error) String) (model:safe-failure $error) ""))
          ($shown (if (== $kind "quota") (str:join " | " (model:limits $value))
                    (let $line (json:get $value "summary") (if (== (get-type $line) String) $line ""))))
          ($state (if (!= $failure "") (str:concat "refresh failed: " $failure)
                    (if (> (model:stamp $record "attempted_at") $at) "refreshing" "refresh unavailable"))))
     (if (== $shown "") $state
       (if (and (> $at 0) (< $age (model:ttl $kind))) $shown
         (str:join "" ($shown " (last known" (if (> $at 0) (str:join "" (", " (claw-text:duration $age) " ago")) "") ", " $state ")"))))))
(= (model:safe-failure $why)
   (if (is-alpha-member $why ("transport error" "bad response" "unexpected response" "submit-error"
                              "invalid quota response" "refresh did not start")) $why
     (if (re:is-match (re:compile "\\AHTTP [0-9]{3}\\z") $why) $why "provider error")))

; These cannot be asked with the key the agent has. What today's calls took is
; counted from the agent's own record (llm-usage.jsonl), the newest line first.
; What came from the provider's cache costs a fraction, so it stands apart.
(= (model:own-count $provider)
   (let* (($health (system:getenv-or-default "METTACLAW_COGNITIVE_HEALTH_PATH" ""))
          ($path (system:getenv-or-default "METTACLAW_LLM_COMPLETION_PATH" $health)))
     (if (== $path "") "no calls recorded"
       (case (catch (fs:tail-text (path:join (path:dirname $path) "llm-usage.jsonl") 262144))
         (((fs:tail $_ $_ $text)
           (model:counted $provider (system:format-time "%Y-%m-%d" (system:wall-time) "local")
             (reverse (filter-atom (str:split "\n" $text) $line (and (str:starts-with $line "{") (claw-text:contains? $line $provider))))
             (ModelCountV1 0 0 0 0)))
          ($other "no calls recorded"))))))
(= (model:counted $provider $today $lines $count)
   (if (== $lines ()) (model:count-text $count "no calls recorded")
     (let* (($record (model:object (json:parse-python (car-atom $lines)))) ($at (model:stamp $record "observed_at"))
            ($rest (cdr-atom $lines)) ((ModelCountV1 $calls $new $read $out) $count))
       (if (or (<= $at 0) (!= (json:get $record "provider") $provider)) (model:counted $provider $today $rest $count)
         (if (!= (system:format-time "%Y-%m-%d" $at "local") $today)
           (model:count-text $count (str:concat "no calls today, the last one " (system:format-time "%Y-%m-%d %H:%M" $at "local")))
           (let* (($in (model:number (json:get $record "input_tokens") 0)) ($cached (model:number (json:get $record "cached_tokens") 0)))
             (model:counted $provider $today $rest
               (ModelCountV1 (+ $calls 1) (+ $new (max 0 (- $in $cached))) (+ $read $cached) (+ $out (model:number (json:get $record "output_tokens") 0))))))))))
(= (model:count-text (ModelCountV1 $calls $new $read $out) $none)
   (if (== $calls 0) $none
     (str:join "" ("today " (repr $calls) (if (== $calls 1) " call: " " calls: ") (model:tokens $new) " new in, "
                   (model:tokens $read) " from cache, " (model:tokens $out) " out (own count)"))))

;; ------------------------------------------------------------ refresh

; An observation's time to live, in seconds, and the least interval between
; two attempts at it.
(= (model:ttl "models") 300.0)
(= (model:ttl "kimi-models") 300.0)
(= (model:ttl "deepseek-models") 300.0)
(= (model:ttl "quota") 60.0)
(= (model:ttl "deepseek-balance") (model:ttl "quota"))
(= (model:ttl "kimi-quota") (model:ttl "quota"))
(= (model:ttl "model-window") 300.0)
(= (model:retry-seconds) 30.0)
(= (model:window-uses-observation? $model)
   (or (model:anthropic? $model) (str:starts-with $model "chatgpt:")))
(= (model:window-matches? $record $selected)
   (== (json:get (model:object (json:get $record "value")) "id") $selected))
(= (model:window-last-error $model)
   (if (not (model:window-uses-observation? $model)) ""
     (let* (($record (model:record (model:observations) "model-window"))
            ($err (json:get $record "last_error")))
       (if (or (== $err JsonNull) (== $err "")) ""
         (let $who (json:get $record "attempted_model")
           (if (or (== $who $model) (and (== $who JsonNull) (not (model:window-matches? $record $model))))
             (str:trim (system:redact-secrets (model:python-str $err)))
             ""))))))
(= (model:window-attempted-same? $record $selected)
   (let $who (json:get $record "attempted_model")
     (if (== $who $selected) True
       (if (== $who JsonNull)
         (let $id (json:get (model:object (json:get $record "value")) "id")
           (or (== $id JsonNull) (== $id $selected)))
         False))))
(= (model:refresh-due? $record $kind $now)
   (let* (($observed (model:stamp $record "observed_at"))
          ($attempted (model:stamp $record "attempted_at"))
          ($selected (if (== $kind "model-window") (model:current "") ""))
          ($stale (or (== $observed 0)
                    (or (>= (- $now $observed) (model:ttl $kind))
                      (and (== $kind "model-window") (not (model:window-matches? $record $selected))))))
          ($retry-ok (or (== $attempted 0)
                       (or (>= (- $now $attempted) (model:retry-seconds))
                         (and (== $kind "model-window") (not (model:window-attempted-same? $record $selected)))))))
     (and $stale $retry-ok)))
; Refresh each of KINDS ("models", "quota") that is due; "models" includes the
; catalog of each listed provider whose key is configured. The kinds started.
(= (model:refresh-kinds $kinds)
   (let* (($expanded (if (is-alpha-member "models" $kinds)
                (model:add-new $kinds (model:keyed-kinds (model:listed-providers))) $kinds))
          ($skip (or (model:hide-synthetic?) (not (model:env-set? "SYNTHETIC_API_KEY")))))
     (if $skip (filter-atom $expanded $kind (and (!= $kind "models") (!= $kind "quota"))) $expanded)))
(= (model:refresh $kinds)
   (model:refresh-each (model:refresh-kinds $kinds) (system:wall-time)))
; A manual refresh can ask sooner than the ordinary five-minute interval.
; Keep the retry interval, and show the last good list while requests run.
(= (model:refresh-menu)
   (let* (($records (model:observations)) ($now (system:wall-time))
          ($kinds (model:refresh-kinds ("models")))
          ($due (filter-atom $kinds $kind
             (>= (- $now (model:stamp (model:record $records $kind) "attempted_at")) (model:retry-seconds))))
          ($started (filter-atom $due $kind (model:start-refresh $kind $now))))
     (if (== $started ()) "Menu reloaded" "Updating catalogs. Tap Refresh again for results.")))
(= (model:keyed-kinds $providers)
   (if (== $providers ()) ()
     (let* (((ListedProviderV1 $prefix $kind $provider $api $label $key $base $url) (car-atom $providers))
            ($rest (model:keyed-kinds (cdr-atom $providers))))
       (if (model:env-set? $key) (cons-atom $kind $rest) $rest))))
(= (model:refresh-each $kinds $now)
   (if (== $kinds ()) ()
     (let* (($kind (car-atom $kinds))
            ($rest (model:refresh-each (cdr-atom $kinds) $now)))
       (if (and (== $kind "model-window") (not (model:anthropic? (model:current ""))))
         $rest
         (if (model:refresh-due? (model:record (model:observations) $kind) $kind $now)
           (if (model:start-refresh $kind $now) (cons-atom $kind $rest) $rest)
           $rest)))))
; The attempt is stamped first, so a second control within the retry interval
; starts none; the child then runs on its own, its output discarded.
(= (model:start-refresh $kind $now)
   (let $stamp (if (== $kind "model-window")
                 (("attempted_at" $now) ("attempted_model" (model:current "")))
                 (("attempted_at" $now)))
     (if (not (model:update $kind $stamp False)) False
       (let* (($engine (system:executable))
              ($configured (system:getenv-or-default "METTACLAW_RUNTIME_ROOT" ""))
              ($root (if (== $configured "") (system:cwd) $configured))
              ($program (path:join $root "src/provider_observation_main.metta"))
              ($credential (model:credential-env $kind))
              ($child (catch (proc:spawn ($engine "--lang" "petta" "--import-mode" "ancestor-walk" "--quiet" $program $kind)
                                         ((env (inherit $credential)) (lifetime detached) (stdout null) (stderr null))))))
         (case $child
           (((Error $call $why) (model:start-failed $kind)) ((proc:failed $why) (model:start-failed $kind))
            ($owner (let $closed (proc:close $owner) True))))))))
(= (model:start-failed $kind)
   (let $_ (model:update $kind (("last_error" "refresh did not start")) False) False))
; Each provider's credential is an alias the child's requests name; the key
; stays in the environment.
(= (model:credential-alias "kimi-models") "OBSERVE_KIMI")
(= (model:credential-alias "deepseek-models") "OBSERVE_DEEPSEEK")
(= (model:credential-alias "deepseek-balance") "OBSERVE_DEEPSEEK")
(= (model:credential-alias "kimi-quota") "OBSERVE_KIMI")
(= (model:credential-alias "models") "OBSERVE_SYNTHETIC")
(= (model:credential-alias "quota") "OBSERVE_SYNTHETIC")
(= (model:credential-alias "model-window") "OBSERVE_ANTHROPIC")
(= (model:credential-env $kind)
   (if (== $kind "model-window")
     (("CETTA_IO_AUTH_OBSERVE_ANTHROPIC_URL_PREFIX" (str:concat (model:anthropic-base) "/"))
      ("CETTA_IO_AUTH_OBSERVE_ANTHROPIC_HEADER" "x-api-key")
      ("CETTA_IO_AUTH_OBSERVE_ANTHROPIC_ENV" "ANTHROPIC_API_KEY")
      ("CETTA_IO_AUTH_OBSERVE_ANTHROPIC_PREFIX" ""))
     (model:catalog-credential-env $kind)))
(= (model:catalog-credential-env $kind)
   (let* (($alias (str:concat "CETTA_IO_AUTH_" (model:credential-alias $kind)))
          ($catalog (case $kind (("kimi-quota" "kimi-models") ("deepseek-balance" "deepseek-models") ($original $original))))
          (($address $key) (case (model:listed-of-kind $catalog)
             (((ListedProviderV1 $prefix $listed $provider $api $label $name $base $url) ((model:listed-base $base $url) $name))
              ($other ((model:api-root) "SYNTHETIC_API_KEY"))))))
     (((str:concat $alias "_URL_PREFIX") (str:concat $address "/"))
      ((str:concat $alias "_HEADER") "Authorization")
      ((str:concat $alias "_ENV") $key)
      ((str:concat $alias "_PREFIX") "Bearer "))))
(= (model:rstrip-slash $text)
   (if (str:ends-with $text "/") (model:rstrip-slash (str:byte-slice $text 0 (- (str:byte-length $text) 1))) $text))
(= (model:synthetic-base)
   (model:rstrip-slash (system:getenv-or-default "SYNTHETIC_BASE_URL" "https://api.synthetic.new/openai/v1")))
; The provider's root: its base before "/openai/".
(= (model:api-root)
   (let $base (system:getenv-or-default "SYNTHETIC_BASE_URL" "https://api.synthetic.new/openai/v1")
     (model:rstrip-slash (car-atom (str:split "/openai/" $base)))))
(= (model:listed-base $base $url) (model:rstrip-slash (system:getenv-or-default $base $url)))
(= (model:anthropic-base)
   (model:rstrip-slash (system:getenv-or-default "ANTHROPIC_BASE_URL" "https://api.anthropic.com/v1")))
; Merge FIELDS ((key value) ...) into KIND's record, or with REPLACE make
; them the whole record, and write the file back as Python's json.dump wrote
; it, readable by its owner only. One step under the file's lock, so two
; refreshes that finish together both land. True when it landed.
(= (model:update $kind $fields $replace)
   (let* (($path (model:observation-path))
          ($made (fs:make-directories (path:dirname $path) 511)))
     (case (sf:locked (str:concat $path ".lock") 384
             (let* (($observations (model:observations))
                    ($record (model:put-all (if $replace (JsonObject ()) (model:record $observations $kind)) $fields)))
               (model:write-observations $path (model:put (model:put $observations "schema" 1) $kind $record))))
       ((True True) ($failed False)))))
(= (model:put (JsonObject $pairs) $key $value)
   (JsonObject (model:put-pair $pairs $key $value)))
(= (model:put-pair $pairs $key $value)
   (if (== $pairs ()) ((JsonPair $key $value))
     (case (car-atom $pairs)
       (((JsonPair $key $old) (cons-atom (JsonPair $key $value) (cdr-atom $pairs)))
        ($other (cons-atom $other (model:put-pair (cdr-atom $pairs) $key $value)))))))
(= (model:put-all $object $fields)
   (if (== $fields ()) $object
     (let ($key $value) (car-atom $fields) (model:put-all (model:put $object $key $value) (cdr-atom $fields)))))
(= (model:write-observations $path $observations)
   (let $text (str:concat (json:stringify-python-with $observations ((ensure-ascii True) (sort-keys True))) "\n")
     (case (sf:replace $path $text 384 True) ((True True) ((SfUncertain $unsynced) True) ($failed False)))))

;; ------------------------------------------------------------ the refresh child

(= (model:introspect-ms)
   (case (catch (str:string->number (system:getenv-or-default "SYNTHETIC_INTROSPECT_TIMEOUT" "8")))
     (((Error $call $why) 8000) ($seconds (if (> $seconds 0) (math:floor (* 1000 $seconds)) 8000)))))
; KIND's provider request: its URL, its headers and the variable holding its key.
(= (model:request "models")
   ((str:concat (model:synthetic-base) "/models") ((http:credential "OBSERVE_SYNTHETIC")) "SYNTHETIC_API_KEY"))
(= (model:request "kimi-models") (model:listed-request "kimi-models"))
(= (model:request "deepseek-models") (model:listed-request "deepseek-models"))
(= (model:request "kimi-quota") (model:listed-request "kimi-models" "/usages"))
(= (model:request "deepseek-balance") (model:listed-request "deepseek-models" "/user/balance"))
(= (model:listed-request $kind) (model:listed-request $kind "/models"))
(= (model:listed-request $kind $suffix)
   (let (ListedProviderV1 $prefix $same $provider $api $label $key $base $url) (model:listed-of-kind $kind)
     ((str:concat (model:listed-base $base $url) $suffix)
      ((http:credential (model:credential-alias $kind)) (http:header "User-Agent" "godelclaw/1.0") (http:header "Accept" "application/json"))
      $key)))
(= (model:request "quota")
   ((str:concat (model:api-root) "/v2/quotas") ((http:credential "OBSERVE_SYNTHETIC")) "SYNTHETIC_API_KEY"))
; The provider's JSON object for KIND, or (ModelObservationFailed reason).
(= (model:fetch $kind)
   (if (== $kind "model-window") (model:window-fetch)
     (model:catalog-fetch $kind)))
(= (model:catalog-fetch $kind)
   (let ($url $headers $key) (model:request $kind)
     (if (not (model:env-set? $key))
       (ModelObservationFailed (case (model:listed-of-kind $kind)
         (((ListedProviderV1 $prefix $same $provider $api $label $name $base $address) (str:concat $label " credential is not configured"))
          ($other (str:concat $key " is not set")))))
       (let* (($deadline (model:introspect-ms))
              ($request (http:request "GET" $url $headers "" $deadline 4194304)))
         (case (io:try-submit $request)
           (((io:pending $id) (model:received (model:await $id)))
            ($refused (ModelObservationFailed "submit-error"))))))))
(= (model:await $id)
   (case (io:try-wait $id 250) (((io:idle) (model:await $id)) ((io:event $received $result) $result) ($other $other))))
(= (model:parse-error? $value)
   (if (== (get-metatype $value) Expression) (== (car-atom $value) JsonPythonErrorV1) False))
(= (model:received $result)
   (case $result
     (((http:response-with-metadata $status $body $metadata) (model:received (http:response $status $body)))
      ((http:response $status $body)
       (if (>= $status 400) (ModelObservationFailed (str:concat "HTTP " (repr $status)))
         (let $payload (json:parse-python $body)
           (case $payload
             (((JsonObject $pairs)
               (case (json:get-first $payload "error")
                 (((JsonFoundV1 $index $error) (ModelObservationFailed (model:python-str $error))) ($missing $payload))))
              ($other (ModelObservationFailed (if (model:parse-error? $other) "bad response" "unexpected response"))))))))
      ($other (ModelObservationFailed "transport error")))))
; A catalog keeps each model's id, once, its context window, and the output it
; may produce when the provider says; a listed provider's ids carry the prefix
; the menu selects them by.
(= (model:catalog $payload $prefix)
   (case (json:get $payload "data")
     (((JsonArray $rows)
       (let* (($named (model:named-rows $rows)) ($ids (model:named-ids $named)) ($order (unique-atom $ids)))
         (JsonArray (if (== (size-atom $order) (size-atom $ids))
                      (map-atom $named $pair (let ($id $row) $pair (model:catalog-row $id $row $prefix)))
                      (model:first-rows $named $order $prefix)))))
      ($other (JsonArray ())))))
; (id row) for each row that is an object with an id, the id trimmed.
(= (model:named-rows $rows) (collapse (let $row (superpose $rows) (model:named-row $row))))
(= (model:named-row $row)
   (case $row
     (((JsonObject $pairs)
       (let* (($given (json:get $row "id"))
              ($id (str:strip-python (if (model:truthy? $given) (model:python-str $given) ""))))
         (if (== $id "") (empty) ($id $row))))
      ($other (empty)))))
(= (model:named-ids $named) (map-atom $named $pair (car-atom $pair)))
; Each id's first row, in order, when the provider repeated an id: walking the
; rows, an id's first row is the one that meets it at the head of the ids
; still to emit. Consing makes this quadratic in the rows, so it is kept for
; that case; a catalog without repeats is mapped whole.
(= (model:first-rows $named $order $prefix)
   (if (or (== $named ()) (== $order ())) ()
     (let (($id $row) $rest) ((car-atom $named) (cdr-atom $named))
       (if (== $id (car-atom $order))
         (cons-atom (model:catalog-row $id $row $prefix) (model:first-rows $rest (cdr-atom $order) $prefix))
         (model:first-rows $rest $order $prefix)))))
(= (model:catalog-row $id $row $prefix)
   (let* (($length (json:get $row "context_length"))
          ($context (if (model:truthy? $length) $length (json:get $row "context_window")))
          ($named (if (== $prefix "") $id
                    (str:concat $prefix (if (str:starts-with $id $prefix)
                                          (str:byte-slice $id (str:byte-length $prefix) (str:byte-length $id)) $id)))))
     (JsonObject (model:append ((JsonPair "id" $named) (JsonPair "context" $context))
       (let $output (model:number (json:get $row "max_output_tokens") 0)
         (if (> $output 0) ((JsonPair "output" $output)) ()))))))
; The quota keeps only the numbers the quota line shows.
(= (model:quota-value $payload)
   (let* (($search (model:object (json:get (model:object (json:get $payload "search")) "hourly")))
          ($rates (model:append (model:subset $payload "subscription" ("requests" "limit" "renewsAt"))
                    (if (== $search (JsonObject ())) ()
                      ((JsonPair "searchHourly" (JsonObject (model:fields $search ("requests" "limit" "renewsAt"))))))))
          ($plans (model:append (model:subset $payload "planWeeklyLimit" ("percentRemaining" "nextRegenAt" "nextRegenPercent"))
                   (model:append (model:subset $payload "weeklyTokenLimit" ("remainingCredits" "maxCredits" "percentRemaining"))
                     (model:subset $payload "rollingFiveHourLimit" ("remaining" "max" "limited"))))))
     (JsonObject (model:append $plans $rates))))
(= (model:subset $payload $key $fields)
   (case (json:get $payload $key)
     (((JsonObject $pairs) ((JsonPair $key (JsonObject (model:fields (JsonObject $pairs) $fields))))) ($other ()))))
(= (model:fields $object $fields)
   (if (== $fields ()) ()
     (cons-atom (JsonPair (car-atom $fields) (json:get $object (car-atom $fields))) (model:fields $object (cdr-atom $fields)))))
(= (model:value "models" $payload) (model:catalog $payload ""))
(= (model:value "kimi-models" $payload) (model:catalog $payload "kimi:"))
(= (model:value "deepseek-models" $payload) (model:catalog $payload "deepseek:"))
(= (model:value "quota" $payload)
   (let $value (model:quota-value $payload)
     (if (== (model:limits $value) ()) (ModelObservationFailed "invalid quota response") $value)))
; Keep only the displayable amounts. A malformed response must leave the
; previous observation intact. No wallet IDs or remote error bodies are kept.
(= (model:summary $parts)
   (let $present (filter-atom $parts $part (!= $part ""))
     (if (== $present ()) (ModelObservationFailed "invalid quota response")
       (JsonObject ((JsonPair "summary" (str:join " | " $present)))))))
(= (model:balance $row)
   (let* (($info (model:object $row)) ($unit (json:get $info "currency")) ($amount (json:get $info "total_balance")))
     (if (and (is-alpha-member $unit ("USD" "CNY")) (== (get-type $amount) String))
       (if (re:is-match (re:compile "\\A-?[0-9]+(?:\\.[0-9]+)?\\z") $amount)
         (str:join "" ($unit " " $amount " prepaid")) "")
       "")))
(= (model:value "deepseek-balance" $payload)
   (case (json:get $payload "balance_infos")
     (((JsonArray $rows)
       (let $amounts (map-atom $rows $row (model:balance $row))
         (model:summary (map-atom $amounts $amount
            (if (and (!= $amount "") (== (json:get $payload "is_available") False))
              (str:concat $amount " (insufficient credit)") $amount)))))
      ($other (ModelObservationFailed "invalid quota response")))))
(= (model:kimi-limit $usage $key $label)
   (let* (($window (model:object (json:get $usage $key)))
          ($used (model:number (json:get $window "used_ratio") -1))
          ($reset (json:get $window "reset_time")))
     (if (or (< $used 0) (or (> $used 1) (math:isnan $used))) ""
       (str:join "" ($label " " (model:percent (* 100 $used)) "% used" (model:reset $reset))))))
(= (model:value "kimi-quota" $payload)
   (let $usage (model:object (json:get $payload "usages"))
     (model:summary ((model:kimi-limit $usage "limit_5h" "5h")
                     (model:kimi-limit $usage "limit_month_total" "monthly")
                     (model:kimi-limit $usage "limit_month_code" "monthly code")))))
; The selected model's window as its provider reports it: the context, and the
; output tokens it may produce when the provider says (Anthropic's max_tokens).
(= (model:value "model-window" (ModelWindowPayloadV1 $id $capacity $output))
   (if (> $output 0)
     (JsonObject ((JsonPair "id" $id) (JsonPair "context" $capacity) (JsonPair "output" $output)
                  (JsonPair "source" "provider-model-metadata")))
     (JsonObject ((JsonPair "id" $id) (JsonPair "context" $capacity) (JsonPair "source" "provider-model-metadata")))))
(= (model:window-fetch)
   (let $selected (model:current "")
     (if (or (not (model:anthropic? $selected)) (not (model:env-set? "ANTHROPIC_API_KEY")))
       (ModelObservationFailed "selected model has no configured metadata route")
       (let* (($url (str:concat (model:anthropic-base) (str:concat "/models/" (uri:encode $selected))))
              ($deadline (model:introspect-ms))
              ($request (http:request "GET" $url
                          ((http:credential "OBSERVE_ANTHROPIC") (http:header "anthropic-version" "2023-06-01"))
                          "" $deadline 4194304))
              ($reply (case (io:try-submit $request)
                        (((io:pending $id) (model:received (model:await $id)))
                         ($bad (ModelObservationFailed "submit-error"))))))
         (case $reply
           (((ModelObservationFailed $_) $reply)
            ($payload
              (let* (($capacity (model:number (json:get $payload "max_input_tokens") 0))
                     ($output (model:number (json:get $payload "max_tokens") 0)))
                (if (> $capacity 0) (ModelWindowPayloadV1 $selected $capacity $output)
                  (ModelObservationFailed "invalid model window"))))))))))
(= (model:clip $text $limit) (if (> (str:char-length $text) $limit) (str:char-slice $text 0 $limit) $text))
; Read KIND from its provider and record it whole, or note the failure and
; keep the last good value. True when the file was written.
(= (model:observe $kind)
   (let* (($fetched (model:fetch $kind)) ($now (system:wall-time)))
     (model:record-result $kind $now $fetched)))
(= (model:record-result $kind $now $fetched)
   (let $value (case $fetched (((ModelObservationFailed $_) $fetched) ($payload (model:value $kind $payload))))
     (case $value
       (((ModelObservationFailed $why)
         (model:update $kind
           (if (== $kind "model-window")
             (("attempted_at" $now) ("attempted_model" (model:current "")) ("last_error" (model:clip $why 160)))
             (("attempted_at" $now) ("last_error" (if (model:remote-quota? $kind) (model:safe-failure $why) (model:clip $why 160)))))
           False))
        ($good (model:update $kind (("observed_at" $now) ("attempted_at" $now) ("value" $good)) True))))))
