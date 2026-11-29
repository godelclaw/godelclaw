; The task context on the wire: a guest builds the task store with
; tests/task_context_fixture.metta on its world's ledger, renders the full
; context and sends it; the claims read the request bodies the provider got.

!(import! &self (library fs))
!(import! &self (library str))
(= (tcw:root $world)
   (let (NativeProviderTestWorldV1 $root $sdk $core $directory $socket $base $peer $server $env-base $io_fixture) $world $root))
(= (tcw:prelude $world)
   (let $root (tcw:root $world)
     (str:join "" ("!(import! &self " (preq:repr (nt:join $root "tests/task_context_fixture.metta")) ")\n"
                   "!(import! &self (library lib_import))\n!(import! &self (library list))\n"
                   "!(import! &self " (preq:repr (nt:join $root "src/task_context_cetta.metta")) ")\n"
                   "!(import! &self " (preq:repr (nt:join $root "src/task_context_views.metta")) ")\n"
                   "!(tcf:accept \"guide\" \"Explain the API conditions; distinguish source inspection from compilation.\")\n"
                   "!(tcf:begin \"guide\" \"operator-event\" none \"research\" none)\n"))))
; The guest form that renders the full context with FACTS and sends it to MODEL.
(= (tcw:send $tag $model $facts)
   (str:join "" ("!(let $prompt (task:append-context \"P_cache_boundary_" $facts "_cache_boundary_CONV_cache_boundary_TURN\" \"guide\" \"continuation-tick\" \"400000\" \"model\")\n"
                 "   (let $_ (fs:write (path:join (path:dirname (system:getenv-or-default \"METTACLAW_COGNITIVE_HEALTH_PATH\" \"\")) \"" $tag ".prompt\") $prompt)\n"
                 "     (println! (" $tag " (llm:command \"" $model "\" 100 \"high\" $prompt)))))\n")))
(= (tcw:prompt $world $tag) (fs:read-text (nq:path $world (str:concat $tag ".prompt"))))
; The cache layout each request event recorded, in request order.
(= (tcw:layouts $world)
   (map-atom (filter-atom (nq:rows $world "events") $row
               (case $row (((llm:event $n $call $event $time $detail) (== $event "request")) ($other-row False))))
     $request-row
     (case $request-row (((llm:event $n2 $call2 $event2 $time2 $detail2) (preq:get (preq:parse $detail2) "cache_layout" JsonNull))))))
(= (tcw:texts $blocks) (map-atom $blocks $block (case (preq:get $block "text" JsonNull) (((JsonString $text) $text) ($no-text "")))))

(= (tcw:items $value) (case $value (((JsonArray $items) $items) ($not-items ()))))
(= (tcw:take $items $n) (if (or (<= $n 0) (== $items ())) () (cons-atom (car-atom $items) (tcw:take (cdr-atom $items) (- $n 1)))))
(= (tcw:canonical-items $items) (map-atom $items $item (preq:canonical $item)))
(= (tcw:mentions $text $needle) (case (str:find $text $needle) (((TextNotFound $missing) False) ($found True))))
(= (tcw:number $value) (case $value (((JsonNumber $text) (str:string->number $text)) ($not-number -1))))

