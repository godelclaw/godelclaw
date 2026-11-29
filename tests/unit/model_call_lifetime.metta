; The model-call lifetime on the native ledger: claims and capacity, soft
; waits, recovery after a dead owner or a terminal request, retained evidence,
; its bounded view and one durable wake, compaction and internal calls, and a
; rejected public answer (src/native_lifetime_cetta.metta,
; src/model_receipts_cetta.metta, src/native_call_cetta.metta,
; src/process_identity_cetta.metta). This process owns every call; a dead
; owner is one whose birth stamp no longer matches.
!(import! &self ../task_context_fixture.metta)
!(import! &self ../../src/native_lifetime_cetta.metta)
!(import! &self ../../src/model_receipts_cetta.metta)
!(import! &self ../../src/native_call_cetta.metta)
!(import! &self ../../src/process_identity_cetta.metta)
!(import! &self (library list))
!(import! &self (library json))
!(import! &self (library str))
!(import! &self (library fs))
!(import! &self (library path))
!(import! &self (library proc))

; The LLM policy, as its file names it (reread at every call).
(= (mcl:policy $profile)
   (fs:write (nt:required-env "METTACLAW_LLM_POLICY_PATH") (str:concat "{\"profile\":" (str:concat (repr $profile) "}"))))
!(mcl:policy "upstream")

(= (mcl:now) (system:wall-time))
(= (mcl:changed $answer)
   (case $answer (((LedgerChanged $value) (or (== $value True) (== $value true))) ($other False))))
(= (mcl:true? $value) (or (== $value True) (== $value true)))
(= (mcl:false? $value) (or (== $value False) (== $value false)))
(= (mcl:field $row $index) (if (== (get-metatype $row) Expression) (if (> (size-atom $row) $index) (index-atom $row $index) none) none))
(= (mcl:first $rows) (if (== (get-metatype $rows) Expression) (if (== $rows ()) none (car-atom $rows)) none))

; A plan: an admitted call's metadata.
(= (mcl:metadata $id $epoch $cap $activity $lane $purpose)
   (json:parse (str:join "" ("{\"id\":" (repr $id) ",\"epoch\":" (repr $epoch) ",\"guard\":\"revision\",\"cap\":" (repr $cap)
                              ",\"activity\":" (repr $activity) ",\"lane\":" (repr $lane) ",\"purpose\":" (repr $purpose) "}"))))
(= (mcl:admit $fingerprint)
   (let* (($ticket (system:uuid4-hex)) ($answer (lp:admit $ticket "synthetic" 10 $fingerprint (mcl:now))))
     (case $answer (((LedgerAdmitted $id) $id) ($other (let $_ (println! (MCL_ADMISSION_REFUSED $answer)) ""))))))
(= (mcl:plan-as $activity $lane $purpose) (let $id (mcl:admit "") (mcl:metadata $id "session" 1024 $activity $lane $purpose)))
(= (mcl:plan) (mcl:plan-as "" "" "turn"))
(= (mcl:id $plan) (nl:field $plan "id" ""))

(= (mcl:claim $plan) (mcl:changed (nl:claim $plan (mcl:now))))
(= (mcl:submitted $plan $transport) (nl:submitted $plan $transport (mcl:now)))
(= (mcl:progress $plan $bytes $quiet $soft) (nl:progress $plan $bytes $quiet $soft (mcl:now)))
(= (mcl:settle-soft $plan $state $result $reason $soft) (mcl:changed (nl:settle $plan $state $result $reason $soft (mcl:now))))
(= (mcl:settle $plan $state $result $reason) (mcl:settle-soft $plan $state $result $reason 0))
(= (mcl:recover-at $time) (let $rid (tcf:rid) (lp:native "llm-recover" ($time $rid))))
(= (mcl:recover) (mcl:recover-at (mcl:now)))
; Recovery after the calls' 2 s grace has passed.
(= (mcl:recover-later $seconds) (mcl:recover-at (+ (mcl:now) $seconds)))
(= (mcl:records $kind) (ledger-client:call (tcf:socket) "llm-records" ($kind)))
(= (mcl:row-of $kind $id) (mcl:first (filter-atom (mcl:records $kind) $row (== (mcl:field $row 1) $id))))
(= (mcl:tokens) (mcl:field (lp:native "llm-requests" ()) 2))

