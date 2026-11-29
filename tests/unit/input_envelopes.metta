; Retry envelopes keep their occurrences and independent work across
; restarts. A batch whose inputs a later batch of the same chat and kind holds
; is covered by it, nested retries included, and every source, note and slot
; stays readable; a partial overlap, the same text with other occurrences,
; another chat, another kind or a task kept on purpose is not covered; a
; repeated batch is the same batch, and a batch's inputs never change.
!(import! &self ../task_context_fixture.metta)
!(import! &self (library list))
!(import! &self ../../src/task_context_views.metta)

; The inputs FROM .. TO-1 as the ledger keeps them: text, in sorted order.
(= (env:inputs $from $to) (list:sort (map-atom (list:range $from $to) $n (repr $n))))
(= (env:batch $key $inputs $text $chat $kind)
   (let* (($content (if (== $text none) (str:concat $key ": complete input") $text))
          ($_ (tcf:accept-kind $key $content $kind))
          ($linked (tcf:link-inputs $key $inputs))
          ($_ (tcf:begin $key "operator-event" none $chat none)))
     $linked))
(= (env:message $key $inputs) (env:batch $key $inputs none "private" "message"))
(= (env:rows) (tcf:call "request-rows" (all)))
(= (env:statuses) (map-atom (env:rows) $row (index-atom $row 3)))
(= (env:active) (filter-atom (env:rows) $row (== (index-atom $row 3) "active")))
(= (env:field $object $name) (json-object-get $object $name))
(= (env:text $value) (case $value (((JsonString $text) $text) ($other ""))))
(= (env:items $value) (case $value (((JsonArray $items) $items) ($other ()))))

!(let* (($_ (tcf:start "nested"))
        ($_ (env:message "input:a" (env:inputs 0 128)))
        ($_ (tcf:note "input:a" "Still need to inspect the original contract" "[]"))
        ($before (task:items (task:conversation-projection "input:a" "tick" 0 0) "transcript"))
        ($_ (env:message "input:b" (env:inputs 0 146)))
        ($_ (env:message "input:c" (env:inputs 0 147)))
        ($_ (tcf:settle "input:c"))
        ($view (task:items (task:conversation-projection "input:c" "tick" 0 0) "transcript"))
        ($family (state:encoded (task:projection "input:c" "continuation-tick")))
        ($source (task:read "task-input:input:a" 0 8192))
        ($linked (map-atom (list:range 0 150) $n (not (== (tcf:call "linked" ((repr $n))) ()))))
        ($resumed (tcf:call "task-resume" ("input:a"))))
   (nt:require nested-retries-keep-all-sources-progress-and-stable-slots
     (and (and (== (env:active) ()) (not (preq:member? "achieved" (env:statuses))))
          (and (and (== (size-atom $view) 3) (== (env:field (car-atom $before) "id") (env:field (car-atom $view) "id")))
               (and (and (tcf:has-text (env:text (env:field (car-atom $view) "result")) "covered by input:b")
                         (== (env:field (index-atom $view 2) "result") (JsonString "input:c: complete input")))
                    (and (and (== (size-atom (env:items (env:field (json-parse $family) "requests"))) 3)
                              (tcf:has-text (env:text (env:field (car-atom (env:items (env:field (json-parse $family) "notes"))) "text")) "Still need"))
                         (and (and (tcf:has-text (env:text (env:field $source "text")) "\"result\":\"input:a: complete input\"")
                                   (== $linked (map-atom (list:range 0 150) $n (< $n 147))))
                              (== $resumed "input:c"))))))))

; Neither a partial overlap, nor the same text with other occurrences, nor
; another chat or kind, nor a task kept on purpose is covered.
!(let* (($_ (tcf:start "independent"))
        ($_ (env:batch "input:a" ("1" "2") "same text" "private" "message"))
        ($_ (env:batch "input:other-occurrences" ("3" "4") "same text" "private" "message"))
        ($_ (env:batch "input:partial" ("2" "5") none "private" "message"))
        ($_ (env:batch "input:other-chat" ("1" "2" "6") none "group" "message"))
        ($_ (env:batch "input:other-kind" ("1" "2" "7") none "private" "notification"))
        ; checked before the keep: a keep would reopen a batch already covered
        ($before-keep (env:statuses))
        ($_ (tcf:dispose "input:a" "keep" "An independent continuing task"))
        ($_ (env:batch "input:superset" ("1" "2" "8") none "private" "message")))
   (nt:require partial-overlap-duplicate-text-scope-kind-and-a-kept-task-do-not-cover
     (and (and (== (size-atom (env:active)) 6) (not (preq:member? "covered" (env:statuses))))
          (not (preq:member? "covered" $before-keep)))))

; A repeated batch is the same batch; a batch's inputs never change; a reopened
; batch stays active beside the one that would have covered it.
!(let* (($_ (tcf:start "idempotent"))
        ($_ (env:message "input:a" ("1" "2")))
        ($_ (env:message "input:b" ("1" "2" "3")))
        ($again (env:message "input:b" ("1" "2" "3")))
        ($changed (tcf:link-inputs "input:a" ("1" "2" "4")))
        ($reopened (tcf:dispose "input:a" "reopen" "Independent work remains"))
        ($_ (env:message "input:c" ("1" "2" "3" "4"))))
   (nt:require retries-are-idempotent-and-input-membership-is-immutable
     (and (and (== $again ok) (== $changed conflict))
          (and (== $reopened ok) (preq:member? "input:a" (map-atom (env:active) $row (index-atom $row 1)))))))

!(let* (($_ (tcf:stop)) ($_ (nt:all-ran 3))) (println! UNIT_INPUT_ENVELOPES_OK))
