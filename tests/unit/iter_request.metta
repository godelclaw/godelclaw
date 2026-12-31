!(import! &self ../native_test_support.metta)
!(import! &self ../../src/iter_host_cetta.metta)
!(import! &self ../../src/provider_request_cetta.metta)
!(import! &self (library llm))
; Iter's provider request meets the native request contract that every
; provider path, the agents' ChatGPT models among them, checks before sending.
!(let* (($message (JsonObject ((JsonPair "role" "user") (JsonPair "content" "unit"))))
        ($body (ih:request-body "chatgpt:unit-model" (JsonArray ($message)) (JsonArray ())))
        ; As llm:structured-plan hands it to the provider path: tagged JSON.
        ($tagged (preq:tag $body))
        ($_ (nt:require iter-request-fields-admitted (== (llm:v1:request-fields $tagged) True)))
        ($_ (nt:require iter-request-valid (== (llm:v1:validate-request $tagged) True)))
        ($_ (nt:require iter-reasoning-is-an-effort
              (== (sf:get (sf:get $body "reasoning" JsonNull) "effort" "") "medium")))
        ($_ (nt:require iter-default-max-tokens-20000
              (== (sf:get $body "max_tokens" 0) 20000)))
        ($_ (nt:require iter-default-tool-choice-required
              (== (sf:get $body "tool_choice" "") "required")))
        ($kimi (ih:with-model $body "kimi:fixture"))
        ($_ (nt:require kimi-selects-tools-automatically (== (sf:get $kimi "tool_choice" "") "auto")))
        ($_ (nt:require switching-back-restores-the-default
             (== (sf:get (ih:with-model $kimi "chatgpt:unit-model") "tool_choice" "") "required")))
        ; Malformed JSON tool arguments must fail decoding rather than falling through.
        ($bad-json (ih:decode "{"))
        ($_ (nt:require bad-json-decode-fails (not (ih:flag $bad-json "ok"))))
        ($_ (nt:require bad-json-decode-message (str:starts-with (ih:get $bad-json "error") "Invalid tool arguments from model")))
        ($_ (nt:require ambiguous-tool-arguments-are-refused
              (not (ih:flag (ih:decode "{\"x\":1,\"x\":2}") "ok"))))
        ($good-obj (ih:decode "{\"a\":1}"))
        ($_ (nt:require good-json-decode-ok (and (ih:flag $good-obj "ok") (ih:flag $good-obj "object"))))
        ($good-arr (ih:decode "[]"))
        ($_ (nt:require array-json-not-object (and (ih:flag $good-arr "ok") (not (ih:flag $good-arr "object")))))
        ; LLM_BACKUP_MODEL is strictly opt-in (off by default when unset).
        ($_ (nt:require backup-model-off-by-default (== (ih:backup-model "openai:primary") "")))
        ; Refusal classification matches upstream utils.py:is_refusal.
        ($ref-fin (ih:box (JsonObject ((JsonPair "finish" "refusal") (JsonPair "message" (JsonObject ((JsonPair "content" "no"))))))))
        ($ref-cf (ih:box (JsonObject ((JsonPair "finish" "content_filter") (JsonPair "message" (JsonObject ((JsonPair "content" "no"))))))))
        ($ref-fld (ih:box (JsonObject ((JsonPair "finish" "stop") (JsonPair "message" (JsonObject ((JsonPair "refusal" "policy") (JsonPair "content" "hi"))))))))
        ($ref-empty (ih:box (JsonObject ((JsonPair "finish" "stop") (JsonPair "message" (JsonObject ((JsonPair "content" ""))))))))
        ($ref-null (ih:box (JsonObject ((JsonPair "finish" "stop") (JsonPair "message" JsonNull)))))
        ($ok-call (ih:box (JsonObject ((JsonPair "finish" "tool_calls") (JsonPair "message" (JsonObject ((JsonPair "tool_calls" (JsonArray ((JsonObject ((JsonPair "id" "1")))))))))))))
        ($ok-txt (ih:box (JsonObject ((JsonPair "finish" "stop") (JsonPair "message" (JsonObject ((JsonPair "content" "hello"))))))))
        ($_ (nt:require refusal-on-finish (ih:reply-refusal? $ref-fin)))
        ($_ (nt:require refusal-on-content-filter (ih:reply-refusal? $ref-cf)))
        ($_ (nt:require refusal-on-message-field (ih:reply-refusal? $ref-fld)))
        ($_ (nt:require refusal-on-empty-message (ih:reply-refusal? $ref-empty)))
        ($_ (nt:require refusal-on-null-message (ih:reply-refusal? $ref-null)))
        ($_ (nt:require non-refusal-on-tool-call (not (ih:reply-refusal? $ok-call))))
        ($_ (nt:require non-refusal-on-text (not (ih:reply-refusal? $ok-txt)))))
   (println! UNIT_ITER_REQUEST_OK))