; A project revision keeps the completed history's cache prefix: the request
; that follows a revision of the stable facts shares every cached block
; through the end of the transcript, the last one marked, and differs after.
(= (tcw:revision $root $sdk $core $artifacts $fixture)
   (let* (($world (nq:world $root $sdk $core $artifacts $fixture "task-revision"))
          ($_ (fs:write (nq:path $world "response.body")
                "{\"id\":\"fixture\",\"stop_reason\":\"end_turn\",\"content\":[{\"type\":\"text\",\"text\":\"(nop)\"}],\"usage\":{\"input_tokens\":3,\"output_tokens\":2}}"))
          ($out (nq:output (nq:guest $world "claude-fixture" "petta"
                  (str:join "" ((tcw:prelude $world)
                    "!(map-atom (list:range 0 20) $i (tcf:call-turn ((\"read-file\" (repr $i))) ((str:concat \"inspected source \" (repr $i)))))\n"
                    (tcw:send "FIRST" "claude-fixture" "STABLE") (tcw:send "SECOND" "claude-fixture" "NEW_REVISION"))) ())))
          ($system1 (tcw:items (preq:get (nb:body $world 1) "system" JsonNull)))
          ($layouts (tcw:layouts $world))
          ($first (car-atom $layouts)) ($second (index-atom $layouts 1))
          ($history-end (tcw:number (index-atom (tcw:items (preq:get $first "regions" JsonNull)) 1)))
          ($blocks1 (tcw:items (preq:get $first "blocks" JsonNull))) ($blocks2 (tcw:items (preq:get $second "blocks" JsonNull)))
          ($prompts (map-atom ("FIRST" "SECOND") $tag (tcw:prompt $world $tag)))
          ($_ (nt:require a-project-revision-keeps-the-completed-historys-cache-prefix
                (and (and (and (nt:contains $out "(FIRST \"(nop)\")") (nt:contains $out "(SECOND \"(nop)\")"))
                          (and (> $history-end 0) (== (size-atom $layouts) 2)))
                     (and (and (== (tcw:canonical-items (tcw:take $blocks1 (+ $history-end 1))) (tcw:canonical-items (tcw:take $blocks2 (+ $history-end 1))))
                               (not (== (preq:get (index-atom $blocks1 (- (size-atom $blocks1) 1)) "prefix_digest" JsonNull)
                                        (preq:get (index-atom $blocks2 (- (size-atom $blocks2) 1)) "prefix_digest" JsonNull))))
                          (and (preq:has (index-atom $system1 $history-end) "cache_control")
                               (== (filter-atom $prompts $prompt
                                     (not (and (tcw:mentions $prompt "inspected source 0")
                                               (and (tcw:mentions $prompt "inspected source 19") (tcw:mentions $prompt "CONV"))))) ()))))))
          ($_ (nq:close $world)))
     True))

; The pending-request index precedes the volatile state and keeps every
; request's values; a change of state leaves the index's items in place, and
; a new request only extends its last item.
(= (tcw:input-texts $body)
   (map-atom (tcw:items (preq:get $body "input" JsonNull)) $item
     (case (preq:get $item "content" JsonNull)
       (((JsonString $text) $text)
        ((JsonArray $parts) (str:join "" (map-atom $parts $part (case (preq:get $part "text" JsonNull) (((JsonString $piece) $piece) ($no-piece ""))))))
        ($no-content "")))))
(= (tcw:indexed $texts) (filter-atom $texts $text (str:starts-with $text "TASK_REQUESTS")))
(= (tcw:last-indexed $texts $at $last)
   (if (== $texts ()) $last
     (tcw:last-indexed (cdr-atom $texts) (+ $at 1) (if (str:starts-with (car-atom $texts) "TASK_REQUESTS") $at $last))))
(= (tcw:index-rows $parts)
   (if (== $parts ()) ()
     (let* (($part (car-atom $parts)) ($lines (str:split "\n" $part))
            ($rows (tcw:items (preq:parse (str:join "\n" (cdr-atom $lines))))))
       (preq:append $rows (tcw:index-rows (cdr-atom $parts))))))
(= (tcw:expected-row $row)
   (let (row $id $content $status $checker $kind $processed $note) $row
     (preq:object ((preq:pair "excerpt" (preq:string (str:char-slice $content 0 (min 160 (str:char-length $content)))))
                   (preq:pair "id" (preq:string $id)) (preq:pair "kind" (preq:string $kind))
                   (preq:pair "note" (preq:string $note)) (preq:pair "status" (preq:string $status))))))
