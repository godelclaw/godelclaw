; A received answer survives local storage faults: retries record it, never
; send it again (tests/completion_fault_guest.metta injects the faults).

!(import! &self (library fs))
!(import! &self (library str))
(= (cr:fault-forms $world)
   (let (NativeProviderTestWorldV1 $root $sdk $core $directory $socket $base $peer $server $env-base $io_fixture) $world
     (fs:read-text (nt:join $root "tests/completion_fault_guest.metta"))))
; A guest's own imports come before the faults, its forms after them.
(= (cr:guest $world $imports $forms $extra)
   (nq:guest $world "fixture-model" "petta" (str:join "\n" ($imports (cr:fault-forms $world) $forms)) $extra))
(= (cr:count $items $item) (size-atom (filter-atom $items $x (== $x $item))))
(= (cr:repeat $item $n) (if (<= $n 0) () (cons-atom $item (cr:repeat $item (- $n 1)))))
(= (cr:repeat-text $text $n) (if (<= $n 0) "" (str:concat $text (cr:repeat-text $text (- $n 1)))))
(= (cr:request-statuses $world)
   (map-atom (nq:rows $world "requests") $row
     (case $row (((llm:request $i $st $rv $status $o $p $m $f $ow $fp) $status) ($other-request none)))))
(= (cr:events $world)
   (map-atom (nq:rows $world "events") $row (case $row (((llm:event $n $call $event $time $detail) $event) ($other-event none)))))
(= (cr:purposes $world)
   (map-atom (nq:rows $world "calls") $row
     (case $row (((llm:call $id $e $pid $s $c $u $state $g $t $so $b $q $r $a $l $purpose $n) $purpose) ($other-call none)))))
; Each call recorded once: completed with its request, one usage and one
; completion event each, and no failed or unknown event.
(= (cr:recorded-once? $world $count)
   (let $events (cr:events $world)
     (and (and (nt:equal (nq:call-states $world) (cr:repeat "completed" $count))
               (nt:equal (cr:request-statuses $world) (cr:repeat "completed" $count)))
          (and (and (== (cr:count $events "usage") $count) (== (cr:count $events "completed") $count))
               (and (== (cr:count $events "failed") 0) (== (cr:count $events "unknown") 0))))))
(= (cr:health $world) (sf:native-object (nq:path $world "health.json")))
(= (cr:command $tag $input) (format-args "!(println! ({} (llm:command \"fixture-model\" 100 \"high\" \"{}\")))" ($tag $input)))
(= (cr:coding-imports $world)
   (let (NativeProviderTestWorldV1 $root $sdk $core $directory $socket $base $peer $server $env-base $io_fixture) $world
     (str:join "" ("!(import! &self (library lib_import))\n!(import! &self " (preq:repr (nt:join $root "src/coding_session.metta")) ")"))))
(= (cr:coding-env) (("METTACLAW_CODING_SESSION" "1") ("METTACLAW_ACTIVITY_CALL_SCOPE" "work-fixture") ("METTACLAW_ACTIVITY_CALL_LANE" "background")))
(= (cr:ask $session $request) (str:join "" ("!(println! (RESULT (coding:ask " (preq:repr $session) " (json-parse " (preq:repr $request) ") 0)))")))
(= (cr:session-request $tools)
   (str:join "" ("{\"model\": \"session\", \"max_tokens\": 100, \"messages\": [{\"role\": \"user\", \"content\": \"input\"}]"
                 (if $tools ", \"tools\": []" "") "}")))

; The process owner is this process at its start; the same process id at
; another start is not alive, nor is a value that names no process.
(= (cr:owner $root $sdk $core $artifacts $fixture)
   (let* (($world (nq:world $root $sdk $core $artifacts $fixture "recovery-owner"))
          ($out (nq:output (cr:guest $world "" (str:join "\n" (
                  "!(let* (($owner (process:owner)) ($parts (str:split \":\" $owner)) ($start (if (== (size-atom $parts) 2) (index-atom $parts 1) \"\")))"
                  "   (println! (OWNER (== (size-atom $parts) 2) (== (car-atom $parts) (repr (system:pid))) (== (repr (str:string->number $start)) $start))))"
                  "!(println! (LIVE (process:alive? (process:owner))))"
                  "!(let $pid (system:pid) (println! (STALE (process:alive? (format-args \"{}:0\" ($pid))))))"
                  "!(println! (INVALID (process:alive? \"not-a-process\")))")) ())))
          ($_ (nt:require the-owner-is-this-process-at-its-start-and-no-other-value-is-alive
                (and (and (nt:contains $out "(OWNER true true true)") (nt:contains $out "(LIVE true)"))
                     (and (and (nt:contains $out "(STALE false)") (nt:contains $out "(INVALID false)")) (nt:equal (nq:posts $world) 0)))))
          ($_ (nq:close $world)))
     True))

