; Recorded health reaches decisions without becoming action authority. The
; runtime reader (src/runtime_cetta.metta) on fixture files at the paths the
; unit's settings name: a returned call keeps its unsettled obligation; a
; failure keeps it with its exact retry window; a local preparation failure is
; no provider failure; an answer waiting for storage is no provider wait; a
; missing, stale, future or false channel are told apart; inbox ages are
; pending processing; an absent inbox is unknown, not empty; the receipts
; window counts and labels without reflecting content; a recorded exception
; failed; no volume cap reappears; reading writes nothing and creates no
; database; the projection is bounded and structured; an oversized or
; malformed record stays unknown.
!(import! &self ../native_test_support.metta)
!(import! &self (library list))
!(import! &self (library json))
!(import! &self ../task_context_fixture.metta)
!(import! &self ../../src/runtime_cetta.metta)
!(import! &self ../../src/state_io.metta)
!(import! &self ../../src/request_state_cetta.metta)

(= (rtc:now) 2000000000)
(= (rtc:home) (nt:required-env "HOME"))
(= (rtc:path $name) (path:join (rtc:home) $name))
(= (rtc:write $name $text) (fs:write (rtc:path $name) $text))
(= (rtc:health $pairs) (rtc:write "health.json" (json-stringify (JsonObject $pairs))))
(= (rtc:number $n) (JsonNumber (repr $n)))
(= (rtc:control $pairs) (rtc:write "modes/control-status.json" (json-stringify (JsonObject $pairs))))
(= (rtc:field $facts $name) (json-object-get $facts $name))
(= (rtc:read) (runtime:read (rtc:now)))
(= (rtc:mentions $text $needle) (case (str:find $text $needle) (((TextNotFound $missing) False) ($found True))))
; The standing fixture: an obligation ten seconds old whose last call
; completed four seconds ago, and a ready channel observed a second ago.
(= (rtc:standing)
   (let* (($now (rtc:now))
          ($_ (fs:make-directories (rtc:path "modes/channel-handover") 448))
          ($_ (rtc:health ((JsonPair "schema" (rtc:number 2)) (JsonPair "obligation_since" (rtc:number (- $now 10)))
                           (JsonPair "in_flight_since" (rtc:number 0)) (JsonPair "retry_at" (rtc:number 0))
                           (JsonPair "last_outcome" (JsonString "completed")) (JsonPair "last_completed_at" (rtc:number (- $now 4)))
                           (JsonPair "irrelevant_secret" (JsonString "CANARY_PRIVATE")))))
          ($_ (rtc:control ((JsonPair "observed_at" (rtc:number (- $now 1))) (JsonPair "channel_ready" (JsonBool True)))))
          ($_ (rtc:write "receipts.jsonl" "")))
     standing))
(= (rtc:failed-health $retry $type)
   (let $now (rtc:now)
     (rtc:health ((JsonPair "schema" (rtc:number 2)) (JsonPair "obligation_since" (rtc:number (- $now 100)))
                  (JsonPair "in_flight_since" (rtc:number 0)) (JsonPair "retry_at" (rtc:number (+ $now $retry)))
                  (JsonPair "last_outcome" (JsonString "failed")) (JsonPair "last_failed_at" (rtc:number (- $now 1)))
                  (JsonPair "last_failure_type" (JsonString $type))))))

!(let* (($_ (rtc:standing)) ($facts (rtc:read)))
   (nt:require a-returned-provider-preserves-the-unsettled-obligation
     (and (== (rtc:field $facts "call") (JsonObject ((JsonPair "phase" (JsonString "returned")) (JsonPair "ageSeconds" (JsonNumber "4")))))
          (== (rtc:field $facts "turnPending") (JsonBool True)))))

!(let* (($_ (rtc:standing)) ($_ (rtc:failed-health 30 "TimeoutError"))
        ($call (rtc:field (rtc:read) "call")) ($pending (rtc:field (rtc:read) "turnPending"))
        ($later (rtc:field (rtc:field (runtime:read (+ (rtc:now) 31)) "call") "phase")))
   (nt:require a-failure-keeps-the-obligation-and-its-exact-retry-window
     (and (and (== (rtc:field $call "phase") (JsonString "backoff")) (== (rtc:field $call "retrySeconds") (JsonNumber "30")))
          (and (and (== (rtc:field $call "reason") (JsonString "timeout")) (== $pending (JsonBool True)))
               (== $later (JsonString "failed"))))))

!(let* (($_ (rtc:standing)) ($_ (rtc:failed-health 15 "context-compaction-required")) ($facts (rtc:read)))
   (nt:require a-local-preparation-failure-is-not-an-unclassified-provider-failure
     (and (== (rtc:field (rtc:field $facts "call") "reason") (JsonString "context-preparation"))
          (== (rtc:field $facts "turnPending") (JsonBool True)))))

