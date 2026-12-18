; Continuous history and durable handoffs (src/context_compaction.metta) on a
; world's native ledger and HTTP peer: guests build the task store with
; tests/task_context_fixture.metta and prepare the context; the peer is the
; compaction provider. The parent turn's health and completion records are
; fixtures that maintenance must leave as they are.

!(import! &self (library fs))
!(import! &self (library list))
!(import! &self (library math))
!(import! &self (library str))
!(import! &self (library system))
(= (ctx:base) "soul_cache_boundary_tools_cache_boundary_conversation_cache_boundary_now")
(= (ctx:health-fixture) "{\"fixture\":\"parent turn must remain unchanged\"}\n")
(= (ctx:completion-fixture) "{\"fixture\":\"parent completion must remain unchanged\"}\n")
(= (ctx:repo $world)
   (let (NativeProviderTestWorldV1 $root $sdk $core $directory $socket $base $peer $server $env-base $io_fixture) $world $root))
(= (ctx:socket $world)
   (let (NativeProviderTestWorldV1 $root $sdk $core $directory $socket $base $peer $server $env-base $io_fixture) $world $socket))
(= (ctx:prelude $world)
   (let $root (ctx:repo $world)
     (str:join "" ("!(import! &self " (preq:repr (nt:join $root "tests/task_context_fixture.metta")) ")\n"
                   "!(import! &self (library lib_import))\n!(import! &self (library list))\n"
                   "!(import! &self " (preq:repr (nt:join $root "src/context_compaction.metta")) ")\n"))))
(= (ctx:env $world $extra)
   (preq:append (("METTACLAW_LLM_COMPLETION_PATH" (nq:path $world "completion.json"))
                 ("METTACLAW_STRATEGY_PATH" (nq:path $world "state"))) $extra))
(= (ctx:guest $world $forms $extra)
   (nq:output (nq:guest $world "fixture-model" "petta" (str:join "" ((ctx:prelude $world) $forms)) (ctx:env $world $extra))))
; A guest whose work grows with its input, allowed TIMEOUT ms.
(= (ctx:guest-within $world $forms $extra $timeout)
   (nq:output (nq:guest-long $world "fixture-model" (str:join "" ((ctx:prelude $world) $forms)) (ctx:env $world $extra) $timeout)))
; A world for one claim: its ledger holds the task "guide", and the parent
; turn's records are in place.
(= (ctx:world $root $sdk $core $artifacts $fixture $name)
   (let* (($world (nq:world $root $sdk $core $artifacts $fixture $name))
          ($_ (fs:write (nq:path $world "health.json") (ctx:health-fixture)))
          ($_ (fs:write (nq:path $world "completion.json") (ctx:completion-fixture)))
          ($_ (ctx:guest $world (str:join "" ("!(tcf:accept \"guide\" \"Explain the API conditions; distinguish source inspection from compilation.\")\n"
                                               "!(tcf:begin \"guide\" \"operator-event\" none \"research\" none)\n")) ())))
     $world))
(= (ctx:parent-unchanged? $world)
   (and (== (fs:read-text (nq:path $world "health.json")) (ctx:health-fixture))
        (== (fs:read-text (nq:path $world "completion.json")) (ctx:completion-fixture))))
(= (ctx:reply $world $finish $content)
   (fs:write (nq:path $world "response.body")
     (preq:canonical (preq:object ((preq:pair "id" (preq:string "fixture"))
       (preq:pair "choices" (preq:array ((preq:object ((preq:pair "message" (preq:object ((preq:pair "role" (preq:string "assistant")) (preq:pair "content" (preq:string $content)))))
                                                      (preq:pair "finish_reason" (preq:string $finish)))))))
       (preq:pair "usage" (preq:object ((preq:pair "prompt_tokens" (preq:number "10")) (preq:pair "completion_tokens" (preq:number "2"))))))))))
; The store's owner and its meta records, read on the world's ledger.
(= (ctx:entry $entries $key)
   (let $found (filter-atom $entries $entry (case $entry ((($name $value) (== $name $key)) ($other-entry False))))
     (if (== $found ()) none (index-atom (car-atom $found) 1))))
(= (ctx:owner $world) (ctx:entry (ledger-client:call (ctx:socket $world) "state" ()) "owner"))
(= (ctx:root $world) (str:concat "conversation:" (ctx:owner $world)))
(= (ctx:meta $world $key) (ctx:entry (ledger-client:call (ctx:socket $world) "meta-prefix" ($key)) $key))
(= (ctx:meta-put $world $key $text) (ledger-client:call (ctx:socket $world) "meta-put" ($key $text (system:uuid4-hex))))
(= (ctx:checkpoint $world)
   (let $raw (ctx:meta $world (str:concat "task_window:" (ctx:root $world)))
     (if (== $raw none) none (preq:parse $raw))))
(= (ctx:checkpoint-number $world $key)
   (case (ctx:checkpoint $world) ((none -1) ($checkpoint (case (preq:get $checkpoint $key JsonNull) (((JsonNumber $n) (str:string->number $n)) ($not-number -1)))))))
(= (ctx:checkpoint-text $world $key)
   (case (ctx:checkpoint $world) ((none none) ($checkpoint (case (preq:get $checkpoint $key JsonNull) (((JsonString $s) $s) ($not-text none)))))))
(= (ctx:mentions $text $needle) (case (str:find $text $needle) (((TextNotFound $missing) False) ($found True))))
(= (ctx:count $text $needle) (- (size-atom (str:split $needle $text)) 1))
(= (ctx:repeat $text $n) (if (<= $n 0) "" (str:concat $text (ctx:repeat $text (- $n 1)))))
(= (ctx:tokens $text) (/ (str:byte-length $text) 2.5))

; N turns of findings on REQUEST, after the conversation's window record is
; in place, as a running continuity installation has it. Each turn costs about
; the same however long the history is, so the guard grows with the turns: it
; catches a hang, not a slow machine.
(= (ctx:populate-guard $count) (+ 30000 (* 1000 $count)))
(= (ctx:populate $world $count $request)
   (ctx:guest-within $world (str:join "" (
     "!(let* (($owner (tcf:owner)) ($key (str:concat \"task_window:conversation:\" $owner))\n"
     "        ($kept (tcf:call \"meta-prefix\" ($key))))\n"
     "   (if (== $kept ()) (tcf:call \"meta-put\" ($key \"{\\\"version\\\": 1, \\\"start\\\": 0, \\\"summary\\\": \\\"\\\"}\" (system:uuid4-hex))) ok))\n"
     "!(map-atom (list:range 0 " (repr $count) ") $n (tcf:turn ((\"read-file\" (repr $n))) ((tcf:repeat (str:join \"\" (\"FINDING_\" (repr $n) \" λ \")) 200)) "
     (preq:repr $request) " True))\n")) () (ctx:populate-guard $count)))
; The context prepared for FOCUS within CAPACITY tokens, or "WITHHELD: why".
(= (ctx:render $world $name $capacity $focus $extra)
   (let* (($out (nq:path $world (str:concat $name ".txt")))
          ($_ (ctx:guest $world (str:join "" (
                "!(let $result (context:prepare " (preq:repr (ctx:base)) " " (preq:repr $focus) " \"continuation-tick\" " (preq:repr (repr $capacity))
                " \"fixture-model\" 256 \"default\")\n"
                "   (case $result (((ContextPreparationFailed $why) (fs:write " (preq:repr $out) " (str:concat \"WITHHELD: \" $why)))\n"
                "                  ($text (fs:write " (preq:repr $out) " $text)))))\n")) $extra)))
     (if (fs:exists $out) (fs:read-text $out) "RENDER-ANSWERED-NOTHING")))
(= (ctx:render-default $world $name) (ctx:render $world $name 20000 "guide" ()))
; What a guest expression answers, printed as (RESULT value).
(= (ctx:value $world $expression) (ctx:guest $world (str:join "" ("!(println! (RESULT " $expression "))\n")) ()))
(= (ctx:history-total $world $request)
   (ctx:value $world (str:join "" ("(size-atom (task:items (task:projection " (preq:repr $request) " \"continuation-tick\") \"transcript\"))"))))
