; The conversation on the wire: a guest builds the task store with
; tests/task_context_fixture.metta on its world's ledger, makes the request of
; a turn and sends it; the claims read the request bodies the provider got.

!(import! &self (library fs))
!(import! &self (library str))
!(import! &self (library list))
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
; The guest form that makes a turn's request, with NOW as its latest words, and
; sends it to MODEL.
(= (tcw:send $tag $model $now)
   (str:join "" ("!(let* (($base (RoleContext (request:initial-messages \"STANDING\" \"" $now "\") \"COMMANDS\" \"\" () \"\" \"\"))\n"
                 "        ($prompt (request:render (turns:settled (task:full-context $base \"guide\" \"continuation-tick\" \"400000\" 4)))))\n"
                 "   (println! (" $tag " (llm:command \"" $model "\" 100 \"high\" $prompt))))\n")))
(= (tcw:items $value) (case $value (((JsonArray $items) $items) ($not-items ()))))
(= (tcw:canonical-items $items) (map-atom $items $item (preq:canonical $item)))
(= (tcw:first-of $items) (list:take (- (size-atom $items) 1) $items))
(= (tcw:last-of $items) (index-atom $items (- (size-atom $items) 1)))
(= (tcw:text $item)
   (case (preq:get $item "content" JsonNull)
     (((JsonString $text) $text)
      ((JsonArray $parts) (str:join "" (map-atom $parts $part (case (preq:get $part "text" JsonNull) (((JsonString $piece) $piece) ($no-piece ""))))))
      ($no-content ""))))

; A request begins with all of the one before it, how things stood then
; included; to the Anthropic route both are marked at the end of the standing
; text and at their own end, so the second reads the whole first from the cache.
(= (tcw:marked? $block) (nt:contains (preq:canonical $block) "\"cache_control\""))
; Two messages of one side in a row travel as one message of two blocks.
(= (tcw:blocks $body) (tcw:blocks-of (tcw:items (preq:get $body "messages" JsonNull))))
(= (tcw:blocks-of $messages)
   (if (== $messages ()) ()
     (let* (($blocks (tcw:items (preq:get (car-atom $messages) "content" JsonNull))) ($others (tcw:blocks-of (cdr-atom $messages))))
       (union-atom $blocks $others))))
(= (tcw:block-text $block) (case (preq:get $block "text" JsonNull) (((JsonString $text) $text) ($no-text ""))))
(= (tcw:each-begins-with-the-last $root $sdk $core $artifacts $fixture)
   (let* (($world (nq:world $root $sdk $core $artifacts $fixture "task-revision"))
          ($_ (fs:write (nq:path $world "response.body")
                "{\"id\":\"fixture\",\"stop_reason\":\"end_turn\",\"content\":[{\"type\":\"text\",\"text\":\"(nop)\"}],\"usage\":{\"input_tokens\":3,\"output_tokens\":2}}"))
          ($out (nq:output (nq:guest $world "claude-fixture" "petta"
                  (str:join "" ((tcw:prelude $world)
                    "!(map-atom (list:range 0 20) $i (tcf:call-turn ((\"read-file\" (repr $i))) ((str:concat \"inspected source \" (repr $i)))))\n"
                    (tcw:send "FIRST" "claude-fixture" "[now] at nine")
                    "!(let $told (turn:get \"now\" \"\") (tcf:told-turn $told ((\"nop\")) (\"idle\")))\n"
                    (tcw:send "SECOND" "claude-fixture" "[now] at ten"))) ())))
          ($system1 (preq:get (nb:body $world 1) "system" JsonNull)) ($system2 (preq:get (nb:body $world 2) "system" JsonNull))
          ($one (tcw:blocks (nb:body $world 1))) ($two (tcw:blocks (nb:body $world 2))) ($texts (map-atom $two $block (tcw:block-text $block)))
          ($_ (nt:require a-request-begins-with-the-whole-one-before-it
                (and (and (and (nt:contains $out "(FIRST \"(nop)\")") (nt:contains $out "(SECOND \"(nop)\")"))
                          (and (== (preq:canonical $system1) (preq:canonical $system2)) (tcw:marked? $system1)))
                     (and (and (== (size-atom $one) 41) (== (map-atom $one $block (tcw:block-text $block)) (list:take 41 $texts)))
                          (and (and (tcw:marked? (tcw:last-of $one)) (== (map-atom (list:drop 40 $two) $block (tcw:marked? $block)) (True False True)))
                               (and (str:ends-with (tcw:block-text (tcw:last-of $one)) "\n\n[now] at nine") (str:ends-with (tcw:block-text (tcw:last-of $two)) "idle\n\n[now] at ten")))))))
          ($_ (nq:close $world)))
     True))

