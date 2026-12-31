; A conversation keeps the beginning it began with; what has changed there since
; is told at its end (src/conversation_opening_cetta.metta).
!(import! &self ../native_test_support.metta)
!(import! &self ../../src/task_context_views.metta)
!(import! &self (library json))

!(match &self (= (opening:file) $body) (remove-atom &self (= (opening:file) $body)))
!(bind! &co-file (new-state (path:join (nt:required-env "HOME") "conversation-opening.json")))
(= (opening:file) (get-state &co-file))

(= (co:history $first) ((request:message "user" $first) (request:message "assistant" "((nop))") (request:message "user" "[result]\nidle")))
; What goes out when the standing text reads TEXT: (BEGINNING END), and what is kept of it.
(= (co:sends $first $text)
   (let* (($_ (change-state! &turns-tellings (TellingsV1 () 50))) ($base (RoleContext (request:initial-messages $text "[now]\nFriday.") "(rest seconds)" "" () "" "Say how you feel."))
          ($history (co:history $first)) ($request (turns:settled (request:converse $base $history)))
          ((JsonArray $messages) (json-object-get (json-parse (request:render $request)) "messages"))
          ((JsonString $beginning) (json-object-get (car-atom $messages) "content")) ((JsonString $end) (json-object-get (last $messages) "content")))
     ($beginning $end)))
(= (co:opening $text) (str:join "" ($text "\n\n# Your commands\n\n(rest seconds)\n\nSay how you feel.")))
(= (co:plain-end) "[result]\nidle\n\n[now]\nFriday.")

!(tools:begin "syn:large:text")
!(nt:require a-conversation-begins-with-the-texts-of-its-day
   (== (co:sends "[earlier]\nWe began." "You are Ada.\nBe kind.") ((co:opening "You are Ada.\nBe kind.") (co:plain-end))))
!(nt:require the-beginning-stays-and-what-changed-is-told-at-the-end
   (let ($beginning $end) (co:sends "[earlier]\nWe began.\n\n[now]\nThursday." "You are Ada.\nBe kind and patient.")
     (and (== $beginning (co:opening "You are Ada.\nBe kind."))
          (== $end (str:concat (co:plain-end) "\n\nChanged in your instructions since this conversation began:\nThese parts now read, whole:\n(before the first heading)\nYou are Ada.\nBe kind and patient.")))))
; What a line says depends on where it stands, and how often.
!(nt:require a-part-that-changed-is-told-whole-under-its-heading
   (and (== (opening:changed "# Kitchen\nServe tea\n# Workshop\nRead notes\n# Garden\nWater it" "# Kitchen\nRead notes\n# Workshop\nServe tea\n# Garden\nWater it")
            "These parts now read, whole:\n# Kitchen\nRead notes\n# Workshop\nServe tea")
   (and (== (opening:changed "one\ntwo" "one\ntwo\none") "These parts now read, whole:\n(before the first heading)\none\ntwo\none")
   (and (== (opening:changed "# A\nx\n# B\ny" "# A\nx") "These parts are gone: # B")
   (and (== (opening:changed "# A\nx\n# A\ny" "# A\nx\n# A\nz") "These parts now read, whole:\n# A\nx\n# A\nz")
        (== (opening:changed "# A\nx" "# A\nx") ""))))))
!(nt:require so-it-does-for-the-process-after-this-one
   (let* (($_ (change-state! &opening none)) (($beginning $end) (co:sends "[earlier]\nWe began." "You are Ada.\nBe quick.")))
     (and (== $beginning (co:opening "You are Ada.\nBe kind.")) (nt:contains $end "These parts now read, whole:\n(before the first heading)\nYou are Ada.\nBe quick."))))
!(nt:require a-folded-conversation-begins-anew
   (== (co:sends "[earlier]\nWe went on." "You are Ada.\nBe patient.") ((co:opening "You are Ada.\nBe patient.") (co:plain-end))))
!(nt:require so-does-one-with-a-model-spoken-to-in-another-form
   (let* (($_ (tools:begin "deepseek:deepseek-flash")) (($beginning $end) (co:sends "[earlier]\nWe went on." "You are Ada.\nCall your tools.")))
     (and (== $beginning (co:opening "You are Ada.\nCall your tools.")) (== $end (co:plain-end)))))