; A tool that fails, by raising or by returning an Error, is the step's output.
!(let* (($none (ih:object))
        ((Outcome ("Fault") $failed) (ih:tool-run $none "query" (ih:object)))
        ($_ (nt:require failing-tool-is-its-output (str:starts-with $failed "Tool execution failed: ")))
        ((Outcome ("Fault") $fault) (ih:classify ((Error component-call (Fault "deliberate failure")))))
        ($_ (nt:require fault-is-a-failure (str:starts-with $fault "Tool execution failed: ")))
        ($_ (nt:require failure-is-bounded (<= (str:char-length $fault) 700)))
        ((Outcome ("Uncertain") $uncertain) (ih:classify ((Error component-call (Incomplete (worker-result-unknown died))))))
        ($_ (nt:require incomplete-is-uncertain (str:starts-with $uncertain "Tool outcome uncertain: ")))
        ((Outcome ("Returned") $ordinary) (ih:classify ((MemoryUnavailable embedding endpoint-not-configured))))
        ($_ (nt:require ordinary-value-kept (== $ordinary "(MemoryUnavailable embedding endpoint-not-configured)")))
        ($_ (nt:require text-kept (== (ih:classify ("SUCCESS")) (Outcome ("Returned") "SUCCESS"))))
        ($_ (nt:require nothing-is-a-failure (== (ih:classify ()) (Outcome ("Fault") "Tool execution failed: no result"))))
        ($_ (nt:require backoff-schedule
              (== (map-atom (1 3 4 5 8 9 10 20) $n (ih:failure-wait $n)) (1 1 15 30 240 480 600 600)))))
   (println! UNIT_ITER_TOOL_FAILURE_OK))

; A refusal is how the provider call reports a request that would be refused
; again (host-native:structured-failed); a failure that may pass later is not.
(= (iter-unit:type $cause $kind)
   (case (failure:of $cause $kind 0 -1) (((CallFailureV1 $code $type $status $transient $retry) $type))))