; A dead owner: this process, claiming with a birth stamp that is not its own.
!(bind! &mcl-dead (new-state False))
!(match &self (= (lp:process-start $pid) $body) (add-atom &self (= (mcl:real-process-start $pid) $body)))
!(match &self (= (lp:process-start $pid) $body) (remove-atom &self (= (lp:process-start $pid) $body)))
(= (lp:process-start $pid) (if (get-state &mcl-dead) "gone" (mcl:real-process-start $pid)))
(= (mcl:claim-dead $plan)
   (let* (($_ (change-state! &mcl-dead True)) ($claimed (mcl:claim $plan)) ($_ (change-state! &mcl-dead False))) $claimed))

; The runtime-event spool beside the Telegram health file: its wakes, and
; whether it can be written.
(= (mcl:spool) (rtev:spool (rtev:health-path)))
(= (mcl:wakes) (rtev:names (mcl:spool)))
(= (mcl:clear-spool)
   (let* (($spool (mcl:spool)) ($_ (fs:make-directories $spool 448)))
     (map-atom (fs:entries $spool) $name (fs:remove (path:join $spool $name)))))
(= (mcl:spool-mode $mode) (let $spool (mcl:spool) (proc:run ("chmod" $mode $spool) "/" (nt:environment (nt:required-env "HOME")) 10000 4096)))
(= (mcl:repeat $text $count) (if (<= $count 0) () (cons-atom $text (mcl:repeat $text (- $count 1)))))

!(let* (($_ (tcf:start "soft-wait"))
        ($plan (mcl:plan)) ($first (mcl:claim $plan))
        ($_ (mcl:submitted $plan 3)) ($_ (mcl:progress $plan 10 100 1))
        ($other (mcl:plan)) ($blocked (mcl:claim $other))
        ($settled (mcl:settle $plan "completed" "evidence" JsonNull)) ($second (mcl:claim $other)))
   (nt:require a-soft-wait-does-not-allow-a-second-main-call (and (and $first (not $blocked)) (and $settled $second))))

; The soft wait (50 ms) has elapsed or not when the call settles, even
; between progress polls, and an elapsed wait a poll saw stays recorded.
(= (mcl:soft-after $elapsed-ms)
   (let* (($owner (call:owner inert-host (json:parse "{\"correlation\":\"soft-rule\",\"epoch\":\"session\",\"soft\":50}") "seal"))
          ($submitted 100000000000)
          ($_ (call:set-phase $owner (CallPhaseV1 submitted 3 $submitted () () JsonNull none)))
          ($soft (call:soft-elapsed $owner (+ $submitted (* $elapsed-ms 1000000))))
          ($_ (call:release $owner)))
     $soft))
(= (mcl:soft-case $elapsed-ms $observed)
   (let* (($plan (mcl:plan)) ($_ (mcl:claim $plan)) ($_ (mcl:submitted $plan 3))
          ($_ (if (== $observed 1) (mcl:progress $plan 0 0 1) done))
          ($soft (mcl:soft-after $elapsed-ms))
          ($settled (mcl:settle-soft $plan "completed" "reply" JsonNull $soft)))
     (if $settled (mcl:field (mcl:row-of "calls" (mcl:id $plan)) 10) settle-refused)))
!(let* (($_ (tcf:start "soft-between-polls"))
        ($recorded (map-atom ((20 0) (200 0) (20 1)) $pair (let ($ms $seen) $pair (mcl:soft-case $ms $seen)))))
   (nt:require an-elapsed-soft-wait-is-recorded-even-between-polls (== $recorded (0 1 1))))

!(let* (($_ (tcf:start "killed-sent"))
        ($plan (mcl:plan)) ($_ (mcl:claim-dead $plan)) ($_ (mcl:submitted $plan 3)) ($_ (mcl:recover))
        ($state (mcl:field (mcl:first (model-receipts:status)) 1))
        ($result (model-receipts:result (mcl:id $plan)))
        ($tokens (mcl:tokens))
        ($request (mcl:field (mcl:row-of "requests" (mcl:id $plan)) 4)))
   (nt:require a-killed-sent-call-is-uncertain-and-keeps-its-reservation
     (and (and (== $state "uncertain") (nt:contains $result "remote-outcome-unknown"))
          (and (== $tokens 10) (== $request "unknown")))))