; The recent-window seed within CAPACITY for FOCUS, as the operator migration runs it.
(= (ctx:seed-recent $world $capacity $focus)
   (let $available (- (- $capacity (math:ceil (/ (str:byte-length (str:concat (ctx:base) "\n")) 2.5))) 128)
     (ctx:value $world (str:join "" ("(let $view (task:conversation-view " (preq:repr $focus) " \"continuation-tick\") (context:seed-recent $view " (repr $available) " 2.5))")))))
(= (ctx:publish $world $root $expected $start $summary $call $first $last $digest)
   (ctx:value $world (str:join "" ("(context:publish " (preq:repr $root) " " $expected " " (repr $start) " " (preq:repr $summary) " "
                                   (preq:repr $call) " " (preq:repr $first) " " (preq:repr $last) " " (preq:repr $digest) ")"))))

; A complete input whose middle fits survives preparation and a restart.
(= (ctx:input-middle $root $sdk $core $artifacts $fixture)
   (let* (($world (ctx:world $root $sdk $core $artifacts $fixture "compaction-input-middle"))
          ($marker "CENTRAL_CONSTRAINT: preserve the signed source occurrences")
          ($_ (ctx:guest $world (str:join "" (
                "!(tcf:accept-kind \"input:long\" (str:join \"\" ((tcf:repeat \"before ž\" 9000) " (preq:repr $marker) " (tcf:repeat \"after ž\" 9000))) \"message\")\n"
                "!(tcf:link-inputs \"input:long\" (\"original-occurrence\"))\n"
                "!(tcf:begin \"input:long\" \"operator-event\" none \"private\" none)\n")) ()))
          ($renders (map-atom ("first-input" "after-restart") $name (ctx:render $world $name 200000 "input:long" ())))
          ($_ (nt:require a-complete-input-middle-survives-preparation-and-a-restart
                (and (== (filter-atom $renders $text (not (and (and (not (ctx:mentions $text "WITHHELD:")) (ctx:mentions $text $marker))
                                                               (not (ctx:mentions $text "input excerpt"))))) ())
                     (and (== (nq:posts $world) 0) (ctx:parent-unchanged? $world)))))
          ($_ (nq:close $world)))
     True))

; The summary source holds the middle of a long input.
(= (ctx:summary-middle $root $sdk $core $artifacts $fixture)
   (let* (($world (ctx:world $root $sdk $core $artifacts $fixture "compaction-summary-middle"))
          ($marker "MIDDLE_DIRECTIVE: independently unfinished work survives")
          ($out (nq:path $world "complete-summary-source.txt"))
          ($_ (ctx:guest $world (str:join "" (
                "!(tcf:accept-kind \"input:source\" (str:join \"\" ((tcf:repeat \"left λ\" 8000) " (preq:repr $marker) " (tcf:repeat \"right λ\" 8000))) \"message\")\n"
                "!(tcf:begin \"input:source\" \"operator-event\" none \"private\" none)\n"
                "!(let $view (task:conversation-view \"input:source\" \"continuation-tick\") (fs:write " (preq:repr $out)
                " (context:summary-prompt \"\" (task:items $view \"transcript\") ())))\n")) ()))
          ($_ (nt:require the-summary-source-holds-the-middle-of-a-long-input
                (and (ctx:mentions (fs:read-text $out) $marker) (ctx:parent-unchanged? $world))))
          ($_ (nq:close $world)))
     True))

; A transport failure is no completed parent turn: the history stays unfolded.
(= (ctx:transport-failure $root $sdk $core $artifacts $fixture)
   (let* (($world (ctx:world $root $sdk $core $artifacts $fixture "compaction-transport"))
          ($_ (ctx:populate $world 25 "guide"))
          ($_ (fs:write (nq:path $world "status") "503"))
          ($result (ctx:render $world "view" 10000 "guide" ()))
          ($_ (nt:require a-transport-failure-is-no-completed-parent-turn
                (and (and (not (ctx:mentions $result "WITHHELD:")) (ctx:mentions $result "could not be summarized yet"))
                     (and (== (ctx:checkpoint-number $world "start") 0) (ctx:parent-unchanged? $world)))))
          ($_ (nq:close $world)))
     True))

; An escape-heavy input never makes an oversized success.
(= (ctx:escape-heavy $root $sdk $core $artifacts $fixture)
   (let* (($world (ctx:world $root $sdk $core $artifacts $fixture "compaction-escapes"))
          ($_ (ctx:guest $world (str:join "" ("!(tcf:accept \"escaped\" (tcf:repeat \"\\\\\" 35000))\n"
                                               "!(tcf:begin \"escaped\" \"operator-event\" none \"\" none)\n")) ()))
          ($result (ctx:render $world "view" 20000 "escaped" ()))
          ($_ (nt:require an-escape-heavy-input-never-makes-an-oversized-success
                (or (str:starts-with $result "WITHHELD:")
                    (and (<= (ctx:tokens $result) 20000) (ctx:mentions $result (ctx:repeat "\\" 35000))))))
          ($_ (nq:close $world)))
     True))

; A handoff source reuses an identical result and keeps every occurrence.
(= (ctx:identical-results $root $sdk $core $artifacts $fixture)
   (let* (($world (ctx:world $root $sdk $core $artifacts $fixture "compaction-identical"))
          ($body (ctx:repeat "IDENTICAL_SOURCE_BODY " 100))
          ($out (nq:path $world "handoff-source.txt"))
          ($ids-out (nq:path $world "pair-ids.txt"))
          ($_ (ctx:guest $world (str:join "" (
                "!(tcf:call-turn ((\"read-file\" \"a\")) ((tcf:repeat \"IDENTICAL_SOURCE_BODY \" 100)))\n"
                "!(tcf:call-turn ((\"read-file\" \"a\")) ((tcf:repeat \"IDENTICAL_SOURCE_BODY \" 100)))\n"
                "!(let $view (task:conversation-view \"guide\" \"continuation-tick\")\n"
                "   (let* (($_ (fs:write " (preq:repr $out) " (context:summary-prompt \"\" (task:items $view \"transcript\") ())))\n"
                "          ($pairs (task:items (task:conversation-projection \"guide\" \"continuation-tick\" 0 0) \"transcript\")))\n"
                "     (fs:write " (preq:repr $ids-out) " (str:join \"\\n\" (map-atom $pairs $pair (task:string $pair \"id\"))))))\n")) ()))
          ($prompt (fs:read-text $out))
          ($ids (str:split "\n" (fs:read-text $ids-out)))
          ($_ (nt:require a-handoff-source-reuses-an-identical-result-and-keeps-occurrences
                (and (and (== (ctx:count $prompt $body) 1) (ctx:mentions $prompt "(the same as "))
                     (and (> (size-atom $ids) 1) (== (filter-atom $ids $id (not (ctx:mentions $prompt $id))) ())))))
          ($_ (nq:close $world)))
     True))

; A stale publication cannot separate the summary from its cursor.
(= (ctx:stale-publication $root $sdk $core $artifacts $fixture)
   (let* (($world (ctx:world $root $sdk $core $artifacts $fixture "compaction-stale-publication"))
          ($_ (ctx:guest $world "!(tcf:owner)\n" ()))
          ($root-name (ctx:root $world))
          ($first (ctx:publish $world $root-name "none" 10 "GOOD" "c1" "first" "last" "digest"))
          ($second (ctx:publish $world $root-name "none" 20 "STALE" "c2" "x" "y" "z"))
          ($_ (nt:require a-stale-publication-cannot-separate-summary-and-cursor
                (and (and (ctx:mentions $first "ContextPublished") (ctx:mentions $second "context-checkpoint-changed"))
                     (and (and (== (ctx:checkpoint-number $world "start") 10) (== (ctx:checkpoint-text $world "summary") "GOOD"))
                          (and (== (ctx:checkpoint-text $world "call_id") "c1") (== (nq:posts $world) 0))))))
          ($_ (nq:close $world)))
     True))

