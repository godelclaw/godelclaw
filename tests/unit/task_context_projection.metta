; The steps the ledger gives, and the conversation made of them. Where a value
; was recorded (tests/fixtures/task_context_reference.metta) the ledger's rows
; equal it, on a store that took the same owner; elsewhere each property is
; checked on the conversation the agent reads.
!(import! &self ../task_context_fixture.metta)
!(import! &self (library lib_import))
!(import! &self ../../src/task_context_cetta.metta)
!(import! &self ../../src/task_context_views.metta)
!(import! &self ../../src/request_state_cetta.metta)
!(import! &self ../fixtures/task_context_reference.metta)

(= (tcp:get $view $key) (json-object-get $view $key))
(= (tcp:items $view $key) (task:items $view $key))
(= (tcp:text-of $value) (case $value (((JsonString $text) $text) ($not-text ""))))
(= (tcp:ids $items) (map-atom $items $item (task:string $item "id")))
(= (tcp:last $items) (index-atom $items (- (size-atom $items) 1)))
(= (tcp:mentions $text $needle) (case (str:find $text $needle) (((TextNotFound $missing) False) ($found True))))
(= (tcp:truthy $value)
   (case $value ((JsonNull False) ((JsonBool False) False) ((JsonBool false) False) ((JsonString "") False)
                 ((JsonArray ()) False) ((JsonObject ()) False) ($present True))))
(= (tcp:same-json $a $b) (== (state:encoded $a) (state:encoded $b)))
(= (tcp:owner-of $name) (case (collapse (match &self (tcr:owner $name $owner) $owner)) ((($owner) $owner) ($none none))))
(= (tcp:reference $name $n)
   (case (collapse (match &self (tcr:value $name $n $function $digest $bytes $text) ($digest $bytes $text)))
     (((($digest $bytes $text)) ($digest $bytes $text)) ($none none))))
; VALUE as the store encodes it is the Nth value Python computed in NAME.
(= (tcp:as-python $name $n $value)
   (let* (($text (state:encoded $value)) ($digest (str:sha256 $text)))
     (case (tcp:reference $name $n)
       ((none (let $_ (println! (TCP_NO_REFERENCE $name $n)) False))
        (($want $bytes $known)
          (if (== $digest $want) True
            (let $_ (println! (TCP_DIFFERS $name $n (str:byte-length $text) $bytes
                                (str:char-slice $text 0 (min 600 (str:char-length $text)))
                                (str:char-slice $known 0 (min 600 (str:char-length $known)))))
              False)))))))
(= (tcp:scenario $name) (tcf:fresh-owned $name (tcp:owner-of $name)))
; Every page of a step read SIZE characters at a time, joined, without the line
; each page begins with.
(= (tcp:read-all $id $from $size $length)
   (if (>= $from $length) ""
     (let* (($page (task:read $id $from $size)) ($body (str:join "\n\n" (cdr-atom (str:split "\n\n" $page)))))
       (str:concat $body (tcp:read-all $id (+ $from $size) $size $length)))))
; The conversation as it is sent: each message's role and text.
(= (tcp:base) (RoleContext (request:initial-messages "SYSTEM" "[now]") "COMMANDS" "" () "" ""))
(= (tcp:messages $request)
   (case (json-object-get (json-parse (request:render $request)) "messages")
     (((JsonArray $all) (map-atom $all $m ((tcp:text-of (tcp:get $m "role")) (tcp:text-of (tcp:get $m "content"))))) ($none ()))))
(= (tcp:conversation $capacity $focus)
   (let $request (task:render-context (tcp:base) $focus "continuation-tick" (repr $capacity) "model")
     (case $request (((ContextPreparationFailed $why) $request) ($made (tcp:messages $made))))))
(= (tcp:whole $messages) (str:join "\n" (map-atom $messages $m (index-atom $m 1))))
(= (tcp:count $text $needle) (- (size-atom (str:split $needle $text)) 1))