; A completion write the ledger refuses for a third of a second is retried
; only locally; the health record ends with no pending commit or failure.
(= (cr:rollback $root $sdk $core $artifacts $fixture)
   (let* (($world (nq:world $root $sdk $core $artifacts $fixture "recovery-rollback"))
          ($_ (fs:write (nq:path $world "delay-ms") "10"))
          ($out (nq:output (cr:guest $world "" (str:join "\n" ("!(cf:arm (CfRefuseFor \"llm-complete\" 0.35))" (cr:command RESULT "input")
                  "!(println! (FAULTED (> (size-atom (cf:faults)) 0)))")) ())))
          ($health (cr:health $world))
          ($_ (nt:require a-refused-completion-write-retries-only-the-local-recording
                (and (and (nt:contains $out "(RESULT \"(nop)\")") (and (nt:equal (nq:posts $world) 1) (nt:contains $out "(FAULTED true)")))
                     (and (and (nt:equal (nq:call-states $world) ("completed")) (== (cr:count (cr:events $world) "usage") 1))
                          (and (not (== (sf:get $health "local_commit_pending" False) True))
                               (and (== (sf:get $health "started_count" 0) 1)
                                    (and (== (sf:get $health "completed_count" 0) 1) (== (sf:get $health "failed_count" 0) 0))))))))
          ($_ (nq:close $world)))
     True))

; Completing a call again with its own receipt is a duplicate: nothing new is
; published and no turn fails.
(= (cr:duplicate $root $sdk $core $artifacts $fixture)
   (let* (($world (nq:world $root $sdk $core $artifacts $fixture "recovery-duplicate"))
          ($_ (fs:write (nq:path $world "delay-ms") "10"))
          ($legacy (preq:repr (fs:read-text (nq:path $world "response.body"))))
          ($out (nq:output (cr:guest $world "" (str:join "" (
                  "!(let* (($prepared (pcall:command-plan \"fixture-model\" 100 \"high\" \"input\")) ($plan (llm:owner $prepared))\n"
                  "        ($epoch (call:fact $plan \"epoch\" \"\")) ($identity (call:correlation $plan))\n"
                  "        ($first (llm:run $prepared)) ($receipt (cf:result-of $identity)))\n"
                  "   (progn (println! (FIRST $first)) (println! (SECOND (account:complete $plan $epoch $identity " $legacy " $receipt)))))")) ())))
          ($health (cr:health $world))
          ($_ (nt:require a-duplicate-completion-publishes-nothing-new-and-fails-no-turn
                (and (and (nt:contains $out "(FIRST \"(nop)\")") (nt:contains $out "(SECOND \"()\")"))
                     (and (and (nt:equal (nq:posts $world) 1) (cr:recorded-once? $world 1))
                          (and (== (sf:get $health "completed_count" 0) 1) (== (sf:get $health "failed_count" 0) 0))))))
          ($_ (nq:close $world)))
     True))

; A completion observation that cannot be written does not discard the
; committed answer.
(= (cr:observation $root $sdk $core $artifacts $fixture)
   (let* (($world (nq:world $root $sdk $core $artifacts $fixture "recovery-observation"))
          ($_ (fs:write (nq:path $world "delay-ms") "10"))
          ($blocker (nq:path $world "observation-blocker"))
          ($_ (fs:write $blocker "not a directory"))
          ($observation (nt:join $blocker "llm-completion.json"))
          ($out (nq:output (cr:guest $world "" (cr:command RESULT "input") (("METTACLAW_LLM_COMPLETION_PATH" $observation)))))
          ($_ (nt:require an-unwritable-observation-keeps-the-committed-answer
                (and (and (nt:contains $out "(RESULT \"(nop)\")") (not (fs:exists $observation)))
                     (and (nt:equal (nq:posts $world) 1) (cr:recorded-once? $world 1)))))
          ($_ (nq:close $world)))
     True))