!(let* (($_ (rtc:standing)) ($now (rtc:now))
        ($_ (rtc:health ((JsonPair "schema" (rtc:number 2)) (JsonPair "obligation_since" (rtc:number (- $now 100)))
                         (JsonPair "in_flight_since" (rtc:number (- $now 60))) (JsonPair "retry_at" (rtc:number 0))
                         (JsonPair "local_commit_pending" (JsonBool True)))))
        ($facts (rtc:read)))
   (nt:require a-received-answer-waiting-for-storage-is-not-a-provider-wait
     (and (== (rtc:field $facts "call") (JsonObject ((JsonPair "phase" (JsonString "recording")) (JsonPair "ageSeconds" (JsonNumber "60")))))
          (== (rtc:field $facts "turnPending") (JsonBool True)))))

!(let* (($_ (rtc:standing)) ($now (rtc:now))
        ($stale (- $now 31)) ($future (+ $now 1))
        ($stamps (map-atom ($stale $future) $stamp
                   (let $_ (rtc:control ((JsonPair "observed_at" (rtc:number $stamp)) (JsonPair "channel_ready" (JsonBool True))))
                     (rtc:field (rtc:read) "localChannelReady"))))
        ($_ (rtc:control ((JsonPair "observed_at" (rtc:number (- $now 1))) (JsonPair "channel_ready" (JsonBool False)))))
        ($false (rtc:field (rtc:read) "localChannelReady"))
        ($_ (fs:remove (rtc:path "modes/control-status.json")))
        ($missing (rtc:field (rtc:read) "localChannelReady")))
   (nt:require missing-stale-future-and-false-channels-are-distinct
     (and (== $stamps (JsonNull JsonNull)) (and (== $false (JsonBool False)) (== $missing JsonNull)))))

; The responder's scan publishes the inbox view (tests/unit/input_notice.metta); these read it.
(= (rtc:inbox $view)
   (rtc:control ((JsonPair "observed_at" (rtc:number (- (rtc:now) 1))) (JsonPair "channel_ready" (JsonBool True)) (JsonPair "operator_inbox" $view))))
!(let* (($_ (rtc:standing)) ($now (rtc:now))
        ($_ (rtc:inbox (JsonObject ((JsonPair "pending" (rtc:number 2)) (JsonPair "newestMessageAt" (rtc:number (- $now 10)))
                                    (JsonPair "oldestMessageAt" (rtc:number (- $now 80))) (JsonPair "observedAt" (rtc:number (- $now 1)))))))
        ($facts (rtc:read))
        ($inbox (rtc:field $facts "humanInbox")))
   (nt:require input-age-is-pending-processing-not-a-completed-answer
     (and (and (== (rtc:field $inbox "pending") (JsonNumber "2")) (== (rtc:field $inbox "newestAgeSeconds") (JsonNumber "10")))
          (and (and (== (rtc:field $inbox "oldestAgeSeconds") (JsonNumber "80")) (== (rtc:field $inbox "sampleAgeSeconds") (JsonNumber "1")))
               (== (rtc:field $facts "turnPending") (JsonBool True))))))

!(let* (($_ (rtc:standing)) ($absent (rtc:field (rtc:read) "humanInbox"))
        ($_ (rtc:inbox (JsonObject ((JsonPair "pending" (rtc:number 0)) (JsonPair "newestMessageAt" JsonNull)
                                    (JsonPair "oldestMessageAt" JsonNull) (JsonPair "observedAt" (rtc:number (- (rtc:now) 1)))))))
        ($empty (rtc:field (rtc:field (rtc:read) "humanInbox") "pending"))
        ; A failed, truncated or unfamiliar scan publishes no view.
        ($_ (rtc:inbox JsonNull))
        ($failed (rtc:field (rtc:read) "humanInbox")))
   (nt:require an-absent-inbox-is-unknown-and-a-complete-empty-scan-is-not-a-failed-one
     (and (== $absent JsonNull) (and (== $empty (JsonNumber "0")) (== $failed JsonNull)))))