; An invalid gap cannot hide history behind an empty summary.
(= (ctx:invalid-gaps $root $sdk $core $artifacts $fixture)
   (let* (($world (ctx:world $root $sdk $core $artifacts $fixture "compaction-invalid-gap"))
          ($_ (ctx:guest $world "!(tcf:call-turn ((\"read-file\" \"first\")) (\"UNSUMMARIZED_SOURCE_MUST_REMAIN_VISIBLE\"))\n" ()))
          ($key (str:concat "task_window:" (ctx:root $world)))
          ($rendered (map-atom ("null" "{\"from\": 0, \"until\": 1, \"status\": \"summarized\"}"
                                "{\"from\": 1, \"until\": 1, \"status\": \"not-summarized\"}"
                                "{\"from\": 0, \"until\": 43, \"status\": \"not-summarized\"}"
                                "{\"from\": 1, \"until\": 42, \"status\": \"not-summarized\"}"
                                "{\"from\": 0, \"until\": 41, \"status\": \"not-summarized\"}") $gap
                        (let $_ (ctx:meta-put $world $key (str:join "" ("{\"start\": 42, \"summary\": \"\", \"archive_gap\": " $gap "}")))
                          (ctx:render $world "view" 100000 "guide" ()))))
          ($_ (nt:require an-invalid-gap-cannot-hide-history-behind-an-empty-summary
                (and (and (== (size-atom $rendered) 6)
                          (== (filter-atom $rendered $text (not (and (not (ctx:mentions $text "WITHHELD:"))
                                (and (ctx:mentions $text "UNSUMMARIZED_SOURCE_MUST_REMAIN_VISIBLE") (not (ctx:mentions $text "are not covered by the summary")))))) ()))
                     (and (== (nq:posts $world) 0) (ctx:parent-unchanged? $world)))))
          ($_ (nq:close $world)))
     True))

; The recent migration refuses a newest record that cannot fit.
(= (ctx:oversized-newest $root $sdk $core $artifacts $fixture)
   (let* (($world (ctx:world $root $sdk $core $artifacts $fixture "compaction-oversized-newest"))
          ($_ (ctx:guest $world (str:join "" ("!(tcf:accept \"large\" (tcf:repeat \"λ\" 35000))\n"
                                               "!(tcf:begin \"large\" \"operator-event\" none \"\" none)\n")) ()))
          ($output (ctx:seed-recent $world 20000 "large"))
          ($_ (nt:require the-recent-migration-refuses-a-newest-record-that-cannot-fit
                (and (and (ctx:mentions $output "context-migration-window-exceeds-capacity") (== (ctx:checkpoint $world) none))
                     (and (== (nq:posts $world) 0) (ctx:parent-unchanged? $world)))))
          ($_ (nq:close $world)))
     True))

; An old numeric trim cursor does not hide unsummarized evidence.
(= (ctx:numeric-cursor $root $sdk $core $artifacts $fixture)
   (let* (($world (ctx:world $root $sdk $core $artifacts $fixture "compaction-numeric-cursor"))
          ($_ (ctx:guest $world "!(tcf:call-turn ((\"read-file\" \"first\")) (\"ORIGINAL_UNSUMMARIZED_FINDING\"))\n" ()))
          ($_ (ctx:meta-put $world (str:concat "task_window:" (ctx:root $world)) "42"))
          ($rendered (ctx:render $world "view" 100000 "guide" ()))
          ($_ (nt:require an-old-numeric-cursor-does-not-hide-unsummarized-evidence
                (and (and (ctx:mentions $rendered "ORIGINAL_UNSUMMARIZED_FINDING") (ctx:mentions $rendered "Explain the API conditions"))
                     (and (== (nq:posts $world) 0) (ctx:parent-unchanged? $world)))))
          ($_ (nq:close $world)))
     True))

; The requests the peer received: their bodies, messages and prompts.
(= (ctx:body $world $n) (nb:body $world $n))
(= (ctx:messages $body) (case (preq:get $body "messages" JsonNull) (((JsonArray $all) $all) ($no-messages ()))))
(= (ctx:message-text $message) (case (preq:get $message "content" JsonNull) (((JsonString $text) $text) ($no-text ""))))
(= (ctx:last-message $world $n) (let $messages (ctx:messages (ctx:body $world $n)) (if (== $messages ()) "" (ctx:message-text (index-atom $messages (- (size-atom $messages) 1))))))
(= (ctx:prompt $world $n) (str:join "\n" (map-atom (ctx:messages (ctx:body $world $n)) $message (ctx:message-text $message))))
(= (ctx:bodies $world) (map-atom (list:range 1 (+ (nq:posts $world) 1)) $i (ctx:body $world $i)))
(= (ctx:all-requests? $world $check)
   (== (filter-atom (list:range 1 (+ (nq:posts $world) 1)) $i (not (ctx:check $check (ctx:prompt $world $i)))) ()))
; What every maintenance request must hold.
(= (ctx:check within-maintenance-bound $prompt) (<= (ctx:tokens $prompt) 18000))
(= (ctx:check names-the-unsummarized-gap $prompt)
   (ctx:mentions $prompt "are not covered by the summary"))
; Guest answers, read from the guest's printed (RESULT value).
(= (ctx:result $output)
   (let $lines (filter-atom (str:split "\n" $output) $line (str:starts-with $line "(RESULT "))
     (if (== $lines ()) none (str:char-slice (car-atom $lines) 8 (- (str:char-length (car-atom $lines)) 1)))))
(= (ctx:number $output) (case (ctx:result $output) ((none -1) ($text (str:string->number $text)))))
(= (ctx:history $world $request) (ctx:number (ctx:history-total $world $request)))
(= (ctx:pair-ids $world $request)
   (case (ctx:result (ctx:value $world (str:join "" ("(str:join \",\" (map-atom (task:items (task:conversation-projection " (preq:repr $request)
                        " \"continuation-tick\" 0 0) \"transcript\") $pair (task:string $pair \"id\")))"))))
     ((none ()) ($text (str:split "," (str:char-slice $text 1 (- (str:char-length $text) 1)))))))
(= (ctx:read-result $world $id)
   (ctx:result (ctx:value $world (str:join "" ("(json-stringify (JsonString (task:read " (preq:repr $id) " 0 8192)))")))))
(= (ctx:failures $world) (ledger-client:call (ctx:socket $world) "meta-prefix" ("context_failure:")))
(= (ctx:clear-failures $world)
   (map-atom (ctx:failures $world) $entry
     (let ($key $raw) $entry (ctx:meta-put $world $key "{\"digest\": \"\", \"reason\": \"cleared\", \"streak\": 0, \"retry_at\": 0}"))))
(= (ctx:json-number $object $key) (case (preq:get $object $key JsonNull) (((JsonNumber $n) (str:string->number $n)) ($not-number -1))))
(= (ctx:call-states-completed? $world) (== (filter-atom (nq:call-states $world) $state (not (== $state "completed"))) ()))