!(let* (($_ (tcf:start "failed-submitted"))
        ($plan (mcl:plan)) ($claimed (mcl:claim $plan)) ($_ (mcl:submitted $plan 7))
        ($failed (mcl:changed (lp:fail (mcl:id $plan) True JsonNull JsonNull (mcl:now))))
        ($_ (mcl:recover-later 10))
        ($row (mcl:first (model-receipts:status)))
        ($request (mcl:row-of "requests" (mcl:id $plan)))
        ($next (mcl:claim (mcl:plan))))
   (nt:require a-failed-submitted-request-cannot-keep-a-live-lease
     (and (and (and $claimed $failed) (and (== (mcl:field $row 1) "uncertain") (== (mcl:field $row 7) "terminal-request-remote-outcome-unknown")))
          (and (and (== (mcl:field $request 4) "unknown") (== (mcl:field $request 8) "transport-unknown")) $next))))

!(let* (($_ (tcf:start "failed-unsubmitted"))
        ($plan (mcl:plan)) ($claimed (mcl:claim $plan))
        ($failed (mcl:changed (lp:fail (mcl:id $plan) False JsonNull JsonNull (mcl:now))))
        ($_ (mcl:recover-later 10))
        ($row (mcl:first (model-receipts:status))))
   (nt:require a-failed-unsubmitted-request-releases-its-claim-as-failed
     (and (and $claimed $failed) (and (== (mcl:field $row 1) "failed") (== (mcl:field $row 7) "request-failed-before-submission")))))

!(let* (($_ (tcf:start "completed-request"))
        ($plan (mcl:plan)) ($claimed (mcl:claim $plan)) ($_ (mcl:submitted $plan 9))
        ($completed (mcl:changed (lp:complete (mcl:id $plan) (json:parse "{\"output_tokens\":1}") "stop" (mcl:now))))
        ($_ (mcl:recover-later 10))
        ($state (mcl:field (mcl:first (model-receipts:status)) 1)))
   (nt:require a-completed-request-releases-its-lease-after-the-grace
     (and (and $claimed $completed) (== $state "completed"))))

; Capacity 2 with an interactive reserve of 1: one background call, then an
; interactive one; neither an unscoped call nor a second call of an active
; activity fits until that call settles.
!(let* (($_ (tcf:start "reserve"))
        ($first (mcl:claim (mcl:plan-as "long-work" "background" "turn")))
        ($second (mcl:claim (mcl:plan-as "more-work" "background" "turn")))
        ($reply-plan (mcl:plan-as "conversation" "interactive" "turn")) ($reply (mcl:claim $reply-plan))
        ($unscoped (mcl:claim (mcl:plan)))
        ($duplicate-plan (mcl:plan-as "conversation" "interactive" "turn")) ($duplicate (mcl:claim $duplicate-plan))
        ($settled (mcl:settle $reply-plan "completed" "owned reply" JsonNull))
        ($after (mcl:claim $duplicate-plan)))
   (nt:require scoped-calls-reserve-interactive-capacity
     (and (and (and $first (not $second)) (and $reply (not $unscoped))) (and (and (not $duplicate) $settled) $after))))

!(let* (($_ (tcf:start "transport-uncertainty"))
        ($_ (mcl:policy "managed"))
        ($id (mcl:admit "captured-request")) ($plan (mcl:metadata $id "session" 1024 "" "" "turn"))
        ($claimed (mcl:claim $plan)) ($_ (mcl:submitted $plan 3))
        ($settled (mcl:settle $plan "uncertain" JsonNull "transport-error"))
        ($fresh (mcl:admit "captured-request"))
        ($tokens (mcl:tokens))
        ($_ (mcl:policy "upstream")))
   (nt:require transport-uncertainty-does-not-block-a-fresh-request
     (and (and $claimed $settled) (and (and (not (== $fresh "")) (not (== $fresh $id))) (== $tokens 20)))))

!(let* (($fields ("0" "0" "0" "0" "0" "0" "0" "0" "0" "0" "0" "0" "0" "0" "0" "0" "0" "0" "process-birth"))
        ($zombie (process:birth-of-stat (str:join " " (cons-atom "42 (fix) ture)" (cons-atom "Z" $fields)))))
        ($sleeping (process:birth-of-stat (str:join " " (cons-atom "42 (fix) ture)" (cons-atom "S" $fields))))))
   (nt:require a-zombie-has-no-birth-stamp (and (== $zombie JsonNull) (== $sleeping "process-birth"))))