(= (rtc:receipt-line $pairs) (json-stringify (JsonObject $pairs)))
!(let* (($_ (rtc:standing))
        ($returned (rtc:receipt-line ((JsonPair "command" (JsonString "CANARY_PRIVATE")) (JsonPair "result" (JsonString "CANARY_PRIVATE"))
                                      (JsonPair "disposition" (JsonString "returned")))))
        ($withheld (rtc:receipt-line ((JsonPair "commands" (JsonString "CANARY_PRIVATE")) (JsonPair "disposition" (JsonString "withheld"))
                                      (JsonPair "reason" (JsonString "{\"reason\":\"stale\"}")))))
        ($deferred (rtc:receipt-line ((JsonPair "commands" (JsonString "CANARY_PRIVATE")) (JsonPair "disposition" (JsonString "deferred"))
                                      (JsonPair "reason" (JsonString "CANARY_PRIVATE")))))
        ($lines (list:append (map-atom (list:range 0 20) $n $returned) ($withheld $deferred)))
        ($_ (rtc:write "receipts.jsonl" (str:concat (str:join "\n" $lines) "\n")))
        ($facts (rtc:read))
        ($counts (rtc:field $facts "commands")))
   (nt:require the-recent-receipt-window-counts-and-labels-without-reflecting-content
     (and (and (== (map-atom ("returned" "withheld" "deferred" "uncertain" "failed" "windowRecords") $key (rtc:field $counts $key))
                   ((JsonNumber "14") (JsonNumber "1") (JsonNumber "1") (JsonNumber "0") (JsonNumber "0") (JsonNumber "16")))
               (== (rtc:field $counts "reasons") (JsonArray ((JsonString "other") (JsonString "stale")))))
          (not (rtc:mentions (runtime:words $facts) "CANARY_PRIVATE")))))

!(let* (($_ (rtc:standing))
        ($_ (rtc:write "receipts.jsonl" "{\"command\": \"probe\", \"disposition\": \"exception\"}\n"))
        ($counts (rtc:field (rtc:read) "commands")))
   (nt:require a-recorded-command-exception-failed-and-is-not-uncertain
     (and (== (rtc:field $counts "failed") (JsonNumber "1")) (== (rtc:field $counts "uncertain") (JsonNumber "0")))))

; Reading is read-only: every file keeps its digest, no database appears, and
; with no native memory service the memory fact claims nothing about documents.
(= (rtc:digests) (map-atom ("health.json" "modes/control-status.json" "receipts.jsonl") $name
                   (if (fs:exists (rtc:path $name)) (str:sha256 (fs:read-text (rtc:path $name))) absent)))
(= (rtc:keys $object) (case $object (((JsonObject $pairs) (list:sort (map-atom $pairs $pair (case $pair (((JsonPair $key $value) $key)))))) ($other $other))))
!(let* (($_ (rtc:standing)) ($before (rtc:digests)) ($facts (rtc:read)) ($after (rtc:digests))
        ($memory (rtc:field $facts "memory"))
        ($databases (case (proc:run ("find" (rtc:home) "-name" "*.sqlite3") "/" (nt:environment (rtc:home)) 10000 65536)
                      (((proc:exited 0 $out $err) $out) ($other failed))))
        ($budget (rtc:field $facts "budgetStatus")))
   (nt:require reading-writes-nothing-creates-no-database-and-caps-no-volume
     (and (and (== $before $after) (== (rtc:field $facts "background") JsonNull))
          (and (and (== (rtc:keys $memory) ("backend" "supported")) (== (rtc:field $memory "supported") (JsonBool False)))
               (and (== $databases "") (and (== $budget (JsonString "no-volume-caps")) (not (preq:member? "budget" (rtc:keys $facts)))))))))

!(let* (($_ (rtc:standing))
        ($_ (rtc:write "health.json" (str:concat "{" (str:join "" (map-atom (list:range 0 70000) $n "x")))))
        ($facts (rtc:read)))
   (nt:require an-oversized-or-malformed-record-stays-unknown
     (and (== (rtc:field $facts "call") (JsonObject ((JsonPair "phase" (JsonString "unknown")))))
          (== (rtc:field $facts "turnPending") JsonNull))))

; Preparation says the facts once and keeps what was asked; a capture of any
; other text credits nothing it was shown, while the exact prepared text is
; credited; no capture adds an action, and the request stays active.
!(let* (($_ (tcf:start "capture"))
        ($_ (rtc:standing))
        ; cognition runs: the capture is not the stop's
        ($_ (rtc:write "lifecycle.json" "{\"schema\":1,\"state\":\"running\"}\n"))
        ($begun (turn:begin 1 "operator-event" "retained human request" "[\"101\"]"))
        ($actions (tcf:actions))
        ($prompt (state:prepare-context "after replaceable preparation" 32768))
        ($said (runtime:words (rtc:read)))
        ($once (and (not (== $said "")) (== (size-atom (str:split $said $prompt)) 2)))
        ($kept (rtc:mentions $prompt "retained human request"))
        ($altered (str:join "" (str:split $said $prompt)))
        ($inexact (turn:capture $altered 60))
        ($inexact-flag (turn:get "context-incomplete" none))
        ($_ (turn:put "phase" "preparing"))
        ($again (state:prepare-context "after replaceable preparation" 32768))
        ($exact (turn:capture $again 60))
        ($exact-flag (turn:get "context-incomplete" none))
        ($active (map-atom (filter-atom (tcf:call "request-rows" (all)) $row (== (index-atom $row 3) "active")) $row (index-atom $row 1))))
   (nt:require preparation-says-the-facts-once-and-only-the-exact-capture-is-credited
     (and (and (and (== $begun 1) $once) (and $kept (== ($inexact $exact) (1 1))))
          (and (and (== $inexact-flag 1) (== $exact-flag 0))
               (and (== (tcf:actions) $actions) (not (== $active ())))))))

