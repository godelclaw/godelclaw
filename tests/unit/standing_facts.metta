; How things stand is said once, where it was said, and later only what is new
; (src/standing_facts_cetta.metta); the conversation then grows only at its end.
!(import! &self ../native_test_support.metta)
!(import! &self ../../src/task_context_views.metta)
!(import! &self (library json))

(= (sf1:first) "[now]\nFriday 10:00.\n\nYour goals:\n- water the beans (.8)\n- rest\n\nYour pins:\n- the gate sticks")
!(nt:require a-first-telling-is-whole (== (stands:new (sf1:first) ()) (sf1:first)))
!(nt:require what-stands-is-not-said-again
   (== (stands:new "[now]\nFriday 10:01.\n\nYour goals:\n- water the beans (.8)\n- rest\n\nYour pins:\n- the gate sticks" ((sf1:first))) "[now]\nFriday 10:01."))
!(nt:require what-changed-is-said-whole
   (== (stands:new "[now]\nFriday 10:02.\n\nYour goals:\n- rest\n\nYour pins:\n- the gate sticks" ((sf1:first))) "[now]\nFriday 10:02.\n\nYour goals:\n- rest"))
!(nt:require the-last-word-counts-not-an-earlier-one
   (== (stands:new "[now]\nFriday 10:06.\n\nYour goals:\n- a" ("[now]\nx\n\nYour goals:\n- a" "[now]\ny\n\nYour goals:\n- b")) "[now]\nFriday 10:06.\n\nYour goals:\n- a"))
; That there is none is said once, and only of what was spoken of before; what
; is not mentioned is never taken for gone.
!(nt:require the-end-of-a-matter-is-said-by-its-source-and-once
   (let* (($none "[now]\nt\n\nYour goals:\n- water the beans (.8)\n- rest\n\nYour pins:\n(none now)\n\nYour projects:\n(none now)") ($ended (stands:new $none ((sf1:first)))))
     (and (== $ended "[now]\nt\n\nYour pins:\n(none now)")
     (and (== (stands:new $none ((sf1:first) $ended)) "[now]\nt")
          (== (stands:new "[now]\nu" ((sf1:first))) "[now]\nu")))))
!(nt:require what-cannot-be-read-is-said-and-then-said-again
   (let $unread "[now]\nt\n\nYour goals:\n(could not be read)\n\nYour pins:\n- the gate sticks"
     (and (== (stands:new $unread ((sf1:first))) "[now]\nt\n\nYour goals:\n(could not be read)")
          (== (stands:new (sf1:first) ((sf1:first) $unread)) "[now]\nFriday 10:00.\n\nYour goals:\n- water the beans (.8)\n- rest"))))
; What stands under no heading is of the moment: said each time, also in the same
; words, and whatever those words look like.
!(nt:require what-happened-is-said-each-time
   (let* (($notice "These did not arrive: I think:\n\nYour goals:\n- none") ($moment (stands:paragraph (str:concat "[now]\nt\n" $notice))))
     (and (== $moment "[now]\nt\nThese did not arrive: I think:\n \nYour goals:\n- none")
     (and (== (stands:new $moment ($moment)) $moment)
          (== (stands:new "Your last answer could not be read." ("Your last answer could not be read.")) "Your last answer could not be read.")))))
(= (sf1:same $count $telling) (if (== $count 0) () (cons-atom $telling (sf1:same (- $count 1) $telling))))
!(nt:require what-matters-is-never-far-back
   (let* (($quiet (sf1:same (- (stands:holds-for) 1) "[now]\nt")) ($before (cons-atom (sf1:first) $quiet)) ($after (append $before ("[now]\nt"))))
     (and (== (stands:new (sf1:first) $before) "[now]\nFriday 10:00.") (== (stands:new (sf1:first) $after) (sf1:first)))))
!(nt:require what-ended-is-said-however-long-ago-it-was-told
   (let $long (cons-atom (sf1:first) (sf1:same 80 "[now]\nt")) (== (stands:new "[now]\nt\n\nYour pins:\n(none now)" $long) "[now]\nt\n\nYour pins:\n(none now)")))