(= (iter-unit:reported $cause $kind) (host-native:structured-failed 0 (iter-unit:type $cause $kind)))
!(let* (($_ (nt:require provider-rejection-refuses (ih:refusal? (host-native:structured-failed 400 "RuntimeError"))))
        ($_ (nt:require contract-refusal-refuses
              (ih:refusal? (iter-unit:reported (CallPreparation "unsupported-request-field") admission-error))))
        ($_ (nt:require seed-refusal-refuses (ih:refusal? (iter-unit:reported (CallError "ValueError") admission-error))))
        ($_ (nt:require lost-receipt-refuses (ih:refusal? (iter-unit:reported CallConflict local-completion-conflict))))
        ($_ (nt:require rate-limit-may-pass (not (ih:refusal? (host-native:structured-failed 429 "RuntimeError")))))
        ($_ (nt:require timeout-status-may-pass (not (ih:refusal? (host-native:structured-failed 408 "RuntimeError")))))
        ($_ (nt:require server-error-may-pass (not (ih:refusal? (host-native:structured-failed 503 "RuntimeError")))))
        ($_ (nt:require timeout-may-pass (not (ih:refusal? (iter-unit:reported (CallTransport "timeout" 0) transport-error)))))
        ($_ (nt:require denial-may-pass (not (ih:refusal? (iter-unit:reported (CallDenied "provider-cooldown" 5) admission-error)))))
        ($_ (nt:require submission-limit-may-pass (not (ih:refusal? (iter-unit:reported none submission-limit)))))
        ($_ (nt:require unavailable-session-may-pass (not (ih:refusal? (Error llm:structured-plan no-session)))))
        ; When both calls fail, utils.chat_completion raises the primary error.
        ; A refusal was a reply, so only the backup threw in the second case.
        ($down ((Error provider (Fault "backup"))))
        ($failed (Attempt "pair" ("Last") (Used "" ((Error provider (Fault "primary"))))))
        ($declined (Attempt "pair" ("Last") (Used "" no-error)))
        ($_ (nt:require both-failed-reports-primary
              (== (ih:received $failed ("Unavailable") $down) (Error provider (Fault "primary")))))
        ($_ (nt:require primary-refused-reports-backup-error
              (== (ih:received $declined ("Unavailable") $down) (Error provider (Fault "backup")))))
        ; A failed call ends the step; only a refusal is kept, by its request's key.
        ($refused (ih:provider-failed ((Error provider (Fault "native provider rejected the request: HTTP 400"))) "key-1"))
        ($_ (nt:require refusal-ends-step (turn:failed? $refused)))
        ($_ (nt:require refusal-kept (== (get-state &iter-refused) "key-1")))
        ($_ (nt:require refusal-reported (nt:contains (diagnostic:text $refused 600) "not sent again unchanged")))
        ($passing (ih:provider-failed ((Error provider (Fault "native provider failed: TimeoutError"))) "key-2"))
        ($_ (nt:require transient-ends-step (turn:failed? $passing)))
        ($_ (nt:require transient-not-kept (== (get-state &iter-refused) "key-1")))
        ($_ (nt:require no-result-ends-step (turn:failed? (ih:provider-failed () "key-3")))))
   (println! UNIT_ITER_REFUSAL_OK))

(= (iter-unit:chmod $mode $path)
   (proc:run ("/bin/chmod" $mode $path) (system:cwd) (("PATH" "/usr/bin:/bin")) 5000 1024))
; An operator's submission limit (submission-limit.json beside the health
; record): each submission of its purpose takes one, a call finding none left
; is refused, and a limit that cannot be read refuses.
!(let $health (system:getenv-or-default "METTACLAW_COGNITIVE_HEALTH_PATH" "")
   (if (== $health "") (println! UNIT_SUBMISSION_LIMIT_SKIPPED)
     (let* (($limit (path:join (path:dirname $health) "submission-limit.json"))
            ($coding (HostCallV1 (JsonObject ((JsonPair "purpose" "coding")))))
            ($turn (HostCallV1 (JsonObject ((JsonPair "purpose" "turn")))))
            ($_ (nt:require no-limit-allows (llm:submission-allowed $coding)))
            ($_ (fs:write $limit "{\"remaining\": 2, \"purpose\": \"coding\"}"))
            ($_ (nt:require other-purpose-not-counted (llm:submission-allowed $turn)))
            ($_ (nt:require first-allowed (llm:submission-allowed $coding)))
            ($_ (nt:require second-allowed (llm:submission-allowed $coding)))
            ($_ (nt:require third-refused (not (llm:submission-allowed $coding))))
            ($_ (nt:require count-spent (== (sf:get (sf:native-object $limit) "remaining" -1) 0)))
            ($_ (fs:write $limit "{\"remaining\": 1}"))
            ($_ (nt:require every-purpose-counted (llm:submission-allowed $turn)))
            ($_ (nt:require every-purpose-refused (not (llm:submission-allowed $coding))))
            ($_ (fs:write $limit "not a limit"))
            ($_ (nt:require unreadable-limit-refuses (not (llm:submission-allowed $coding))))
            ($_ (fs:write $limit "{\"remaining\": \"3\"}"))
            ($_ (nt:require non-count-refuses (not (llm:submission-allowed $coding))))
            ($_ (fs:write $limit "{\"remaining\": 3, \"purpose\": null}"))
            ($_ (nt:require non-purpose-refuses (not (llm:submission-allowed $coding))))
            ($_ (fs:write $limit "{\"remaining\": 1.5}"))
            ($_ (nt:require fractional-count-refuses (not (llm:submission-allowed $coding))))
            ($_ (fs:write $limit "{\"remaining\": -1}"))
            ($_ (nt:require negative-count-refuses (not (llm:submission-allowed $coding))))
            ($_ (fs:remove $limit))
            ($_ (nt:require removed-limit-allows (llm:submission-allowed $coding)))
            ; Only a limit known to be missing is no limit: a lookup or a lock
            ; that fails refuses, and the count stays.
            ($home (path:dirname $health))
            ($_ (nt:require missing-directory-allows (llm:submission-allowed-in $coding (path:join $home "nowhere"))))
            ($file (path:join $home "a-file")) ($_ (fs:write $file "not a directory"))
            ($_ (nt:require path-through-a-file-allows (llm:submission-allowed-in $coding $file)))
            ($denied (path:join $home "denied")) ($_ (fs:make-directories $denied 448))
            ($_ (fs:write (path:join $denied "submission-limit.json") "{\"remaining\": 5}"))
            ($_ (iter-unit:chmod "000" $denied))
            ($blind (llm:submission-allowed-in $coding $denied))
            ($_ (iter-unit:chmod "700" $denied))
            ($_ (nt:require failed-lookup-refuses (not $blind)))
            ($unlockable (path:join $home "unlockable"))
            ($_ (fs:make-directories (path:join $unlockable "submission-limit.json.lock") 448))
            ($_ (fs:write (path:join $unlockable "submission-limit.json") "{\"remaining\": 5}"))
            ($_ (nt:require failed-lock-refuses (not (llm:submission-allowed-in $coding $unlockable))))
            ($_ (nt:require failed-lock-keeps-count
                  (== (sf:get (sf:native-object (path:join $unlockable "submission-limit.json")) "remaining" -1) 5))))
       (println! UNIT_SUBMISSION_LIMIT_OK))))