; Bootstrap batches and a restart carry the handoff and the original ids.
(= (ctx:bootstrap $root $sdk $core $artifacts $fixture)
   (let* (($world (ctx:world $root $sdk $core $artifacts $fixture "compaction-bootstrap"))
          ($_ (ctx:populate $world 60 "guide"))
          ($ids (ctx:pair-ids $world "guide"))
          ($_ (ctx:reply $world "stop" "HANDOFF_ONE: preserve findings and unfinished guide task."))
          ($rendered (ctx:render-default $world "view"))
          ($first-start (ctx:checkpoint-number $world "start"))
          ($first-source (ctx:checkpoint-text $world "first_source")) ($last-source (ctx:checkpoint-text $world "last_source"))
          ($_ (nt:require bootstrap-batches-carry-the-handoff-and-original-ids
                (and (and (and (not (ctx:mentions $rendered "WITHHELD:")) (ctx:mentions $rendered "HANDOFF_ONE"))
                          (and (> $first-start 0) (and (preq:member? $first-source $ids) (preq:member? $last-source $ids))))
                     (and (and (and (ctx:mentions (ctx:last-message $world 1) (car-atom $ids)) (not (== (ctx:checkpoint-text $world "call_id") "")))
                               (and (== (nq:posts $world) 1) (ctx:mentions $rendered "could not be summarized yet")))
                          (and (and (ctx:all-requests? $world within-maintenance-bound)
                                    (not (ctx:mentions (ctx:last-message $world 1) "HANDOFF_ONE")))
                               (and (ctx:call-states-completed? $world) (ctx:parent-unchanged? $world)))))))
          ; A new, unrelated input and a fresh evaluator keep the earlier handoff,
          ; the next summary is written from it, and what neither holds is named.
          ($_ (ctx:guest $world (str:join "" ("!(tcf:accept \"other\" \"OTHER_TASK_CONSTRAINT: do not abandon the guide task\")\n"
                                               "!(tcf:begin \"other\" \"channel-event\" \"guide\" \"\" none)\n")) ()))
          ($_ (ctx:populate $world 40 "other"))
          ($before (nq:posts $world))
          ($_ (ctx:reply $world "stop" "HANDOFF_TWO: includes HANDOFF_ONE and the new task."))
          ($second (ctx:render $world "second" 20000 "other" ()))
          ($_ (nt:require a-restart-carries-the-earlier-handoff
                (and (and (and (not (ctx:mentions $second "WITHHELD:")) (ctx:mentions $second "HANDOFF_TWO"))
                          (and (ctx:mentions (ctx:last-message $world (+ $before 1)) "HANDOFF_ONE")
                               (ctx:mentions $second (str:join "" ("Steps " (repr (ctx:checkpoint-number $world "start")) " to ")))))
                     (and (and (> (ctx:checkpoint-number $world "start") $first-start) (== (ctx:history $world "guide") 60))
                          (and (ctx:mentions (ctx:read-result $world (index-atom $ids 1)) "FINDING_0") (ctx:parent-unchanged? $world))))))
          ($_ (nq:close $world)))
     True))

; An incomplete or empty handoff never advances the frontier.
(= (ctx:incomplete-handoff $root $sdk $core $artifacts $fixture)
   (let* (($world (ctx:world $root $sdk $core $artifacts $fixture "compaction-incomplete-handoff"))
          ($_ (ctx:populate $world 25 "guide"))
          ($outcomes (map-atom (("length" "partial handoff") ("stop" "  ")) $case
                       (let ($finish $text) $case
                         (let* (($_ (ctx:clear-failures $world)) ($_ (ctx:reply $world $finish $text))
                                ($result (ctx:render $world $finish 10000 "guide" ())))
                           (and (and (not (ctx:mentions $result "WITHHELD:")) (ctx:mentions $result "could not be summarized yet"))
                                (and (and (== (ctx:checkpoint-number $world "start") 0) (== (ctx:checkpoint-text $world "summary") ""))
                                     (and (== (ctx:history $world "guide") 25) (ctx:parent-unchanged? $world))))))))
          ($_ (nt:require an-incomplete-or-empty-handoff-never-advances-the-frontier (== $outcomes (True True))))
          ($_ (nq:close $world)))
     True))

; A failure the ledger does not take is remembered all the same: the next turn
; waits like after any other, and pays for no further attempt.
(= (ctx:unwritten-failure $root $sdk $core $artifacts $fixture)
   (let* (($world (ctx:world $root $sdk $core $artifacts $fixture "compaction-unwritten"))
          ($_ (ctx:populate $world 25 "guide"))
          ($_ (fs:write (nq:path $world "status") "503"))
          ($asks (str:join "" ("!(let $result (context:prepare " (preq:repr (ctx:base)) " \"guide\" \"continuation-tick\" \"10000\" \"fixture-model\" 256 \"default\")\n"
                               "   (fs:append " (preq:repr (nq:path $world "unwritten.txt")) " (case $result (((ContextPreparationFailed $why) (str:concat \"WITHHELD: \" $why)) ($text $text)))))\n")))
          ($_ (ctx:guest $world (str:join "" (
                "!(match &self (= (state:ledger $verb $arguments) $body) (let $_ (remove-atom &self (= (state:ledger $verb $arguments) $body)) (add-atom &self (= (ctx:ledger $verb $arguments) $body))))\n"
                "(= (state:ledger $verb $arguments) (if (== $verb \"meta-put\") (if (str:starts-with (car-atom $arguments) \"context_failure:\") (Error state:ledger refused) (ctx:ledger $verb $arguments)) (ctx:ledger $verb $arguments)))\n"
                $asks $asks)) ()))
          ($shown (fs:read-text (nq:path $world "unwritten.txt")))
          ($_ (nt:require a-failure-the-ledger-did-not-take-is-paid-for-once
                (and (== (size-atom (str:split "could not be summarized yet" $shown)) 3) (and (== (nq:posts $world) 1) (== (ctx:failures $world) ())))))
          ($_ (nq:close $world)))
     True))

; A received transient failure waits for its retry time, then recovers.
(= (ctx:transient $root $sdk $core $artifacts $fixture)
   (let* (($world (ctx:world $root $sdk $core $artifacts $fixture "compaction-transient"))
          ($_ (ctx:populate $world 25 "guide"))
          ($_ (fs:write (nq:path $world "status") "503"))
          ($_ (fs:write (nq:path $world "retry-after") "120"))
          ($began (system:wall-time))
          ($first (ctx:render $world "view" 10000 "guide" ()))
          ($first-posts (nq:posts $world))
          ($failures (ctx:failures $world))
          (($key $raw) (if (== (size-atom $failures) 1) (car-atom $failures) ("" "{}")))
          ($failure (preq:parse $raw))
          ($second (ctx:render $world "still-waiting" 10000 "guide" ()))
          ($second-posts (nq:posts $world))
          ($_ (ctx:meta-put $world $key (preq:canonical (preq:put $failure "retry_at" (preq:number (repr (- (system:wall-time) 1)))))))
          ($_ (fs:remove (nq:path $world "retry-after")))
          ($_ (fs:write (nq:path $world "status") "200"))
          ($_ (ctx:reply $world "stop" "RECOVERED_HANDOFF with original findings."))
          ($third (ctx:render $world "recovered" 10000 "guide" ()))
          ($_ (nt:require a-transient-failure-waits-for-its-retry-then-recovers
                (and (and (and (ctx:mentions $first "could not be summarized yet") (== $first-posts 1))
                          (and (== (size-atom $failures) 1) (>= (ctx:json-number $failure "retry_at") (+ $began 120))))
                     (and (and (ctx:mentions $second "could not be summarized yet") (== $second-posts 1))
                          (and (and (ctx:mentions $third "RECOVERED_HANDOFF") (== (nq:posts $world) 2))
                               (and (> (ctx:checkpoint-number $world "start") 0) (ctx:parent-unchanged? $world)))))))
          ($_ (nq:close $world)))
     True))

; The internal handoff is no public commentary turn.
(= (ctx:private-handoff $root $sdk $core $artifacts $fixture)
   (let* (($world (ctx:world $root $sdk $core $artifacts $fixture "compaction-private-handoff"))
          ($worklog (nq:path $world "public"))
          ($_ (pw:transact $worklog "on" "" JsonNull))
          ($_ (ctx:populate $world 25 "guide"))
          ($_ (ctx:reply $world "stop" "PRIVATE_HANDOFF: retain the task evidence."))
          ($result (ctx:render $world "view" 10000 "guide"
                     (("METTACLAW_MODEL_COMMENTARY" "1") ("METTACLAW_PUBLIC_WORK_DIR" $worklog) ("METTACLAW_PUBLIC_WORK_LIB" ""))))
          ($_ (nt:require the-internal-handoff-is-no-public-commentary-turn
                (and (and (not (ctx:mentions $result "WITHHELD:")) (ctx:mentions $result "PRIVATE_HANDOFF"))
                     (and (== (cm:notes $worklog) ()) (ctx:parent-unchanged? $world)))))
          ($_ (nq:close $world)))
     True))