!(let* (($_ (tcf:start "late-reply"))
        ($plan (mcl:plan)) ($_ (mcl:claim $plan))
        ($late (mcl:settle $plan "late" "old evidence" "captured-authority-changed"))
        ($replaced (mcl:settle $plan "completed" "replacement" JsonNull))
        ($result (model-receipts:result (mcl:id $plan)))
        ($foreign (mcl:settle (mcl:metadata (mcl:id $plan) "other" 1024 "" "" "turn") "completed" "foreign" JsonNull)))
   (nt:require a-correlated-late-reply-is-retained-and-settles-once
     (and (and $late (not $replaced)) (and (nt:contains $result "old evidence") (not $foreign)))))

(= (mcl:settled-calls $count)
   (if (<= $count 0) True
     (let* (($plan (mcl:plan)) ($_ (mcl:claim $plan)) ($_ (mcl:settle $plan "completed" "fixture evidence" JsonNull)))
       (mcl:settled-calls (- $count 1)))))
!(let* (($_ (tcf:start "history"))
        ($_ (mcl:settled-calls 35))
        ($pending (mcl:plan)) ($_ (mcl:claim $pending))
        ($results (size-atom (mcl:records "results")))
        ($_ (mcl:recover-later 2592000))
        ($calls (size-atom (mcl:records "calls")))
        ($state (mcl:field (mcl:row-of "calls" (mcl:id $pending)) 7)))
   (nt:require terminal-history-survives-volume-and-age (and (== $results 35) (and (== $calls 36) (== $state "claimed")))))

; A missed wake is tried again; a sent one is never repeated, and the
; evidence stays listed.
!(let* (($_ (tcf:start "late-evidence")) ($_ (mcl:clear-spool))
        ($plan (mcl:plan)) ($_ (mcl:claim $plan))
        ($_ (mcl:settle $plan "late" (str:join "" (mcl:repeat "quoted evidence " 200)) JsonNull))
        ($raw (model-receipts:result (mcl:id $plan))) ($value (json:parse $raw))
        ($_ (mcl:spool-mode "500")) ($_ (model-receipts:notify)) ($_ (mcl:spool-mode "700"))
        ($missed (mcl:wakes))
        ($_ (model-receipts:notify)) ($_ (model-receipts:notify))
        ($woken (size-atom (mcl:wakes)))
        ($context (turn:lifetime-context))
        ($after (size-atom (mcl:wakes))))
   (nt:require late-evidence-has-a-bounded-view-and-one-durable-wake
     (and (and (<= (str:char-length $raw) 2400) (and (mcl:true? (lp:field $value "truncated" none)) (mcl:false? (lp:field $value "action_authority" none))))
          (and (and (== $missed ()) (== $woken 1)) (and (== $after 1) (nt:contains $context (mcl:id $plan)))))))

!(let* (($_ (tcf:start "dead-owner-wake")) ($_ (mcl:clear-spool))
        ($plan (mcl:plan)) ($_ (mcl:claim-dead $plan)) ($_ (mcl:submitted $plan 3))
        ($_ (model-receipts:notify)) ($_ (model-receipts:notify))
        ($wakes (mcl:wakes))
        ($text (if (== (size-atom $wakes) 1) (fs:read-text (path:join (mcl:spool) (car-atom $wakes))) "")))
   (nt:require a-call-interrupted-by-a-dead-owner-is-announced-once-as-uncertain
     (and (== (size-atom $wakes) 1) (and (nt:contains $text (mcl:id $plan)) (nt:contains $text "uncertain")))))

!(let* (($_ (tcf:start "compaction")) ($_ (mcl:clear-spool))
        ($plan (mcl:plan-as "" "" "compaction")) ($claimed (mcl:claim-dead $plan)) ($_ (mcl:submitted $plan 3)) ($_ (mcl:recover))
        ($status (model-receipts:status))
        ($context (turn:lifetime-context))
        ($receipt (json:parse (model-receipts:result (mcl:id $plan))))
        ($request (mcl:field (mcl:row-of "requests" (mcl:id $plan)) 4))
        ($_ (model-receipts:notify))
        ($wakes (mcl:wakes)))
   (nt:require a-compaction-call-is-durable-but-not-agent-evidence
     (and (and (and $claimed (== $status ())) (and (== (str:trim $context) "") (== $request "unknown")))
          (and (and (== (lp:field $receipt "state" none) "abandoned") (== (lp:field $receipt "purpose" none) "compaction"))
               (and (== (lp:field $receipt "result" none) JsonNull) (== $wakes ()))))))