; Covered batches keep their source slots: the conversation and the family
; projection equal Python's.
!(let* (($name "covered_batches_match_reference_without_shifting_source_slots")
        ($_ (tcp:scenario $name))
        ($_ (map-atom (("input:a" 128) ("input:b" 146) ("input:c" 147)) $batch
              (let ($request $size) $batch
                (let* (($_ (tcf:accept-kind $request (str:concat $request " full body") "message"))
                       ($_ (tcf:link-inputs $request (tcf:inputs $size)))
                       ($_ (tcf:begin $request "operator-event" none "private" none)))
                  (tcf:note $request (str:concat "Retain progress for " $request) "[]")))))
        ($_ (tcf:turn (("read-file" "source")) ("a captured turn gives the ledger its owner") "input:c" True))
        ($root (str:concat "conversation:" (tcf:state-value "owner"))))
   (nt:require covered-batches-keep-their-source-slots
     (and (tcp:as-python $name 0 (task:projection $root "continuation-tick"))
          (tcp:as-python $name 1 (task:projection "input:c" "continuation-tick")))))

; The model's calibration file gives its ratio.
!(let* (($_ (tcf:fresh "calibration"))
        ($_ (fs:write (path:join (nt:required-env "HOME") "context-token-calibration.json")
                      "{\"fixture-model\": {\"bytes_per_token\": 4.0}}")))
   (nt:require the-models-calibration-gives-its-ratio (== (context:ratio "fixture-model") 4.0)))

; The projection keeps commands, results, corrections and null outcomes,
; exactly as Python projected them.
!(let* (($name "projection_retains_commands_results_corrections_and_null_outcomes")
        ($_ (tcp:scenario $name))
        ($_ (tcf:call-turn (("read-file" "source")) ("EARLY λ; not a compilation check")))
        ($_ (tcf:accept-kind "correction" "Retain the original qualification λ" "message"))
        ($_ (tcf:begin "correction" "operator-event" none "" "guide"))
        ($_ (tcf:turn (("help" "read-file")) ("correction retained") "correction" True))
        ($_ (tcf:call-turn (("read-file" "missing") ("read-file" "later")) (none))))
   (nt:require the-projection-keeps-commands-results-corrections-and-null-outcomes
     (tcp:as-python $name 0 (task:projection "correction" "peer-reply"))))

; A step is read as a turn of the conversation, between the standing text and
; how things stand now.
!(let* (($_ (tcf:fresh "text-focus"))
        ($_ (tcf:call-turn (("read-file" "source")) ("inspected evidence λ")))
        ($messages (tcp:conversation 32768 "guide")) ($count (size-atom $messages)))
   (nt:require a-step-is-read-as-a-turn-of-the-conversation
     (let ($role $came) (tcp:last $messages)
       (and (and (== (car-atom (car-atom $messages)) "system") (== (index-atom $messages (- $count 2)) ("assistant" "((read-file \"source\"))")))
            (and (== $role "user") (and (tcp:mentions $came "inspected evidence λ") (str:ends-with $came "\n\n[now]")))))))

; Unicode topic names and notes are kept.
!(let* (($_ (tcf:fresh "topics"))
        ($name "Café / PLN λ") ($notes "inspect the original source; correction preserved")
        ($_ (topic-select $name))
        ($_ (topic-note $notes))
        ($listed (json-parse (topics)))
        ($rows (filter-atom (task:items $listed "topics") $row (== (task:string $row "name") $name))))
   (nt:require unicode-topic-names-and-notes-are-kept
     (and (== (task:string $listed "active") $name)
          (and (== (map-atom $rows $row (state:encoded $row)) ((str:join "" ("{\"name\":\"" $name "\",\"revision\":1}"))))
               (== (topics:context) (str:join "" ("Your notes on " $name ":\n" $notes)))))))

; Compaction and a fresh read recover the exact unicode source.
!(let* (($name "compaction_and_fresh_process_recover_exact_unicode_source")
        ($_ (tcp:scenario $name))
        ($text (tcf:repeat "ž🙂 inspected source " 120))
        ($_ (tcf:call-turn (("read-file" "large")) ($text)))
        ($_ (tcf:call-turn (("read-file" "later") ("send" "unexecuted")) ("newest observation")))
        ($original (task:projection "guide" "continuation-tick"))
        ($identity (task:string (car-atom (tcp:items $original "transcript")) "id"))
        ($_ (task-note "Keep the source-inspection qualification" (tcf:encoded (tcf:strings ($identity)))))
        ($step (car-atom (tcp:items $original "transcript")))
        ($length (+ (str:char-length $text) (str:char-length "(read-file \"large\")\n")))
        ($recovered (tcp:read-all $identity 0 173 $length)))
   (nt:require paging-recovers-the-exact-unicode-source
     (and (tcp:as-python $name 0 $original)
          (and (== (task:read $identity 0 100000) (str:join "" ("(read-file \"large\")\n" $text)))
               (== $recovered (task:read $identity 0 100000))))))