; The coding retry loop, shared with compaction, records a refused completion
; locally and never sends the request again.
(= (cr:coding-rollback $root $sdk $core $artifacts $fixture $purpose)
   (let* (($world (nq:world $root $sdk $core $artifacts $fixture (str:concat "recovery-retry-" $purpose)))
          ($_ (fs:write (nq:path $world "delay-ms") "10"))
          ($session (nq:path $world $purpose))
          ($_ (fs:make-directories $session))
          ($out (nq:output (cr:guest $world (cr:coding-imports $world)
                  (str:join "\n" ("!(cf:arm (CfRefuseFor \"llm-complete\" 0.35))" (cr:ask $session (cr:session-request (== $purpose "coding")))))
                  (cr:coding-env))))
          ($_ (nt:require the-coding-retry-loop-records-a-refused-completion-without-resending
                (and (and (not (nt:contains $out "CodingCallFailed")) (nt:equal (nq:posts $world) 1))
                     (and (cr:recorded-once? $world 1) (nt:equal (cr:purposes $world) ($purpose))))))
          ($_ (nq:close $world)))
     True))

; 255 refused local writes keep one owned answer, a long one, and one
; provider request.
(= (cr:many $root $sdk $core $artifacts $fixture)
   (let* (($world (nq:world $root $sdk $core $artifacts $fixture "recovery-many"))
          ($_ (fs:write (nq:path $world "delay-ms") "10"))
          ($_ (fs:write (nq:path $world "response.body")
                (str:join "" ("{\"id\":\"fixture\",\"choices\":[{\"message\":{\"role\":\"assistant\",\"content\":\"(nop)\"},\"finish_reason\":\"stop\"}],"
                              "\"usage\":{\"prompt_tokens\":10,\"completion_tokens\":2,\"fixture_padding\":\"" (cr:repeat-text "retained answer " 4000) "\"}}"))))
          ($out (nq:output (nq:guest-long $world "fixture-model"
                  (str:join "\n" ((cr:fault-forms $world) "!(cf:arm (CfRefuseUntilWait \"llm-complete\" 255))" (cr:command RESULT "input")
                                  "!(println! (FAULTED (>= (size-atom (cf:faults)) 255)))")) () 600000)))
          ($_ (nt:require many-refused-local-writes-keep-one-answer-and-one-request
                (and (and (nt:contains $out "(RESULT \"(nop)\")") (nt:contains $out "(FAULTED true)"))
                     (and (nt:equal (nq:posts $world) 1) (cr:recorded-once? $world 1)))))
          ($_ (nq:close $world)))
     True))

; Another writer's different answer for the call stops the coding retry loop
; at once.
(= (cr:conflict $root $sdk $core $artifacts $fixture)
   (let* (($world (nq:world $root $sdk $core $artifacts $fixture "recovery-conflict"))
          ($_ (fs:write (nq:path $world "delay-ms") "10"))
          ($session (nq:path $world "conflict"))
          ($_ (fs:make-directories $session))
          ($out (nq:output (cr:guest $world (cr:coding-imports $world)
                  (str:join "\n" ("!(cf:arm CfCompletedElsewhere)" (cr:ask $session (cr:session-request True)))) ())))
          ($_ (nt:require a-conflicting-receipt-stops-the-coding-retry-loop
                (and (and (nt:contains $out "CallFailed") (nt:contains $out "CompletionConflict")) (nt:equal (nq:posts $world) 1))))
          ($_ (nq:close $world)))
     True))

; A completion that landed but whose reply was lost is read back: no second
; request for it, and a fresh call after it is its own request.
(= (cr:landed $root $sdk $core $artifacts $fixture)
   (let* (($world (nq:world $root $sdk $core $artifacts $fixture "recovery-landed"))
          ($_ (fs:write (nq:path $world "delay-ms") "10"))
          ($out (nq:output (cr:guest $world "" (str:join "\n" ("!(cf:arm (CfLoseReplyOnce \"llm-complete\"))" (cr:command RESULT "input")
                  (cr:command NEXT "fresh") "!(println! (FAULTS (cf:faults) (get-state &cf-fault)))")) ())))
          ($_ (nt:require a-landed-completion-whose-reply-was-lost-is-read-back
                (and (and (nt:contains $out "(FAULTS (reply) CfNone)") (nt:equal (nq:posts $world) 2))
                     (and (and (nt:contains $out "(RESULT \"(nop)\")") (nt:contains $out "(NEXT \"(nop)\")")) (cr:recorded-once? $world 2)))))
          ($_ (nq:close $world)))
     True))