(= (mcl:internal-calls $count $last)
   (if (<= $count 0) $last
     (let* (($internal (mcl:plan-as "" "" "coding")) ($claimed (mcl:claim $internal))
            ($_ (mcl:settle $internal "completed" "internal private output" JsonNull)))
       (if $claimed (mcl:internal-calls (- $count 1) $internal) unclaimed))))
!(let* (($_ (tcf:start "internal-at-limit"))
        ($turn (mcl:plan)) ($claimed (mcl:claim $turn)) ($_ (mcl:settle $turn "uncertain" JsonNull "fixture"))
        ($internal (mcl:internal-calls 15 none))
        ($ids (map-atom (model-receipts:status) $row (mcl:field $row 0)))
        ($turn-id (mcl:id $turn))
        ($context (turn:lifetime-context))
        ($result (if (== $internal unclaimed) "" (model-receipts:result (mcl:id $internal)))))
   (nt:require internal-calls-do-not-hide-old-turn-evidence-at-the-limit
     (and (and $claimed (not (== $internal unclaimed)))
          (and (== $ids ($turn-id)) (and (nt:contains $context $turn-id) (not (nt:contains $result "internal private output")))))))

!(let* (($_ (tcf:start "internal-active"))
        ($internal (mcl:plan-as "" "" "compaction")) ($claimed (mcl:claim $internal))
        ($blocked (mcl:claim (mcl:plan)))
        ($settled (mcl:settle $internal "completed" "handoff" JsonNull))
        ($after (mcl:claim (mcl:plan))))
   (nt:require internal-active-calls-still-own-admission (and (and $claimed (not $blocked)) (and $settled $after))))

; The rejected reply's public text is recovered page by page, never its
; reasoning; the notice clears once a reply is accepted.
(= (mcl:pages $id $offset $raws)
   (let* (($raw (model-receipts:result $id $offset)) ($value (json:parse $raw))
          ($next (lp:field $value "next_offset" JsonNull)) ($seen (list:append $raws ($raw))))
     (if (== (get-type $next) Number)
       (if (> $next $offset) (mcl:pages $id $next $seen) (cons-atom stalled $seen))
       $seen)))
(= (mcl:page-ok? $raw)
   (let $value (json:parse $raw)
     (and (and (<= (str:char-length $raw) 2400) (not (nt:contains $raw "PRIVATE_REASONING")))
          (and (mcl:false? (lp:field $value "action_authority" none)) (== (lp:field $value "representation" none) "assistant-text")))))
!(let* (($_ (tcf:start "rejected-answer"))
        ($id (mcl:admit "")) ($plan (mcl:metadata $id "session" 16384 "" "" "turn")) ($claimed (mcl:claim $plan))
        ($text (str:join "" (mcl:repeat "Recovered review λ " 700)))
        ($boundary (str:join "" ("{\"items\":[{\"kind\":\"message\",\"role\":\"assistant\",\"parts\":[{\"kind\":\"reasoning\",\"text\":\"PRIVATE_REASONING_MUST_NOT_APPEAR\"},{\"kind\":\"text\",\"text\":\"" $text "\"}]}]}")))
        ($_ (mcl:settle $plan "completed" $boundary JsonNull))
        ($rejected (mcl:changed (nl:command-output-rejected $plan "invalid-envelope" (mcl:now))))
        ($notice (turn:lifetime-context))
        ($pages (mcl:pages $id 0 ()))
        ($chunks (map-atom $pages $page (if (== $page stalled) "" (lp:field (json:parse $page) "result" ""))))
        ($good (filter-atom $pages $page (if (== $page stalled) False (mcl:page-ok? $page))))
        ($accepted (mcl:plan)) ($_ (mcl:claim $accepted)) ($_ (mcl:settle $accepted "completed" "accepted" JsonNull))
        ($cleared (turn:lifetime-context)))
   (nt:require a-rejected-public-answer-is-recoverable-and-its-notice-clears
     (and (and (and $claimed $rejected)
               (and (nt:contains $notice "PREVIOUS_COMMAND_OUTPUT_REJECTED") (and (nt:contains $notice $id) (nt:contains $notice "No commands"))))
          (and (and (> (size-atom $pages) 1) (== (size-atom $good) (size-atom $pages)))
               (and (== (str:join "" $chunks) $text) (not (nt:contains $cleared "PREVIOUS_COMMAND_OUTPUT_REJECTED")))))))

!(let* (($_ (tcf:stop)) ($_ (nt:all-ran 17))) (println! UNIT_MODEL_CALL_LIFETIME_OK))