; A long history is given as recorded.
!(let* (($name "long_history_fit_check_and_encoding_match_the_full_measure")
        ($_ (tcp:scenario $name))
        ($_ (map-atom (list:range 0 40) $i (tcf:call-turn (("read-file" (repr $i))) ((tcf:repeat (str:join "" ("λ result " (repr $i) " ")) 3000))))))
   (nt:require a-long-history-is-given-as-recorded
     (tcp:as-python $name 0 (task:projection "guide" "continuation-tick"))))

; task-history lists every step with its identity, task-read shows each whole,
; and steps with the same result stay distinct.
!(let* (($name "emitted_archive_commands_recover_distinct_occurrences_and_exact_budget")
        ($_ (tcp:scenario $name))
        ($text (tcf:repeat "same evidence λ🙂 " 300))
        ($_ (tcf:call-turn (("read-file" "first")) ($text)))
        ($_ (tcf:call-turn (("read-file" "second")) ($text)))
        ($_ (tcf:call-turn (("read-file" "correction")) ("corrected interpretation; originals retained")))
        ($view (task:projection "guide" "continuation-tick")) ($pairs (tcp:items $view "transcript"))
        ($ids (tcp:ids $pairs)) ($listed (task-history "guide" 0 0)))
   (nt:require every-earlier-step-can-be-listed-and-read-whole
     (and (and (tcp:as-python $name 0 $view) (== (size-atom $ids) (size-atom (unique-atom $ids))))
          (and (== (filter-atom $ids $id (not (tcp:mentions $listed $id))) ())
               (and (tcp:mentions $listed "(read-file \"second\")")
                    (== (map-atom $pairs $p (task-read (task:string $p "id")))
                        (map-atom $pairs $p (str:join "" ((turns:call $p) "\n" (task:string $p "result"))))))))))
; The whole conversation is listed from any step, and each page says how to go on.
!(nt:require a-page-of-earlier-steps-says-how-to-go-on
   (and (str:starts-with (task-history 0 2) "Steps 0 to 1 of 4; (task-history 2) goes on. (task-read \"id\") shows one whole.\n")
        (and (str:starts-with (task-history 2) "Steps 2 to 3 of 4. ") (== (task-history 9) "No steps from 9 on; there are 4."))))

; The idle view collapses only identical confirmed rest receipts.
(= (tcp:rest-pair $id $request $disposition $text)
   (json-parse (str:join "" ("{\"id\":\"" $id "\",\"request\":\"" $request "\",\"command\":[\"rest\",60],\"disposition\":\""
                             $disposition "\",\"result\":" (tcf:encoded (JsonString $text)) "}"))))
!(let* (($result "(RESTING budget-banked sleep-interval-seconds 60)")
        ($rendered (task:idle-pairs ((tcp:rest-pair "a" "guide" "returned" $result) (tcp:rest-pair "b" "guide" "returned" $result)
                                     (tcp:rest-pair "c" "other" "returned" $result) (tcp:rest-pair "d" "other" "not_run" "not run")))))
   (nt:require the-idle-view-collapses-only-identical-confirmed-rests
     (and (== (size-atom $rendered) 3)
          (and (and (== (state:encoded (tcp:get (car-atom $rendered) "count")) "2") (== (task:string (car-atom $rendered) "id") "a"))
               (and (== (state:encoded (tcp:get (car-atom $rendered) "ids")) "[\"a\",\"b\"]")
                    (and (== (task:string (index-atom $rendered 1) "request") "other")
                         (== (task:string (index-atom $rendered 2) "disposition") "not_run")))))))
; So do rests with the same note, as the record holds it; what a rest says of
; its work is always shown.
(= (tcp:noted-rest $id $words $result)
   (json-parse (str:join "" ("{\"id\":\"" $id "\",\"request\":\"guide\",\"command\":[\"rest\",60" $words "],\"disposition\":\"returned\",\"result\":"
                             (tcf:encoded (JsonString $result)) "}"))))
