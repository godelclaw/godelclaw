; The cognition scenario on the native ledger (tests/task_context_fixture.metta),
; the store's owner fixed: two messages, the second covering the first; a
; child task of three batches, each a shell call with a result and a read
; without one; a legacy call on the second message; a message accepted after
; the calls; a note on the child, which is the focus. (cog:scenario NAME)
; builds it on the store NAME and answers the legacy call's serial.
!(import! &self ./task_context_fixture.metta)
!(import! &self (library list))

(= (cog:owner) "owner-of-both")
(= (cog:router) (JsonObject ((JsonPair "advertised" (tcf:strings ("tool"))) (JsonPair "executable" (tcf:strings ("tool")))
                             (JsonPair "permitted" (tcf:strings ("tool"))))))
(= (cog:returned $result) (JsonObject ((JsonPair "disposition" (JsonString "returned")) (JsonPair "result" (JsonString $result)))))
(= (cog:serial $captured) (case $captured (((captured $serial $revision $mode $owner) $serial) ($refused $refused))))
(= (cog:ticket $issued) (case $issued (((issued $ticket) $ticket) ($refused $refused))))
(= (cog:text-order $left $right) (<= (str:compare (repr $left) (repr $right)) 0))
(= (cog:call-id $serial) (JsonString (str:join ":" ((cog:owner) (repr $serial) "0"))))
; A batch of a shell call with a result and a read without one.
(= (cog:batch $n)
   (let* (($serial (cog:serial (tcf:capture "task-1" (str:concat "b" (repr $n)) (cog:router) "")))
          ($shell (tcf:strings ("shell" (str:concat "ls " (repr $n)))))
          ($read (JsonObject ((JsonPair "tool" (JsonString "read")) (JsonPair "path" (JsonString "fé \"q\"")))))
          ($commands (JsonArray ($shell $read)))
          ($ticket (cog:ticket (tcf:decide $serial "command" "batch"
                     (tcf:encoded (JsonObject ((JsonPair "commands" $commands) (JsonPair "limit" (JsonNumber "2"))))))))
          ($_ (tcf:call "task-proposal" ($serial "task-1" (tcf:encoded $commands) "admitted" (tcf:rid))))
          ($_ (tcf:attempt $ticket 0 $shell (cog:returned (tcf:repeat (str:concat "line " (str:concat (repr $n) " é\n")) 400))))
          ($_ (tcf:attempt $ticket 1 $read none))
          ($_ (tcf:report $ticket (str:concat "batch " (repr $n)))))
     $ticket))

(= (cog:scenario $name)
   (let* (($_ (change-state! &tcf-candidate (cog:owner)))
          ($_ (tcf:start $name))
          ($_ (tcf:accept-kind "input:a" (str:concat "first message " (tcf:repeat "x" 300)) "message"))
          ($_ (tcf:link-inputs "input:a" ("u1")))
          ($_ (tcf:begin "input:a" "operator-event" none "chat" none))
          ($_ (tcf:accept-kind "input:b" "second é日 message" "message"))
          ($_ (tcf:link-inputs "input:b" ("u1" "u2")))
          ; covers input:a
          ($_ (tcf:begin "input:b" "operator-event" "input:a" "chat" none))
          ($_ (tcf:accept "task-1" "child work"))
          ($_ (tcf:begin "task-1" "continuation-tick" "input:b" "" "input:b"))
          ($batches (map-atom (list:range 0 3) $n (cog:batch $n)))
          ($legacy (cog:serial (tcf:capture "input:b" "legacy" (cog:router) "")))
          ($old (cog:ticket (tcf:decide $legacy "command" "shell" (tcf:encoded (tcf:strings ("echo" "old"))))))
          ($_ (tcf:attempt $old 0 (tcf:strings ("echo" "old")) (cog:returned "old")))
          ; ordered after the calls by their captures
          ($_ (tcf:accept-kind "input:late" "after the calls" "message"))
          ($_ (tcf:note "task-1" "a note on the child" "[]"))
          ($_ (tcf:call "task-focus" ("task-1" (tcf:rid)))))
     $legacy))