; Topic notes are budgeted once, before compaction.
(= (ctx:topic-notes $root $sdk $core $artifacts $fixture)
   (let* (($world (ctx:world $root $sdk $core $artifacts $fixture "compaction-topic-notes"))
          ($_ (ctx:populate $world 12 "guide"))
          ($_ (ctx:guest $world (str:join "" ("!(import! &self " (preq:repr (nt:join (ctx:repo $world) "src/task_context_cetta.metta")) ")\n"
                                               "!(topic-select \"topic\")\n"
                                               "!(topic-note (str:join \"\" (\"TOPIC_NOTE_START:\" (tcf:repeat \"t\" 25000) \":TOPIC_NOTE_END\")))\n")) ()))
          ($_ (ctx:reply $world "stop" "HANDOFF_WITH_TOPIC: preserve findings."))
          ($result (ctx:render $world "view" 20000 "guide" ()))
          ($_ (nt:require topic-notes-are-budgeted-once-before-compaction
                (and (and (and (not (ctx:mentions $result "WITHHELD:")) (ctx:mentions $result "HANDOFF_WITH_TOPIC"))
                          (and (== (ctx:count $result "TOPIC_NOTE_START:") 1) (> (nq:posts $world) 0)))
                     (and (<= (ctx:tokens $result) 20000) (ctx:parent-unchanged? $world)))))
          ($_ (nq:close $world)))
     True))

; Failed maintenance acknowledges nothing and never repeats paid work; an
; older source stays addressable.
(= (ctx:failed-maintenance $root $sdk $core $artifacts $fixture)
   (let* (($world (ctx:world $root $sdk $core $artifacts $fixture "compaction-failed-maintenance"))
          ($_ (ctx:populate $world 25 "guide"))
          ($_ (ctx:reply $world "length" "(nop)"))
          ($processed (ledger-client:call (ctx:socket $world) "request-get" ("guide" head)))
          ($first (ctx:render $world "view" 10000 "guide" ()))
          ($first-posts (nq:posts $world))
          ($second (ctx:render $world "retry" 10000 "guide" ()))
          ($ids (ctx:pair-ids $world "guide"))
          ($_ (nt:require failed-maintenance-acknowledges-nothing-and-repeats-no-paid-work
                (and (and (and (ctx:mentions $first "could not be summarized yet") (not (ctx:mentions $first "WITHHELD")))
                          (and (== $first-posts 1) (ctx:mentions $second "could not be summarized yet")))
                     (and (and (== (nq:posts $world) 1) (== (ctx:checkpoint-number $world "start") 0))
                          (and (== (ledger-client:call (ctx:socket $world) "request-get" ("guide" head)) $processed)
                               (and (ctx:mentions (ctx:read-result $world (index-atom $ids 1)) "FINDING_0") (ctx:parent-unchanged? $world)))))))
          ($_ (nq:close $world)))
     True))

; Trouble that lasts costs few attempts, however many steps the agent goes on
; with meanwhile, and though its room is a little different in each: the next one
; waits as long again as the trouble has lasted and takes half as much, and what
; the agent sees is cut where it was.
(= (ctx:goes-on $world $n)
   (ctx:guest $world (str:join "" ("!(tcf:turn ((\"read-file\" \"later-" (repr $n) "\")) ((tcf:repeat \"LATER_" (repr $n) " λ \" 200)) \"guide\" True)\n")) ()))
(= (ctx:gap $view) (let* (($after (str:split "Steps 0 to " $view))) (if (< (size-atom $after) 2) "" (car-atom (str:split " could not be summarized yet" (index-atom $after 1))))))
(= (ctx:trouble $world) (let (($key $raw)) (ctx:failures $world) (Trouble $key (preq:parse $raw))))
(= (ctx:set-trouble $world $fields)
   (let* (((Trouble $key $record) (ctx:trouble $world))
          ($new (foldl-atom $fields $record $all $field (let ($name $value) $field (preq:put $all $name (preq:number (repr $value)))))))
     (ctx:meta-put $world $key (preq:canonical $new))))
(= (ctx:lasting-trouble $root $sdk $core $artifacts $fixture)
   (let* (($world (ctx:world $root $sdk $core $artifacts $fixture "compaction-lasting-trouble"))
          ($_ (ctx:populate $world 40 "guide"))
          ($_ (ctx:reply $world "length" "(nop)"))
          ($views (map-atom (0 1 2 3) $n
             (let* (($view (ctx:render $world (str:concat "view-" (repr $n)) (- 10000 $n) "guide" ())) ($_ (ctx:goes-on $world $n))) $view)))
          ($cuts (unique-atom (map-atom $views $view (ctx:gap $view))))
          ($posts (nq:posts $world)) ($now (system:wall-time))
          ($_ (nt:require four-steps-in-trouble-cost-one-attempt-and-the-cut-stays
                (and (== $posts 1) (and (== (size-atom $cuts) 1) (!= (car-atom $cuts) "")))))
          ; The time has come, after a thousand seconds of trouble.
          ($_ (ctx:set-trouble $world (("retry_at" (- $now 1)) ("first_at" (- $now 1000)))))
          ($again (ctx:render $world "again" 10000 "guide" ()))
          ((Trouble $_ $record) (ctx:trouble $world))
          ($first-size (str:byte-length (fs:read-text (nq:path $world "request-1.body")))) ($second-size (str:byte-length (fs:read-text (nq:path $world "request-2.body"))))
          ($_ (nt:require the-next-attempt-takes-half-and-waits-as-long-again
                (and (and (== (nq:posts $world) 2) (< $second-size (* 0.7 $first-size)))
                     (and (== (ctx:json-number $record "streak") 2) (>= (- (ctx:json-number $record "retry_at") $now) 1000)))))
          ($_ (ctx:set-trouble $world (("retry_at" (- $now 1)))))
          ($_ (ctx:reply $world "stop" "RECOVERED_HANDOFF with original findings."))
          ($recovered (ctx:render $world "recovered" 10000 "guide" ()))
          ((Trouble $_ $closed) (ctx:trouble $world))
          ($_ (nt:require a-summary-ends-the-trouble
                (and (ctx:mentions $recovered "RECOVERED_HANDOFF") (and (== (ctx:json-number $closed "streak") 0) (> (ctx:checkpoint-number $world "start") 0)))))
          ($_ (nq:close $world)))
     True))

; A legacy backlog starts without provider work: 10,000 retained
; occurrences proposed in one turn, with no saved checkpoint.
(= (ctx:legacy-backlog $root $sdk $core $artifacts $fixture)
   (let* (($world (ctx:world $root $sdk $core $artifacts $fixture "compaction-legacy-backlog"))
          ($_ (ctx:guest $world (str:join "" (
                "!(tcf:call \"task-proposal\" (0 \"guide\" (tcf:encoded (tcf:commands (map-atom (list:range 0 10000) $i (\"read-file\" (str:concat \"legacy-\" (repr $i))))))\n"
                "                             \"not run; reconsider\" (tcf:rid)))\n")) ()))
          ($windows (ledger-client:call (ctx:socket $world) "meta-prefix" ("task_window:")))
          ($result (ctx:render $world "view" 10000 "guide" ()))
          ($_ (nt:require a-legacy-backlog-starts-without-provider-work
                (and (and (and (== $windows ()) (not (ctx:mentions $result "WITHHELD")))
                          (and (ctx:mentions $result "are not covered by the summary") (== (nq:posts $world) 0)))
                     (and (and (<= (ctx:tokens $result) 10000) (== (ctx:history $world "guide") 10000)) (ctx:parent-unchanged? $world)))))
          ($_ (nq:close $world)))
     True))