(= (tcw:pending-index $root $sdk $core $artifacts $fixture)
   (let* (($world (nq:world $root $sdk $core $artifacts $fixture "task-pending-index"))
          ($_ (fs:write (nq:path $world "response.body")
                "{\"id\":\"fixture\",\"status\":\"completed\",\"output\":[{\"type\":\"message\",\"role\":\"assistant\",\"content\":[{\"type\":\"output_text\",\"text\":\"(nop)\"}]}],\"usage\":{\"input_tokens\":3,\"output_tokens\":2}}"))
          ($out (nq:output (nq:guest $world "openai:fixture-model" "petta"
                  (str:join "" ((tcw:prelude $world)
                    "!(map-atom (list:range 0 25) $i (tcf:accept-kind (str:concat \"pending-\" (repr $i)) (str:concat \"λ _cache_boundary_ _cache_chunk_ _cache-boundary_ _cache-chunk_ \\\\_cache_chunk_ \" (repr $i)) \"message\"))\n"
                    "!(map-atom (list:range 0 25) $i (tcf:settle (str:concat \"pending-\" (repr $i))))\n"
                    "!(let $rows (tcf:call \"request-rows\" (all)) (fs:write (path:join (path:dirname (system:getenv-or-default \"METTACLAW_COGNITIVE_HEALTH_PATH\" \"\")) \"rows.metta\") (repr $rows)))\n"
                    (tcw:send "BEFORE" "openai:fixture-model" "STABLE") (tcw:send "AFTER" "openai:fixture-model" "CHANGED_STATE")
                    "!(tcf:accept-kind \"new-pending\" \"A new request must stay visible\" \"message\")\n"
                    (tcw:send "GROWN" "openai:fixture-model" "STABLE"))) ())))
          ($rows (parse (fs:read-text (nq:path $world "rows.metta"))))
          ($expected (map-atom $rows $row (preq:canonical (tcw:expected-row $row))))
          ($first (tcw:input-texts (nb:body $world 1))) ($second (tcw:input-texts (nb:body $world 2)))
          ($grown (tcw:input-texts (nb:body $world 3)))
          ($indexed (tcw:indexed $first)) ($newer (tcw:indexed $grown))
          ($decoded (map-atom (tcw:index-rows $indexed) $decoded-row (preq:canonical $decoded-row)))
          ($before (tcw:prompt $world "BEFORE"))
          ($view (preq:parse (index-atom (str:split "TASK_CONTEXT " $before) (- (size-atom (str:split "TASK_CONTEXT " $before)) 1))))
          ($last (tcw:last-indexed $first 0 -1)))
     (let* (($_ (nt:require the-pending-index-precedes-the-volatile-state-and-keeps-request-values
                  (and (and (and (> (size-atom $indexed) 0) (== $decoded $expected))
                            (and (== (preq:canonical (preq:get $view "requests" JsonNull))
                                     (str:join "" ("{\"count\":" (repr (size-atom $expected)) ",\"source\":\"TASK_REQUESTS\"}")))
                                 (== (- (size-atom (str:split "_cache_boundary_" $before)) 1) 3)))
                       (and (and (== (tcw:take $first (+ $last 1)) (tcw:take $second (+ $last 1)))
                                 (and (tcw:mentions (index-atom $first (+ $last 1)) "STABLE") (tcw:mentions (index-atom $second (+ $last 1)) "CHANGED_STATE")))
                            (and (== (tcw:take $indexed (- (size-atom $indexed) 1)) (tcw:take $newer (- (size-atom $newer) 1)))
                                 (tcw:mentions (index-atom $newer (- (size-atom $newer) 1)) "new-pending"))))))
            ($_ (nq:close $world)))
       True)))

(= (tcw:run $root $sdk $core $artifacts $fixture)
   (let* (($_ (tcw:revision $root $sdk $core $artifacts $fixture))
          ($_ (tcw:pending-index $root $sdk $core $artifacts $fixture)))
     NativeTaskContextWireCasesPassedV1))