(= (iter-unit:repeat $s $n)
   (if (<= $n 0) ""
     (if (== $n 1) $s
       (let $half (iter-unit:repeat $s (math:floor (/ $n 2)))
         (if (== (% $n 2) 0) (str:concat $half $half) (str:join "" ($half $half $s)))))))

; Real skills/ and transformations/ directories under MAX_SKILLS and
; MAX_CONTEXT_TRANSFORMATIONS from the environment: verifies ih:skills,
; ih:transformations, the module's notices, and the resulting
; request body (including non-execution of omitted transformations).
!(let $case-dir (system:getenv-or-default "ITER_SKILLS_CASE" "")
   (if (== $case-dir "") (println! UNIT_ITER_SKILLS_LIMIT_SKIPPED)
     (let* (($root (system:getcwd))
            ($engine (nt:required-env "NATIVE_CORE_BIN"))
            ($_ (fs:make-directories (path:join $case-dir "memory") 448))
            ($_ (fs:make-directories (path:join $case-dir "tools") 448))
            ($_ (fs:make-directories (path:join $case-dir "transformations") 448))
            ($_ (fs:make-directories (path:join $case-dir "skills/sub") 448))
            ($_ (fs:make-directories (path:join $case-dir "skills/_hidden") 448))
            ($_ (fs:write (path:join $case-dir "prompt.txt") "Skills limit unit prompt.\n"))
            ($_ (fs:write (path:join $case-dir "skills/01-alpha.md") "DESCRIPTION=\"Alpha \\\"quoted\\\" skill\"\nBody\n"))
            ($_ (fs:write (path:join $case-dir "skills/02-missing.md") "# Missing first-line description\n"))
            ($_ (fs:write (path:join $case-dir "skills/sub/03-omitted.md") "DESCRIPTION=\"Third omitted skill\"\n"))
            ($_ (fs:write (path:join $case-dir "skills/_skip.md") "DESCRIPTION=\"Hidden file\"\n"))
            ($_ (fs:write (path:join $case-dir "skills/_hidden/secret.md") "DESCRIPTION=\"Hidden dir\"\n"))
            ($_ (fs:write (path:join $case-dir "skills/notes.txt") "DESCRIPTION=\"Not markdown\"\n"))
            ($_ (fs:write (path:join $case-dir "transformations/01-run.metta")
                  "(ComponentDeclarationV1 \"First transform\" ())\n(= (component:transform-request (JsonArray ((JsonArray $m) $t))) (JsonArray ((JsonArray (list:append $m ((JsonObject ((JsonPair \"role\" \"user\") (JsonPair \"content\" \"RAN-01\")))))) $t)))\n"))
            ($_ (fs:write (path:join $case-dir "transformations/02-omitted.metta")
                  "(ComponentDeclarationV1 \"Second transform\" ())\n(= (component:transform-request (JsonArray ((JsonArray $m) $t))) (JsonArray ((JsonArray (list:append $m ((JsonObject ((JsonPair \"role\" \"user\") (JsonPair \"content\" \"MUST-NOT-RUN-02\")))))) $t)))\n"))
            ($probe (path:join $case-dir "probe.metta"))
            ($_ (fs:write $probe (str:join "" (
                  "!(import! &self \"" (path:join $root "tests/native_test_support.metta") "\")\n"
                  "!(import! &self \"" (path:join $root "src/iter_host_cetta.metta") "\")\n"
                  "!(let* (($skills (ih:skills))\n"
                  "        ($_ (nt:require plain-iter-keeps-constant-delay (== (ih:failure-wait 8) (ih:cfg-error-recovery-time))))\n"
                  "        ($_ (ih:provider-failed ((Error provider (Fault \"native provider rejected the request: HTTP 400\"))) \"plain\"))\n"
                  "        ($_ (nt:require plain-iter-can-send-again (== (get-state &iter-refused) \"\")))\n"
                  "        ($s-omitted (ih:get $skills \"omitted\"))\n"
                  "        ($s-surface (ih:get $skills \"surface\"))\n"
                  "        ($s-notice (context:limit \"SkillLimit\" $s-omitted))\n"
                  "        ($transforms (ih:transformations))\n"
                  "        ($t-omitted (ih:get $transforms \"omitted\"))\n"
                  "        ($t-notice (context:limit \"TransformLimit\" $t-omitted))\n"
                  "        ($_ (nt:require env-max-skills-omitted (== $s-omitted 1)))\n"
                  "        ($_ (nt:require env-skill-limit-text (== $s-notice \"[SKILL LIMIT REACHED: 1 Markdown skills are omitted. Consolidate or remove skills if they are needed.]\")))\n"
                  "        ($_ (nt:require env-skill-alpha-listed (nt:contains $s-surface \"./skills/01-alpha.md: DESCRIPTION=\\\"Alpha \\\\\\\"quoted\\\\\\\" skill\\\"\")))\n"
                  "        ($_ (nt:require env-skill-missing-sentinel (nt:contains $s-surface \"./skills/02-missing.md: [DESCRIPTION FIRST LINE MISSING]\")))\n"
                  "        ($_ (nt:require env-skill-third-omitted (not (nt:contains $s-surface \"03-omitted.md\"))))\n"
                  "        ($_ (nt:require env-skill-hidden-excluded (and (not (nt:contains $s-surface \"_skip.md\")) (not (nt:contains $s-surface \"_hidden\")))))\n"
                  "        ($_ (nt:require env-skill-non-md-excluded (not (nt:contains $s-surface \"notes.txt\"))))\n"
                  "        ($_ (nt:require env-max-transforms-omitted (== $t-omitted 1)))\n"
                  "        ($_ (nt:require env-transform-limit-text (== $t-notice \"[CONTEXT TRANSFORMATION LIMIT REACHED: 1 transformations are omitted and will not execute. Consolidate or remove transformations if they are needed.]\")))\n"
                  "        ($tools (ih:tools))\n"
                  "        ($draft (iter:draft (ih:list) \"\" $tools $transforms (ih:memory) $skills))\n"
                  "        ((IterRequestV1 $body $_ $_ $_) (ih:request-plan (ih:list) $tools $transforms $draft))\n"
                  "        ((JsonArray ($_ $tn $sn $ran)) (sf:get $body \"messages\" none))\n"
                  "        ($_ (nt:require limits-before-edits (== ((sf:get $tn \"content\" \"\") (sf:get $sn \"content\" \"\") (sf:get $ran \"content\" \"\")) ($t-notice $s-notice \"RAN-01\"))))\n"
                  "        ($wire (turn:json $body))\n"
                  "        ($_ (nt:require wire-carries-skills-and-omitted-notice (and (nt:contains $wire \"./skills/01-alpha.md\") (nt:contains $wire \"SKILL LIMIT REACHED: 1 Markdown skills are omitted\"))))\n"
                  "        ($_ (nt:require wire-ran-first-transform-only (and (nt:contains $wire \"RAN-01\") (not (nt:contains $wire \"MUST-NOT-RUN-02\")))))\n"
                  "        ; First-line streaming reader: \\r-only, \\r\\n, malformed UTF-8 -> U+FFFD, multibyte UTF-8 across 4096B chunk, and unreadable file.\n"
                  "        ($_ (nt:require skill-cr-only-newline (== (component:skill-description \"extra-cr.md\") \"DESCRIPTION=\\\"CR only\\\"\")))\n"
                  "        ($_ (nt:require skill-crlf-newline (== (component:skill-description \"extra-crlf.md\") \"DESCRIPTION=\\\"CRLF line\\\"\")))\n"
                  "        ($_ (nt:require skill-bad-utf8-replaced (== (component:skill-description \"extra-bad-utf8.md\") \"DESCRIPTION=\\\"bad\ufffdbyte\\\"\")))\n"
                  "        ($_ (nt:require skill-split-utf8-preserved (and (str:starts-with (component:skill-description \"extra-split-utf8.md\") \"DESCRIPTION=\\\"\") (nt:contains (component:skill-description \"extra-split-utf8.md\") \"€\\\"\"))))\n"
                  "        ($_ (nt:require skill-empty-file-missing (== (component:skill-description \"extra-empty.md\") \"[DESCRIPTION FIRST LINE MISSING]\")))\n"
                  "        ($_ (nt:require skill-missing-file-read-error (str:starts-with (component:skill-description \"extra-no-such-file.md\") \"[READ ERROR:\"))))\n"
                  "   (println! CHILD_ITER_SKILLS_LIMIT_OK))\n"))))
            ($_ (fs:write (path:join $case-dir "extra-cr.md") "DESCRIPTION=\"CR only\"\rsecond line\r"))
            ($_ (fs:write (path:join $case-dir "extra-crlf.md") "  DESCRIPTION=\"CRLF line\"  \r\nsecond line\r\n"))
            ($_ (fs:write (path:join $case-dir "extra-empty.md") ""))
            ; Write malformed UTF-8 (0xff) and multibyte UTF-8 (€ straddling byte 4096).
            ($_ (proc:run ("/bin/sh" "-c" (str:join "" ("printf 'DESCRIPTION=\"bad\\377byte\"\\nbody\\n' > " (path:join $case-dir "extra-bad-utf8.md"))))
                          $case-dir (("PATH" "/usr/bin:/bin")) 5000 1024))
            ($_ (let* (($pad (iter-unit:repeat "a" 4082))
                       ($w (fs:open-write (path:join $case-dir "extra-split-utf8.md") ("create" "truncate") 384))
                       ($_ (fs:write-all $w (str:join "" ("DESCRIPTION=\"" $pad "€\"\nbody\n"))))
                       ($_ (fs:close $w))) True))
            ($env (list:append (nt:environment $case-dir)
                    (("METTACLAW_RUNTIME_ROOT" $root) ("METTACLAW_MODE_RUNTIME" $case-dir)
                     ("METTACLAW_MODE_PROFILE" "standalone") ("METTACLAW_ACTIVE_LOOP_MODE" "iter")
                     ("METTACLAW_TOOL_OUTPUT_DIR" (path:join $case-dir "artifacts"))
                     ("MAX_SKILLS" "2") ("MAX_CONTEXT_TRANSFORMATIONS" "1"))))
            ($output (nt:exit-ok (proc:run ($engine "--lang" "petta" "--profile" "extended" "--import-mode" "ancestor-walk" "--quiet" $probe)
                                           $case-dir $env 30000 1048576)))
            ($_ (nt:require iter-skills-limit-child (nt:contains $output "CHILD_ITER_SKILLS_LIMIT_OK"))))
       (println! UNIT_ITER_SKILLS_LIMIT_OK))))