; An explicit recent migration keeps the paid prefix and refuses a stale
; publication; a second seed is refused; the rendered window names the steps
; no summary covers.
(= (ctx:explicit-migration $root $sdk $core $artifacts $fixture)
   (let* (($world (ctx:world $root $sdk $core $artifacts $fixture "compaction-explicit-migration"))
          ($_ (ctx:populate $world 60 "guide"))
          ($ids (ctx:pair-ids $world "guide"))
          ($root-name (ctx:root $world))
          ($old-raw (str:join "" ("{\"version\": 1, \"start\": 3, \"summary\": \"PAID_PREFIX: retain earlier findings.\", \"call_id\": \"paid-call\", \"first_source\": \""
                                  (car-atom $ids) "\", \"last_source\": \"" (index-atom $ids 2) "\", \"source_digest\": \"paid-digest\"}")))
          ($_ (ctx:meta-put $world (str:concat "task_window:" $root-name) $old-raw))
          ($seeded (ctx:seed-recent $world 20000 "guide"))
          ($checkpoint (ctx:checkpoint $world))
          ($start (ctx:checkpoint-number $world "start"))
          ($stale (ctx:publish $world $root-name (preq:repr $old-raw) 4 "OBSOLETE" "stale-call" "x" "y" "z"))
          ($after-stale (ctx:checkpoint $world))
          ($again (ctx:seed-recent $world 20000 "guide"))
          ($after-again (ctx:checkpoint $world))
          ($rendered (ctx:render-default $world "view"))
          ($_ (nt:require an-explicit-migration-keeps-the-paid-prefix-and-refuses-stale-publication
                (and (and (and (ctx:mentions $seeded "ContextPublished") (> $start 3))
                          (and (== (preq:canonical (preq:get $checkpoint "archive_gap" JsonNull))
                                   (str:join "" ("{\"from\":3,\"status\":\"not-summarized\",\"until\":" (repr $start) "}")))
                               (== (map-atom ("summary" "call_id" "first_source" "last_source" "source_digest") $key (preq:get $checkpoint $key JsonNull))
                                   (map-atom ("PAID_PREFIX: retain earlier findings." "paid-call" (car-atom $ids) (index-atom $ids 2) "paid-digest") $want (preq:string $want)))))
                     (and (and (and (ctx:mentions $stale "context-checkpoint-changed") (== (preq:canonical $after-stale) (preq:canonical $checkpoint)))
                               (and (ctx:mentions $again "context-migration-already-seeded") (== (preq:canonical $after-again) (preq:canonical $checkpoint))))
                          (and (and (and (not (ctx:mentions $rendered "WITHHELD:")) (ctx:mentions $rendered "PAID_PREFIX"))
                                    (ctx:mentions $rendered (str:join "" ("Steps 3 to " (repr $start) " are not covered by the summary; (task-history 3) lists them."))))
                               (and (and (<= (ctx:tokens $rendered) 20000) (== (nq:posts $world) 0))
                                    (and (== (ctx:history $world "guide") 60) (ctx:parent-unchanged? $world))))))))
          ($_ (nq:close $world)))
     True))

; An empty seed holds no model-authored handoff, and its gap survives a
; later summary.
(= (ctx:empty-seed $root $sdk $core $artifacts $fixture)
   (let* (($world (ctx:world $root $sdk $core $artifacts $fixture "compaction-empty-seed"))
          ($_ (ctx:populate $world 60 "guide"))
          ($seeded (ctx:seed-recent $world 20000 "guide"))
          ($checkpoint (ctx:checkpoint $world))
          ($gap (preq:get $checkpoint "archive_gap" JsonNull))
          ($rendered (ctx:render-default $world "view"))
          ($seed-posts (nq:posts $world))
          ($_ (ctx:populate $world 40 "guide"))
          ($_ (ctx:reply $world "stop" "RECENT_HANDOFF: summarizes only the subsequent source records."))
          ($later (ctx:render-default $world "after-migration"))
          ($_ (nt:require an-empty-seed-holds-no-model-authored-handoff-and-its-gap-survives
                (and (and (and (ctx:mentions $seeded "ContextPublished") (== (preq:get $checkpoint "summary" JsonNull) (preq:string "")))
                          (and (== (ctx:json-number $gap "from") 0) (== (ctx:json-number $gap "until") (ctx:json-number $checkpoint "start"))))
                     (and (and (and (not (ctx:mentions $rendered "WITHHELD:")) (ctx:mentions $rendered "are not covered by the summary"))
                               (and (not (ctx:mentions $rendered "in your own summary")) (and (<= (ctx:tokens $rendered) 20000) (== $seed-posts 0))))
                          (and (and (and (not (ctx:mentions $later "WITHHELD:")) (ctx:mentions $later "RECENT_HANDOFF"))
                                    (and (ctx:mentions $later "are not covered by the summary")
                                         (== (preq:canonical (preq:get (ctx:checkpoint $world) "archive_gap" JsonNull)) (preq:canonical $gap))))
                               (and (and (> (ctx:checkpoint-number $world "start") (ctx:json-number $gap "until")) (> (nq:posts $world) 0))
                                    (and (and (ctx:all-requests? $world names-the-unsummarized-gap)
                                              (not (== (ctx:checkpoint-text $world "call_id") "")))
                                         (and (== (ctx:history $world "guide") 100) (ctx:parent-unchanged? $world)))))))))
          ($_ (nq:close $world)))
     True))

; A provider that rejects the request's size asks for a repair, which folds
; history only while the checkpoint advances: each rejection is followed by
; one paid handoff, preparing again without a rejection repeats none, and
; when nothing older is left to fold no request is sent.
(= (ctx:strategy) (("METTACLAW_OBSERVED_STRATEGY" "1")))
(= (ctx:send $world $text)
   (nq:output (nq:guest $world "fixture-model" "petta"
     (str:join "" ("!(println! (RESULT (llm:command \"fixture-model\" 256 \"default\" " (preq:repr $text) ")))\n")) (ctx:env $world (ctx:strategy)))))
(= (ctx:source-count $world)
   (ctx:number (ctx:guest $world "!(println! (RESULT (size-atom (task:items (task:conversation-view \"guide\" \"continuation-tick\") \"transcript\"))))\n" (ctx:strategy))))
(= (ctx:repair-requested? $world)
   (== (preq:get (preq:get (preq:parse (fs:read-text (nq:path $world "health.json"))) "provider_rejection" JsonNull) "repair" JsonNull) (preq:string "requested")))
(= (ctx:repair-loop $world $turn $limit $count $rendered $bodies)
   (if (>= $turn $limit) (RepairDidNotTerminate $bodies)
     (let* (($_ (fs:write (nq:path $world "status") "400"))
            ($_ (fs:write (nq:path $world "response.body") "{\"error\":{\"code\":\"context_length_exceeded\",\"message\":\"Context too long\"}}"))
            ($_ (ctx:send $world $rendered))
            ($body (preq:canonical (ctx:body $world (nq:posts $world))))
            ($requested (ctx:repair-requested? $world))
            ($before (ctx:checkpoint-number $world "start")) ($calls (nq:posts $world))
            ($_ (fs:write (nq:path $world "status") "200"))
            ($_ (ctx:reply $world "stop" "HANDOFF retained findings"))
            ($next (ctx:render $world (str:concat "repair-" (repr $turn)) 200000 "guide" (ctx:strategy))))
       (if (<= $count 1)
         (let* (($noted (ctx:mentions $next "no-older-history-to-fold"))
                ($_ (ctx:send $world $rendered)))
           (RepairEnded (and $requested (and $noted (== (nq:posts $world) $calls))) (cons-atom $body $bodies)))
         (let* (($advanced (> (ctx:checkpoint-number $world "start") $before))
                ($paid-once (== (nq:posts $world) (+ $calls 1)))
                ($remaining (ctx:source-count $world))
                ($_ (ctx:render $world "same-checkpoint" 200000 "guide" (ctx:strategy)))
                ($no-repeat (== (nq:posts $world) (+ $calls 1))))
           (if (and (and $requested $advanced) (and (and $paid-once (< $remaining $count)) $no-repeat))
             (ctx:repair-loop $world (+ $turn 1) $limit $remaining $next (cons-atom $body $bodies))
             (RepairStepFailed $turn $requested $advanced $paid-once $remaining $count $no-repeat)))))))