; TOOLS are today's from here on, as in the process after this one, which has the
; file alone.
(= (co:later $tools) (let* (($_ (change-state! &tool-list-text $tools)) ($_ (change-state! &opening none)) ($_ (co:sends "[earlier]\nWe went on." "You are Ada."))) (opening:tools)))
(= (co:tools $several) (str:join "" ("[" (str:join "," $several) "]")))
(= (co:tool $name $about) (json-stringify (tools:function $name $about () ())))
(= (co:taking $name $about $argument $means)
   (json-stringify (tools:function $name $about ((JsonPair $argument (JsonObject ((tools:text "type" "string") (tools:text "description" $means))))) ())))
!(nt:require the-tools-offered-stay-while-they-take-the-same
   (let* (($then (opening:tools)) ($first (co:tools ((co:taking "rest" "Rest." "duration" "seconds") (co:tool "walk" "Go.")))) ($_ (co:later $first))
          ($described (co:later (co:tools ((co:taking "rest" "Rest a while." "duration" "how many seconds") (co:tool "walk" "Go on.")))))
          ($told (opening:tools-changed (opening:tools))))
     (and (nt:contains $then "\"shell\"") (and (== $described $first) (nt:contains $told "how many seconds")))))
!(nt:require they-are-todays-once-they-take-something-else
   (let* (($first (co:tools ((co:taking "rest" "Rest." "duration" "seconds") (co:tool "walk" "Go.")))) ($_ (co:later $first))
          ($argument (co:tools ((co:taking "rest" "Rest." "helped" "seconds") (co:tool "walk" "Go.")))) ($_1 (co:later $argument)) ($said (opening:tools-changed (opening:tools)))
          ; A parameter may be called description.
          ($called (co:tools ((co:taking "rest" "Rest." "description" "seconds") (co:tool "walk" "Go.")))) ($_2 (co:later $called)) ($after (opening:tools))
          ($fewer (co:tools ((co:tool "walk" "Go."))))
          (($beginning $end) (let $_ (co:later $fewer) (co:sends "[earlier]\nWe went on." "You are Ada."))))
     (and (== $_1 $argument) (and (== $said "") (and (== $after $called) (and (== (opening:tools) $fewer) (== $beginning (co:opening "You are Ada.\nCall your tools."))))))))
!(nt:require a-new-conversation-has-the-tools-of-its-day
   (let* (($today (co:tools ((co:tool "walk" "Go slowly.")))) ($_ (co:later $today)) ($before (opening:tools)) ($_ (co:sends "[earlier]\nAnother day." "You are Ada.")))
     (and (== $before (co:tools ((co:tool "walk" "Go.")))) (== (opening:tools) $today))))
; Where the tools stay as they were, what today's are like is told.
!(nt:require what-changed-in-the-tools-is-told
   (let* (($_ (change-state! &tool-list-text (str:join "" ("[" (co:tool "look" "Look far.") "," (co:tool "walk" "Go.") "]"))))
          ($then (str:join "" ("[" (co:tool "look" "Look.") "," (co:tool "walk" "Go.") "," (co:tool "swim" "Swim.") "]")))
          ($told (opening:tools-changed $then)) ($same (opening:tools-changed (tools:list-text)))
          ($said (json-stringify (json-object-get (json-parse (co:tool "look" "Look far.")) "function"))))
     (and (== $told (str:join "" ("These are now as follows:\n" $said "\nThese are gone: swim"))) (== $same ""))))
; A beginning that could not be written is written with a later request.
!(nt:require a-beginning-that-could-not-be-written-is-written-later
   (let* (($home (nt:required-env "HOME")) ($good (get-state &co-file)) ($_ (fs:write (path:join $home "blocked") "a file"))
          ($_ (change-state! &co-file (path:join $home "blocked/opening.json"))) (($first $e1) (co:sends "[earlier]\nA full disk." "You are Ada.\nBe calm."))
          ($unwritten (get-state &opening-written)) ($_ (change-state! &co-file $good)) (($second $e2) (co:sends "[earlier]\nA full disk." "You are Ada.\nBe quick."))
          ($_ (change-state! &opening none)) (($next $e3) (co:sends "[earlier]\nA full disk." "You are Ada.\nBe quick.")))
     (and (== $unwritten False) (and (== $first (co:opening "You are Ada.\nBe calm.")) (and (== $second $first) (== $next $first))))))
!(let* (($_ (tools:begin "syn:large:text")) ($_ (nt:all-ran 11))) (println! UNIT_CONVERSATION_OPENING_OK))