; The pinned loop retries every reply without calls and stops on provider failure.
(= (iru:reply $calls)
   (let $message (if $calls (JsonObject ((JsonPair "content" "") (JsonPair "tool_calls" (JsonArray ((JsonObject ((JsonPair "id" "1"))))))))
                   (JsonObject ((JsonPair "content" "I am done."))))
     (ih:box (JsonObject ((JsonPair "finish" (if $calls "tool_calls" "stop")) (JsonPair "message" $message))))))
!(bind! &iru-asked (new-state 0))
!(bind! &iru-calls-at (new-state 0))
!(bind! &iru-fault-at (new-state 0))
!(bind! &iru-park (new-state False))
!(match &self (= (iter:request $h $b $r) $body) (remove-atom &self (= (iter:request $h $b $r) $body)))
(= (iter:request $history $base $retry)
   (let* (($n (+ (get-state &iru-asked) 1)) ($_ (change-state! &iru-asked $n))
          ($reply (if (get-state &iru-park) (IterWait $n (Attempt "fixture" ("Last") ()))
                    (if (== $n (get-state &iru-fault-at)) (Error provider interrupted)
                      (iru:reply (== $n (get-state &iru-calls-at)))))))
     (IterSubmission (ih:object) $reply)))
(= (iru:start $prompt)
   (let* ((("AskProvider" $_ $_ $_ $k)
           (iteration:effect ("Run" ("Evaluate" ("StartTurn" ("User") ("On") ("Auto"))))))
          ($base (IterBase (ih:box (JsonArray ($prompt))) False 0)))
     (ih:ask (ih:list) $base "" $k)))