(= (ctx:size-rejection $root $sdk $core $artifacts $fixture)
   (let* (($world (ctx:world $root $sdk $core $artifacts $fixture "compaction-size-rejection"))
          ($_ (ctx:populate $world 8 "guide"))
          ($initial (ctx:render $world "initial" 200000 "guide" (ctx:strategy)))
          ($count (ctx:source-count $world))
          ($outcome (ctx:repair-loop $world 0 $count $count $initial ()))
          ($_ (nt:require a-size-rejection-repairs-only-while-the-checkpoint-advances
                (case $outcome
                  (((RepairEnded $ended $sent) (and $ended (and (> (size-atom $sent) 2) (== (size-atom (unique-atom $sent)) (size-atom $sent)))))
                   ($not-ended False)))))
          ($_ (nq:close $world)))
     True))

; The commentary contract applies before the protected history and before
; admission: in a turn begun as the loop begins one, the prepared request
; carries the history and the one tool, the reply's commands are the turn's
; answer, and its commentary is the public note.
(= (ctx:commentary-contract $root $sdk $core $artifacts $fixture)
   (let* (($world (ctx:world $root $sdk $core $artifacts $fixture "compaction-commentary-contract"))
          ($worklog (nq:path $world "public"))
          ($_ (pw:transact $worklog "on" "" JsonNull))
          ($_ (ctx:guest $world "!(tcf:call-turn ((\"read-file\" \"source\")) (\"PROTECTED_NATIVE_HISTORY\"))\n" ()))
          ($_ (ctx:reply $world "stop" "{\"commentary\": \"Checked the retained evidence.\", \"commands\": \"((nop))\"}"))
          ($out (nq:output (nq:guest $world "fixture-model" "petta"
                  (str:join "" ("!(import! &self " (preq:repr (nt:join (ctx:repo $world) "cetta_bootstrap.metta")) ")\n"
                    "!(initMemory)\n!(configure commchannel telegram)\n"
                    "!(println! (BEGUN (addition-strategy-begin 1 \"continuation-tick\" \"\")))\n"
                    "!(println! (FOCUS (turn:focus-request \"guide\")))\n"
                    "!(let $prepared (addition-protected-request (commentary:prompt (commentary:legacy-batch-clause)) 256)\n"
                    "   (println! (RESULT (addition-model-call \"fixture-model\" 256 \"default\" $prepared 1))))\n"
                    "!(println! (SUCCESS (health:turn-succeeded)))\n"))
                  (ctx:env $world (("METTACLAW_OBSERVED_STRATEGY" "1") ("METTACLAW_CONTEXT_WINDOW_TOKENS" "100000")
                    ("METTACLAW_MODEL_COMMENTARY" "1") ("METTACLAW_PUBLIC_WORK_DIR" $worklog) ("METTACLAW_PUBLIC_WORK_LIB" "")
                    ("METTACLAW_HISTORY_PATH" (nq:path $world "history")) ("METTACLAW_TELEGRAM_LOG_PATH" (nq:path $world "updates.jsonl")))))))
          ($wire (if (> (nq:posts $world) 0) (preq:canonical (ctx:body $world 1)) ""))
          ($_ (nt:require the-commentary-contract-applies-before-protected-history-and-admission
                (and (and (and (ctx:mentions $out "(RESULT ") (ctx:mentions $out "(nop)")) (and (ctx:mentions $out "(SUCCESS 1)") (== (nq:posts $world) 1)))
                     (and (and (ctx:mentions $wire "PROTECTED_NATIVE_HISTORY") (ctx:mentions $wire "Use the metta tool exactly once"))
                          (and (== (preq:get (preq:get (car-atom (case (preq:get (ctx:body $world 1) "tools" JsonNull) (((JsonArray $tools) $tools) ($no-tools (JsonNull))))) "function" JsonNull) "name" JsonNull)
                                   (preq:string "metta"))
                               (== (cm:notes $worklog) ("Checked the retained evidence.")))))))
          ($_ (nq:close $world)))
     True))

; A conversation read the ledger leaves uncertain fails the turn's preparation
; closed, once: one withheld report, one read with its session retries, no
; model call; and a consumer that backtracks runs the turn request once.
(= (ctx:uncertain-conversation $root $sdk $core $artifacts $fixture)
   (let* (($stub (nt:join $root "tests/fixtures/uncertain_conversation_ledger.metta"))
          ($world (nq:world-at $root $sdk $core $artifacts $fixture "compaction-uncertain-conversation" $stub "ucl:configuration"))
          ($_ (fs:write (nq:path $world "health.json") (ctx:health-fixture)))
          ($_ (fs:write (nq:path $world "completion.json") (ctx:completion-fixture)))
          ($_ (ctx:guest $world (str:join "" ("!(tcf:accept-kind \"guide\" \"Check ledger resilience\" \"message\")\n"
                                              "!(tcf:begin \"guide\" \"operator-event\" none \"private\" none)\n")) ()))
          ($bootstrap (preq:repr (nt:join (ctx:repo $world) "cetta_bootstrap.metta")))
          ($history (nq:path $world "history")) ($updates (nq:path $world "updates.jsonl"))
          ($loop-mode (nq:path $world "loop-mode.json")) ($working (nq:path $world "working-set.json"))
          ($result (nq:guest $world "fixture-model" "petta"
                     (str:join "" ("!(import! &self " $bootstrap ")\n"
                       "!(initMemory)\n!(configure commchannel telegram)\n"
                       "!(println! (BEGUN (addition-strategy-begin 1 \"continuation-tick\" \"\")))\n"
                       "!(println! (FOCUS (turn:focus-request \"guide\")))\n"
                       "!(let* (($periphery (process-periphery (initLoop)))\n"
                       "        ($request (turnRequest $periphery (NEW_ACTIVITY: \"Check ledger resilience\")))\n"
                       "        ($send (addition-protected-request (coding-request-prompt $request) (maxOutputToken)))\n"
                       "        ($_ (addition-request-observation $send))\n"
                       "        ($rmode (policy-reasoning (loop-active-policy $periphery) (reasoningMode)))\n"
                       "        ($respi (addition-model-call (LLM) (maxOutputToken) $rmode $send (policy-idle-wait (loop-active-policy $periphery)))))\n"
                       "   (println! (TURN_OUTCOME $send $respi)))\n"
                       "!(println! (BACKTRACK_CHECK (collapse (let* (($periphery (initialPeriphery))\n"
                       "                                             ($req (turnRequest $periphery (NEW_ACTIVITY: \"backtrack\")))\n"
                       "                                             ($_ (println! BACKTRACK_OBS_RAN))\n"
                       "                                             ($_ (empty)))\n"
                       "                                        $req))))\n"))
                     (ctx:env $world (("METTACLAW_OBSERVED_STRATEGY" "1") ("METTACLAW_CONTEXT_WINDOW_TOKENS" "100000")
                                      ("METTACLAW_HISTORY_PATH" $history) ("METTACLAW_TELEGRAM_LOG_PATH" $updates)
                                      ("METTACLAW_LOOP_MODE_PATH" $loop-mode) ("METTACLAW_WORKING_SET_PATH" $working)))))
          (($out $err) (case $result (((NativeTestGuestResultV1 $elapsed (proc:exited 0 $o $e)) ($o $e)) ($other ((repr $other) "")))))
          ($reads-file (nq:path $world "conversation-reads"))
          ($reads (if (fs:exists $reads-file) (ctx:count (fs:read-text $reads-file) "x\n") 0))
          ($_ (nt:require an-uncertain-conversation-read-fails-the-preparation-closed-once
                (and (and (ctx:mentions $out "(TURN_OUTCOME (ContextPreparationFailed \"context-conversation-read-failed\")")
                          (== (ctx:count $err "preparation withheld: context-conversation-read-failed") 1))
                     (and (and (== $reads 3) (== (nq:posts $world) 0))
                          (and (ctx:mentions $out "(BACKTRACK_CHECK ())") (== (ctx:count $out "BACKTRACK_OBS_RAN") 1))))))
          ($_ (nq:close $world)))
     True))