!(let* (($noted "(RESTING budget-banked sleep-interval-seconds 60 intent \"until \\\"noon\\\"\")") ($note ",\"until \\\"noon\\\"\"")
        ($told "(RESTING budget-banked sleep-interval-seconds 60 intent \"later\" helped \"care: yes\")") ($tells ",\"later\",\"care: yes\"")
        ($same (task:idle-pairs ((tcp:noted-rest "a" $note $noted) (tcp:noted-rest "b" $note $noted))))
        ($other (task:idle-pairs ((tcp:noted-rest "a" $note $noted) (tcp:noted-rest "b" $note "something else"))))
        ($shown (task:idle-pairs ((tcp:noted-rest "a" $tells $told) (tcp:noted-rest "b" $tells $told)))))
   (nt:require rests-with-the-same-note-collapse-but-not-what-they-say-of-the-work
     (and (== (size-atom $same) 1) (and (== (size-atom $other) 2) (== (size-atom $shown) 2)))))

(= (tcp:same-set $a $b)
   (and (== (size-atom $a) (size-atom $b)) (== (filter-atom $a $x (not (preq:member? $x $b))) ())))

; Somebody else's message joins the same conversation; nothing before it leaves.
!(let* (($_ (tcf:fresh "new-frame"))
        ($_ (map-atom (list:range 0 9) $i (tcf:call-turn (("read-file" (repr $i))) ((str:concat "A_FINDING_" (repr $i))))))
        ($before (tcp:conversation 400000 "guide"))
        ($_ (tcf:accept-kind "group-post" "[mail from claw; id=1] B_UNRELATED_INPUT" "notification"))
        ($_ (tcf:begin "group-post" "channel-event" "guide" "group" none))
        ($_ (tcf:turn (("help" "work")) ("B_RESULT") "group-post" True))
        ($after (tcp:conversation 400000 "group-post")) ($kept (- (size-atom $before) 1)))
   (nt:require another-message-joins-the-same-conversation
     (let* ((($role $came) (index-atom $after $kept)) ($closed ($role (str:concat $came "\n\n[now]"))))
       (and (== (list:take $kept $before) (list:take $kept $after)) (and (== $closed (tcp:last $before))
            (and (== (index-atom $after (+ $kept 1)) ("user" "[from claw, by mail]\nB_UNRELATED_INPUT"))
                 (and (== (index-atom $after (+ $kept 2)) ("assistant" "((help \"work\"))"))
                      (tcp:mentions (index-atom (index-atom $after (+ $kept 3)) 1) "B_RESULT"))))))))

; Working metadata does not grow with closed requests. Each is accepted,
; settled and addressed; their number does not matter to this property, and
; reading many rows in pages is the ledger page tests' concern.
(= (tcp:working $offset) (task:conversation-projection "guide" "tick" $offset 40000))
!(let* (($_ (tcf:fresh "closed-requests"))
        ($_ (tcf:accept-kind "wait" "OPEN_wait" "message"))
        ($_ (tcf:dispose "wait" "waiting-user" "set aside"))
        ($_ (tcf:accept-kind "later" "OPEN_later" "message"))
        ($_ (tcf:dispose "later" "defer" "set aside"))
        ($_ (tcf:accept-kind "handed-over" "OPEN_handed-over" "message"))
        ($_ (tcf:settle "handed-over"))
        ($before (tcp:working 4))
        ($closed (tcf:repeat "CLOSED_BODY" 100))
        ($_ (map-atom (list:range 0 100) $i
              (let $name (str:concat "closed-" (repr $i))
                (let* (($_ (tcf:accept-kind $name $closed "message")) ($_ (tcf:settle $name))) (tcf:dispose $name "addressed" "answered")))))
        ($after (tcp:working 104))
        ($rows (tcp:items $after "requests")))
   (nt:require working-metadata-does-not-grow-with-closed-requests
     (and (and (tcp:same-json (tcp:get $before "requests") (tcp:get $after "requests"))
               (tcp:same-set (tcp:ids $rows) ("guide" "wait" "later" "handed-over")))
          (and (not (tcp:mentions (state:encoded (tcp:get $after "requests")) "CLOSED_BODY"))
               (== (filter-atom $rows $row (or (not (== (tcp:get $row "content") JsonNull)) (not (== (tcp:get $row "retrieve") JsonNull)))) ())))))

