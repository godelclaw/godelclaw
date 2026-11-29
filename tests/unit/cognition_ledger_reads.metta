; The cognition side's readers on the native ledger: a scenario written the
; way the agents' turns write it (tests/task_context_fixture.metta, the
; store's owner fixed), read back through task_context_views and
; context_compaction. A note from the cognition side lands on the focused
; task; the window checkpoint is published once and a stale write is refused;
; the calls the renderer reports carrying are the rows with a result, and
; reporting them leaves exactly those in the turn frame as presented, for the
; answered prompt to mark;
; the topics keep a name in any script, its notes, and the quiet conversation.
!(import! &self ../cognition_fixture.metta)
!(import! &self (library list))
!(import! &self ../../src/task_context_views.metta)
!(import! &self ../../src/context_compaction.metta)

!(let* (($legacy (cog:scenario "cognition"))
        ; The cognition side.
        ($noted (task-note "noted from the cognition side"))
        ($projection (state:encoded (task:projection "task-1" "continuation-tick")))
        ($published (context:write-checkpoint "task-1" none
                      (JsonObject ((JsonPair "version" (JsonNumber "1")) (JsonPair "start" (JsonNumber "2")) (JsonPair "summary" (JsonString "s"))))))
        ($stale (context:write-checkpoint "task-1" none (JsonObject ((JsonPair "start" (JsonNumber "3"))))))
        ($saved (task:saved-start "task-1"))
        ($pairs (task:items (task:conversation-projection "task-1" "tick" 0 0) "transcript"))
        ($carried (task:carried-ids $pairs))
        ($reported (task:report-carried $pairs))
        ($presented (turn:get "presented" ())))
   (nt:require the-cognition-side-reads-and-writes-its-records
     (and (and (and (str:starts-with $noted "TASK_NOTE_SAVED") (tcf:has-text $projection "noted from the cognition side"))
               (tcf:has-text (repr $published) "ContextPublished"))
          (and (and (tcf:has-text (repr $stale) "context-checkpoint-changed") (== $saved 2))
               (and (== (list:sort-by cog:text-order $carried) (list:sort-by cog:text-order (map-atom (0 1 2 $legacy) $s (cog:call-id $s))))
                    (and (== $reported 1) (== $presented (map-atom $carried $id (case $id (((JsonString $text) $text)))))))))))

!(let* (($l0 (topics)) ($l1 (topics:context)) ($l2 (topic-select "research é")) ($l3 (topic-note "notes \"q\" é"))
        ($l4 (topics)) ($l5 (topics:context)) ($l6 (topic-select "conversation")) ($l7 (topics:context))
        ($l8 (topic-select "research é")) ($l9 (topic-note "second")) ($l10 (topics)) ($l11 (topics:context))
        ($lines ($l0 $l1 $l2 $l3 $l4 $l5 $l6 $l7 $l8 $l9 $l10 $l11)))
   (nt:require topics-keep-a-name-in-any-script-its-notes-and-the-quiet-conversation
     (and (and (== (size-atom $lines) 12)
               (and (== (index-atom $lines 2) "active topic: research é") (== (index-atom $lines 3) "saved topic notes: research é")))
          (and (and (tcf:has-text (index-atom $lines 5) "TOPIC_NOTES") (tcf:has-text (index-atom $lines 5) "notes \\\"q\\\" é"))
               (and (== (index-atom $lines 7) "")
                    (and (tcf:has-text (index-atom $lines 10) "\"name\":\"research é\",\"revision\":2")
                         (tcf:has-text (index-atom $lines 11) "second")))))))

!(let* (($_ (tcf:stop)) ($_ (nt:all-ran 2))) (println! UNIT_COGNITION_LEDGER_READS_OK))