; Observe the requested effect before doing real work or scheduling recovery.
(= (iru:follow (Proceed $state $owner))
   (let $effect (iteration:effect $state)
     (case $effect
       ((("RunTools" $_) answered)
        (("RecoverTurn" $_) failed)
        (("RetryProvider" $_ $_) (iru:follow (ih:turn $effect (ih:list) $owner)))))))
(= (iru:follow (AwaitModel $p $route $k $base $tools))
   (AwaitModel $p $route $k $base $tools))
(= (iru:step $calls-at)
   (let* (($_ (change-state! &iru-asked 0)) ($_ (change-state! &iru-calls-at $calls-at))
          ($result (iru:follow (iru:start "user"))))
     ((get-state &iru-asked) $result)))
; The request owns its base messages, also while another one advances.
(= (iru:resume (AwaitModel $_ $route $k $base $tools))
   (let $reply (ih:provider-result $route ((ProviderReplyV1 (ih:json (iru:reply False)))))
     (iru:follow (ih:reply $reply $k $base $tools))))
(= (iru:prompt (AwaitModel $_ $_ $_ (IterBase $base $_ $_) $_)) (ih:get $base 0))
!(let* (($_ (nt:require a-call-after-twelve-empty-replies-is-taken (== (iru:step 13) (13 answered))))
        ($_ (nt:require a-call-after-words-is-taken (== (iru:step 3) (3 answered))))
        ($_ (nt:require consecutive-steps-keep-asking-until-a-call
              (== (map-atom (2 2 4 1) $n (iru:step $n)) ((2 answered) (2 answered) (4 answered) (1 answered)))))
        ($_ (change-state! &iru-fault-at 2))
        ($_ (nt:require second-attempt-interrupted (== (iru:step 5) (2 failed))))
        ($_ (change-state! &iru-fault-at 0))
        ($_ (nt:require interrupted-step-cannot-shorten-the-next-one (== (iru:step 4) (4 answered))))
        ($_ (change-state! &iru-park True))
        ($a (iru:start "a")) ($b (iru:start "b"))
        ($a2 (iru:resume $a)) ($b2 (iru:resume $b))
        ($a3 (iru:resume $a2)) ($a4 (iru:resume $a3))
        ($_ (nt:require third-empty-reply-resumes-the-same-step (== (iru:prompt $a4) "a")))
        ($b3 (iru:resume $b2))
        ($_ (nt:require parked-steps-have-independent-prompts
              (== (map-atom ($a $b $a2 $b2 $a3 $b3) $w (iru:prompt $w)) ("a" "b" "a" "b" "a" "b")))))
   (println! UNIT_ITER_WORDS_OK))