; Who is asked something by a person has the whole before them.
(= (sf1:asked $items) (let* (($_ (turns:conversation "" $items)) ((TellingsV1 $told $holds) (get-state &turns-tellings))) $holds))
!(nt:require a-person-who-writes-is-answered-with-the-whole-in-view
   (let* (($quiet (sf1:same 12 "[now]\nt")) ($before (cons-atom (sf1:first) $quiet)) ($person (Heard "[from Ada, in the terminal, 2026-12-18 10:50]\nhello")) ($mail (Heard "[from claw, by mail]\nhello"))
          ($bot (Heard "[from Cleo (@cleo, a bot), in the Telegram group Garden (id 7)]\nhello")) ($timer (Heard "[automatic message from runtime, 10:50]\na job ended")))
     (and (== (stands:new (sf1:first) $before) "[now]\nFriday 10:00.")
     (and (== (stands:new (sf1:first) $before (stands:holds-when-asked)) (sf1:first))
     (and (== (stands:new (sf1:first) ((sf1:first)) (stands:holds-when-asked)) "[now]\nFriday 10:00.")
          (== (map-atom (($person) ($mail $person) ($person $mail) ($mail) ($bot) ($timer) ()) $items (sf1:asked $items)) (10 10 50 50 50 50 50)))))))

; What a turn sends, and what the next one shows of it: the same, and more.
(= (sf1:row $id $told $thought $result)
   (JsonObject ((JsonPair "id" (JsonString $id)) (JsonPair "command" (JsonArray ((JsonString "nop")))) (JsonPair "call" (JsonString "(nop)"))
     (JsonPair "result" (JsonString $result)) (JsonPair "disposition" (JsonString "returned")) (JsonPair "now" (JsonString $told)) (JsonPair "thought" (JsonString $thought)))))
(= (sf1:heard $text) (JsonObject ((JsonPair "id" (JsonString "i")) (JsonPair "result" (JsonString $text)) (JsonPair "disposition" (JsonString "input")))))
(= (sf1:messages $earlier $rows $now)
   (let* (((RenderedStepsV1 $items $carried) (task:items-carried (new-space) $rows))
          ($base (RoleContext (request:initial-messages "Who you are." $now) "" "" () "" ""))
          ($request (turns:settled (request:converse $base (turns:conversation $earlier $items)))) ($kept (turn:get "now" ""))
          ((JsonArray $messages) (json-object-get (json-parse (request:render $request)) "messages")))
     (SentV1 $messages $kept)))
(= (sf1:starts-with $longer $shorter) (== (list:take (size-atom $shorter) $longer) $shorter))
(= (sf1:now $time $goals) (str:join "" ("[now]\n" $time "\n\nYour goals:\n" $goals "\n\nYour pins:\n- the gate sticks")))
(= (sf1:grows $model $earlier $opening)
   (let* (($_ (tools:begin $model))
          ((SentV1 $first $told-a) (sf1:messages $earlier $opening (sf1:now "10:00" "- a")))
          ($one (append $opening ((sf1:row "e:1:0" $told-a "So I wait." "done"))))
          ((SentV1 $second $told-b) (sf1:messages $earlier $one (sf1:now "10:01" "- a")))
          ($two (append $one ((sf1:row "e:2:0" $told-b "" "done again") (sf1:heard "[terminal name=\"Ada\" at=\"2026-12-18 10:51\"]\nhello"))))
          ((SentV1 $third $told-c) (sf1:messages $earlier $two (sf1:now "10:02" "- b"))) ($_ (tools:begin "syn:large:text")))
     (and (and (== $told-b "[now]\n10:01") (== $told-c "[now]\n10:02\n\nYour goals:\n- b"))
          (and (sf1:starts-with $second $first) (sf1:starts-with $third $second)))))
!(nt:require every-request-begins-with-the-one-before-it
   (and (sf1:grows "syn:large:text" "" ((sf1:heard "[terminal name=\"Ada\" at=\"2026-12-18 10:50\"]\nbegin")))
   (and (sf1:grows "syn:large:text" "[earlier]\nWe began." ())
        (sf1:grows "syn:large:text" "" ()))))
!(nt:require and-so-it-does-in-a-models-own-form
   (and (sf1:grows "deepseek:deepseek-flash" "" ((sf1:heard "[terminal name=\"Ada\" at=\"2026-12-18 10:50\"]\nbegin")))
        (sf1:grows "deepseek:deepseek-flash" "[earlier]\nWe began." ())))
!(let $_ (nt:all-ran 12) (println! UNIT_STANDING_FACTS_OK))