; Processed operator notices can be addressed and leave the open work open.
(= (tcp:open-requests) (tcp:items (task:conversation-projection "guide" "continuation-tick" 0 40000) "requests"))
; A request's record: (record id kind checker status processed note content length digest).
(= (tcp:status $name) (index-atom (tcf:call "request-record" ($name 0)) 4))
(= (tcp:processed $name) (index-atom (tcf:call "request-record" ($name 0)) 5))
!(let* (($_ (tcf:fresh "notices"))
        ($finished ("input:finished-message" "input:finished-notification"))
        ($_ (tcf:accept-kind "input:finished-message" "input:finished-message" "message"))
        ($_ (tcf:accept-kind "input:finished-notification" "input:finished-notification" "notification"))
        ($_ (map-atom ("input:later" "input:follow-up" "input:deferred" "input:direct") $name (tcf:accept-kind $name $name "message")))
        ($settled (map-atom ("input:finished-message" "input:finished-notification" "input:follow-up") $name (tcf:settle $name)))
        ($deferred (tcf:dispose "input:deferred" "defer" "genuine later work"))
        ($answered (tcf:call "request-answered" ("input:direct" (tcf:rid))))
        ($direct-settled (tcp:processed "input:direct"))
        ($before (tcp:ids (tcp:open-requests)))
        ($receipts (map-atom $finished $name (turn:request-disposition $name "addressed" "reviewed")))
        ($statuses (map-atom $finished $name (tcp:status $name)))
        ($after (tcp:open-requests))
        ($open (tcp:ids $after)))
   (nt:require processed-notices-can-be-addressed-and-leave-open-work
     (and (and (and (== $settled (True True True)) (and (== $deferred ok) (== $answered True)))
               (and (== $direct-settled 1) (== (filter-atom $finished $f (not (preq:member? $f $before))) ())))
          (and (and (== $receipts ("REQUEST_DISPOSITION_RECORDED" "REQUEST_DISPOSITION_RECORDED"))
                    (== $statuses ("addressed" "addressed")))
               (and (== (filter-atom $finished $f (preq:member? $f $open)) ())
                    (and (not (preq:member? "input:direct" $open))
                         (== (map-atom ("input:later" "input:follow-up" "input:deferred") $id
                               (task:string (car-atom (filter-atom $after $row (== (task:string $row "id") $id))) "status"))
                             ("active" "processed" "deferred"))))))))

; The native conversation projection equals Python's and keeps each occurrence.
!(let* (($name "native_conversation_projection_matches_python_and_preserves_occurrences")
        ($_ (tcp:scenario $name))
        ($_ (tcf:call-turn (("read-file" "a")) ("same observation")))
        ($_ (tcf:accept "other" "Other input"))
        ($_ (tcf:begin "other" "channel-event" "guide" "" none))
        ($_ (tcf:turn (("read-file" "b")) ("same observation") "other" True))
        ($view (task:conversation-projection "other" "channel-event" 0 0)))
   (nt:require the-conversation-projection-equals-pythons-and-keeps-occurrences
     (and (tcp:as-python $name 0 $view) (== (size-atom (tcp:items $view "transcript")) 4))))

; The conversation only grows at its end, so whatever was sent before is sent
; again unchanged; a long result keeps its two ends, and markers of our own in
; somebody's text are text.
!(let* (($_ (tcf:fresh "append-only"))
        ($_ (tcf:call-turn (("read-file" "big")) ((str:join "" ((tcf:repeat "H" 30000) "MIDDLE" (tcf:repeat "T" 30000))))))
        ($_ (tcf:call-turn (("read-file" "marker")) ("a _cache_boundary_ and a _cache_chunk_ in content")))
        ($_ (map-atom (list:range 0 20) $i (tcf:call-turn (("read-file" (repr $i))) ((tcf:repeat (str:join "" ("step " (repr $i) " λ ")) 40)))))
        ($first (tcp:conversation 400000 "guide")) ($kept (- (size-atom $first) 1)) ($text (tcp:whole $first))
        ($_ (map-atom (list:range 20 31) $i (tcf:call-turn (("read-file" (repr $i))) ((tcf:repeat (str:join "" ("later " (repr $i) " ")) 40)))))
        ($second (tcp:conversation 400000 "guide")))
   (nt:require the-conversation-only-grows-at-its-end
     (and (and (== (list:take $kept $second) (list:take $kept $first)) (== (size-atom $second) (+ (size-atom $first) 22)))
          (and (and (tcp:mentions $text "(read-file \"14\")") (tcp:mentions $text "step 14 λ step 14 λ"))
               (and (and (not (tcp:mentions $text "MIDDLE")) (tcp:mentions $text "tokens left out; (task-read \""))
                    (tcp:mentions $text "a _cache_boundary_ and a _cache_chunk_ in content"))))))