; Without the observed strategy (a process of its own), the context passes as given.
!(let* (($root (nt:required-env "TEST_REPOSITORY"))
        ($argv ((path:join (nt:required-env "NATIVE_TEST_CORE") "cetta") "--lang" "petta" "--import-mode" "ancestor-walk"
                (path:join $root "tests/fixtures/upstream_prepare_guest.metta")))
        ($env (list:append (nt:environment (rtc:home)) (("METTACLAW_OBSERVED_STRATEGY" "0"))))
        ($out (case (proc:run $argv $root $env 60000 65536) (((proc:exited 0 $text $err) $text) ($failed (repr $failed))))))
   (nt:require the-upstream-profile-keeps-its-context
     (rtc:mentions $out "(PREPARED \"upstream context\")")))

; A reply cut at the output limit before anything usable is named as such in
; the runtime state, not as an unclassified failure.
!(nt:require output-limit-is-a-named-failure
   (and (== (rt:classify "output-limit") "output-limit") (== (rt:classify "emptyresponse") "unclassified-failure")))

; The health outcome, not the stop reason alone, distinguishes an answer
; that yielded no command from one with a usable prefix.
(= (rtc:limit-call $provider $outcome $failure $wait)
   (let* (($now (rtc:now))
          ($_ (rtc:health ((JsonPair "schema" (rtc:number 2)) (JsonPair "provider" (JsonString $provider))
                    (JsonPair "obligation_since" (rtc:number (- $now 20))) (JsonPair "in_flight_since" (rtc:number 0))
                    (JsonPair "retry_at" (rtc:number (+ $now $wait))) (JsonPair "last_outcome" (JsonString $outcome))
                    (JsonPair "last_failure_type" (JsonString $failure)) (JsonPair "last_failed_at" (rtc:number (- $now 2)))
                    (JsonPair "last_completed_at" (rtc:number (- $now 1)))))))
     (rtc:field (rtc:read) "call")))
(= (rtc:cut-notice? $call)
   (let $words (rt:call-words $call)
     (and (rtc:mentions $words "nothing in it ran")
          (not (rtc:mentions $words "complete commands ran")))))
!(let* (($_ (rtc:standing))
        ($_ (rtc:write "llm-completion.json" "{\"observed_at\":1999999999,\"finish_reason\":\"length\"}"))
        ($backoff (rtc:limit-call "local" "failed" "output-limit" 15))
        ($due (rtc:limit-call "local" "failed" "output-limit" 0))
        ($prefix (rtc:limit-call "local" "completed" "output-limit" 0))
        ($other (rtc:limit-call "local" "failed" "TimeoutError" 15))
        ($remote (rtc:limit-call "deepseek" "failed" "output-limit" 15))
        ($key (rtc:limit-call "openai" "failed" "output-limit" 15)) ($plan (rtc:limit-call "chatgpt" "failed" "output-limit" 0))
        ($_ (fs:remove (rtc:path "llm-completion.json")))
        ($missing (rtc:limit-call "local" "failed" "output-limit" 0))
        ($_ (nt:require a-recovered-or-unrelated-call-does-not-get-local-retry-advice
              (and (== (rtc:field $backoff "phase") (JsonString "backoff"))
              (and (== (rtc:field $due "phase") (JsonString "failed"))
              (and (== (rtc:field $prefix "phase") (JsonString "returned"))
              (and (rtc:mentions (rt:call-words $prefix) "cut off")
                   (== (map-atom ($prefix $other $remote) $one (rtc:cut-notice? $one)) (False False False)))))))))
   (nt:require local-output-limit-says-no-command-ran-and-suggests-a-smaller-step
     (nt:equal (map-atom ($backoff $due $missing $key $plan) $one (rtc:cut-notice? $one)) (True True True True True))))

!(let* (($_ (tcf:stop)) ($_ (nt:all-ran 16))) (println! UNIT_RUNTIME_CONTEXT_FACTS_OK))