; Every ledger call lost for 17 s from the provider's first request: the live
; owner records its answer when the ledger returns, then serves the next call.
(= (cr:outage $root $sdk $core $artifacts $fixture)
   (let* (($world (nq:world $root $sdk $core $artifacts $fixture "recovery-outage"))
          ($_ (fs:write (nq:path $world "delay-ms") "10"))
          ($marker (nq:path $world "request-1.body"))
          ($out (nq:output (nq:guest-long $world "fixture-model"
                  (str:join "\n" ((cr:fault-forms $world) (format-args "!(cf:arm (CfOutageFrom {} 17))" ((preq:repr $marker)))
                                  (cr:command FIRST "input") (cr:command NEXT "fresh")
                                  "!(println! (FAULTED (> (size-atom (cf:faults)) 0)))")) () 600000)))
          ($_ (nt:require a-long-ledger-outage-recovers-without-stranding-the-live-owner
                (and (and (nt:contains $out "(FAULTED true)") (nt:equal (nq:posts $world) 2))
                     (and (and (nt:contains $out "(FIRST \"(nop)\")") (nt:contains $out "(NEXT \"(nop)\")")) (cr:recorded-once? $world 2)))))
          ($_ (nq:close $world)))
     True))

; A coding session's failed call: a rejection ends the session at once, a
; compaction's too; any other failure is retried after its wait.
(= (cr:coding-rejected $root $sdk $core $artifacts $fixture $tools $purpose $name)
   (let* (($world (nq:world $root $sdk $core $artifacts $fixture (str:concat "recovery-rejected-" $purpose)))
          ($_ (fs:write (nq:path $world "status") "400"))
          ($_ (fs:write (nq:path $world "response.body") "{\"error\":{\"message\":\"bad request\"}}"))
          ($session (nq:path $world "rejected"))
          ($_ (fs:make-directories $session))
          ($out (nq:output (cr:guest $world (cr:coding-imports $world) (cr:ask $session (cr:session-request $tools)) (cr:coding-env))))
          ($_ (nt:require $name
                (and (and (nt:contains $out "(RESULT (CallFailed ") (nt:contains $out "native provider rejected the request: HTTP 400"))
                     (and (== (size-atom (str:split "(CodingCallFailed" $out)) 2)
                          (and (nt:equal (nq:posts $world) 1) (nt:equal (cr:purposes $world) ($purpose)))))))
          ($_ (nq:close $world)))
     True))
(= (cr:coding-retried $root $sdk $core $artifacts $fixture)
   (let* (($world (nq:world $root $sdk $core $artifacts $fixture "recovery-retried"))
          ($_ (fs:write (nq:path $world "status-1") "503"))
          ($_ (fs:write (nq:path $world "response-1.body") "{\"error\":{\"message\":\"unavailable\"}}"))
          ($session (nq:path $world "retried"))
          ($_ (fs:make-directories $session))
          ($out (nq:output (cr:guest $world (cr:coding-imports $world) (cr:ask $session (cr:session-request True)) (cr:coding-env))))
          ($_ (nt:require a-failed-coding-call-is-retried-after-its-wait
                (and (and (nt:contains $out "(CodingCallFailed attempt 0 ") (nt:contains $out "native provider failed: "))
                     (and (nt:contains $out "(RESULT (JsonObject") (nt:equal (nq:posts $world) 2)))))
          ($_ (nq:close $world)))
     True))

(= (cr:run $root $sdk $core $artifacts $fixture)
   (let* (($_ (cr:owner $root $sdk $core $artifacts $fixture))
          ($_ (cr:rollback $root $sdk $core $artifacts $fixture))
          ($_ (cr:duplicate $root $sdk $core $artifacts $fixture))
          ($_ (cr:observation $root $sdk $core $artifacts $fixture))
          ($_ (cr:coding-rollback $root $sdk $core $artifacts $fixture "coding"))
          ($_ (cr:coding-rollback $root $sdk $core $artifacts $fixture "compaction"))
          ($_ (cr:many $root $sdk $core $artifacts $fixture))
          ($_ (cr:conflict $root $sdk $core $artifacts $fixture))
          ($_ (cr:landed $root $sdk $core $artifacts $fixture))
          ($_ (cr:outage $root $sdk $core $artifacts $fixture))
          ($_ (cr:coding-rejected $root $sdk $core $artifacts $fixture True "coding" a-rejected-coding-call-ends-the-session-at-once))
          ($_ (cr:coding-rejected $root $sdk $core $artifacts $fixture False "compaction" a-rejected-coding-compaction-ends-the-session-at-once))
          ($_ (cr:coding-retried $root $sdk $core $artifacts $fixture)))
     NativeCompletionRecoveryCasesPassedV1))