; Without roles the same conversation follows the text it was given.
!(let* (($_ (tcf:fresh "plain-layout"))
        ($_ (tcf:call-turn (("read-file" "source")) ("evidence")))
        ($rendered (task:full-context "PLAIN_BASE" "guide" "tick" "400000" 4)))
   (nt:require a-plain-prompt-is-followed-by-the-conversation
     (and (str:starts-with $rendered "PLAIN_BASE\n\n") (and (tcp:mentions $rendered "((read-file \"source\"))") (tcp:mentions $rendered "evidence")))))

; An identical long result is said once and pointed to.
!(let* (($_ (tcf:fresh "same-result"))
        ($same (tcf:repeat "the same long file body " 100))
        ($_ (tcf:call-turn (("read-file" "a")) ($same)))
        ($_ (tcf:call-turn (("read-file" "b")) ("different")))
        ($_ (tcf:call-turn (("read-file" "a")) ($same)))
        ($text (tcp:whole (tcp:conversation 400000 "guide"))))
   (nt:require an-identical-result-is-said-once
     (and (== (tcp:count $text $same) 1) (tcp:mentions $text "(the same as (read-file \"a\") gave above)"))))

; An overflow cannot advance without a durable handoff.
!(let* (($_ (tcf:fresh "overflow"))
        ($_ (map-atom (list:range 0 60) $i (tcf:call-turn (("read-file" (repr $i))) ((tcf:repeat (str:join "" ("step " (repr $i) " ")) 200)))))
        ($rendered (task:render-context (tcp:base) "guide" "continuation-tick" "20000" "model")))
   (nt:require an-overflow-cannot-advance-without-a-durable-handoff
     (and (== $rendered (ContextPreparationFailed "context-compaction-required"))
          (and (== (tcf:call "meta-prefix" ("task_window:")) ()) (str:starts-with (task-history "guide" 0 1) "Steps 0 to 0 of 60; ")))))

; A legacy history keeps its numeric order and original identities.
!(let* (($name "legacy_history_keeps_numeric_order_and_original_identities")
        ($_ (tcp:scenario $name))
        ($_ (map-atom (list:range 0 13) $i
              (tcf:turn (("read-file" (repr $i))) ((str:concat "result " (repr $i))) "guide" (not (preq:member? $i (0 2 10)))))))
   (nt:require a-legacy-history-keeps-numeric-order-and-identities
     (tcp:as-python $name 0 (task:projection "guide" "continuation-tick"))))

; The full driver renders the native context into the protected request.
!(let* (($_ (tcf:fresh "full-driver"))
        ($_ (tcf:call-turn (("read-file" "source")) ("ORIGINAL_FINDING_RETAINED")))
        ($home (nt:required-env "HOME")) ($root (nt:required-env "TEST_REPOSITORY"))
        ($entry (path:join $home "driver.metta"))
        ($_ (fs:write $entry "!(println! (addition-protected-request \"native prompt\" 32768))\n!(println! (task-history \"guide\" \"0\" \"0\"))\n"))
        ($env (preq:append (nt:environment $home)
                (("METTACLAW_OBSERVED_STRATEGY" "1") ("METTACLAW_STRATEGY_PATH" (path:join $home "state"))
                 ("METTACLAW_INPUT_LEDGER_SOCKET" (tcf:socket)) ("METTACLAW_ENGINE_STATE_PATH" (path:join $home "engine"))
                 ("METTACLAW_CONTEXT_WINDOW_TOKENS" "100000") ("METTACLAW_HISTORY_PATH" (path:join $home "history"))
                 ("METTACLAW_MODEL_COMMENTARY" "1") ("METTACLAW_TELEGRAM_LOG_PATH" (path:join $home "updates.jsonl")))))
        ($ran (proc:run ((path:join (nt:required-env "NATIVE_TEST_CORE") "cetta") "--lang" "petta" "--import-mode" "ancestor-walk"
                         (path:join $root "cetta_bootstrap.metta") $entry) $root $env 60000 4194304))
        ($out (case $ran (((proc:exited 0 $stdout $stderr) (str:concat $stdout $stderr)) ($failed (repr $failed))))))
   (nt:require the-full-driver-renders-the-native-context
     (and (and (tcp:mentions $out "ORIGINAL_FINDING_RETAINED") (tcp:mentions $out "Steps 0 to "))
          (and (tcp:mentions $out "If there is no metta tool") (not (tcp:mentions $out "protected history crossed"))))))

!(let* (($_ (tcf:stop)) ($_ (nt:all-ran 21))) (println! UNIT_TASK_CONTEXT_PROJECTION_OK))