; A handoff is asked for as a stream on every protocol, though it is never
; shown: an unstreamed one sends no byte until it is whole, so a long one
; outlasts the first-byte wait and the window is cut afresh each turn.
(= (ctx:streamed-handoff $root $sdk $core $artifacts $fixture $model $protocol)
   (let* (($world (ctx:world $root $sdk $core $artifacts $fixture (str:concat "compaction-stream-" $protocol)))
          ($_ (fs:write (nq:path $world "response.body") (nq:long-sse $protocol)))
          ($out (nq:output (nq:guest $world $model "petta"
                  (str:join "" ((ctx:prelude $world) "!(println! (HANDOFF (context:ask " (preq:repr $model) " 4096 \"high\" \"SOURCE_RECORDS fixture\")))\n"))
                  (ctx:env $world (("METTACLAW_LLM_STREAM" "1") ("METTACLAW_STREAM_DIR" (nq:path $world "display")))))))
          ($_ (nt:require a-handoff-is-streamed-on-every-protocol
                (and (and (ctx:mentions $out "(HANDOFF (ContextSummary \"(nop)\"") (== (nq:posts $world) 1))
                     (nt:equal (preq:field (nq:request-body $world) "stream") (JsonBool True)))))
          ($_ (nt:require a-streamed-handoff-is-not-shown (not (nt:contains (nq:display $world) "weighing the fixture"))))
          ($_ (nq:close $world)))
     True))

; The summary is asked for as the next message of the conversation: the request
; begins with all that the last turn's request began with, tools included. An
; answer that is no summary is asked for once more, from the record alone.
(= (ctx:inside-turns $world $name $capacities)
   (ctx:guest $world (str:join "" (
     "!(tools:begin \"deepseek:fixture\")\n"
     "(= (base) (RoleContext (request:initial-messages \"STANDING\" \"[now]\\nFriday.\") \"COMMANDS\" \"\" () \"\" \"\"))\n"
     (str:join "" (map-atom $capacities $capacity (str:join "" (
       "!(let $made (context:prepare (base) \"guide\" \"continuation-tick\" " (preq:repr (repr $capacity)) " \"fixture-model\" 256 \"default\")\n"
       "   (fs:write " (preq:repr (nq:path $world (str:join "" ($name "-" (repr $capacity) ".txt")))) " (case $made (((ContextPreparationFailed $why) (str:concat \"WITHHELD: \" $why)) ($text $text)))))\n")))))) ()))
(= (ctx:inside-messages $text) (case (preq:get (preq:parse $text) "messages" JsonNull) (((JsonArray $items) $items) ($none ()))))
(= (ctx:inside-question $root $sdk $core $artifacts $fixture)
   (let* (($world (ctx:world $root $sdk $core $artifacts $fixture "compaction-inside"))
          ($_ (ctx:populate $world 40 "guide"))
          ($_ (ctx:reply $world "stop" "{\"kind\": \"godelclaw-handoff-v1\", \"summary\": \"HANDOFF_INSIDE\", \"claims\": []}"))
          ($out (ctx:inside-turns $world "turn" (400000 57500)))
          ($before (ctx:inside-messages (fs:read-text (nq:path $world "turn-400000.txt")))) ($after (fs:read-text (nq:path $world "turn-57500.txt")))
          ($asked (ctx:body $world 1)) ($messages (ctx:messages $asked)) ($question (ctx:message-text (last $messages)))
          ($n (- (size-atom $before) 1))
          ; A number in the question is the one task-history goes by: the entry of
          ; that number is the step itself, and its neighbour's is not.
          ($numbered (ctx:value $world (str:join "" (
             "(let* (($view (task:conversation-view \"guide\" \"continuation-tick\")) ($offset (task:checkpoint-number $view \"offset\"))"
             "       ($call (turns:call (index-atom (task:items $view \"transcript\") 3))))"
             "  (Numbered (map-atom (3 4) $step (> (size-atom (str:split $call (task-history (+ $offset $step) 1))) 1))))"))))
          ($_ (nt:require a-step-is-numbered-as-task-history-numbers-it (== (ctx:count $numbered "(Numbered (true false))") 1)))
          ($_ (nt:require the-summary-is-asked-for-as-the-next-message
                (and (and (== (nq:posts $world) 1) (== (preq:canonical (JsonArray (list:take $n $messages))) (preq:canonical (JsonArray (list:take $n $before)))))
                     (and (and (!= (preq:get $asked "tools" JsonNull) JsonNull) (str:starts-with $question "[now]\nThis conversation is nearly as long as you can see at once."))
                          (and (ctx:mentions $after "HANDOFF_INSIDE") (ctx:parent-unchanged? $world))))))
          ($_ (nq:close $world))
          ($other (ctx:world $root $sdk $core $artifacts $fixture "compaction-inside-refused"))
          ($_ (ctx:populate $other 40 "guide"))
          ($_ (ctx:reply $other "stop" "I would rather go on with the work."))
          ($refused (fs:read-text (nq:path $other "response.body")))
          ($_ (ctx:reply $other "stop" "{\"kind\": \"godelclaw-handoff-v1\", \"summary\": \"HANDOFF_FROM_THE_RECORD\", \"claims\": []}"))
          ($_ (fs:write (nq:path $other "response-1.body") $refused))
          ($_ (ctx:inside-turns $other "turn" (400000 57500)))
          ($again (ctx:body $other 2)) ($made (fs:read-text (nq:path $other "turn-57500.txt")))
          ($_ (nt:require an-answer-that-is-no-summary-is-asked-for-from-the-record
                (and (and (== (nq:posts $other) 2) (== (preq:get $again "tools" JsonNull) JsonNull))
                     (and (ctx:mentions (ctx:message-text (last (ctx:messages $again))) "Below is the older part of an agent's record") (ctx:mentions $made "HANDOFF_FROM_THE_RECORD")))))
          ($_ (nq:close $other)))
     True))

(= (ctx:run $root $sdk $core $artifacts $fixture)
   (let* (($_ (ctx:input-middle $root $sdk $core $artifacts $fixture))
          ($_ (ctx:summary-middle $root $sdk $core $artifacts $fixture))
          ($_ (ctx:transport-failure $root $sdk $core $artifacts $fixture))
          ($_ (ctx:escape-heavy $root $sdk $core $artifacts $fixture))
          ($_ (ctx:identical-results $root $sdk $core $artifacts $fixture))
          ($_ (ctx:stale-publication $root $sdk $core $artifacts $fixture))
          ($_ (ctx:invalid-gaps $root $sdk $core $artifacts $fixture))
          ($_ (ctx:oversized-newest $root $sdk $core $artifacts $fixture))
          ($_ (ctx:numeric-cursor $root $sdk $core $artifacts $fixture))
          ($_ (ctx:bootstrap $root $sdk $core $artifacts $fixture))
          ($_ (ctx:incomplete-handoff $root $sdk $core $artifacts $fixture))
          ($_ (ctx:transient $root $sdk $core $artifacts $fixture))
          ($_ (ctx:unwritten-failure $root $sdk $core $artifacts $fixture))
          ($_ (ctx:private-handoff $root $sdk $core $artifacts $fixture))
          ($_ (ctx:streamed-handoff $root $sdk $core $artifacts $fixture "claude-fixture" "anthropic"))
          ($_ (ctx:streamed-handoff $root $sdk $core $artifacts $fixture "kimi:fixture" "responses"))
          ($_ (ctx:topic-notes $root $sdk $core $artifacts $fixture))
          ($_ (ctx:failed-maintenance $root $sdk $core $artifacts $fixture))
          ($_ (ctx:lasting-trouble $root $sdk $core $artifacts $fixture))
          ($_ (ctx:legacy-backlog $root $sdk $core $artifacts $fixture))
          ($_ (ctx:explicit-migration $root $sdk $core $artifacts $fixture))
          ($_ (ctx:empty-seed $root $sdk $core $artifacts $fixture))
          ($_ (ctx:commentary-contract $root $sdk $core $artifacts $fixture))
          ($_ (ctx:size-rejection $root $sdk $core $artifacts $fixture))
          ($_ (ctx:uncertain-conversation $root $sdk $core $artifacts $fixture))
          ($_ (ctx:inside-question $root $sdk $core $artifacts $fixture)))
     NativeContextCompactionCasesPassedV1))