; On the Responses route somebody's new message only adds to what was sent:
; everything before it is the same, whatever the texts look like.
(= (tcw:only-grows $root $sdk $core $artifacts $fixture)
   (let* (($world (nq:world $root $sdk $core $artifacts $fixture "task-growth"))
          ($_ (fs:write (nq:path $world "response.body")
                "{\"id\":\"fixture\",\"status\":\"completed\",\"output\":[{\"type\":\"message\",\"role\":\"assistant\",\"content\":[{\"type\":\"output_text\",\"text\":\"(nop)\"}]}],\"usage\":{\"input_tokens\":3,\"output_tokens\":2}}"))
          ($out (nq:output (nq:guest $world "openai:fixture-model" "petta"
                  (str:join "" ((tcw:prelude $world)
                    "!(map-atom (list:range 0 10) $i (tcf:accept-kind (str:concat \"message-\" (repr $i)) (str:concat \"[telegram from=\\\"@ada\\\" chat_type=\\\"private\\\" chat_id=\\\"7\\\"]\\nλ _cache_boundary_ _cache_chunk_ [now] \" (repr $i)) \"message\"))\n"
                    (tcw:send "BEFORE" "openai:fixture-model" "[now]")
                    "!(tcf:accept-kind \"new\" \"[telegram from=\\\"@ada\\\" chat_type=\\\"private\\\" chat_id=\\\"7\\\"]\\nA new request\" \"message\")\n"
                    (tcw:send "GROWN" "openai:fixture-model" "[now]"))) ())))
          ($one (tcw:items (preq:get (nb:body $world 1) "input" JsonNull))) ($two (tcw:items (preq:get (nb:body $world 2) "input" JsonNull)))
          ($kept (- (size-atom $one) 1)) ($texts (map-atom $two $item (tcw:text $item)))
          ($_ (nt:require somebodys-new-message-only-adds-to-what-was-sent
                (and (and (nt:contains $out "(BEFORE \"(nop)\")") (nt:contains $out "(GROWN \"(nop)\")"))
                     (and (and (== (size-atom $two) (+ (size-atom $one) 1))
                               (== (tcw:canonical-items (list:take $kept $one)) (tcw:canonical-items (list:take $kept $two))))
                          (let $ninth "[from @ada, in a private Telegram chat (id 7)]\nλ _cache_boundary_ _cache_chunk_ [now] 9"
                            (and (== (tcw:text (tcw:last-of $one)) (str:concat $ninth "\n\n[now]"))
                                 (and (== (index-atom $texts $kept) $ninth)
                                      (== (tcw:text (tcw:last-of $two)) "[from @ada, in a private Telegram chat (id 7)]\nA new request\n\n[now]"))))))))
          ($_ (nq:close $world)))
     True))

(= (tcw:run $root $sdk $core $artifacts $fixture)
   (let* (($_ (tcw:each-begins-with-the-last $root $sdk $core $artifacts $fixture))
          ($_ (tcw:only-grows $root $sdk $core $artifacts $fixture)))
     NativeTaskContextWireCasesPassedV1))
