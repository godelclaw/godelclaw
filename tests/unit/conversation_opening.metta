; A conversation keeps the beginning it began with; what has changed there since
; is told at its end (src/conversation_opening_cetta.metta).
!(import! &self ../native_test_support.metta)
!(import! &self ../../src/task_context_views.metta)
!(import! &self (library json))

!(match &self (= (opening:file) $body) (remove-atom &self (= (opening:file) $body)))
(= (opening:file) (path:join (nt:required-env "HOME") "conversation-opening.json"))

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
          (== $end (str:concat (co:plain-end) "\n\nChanged in your instructions since this conversation began:\nThese lines are new:\nBe kind and patient.\nThese no longer hold:\nBe kind.")))))
!(nt:require so-it-does-for-the-process-after-this-one
   (let* (($_ (change-state! &opening none)) (($beginning $end) (co:sends "[earlier]\nWe began." "You are Ada.\nBe quick.")))
     (and (== $beginning (co:opening "You are Ada.\nBe kind.")) (nt:contains $end "These lines are new:\nBe quick."))))
!(nt:require a-folded-conversation-begins-anew
   (== (co:sends "[earlier]\nWe went on." "You are Ada.\nBe patient.") ((co:opening "You are Ada.\nBe patient.") (co:plain-end))))
!(nt:require so-does-one-with-a-model-spoken-to-in-another-form
   (let* (($_ (tools:begin "deepseek:deepseek-flash")) (($beginning $end) (co:sends "[earlier]\nWe went on." "You are Ada.\nCall your tools.")))
     (and (== $beginning (co:opening "You are Ada.\nCall your tools.")) (== $end (co:plain-end)))))
!(nt:require the-tools-offered-stay-as-well
   (let* (($then (opening:tools)) ($_ (change-state! &tool-list-text "[]")) ($_ (co:sends "[earlier]\nWe went on." "You are Ada.")) ($still (opening:tools))
          ; The process after this one, which has the file alone.
          ($_ (change-state! &opening none)) ($_ (co:sends "[earlier]\nWe went on." "You are Ada.")) ($next (opening:tools))
          ($_ (co:sends "[earlier]\nAnother day." "You are Ada.")) ($today (opening:tools)))
     (and (nt:contains $then "\"shell\"") (and (== $still $then) (and (== $next $then) (== $today "[]"))))))
!(let* (($_ (tools:begin "syn:large:text")) ($_ (nt:all-ran 6))) (println! UNIT_CONVERSATION_OPENING_OK))
