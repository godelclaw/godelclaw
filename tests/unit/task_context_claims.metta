; What a task's context keeps (src/task_context_cetta.metta,
; src/task_context_views.metta), each scenario on a ledger of its own built by
; tests/task_context_fixture.metta: what somebody wrote is never cut; with
; little room the newest result is still there, and a long one keeps its end;
; early evidence survives; an interruption resumes its task; a new message
; starts its own root; a conversation spans frames without merging tasks;
; another ledger's conversation cannot be addressed; a correction survives a
; wait; denied and unexecuted commands have their own results; what is outside
; the view is named, with its notes, and can be listed and read whole; a fresh
; process recovers the request and its uncertainty; retrieval tells an absent
; occurrence from an unavailable store; a new input does not inherit a goal's
; transcript; roots do not share history; a large request is read whole.
!(import! &self ../task_context_fixture.metta)
!(import! &self (library lib_import))
!(import! &self ../../src/task_context_cetta.metta)
!(import! &self ../../src/task_context_views.metta)
!(import! &self ../../src/request_state_cetta.metta)

(= (tcc:requests $view) (task:items $view "requests"))
(= (tcc:transcript $view) (task:items $view "transcript"))
(= (tcc:field $item $key) (json-object-get $item $key))

; The conversation as the agent reads it: the whole of it, or the newest steps
; within a budget of TOKENS at one byte each.
(= (tcc:shown $focus) (task:full-context "BASE" $focus "continuation-tick" "4000000" 1))
(= (tcc:shown-within $focus $tokens)
   (let* (($chosen (context:budget $tokens)) ($text (task:budget-context "BASE" $focus "continuation-tick" "" 1)) ($restored (context:full))) $text))

(= (tcc:get $view $key) (json-object-get $view $key))
(= (tcc:ids $items) (map-atom $items $item (task:string $item "id")))
(= (tcc:dispositions $items) (map-atom $items $item (task:string $item "disposition")))
(= (tcc:last $items) (index-atom $items (- (size-atom $items) 1)))
(= (tcc:projection $request) (task:projection $request "continuation-tick"))
(= (tcc:conversation $request) (task:conversation-projection $request "continuation-tick" 0 0))
; Every page of a step read SIZE characters at a time, joined, without the line
; each page begins with.
(= (tcc:read-all $id $from $size $length)
   (if (>= $from $length) ""
     (let* (($page (task:read $id $from $size)) ($body (str:join "\n\n" (cdr-atom (str:split "\n\n" $page)))))
       (str:concat $body (tcc:read-all $id (+ $from $size) $size $length)))))
(= (tcc:mentions $text $needle) (case (str:find $text $needle) (((TextNotFound $missing) False) ($found True))))
(= (tcc:projection-in-fresh-process $request)
   (let* (($home (nt:required-env "HOME")) ($root (nt:required-env "TEST_REPOSITORY"))
          ($entry (path:join $home "fresh-process.metta")) ($out (path:join $home "fresh-process.json"))
          ($_ (fs:write $entry (str:join "" ("!(import! &self (library lib_import))\n!(import! &self "
                 (preq:repr (path:join $root "src/task_context_cetta.metta")) ")\n!(fs:write " (preq:repr $out)
                 " (state:encoded (task:projection " (preq:repr $request) " \"continuation-tick\")))\n"))))
          ($ran (proc:run ((path:join (nt:required-env "NATIVE_TEST_CORE") "cetta") "--lang" "petta" "--profile" "extended"
                           "--import-mode" "ancestor-walk" "--quiet" $entry) $root inherit 60000 1048576)))
     (json-parse (fs:read-text $out))))

; What somebody wrote is shown whole, however long.
!(let* (($_ (tcf:fresh "fits"))
        ($body (str:join "" ((tcf:repeat "begin " 4000) "CENTRAL_CONSTRAINT" (tcf:repeat " end" 8000))))
        ($_ (tcf:accept-kind "input:fits" $body "message"))
        ($_ (tcf:begin "input:fits" "operator-event" none "" none)))
   (nt:require what-somebody-wrote-is-never-cut
     (and (tcc:mentions (tcc:shown "input:fits") $body) (tcc:mentions (tcc:shown-within "input:fits" 100) $body))))

; With almost no room the newest result is still there, and a long one keeps
; its end.
!(let* (($_ (tcf:fresh "near-full"))
        ($_ (tcf:accept-kind "input:near-full" (tcf:repeat "input " 500) "message"))
        ($_ (tcf:begin "input:near-full" "operator-event" none "" none))
        ($_ (tcf:turn (("write-file" "artifact")) ((tcf:repeat "Committed output; do not repeat. " 200)) "input:near-full" True))
        ($text (tcc:shown-within "input:near-full" 100)))
   (nt:require with-little-room-the-newest-result-is-still-there
     (and (tcc:mentions $text "((write-file \"artifact\"))") (tcc:mentions $text "Committed output; do not repeat."))))
!(let* (($_ (tcf:fresh "failure-tail"))
        ($_ (tcf:call-turn (("compile" "source")) ((str:concat (tcf:repeat "compiler preamble " 4000) "FINAL_FAILURE: theorem remains unproved"))))
        ($text (tcc:shown "guide")))
   (nt:require a-long-result-keeps-its-end
     (and (tcc:mentions $text "FINAL_FAILURE: theorem remains unproved") (tcc:mentions $text "tokens left out; (task-read \""))))

; Early evidence survives in the task's view where the protected view loses it.
!(let* (($_ (tcf:fresh "early"))
        ($_ (tcf:call-turn (("read-file" "contract.lean")) ("EARLY_FACT: requires finite evidence")))
        ($_ (map-atom (list:range 0 6) $i (tcf:call-turn (("read-file" (str:concat "file-" (repr $i)))) ((str:concat "unrelated observation " (repr $i))))))
        ; The protected view: the focus and its open requests, and at most two receipts.
        ($protected (str:concat (repr (tcf:call "request-protected" ("guide"))) (repr (tcf:call "actions" ((protected "guide"))))))
        ($view (tcc:projection "guide")))
   (nt:require early-evidence-survives-where-the-protected-view-loses-it
     (and (and (tcc:mentions $protected "unrelated observation 5") (not (tcc:mentions $protected "EARLY_FACT")))
          (and (tcf:has $view "EARLY_FACT") (== (size-atom (tcc:transcript $view)) 7)))))

; Answering an interruption resumes the original task after a restart.
!(let* (($_ (tcf:fresh "interruption"))
        ($_ (tcf:call-turn (("read-file" "contract.lean")) ("retain this finding")))
        ($_ (tcf:accept-kind "question" "Quick question about the current task" "message"))
        ($_ (tcf:begin "question" "operator-event" "guide" "research" "guide"))
        ($_ (tcf:turn (("help" "read-file")) ("help text") "question" True))
        ($_ (tcf:settle "question"))
        ($addressed (tcf:dispose "question" "addressed" "answered"))
        ($current (tcf:state-value "context_focus"))
        ($resumed (tcf:call "task-resume" ($current)))
        ($view (tcc:projection-in-fresh-process "guide")))
   (nt:require answering-an-interruption-resumes-the-original-task
     (and (and (== $addressed ok) (== $resumed "guide"))
          (and (== (tcc:ids (tcc:requests $view)) ("guide" "question")) (tcf:has $view "retain this finding")))))

; A new operator message does not inherit an unrelated active root.
!(let* (($_ (tcf:fresh "new-message"))
        ($_ (tcf:call-turn (("read-file" "old")) ("old task evidence")))
        ($_ (tcf:accept-kind "new" "A separate question" "message"))
        ($_ (tcf:begin "new" "operator-event" "guide" "research" none))
        ($view (tcc:projection "new")))
   (nt:require a-new-message-does-not-inherit-an-unrelated-root
     (and (== (task:string $view "root") "new")
          (and (== (tcc:ids (tcc:requests $view)) ("new")) (not (tcf:has $view "old task evidence"))))))

; A conversation spans independent frames without merging their tasks.
!(let* (($_ (tcf:fresh "frames"))
        ($_ (tcf:call-turn (("read-file" "source-a")) ("same source observation")))
        ($first (tcc:conversation "guide"))
        ($identity (task:string (index-atom (tcc:transcript $first) 1) "id"))
        ($_ (tcf:note "guide" "Finding from A" (tcf:encoded (tcf:strings ($identity)))))
        ($_ (tcf:accept-kind "unrelated" "Unrelated group post" "notification"))
        ($_ (tcf:begin "unrelated" "channel-event" "guide" "group" none))
        ($_ (tcf:turn (("read-file" "source-b")) ("same source observation") "unrelated" True))
        ($view (tcc:conversation "unrelated"))
        ($pairs (tcc:transcript $view))
        ($root (task:string $view "root"))
        ($results (map-atom (filter-atom $pairs $p (not (== (task:string $p "disposition") "input"))) $q (task:string $q "result")))
        ($note (car-atom (task:items $view "notes"))))
   (nt:require a-conversation-spans-frames-without-merging-tasks
     (and (and (== $root (task:string $first "root")) (and (== (task:string $view "task_root") "unrelated") (== (task:string $view "focus") "unrelated")))
          (and (and (== (map-atom $pairs $p (task:string $p "request")) ("guide" "guide" "unrelated" "unrelated"))
                    (== (size-atom (unique-atom (tcc:ids $pairs))) 4))
               (and (and (== $results ("same source observation" "same source observation")) (== (task:string $note "text") "Finding from A"))
                    (and (and (== (task:string (tcc:projection "unrelated") "root") "unrelated")
                              (str:starts-with (task:history "guide" 0 20) "Steps 0 to 0 of 1. "))
                         (and (str:starts-with (task:history $root 0 20) "Steps 0 to 3 of 4. ")
                              (== (task:read $identity 0 8192) "(read-file \"source-a\")\nsame source observation"))))))))

; Another ledger's conversation cannot be addressed.
!(let* (($_ (tcf:fresh "foreign-scope")))
   (nt:require another-ledgers-conversation-cannot-be-addressed
     (== (tcc:projection "conversation:foreign") (Error task:projection another-ledger))))

; A correction made during a wait survives until the correlated resumption.
!(let* (($_ (tcf:fresh "correction"))
        ($_ (tcf:call-turn (("read-file" "contract")) ("earlier finding")))
        ($waiting (tcf:dispose "guide" "waiting-user" "awaiting the operator"))
        ($_ (tcf:accept "correction" "Keep the source-inspection qualification."))
        ($_ (tcf:begin "correction" "operator-event" "guide" "" none))
        ($_ (tcf:dispose "correction" "addressed" "retained the correction"))
        ($open-wait (tcf:call "task-resume" ("correction")))
        ($reopened (tcf:dispose "guide" "reopen" "the operator answered"))
        ($_ (tcf:accept "review" "peer review"))
        ($_ (tcf:begin "review" "channel-event" none "" "guide"))
        ($view (tcc:projection "review")))
   (nt:require a-correction-during-a-wait-survives-until-resumption
     (and (and (== $waiting ok) (and (== $open-wait none) (== $reopened ok)))
          (and (== (task:string $view "root") "guide")
               (and (tcf:has $view "Keep the source-inspection qualification.") (tcf:has $view "earlier finding"))))))

; Denied and unexecuted commands have their own results.
!(let* (($_ (tcf:fresh "unexecuted"))
        ($_ (tcf:call-turn (("read-file" "missing") ("send" "premature claim")) ("read failed: missing")))
        ($view (tcc:projection "guide")))
   (nt:require unexecuted-commands-have-their-own-results
     (and (== (tcc:dispositions (tcc:transcript $view)) ("returned" "not_run"))
          (and (== (tcc:get $view "pending") JsonNull) (== (size-atom (tcf:call "actions" ("all"))) 1)))))

; What is outside the view is named, its notes stay in view, and its exact text
; can be read page by page.
!(let* (($_ (tcf:fresh "notes-pending"))
        ($text (tcf:repeat "ž🙂 source observation " 500))
        ($_ (tcf:call-turn (("read-file" "large")) ($text)))
        ($_ (tcf:call-turn (("read-file" "small") ("send" "not executed")) ("newest result")))
        ($identity (task:string (car-atom (tcc:transcript (tcc:projection "guide"))) "id"))
        ($_ (tcf:note "guide" "Earlier source supports a conditional result, not unconditional success." (tcf:encoded (tcf:strings ($identity)))))
        ($shown (tcc:shown-within "guide" 400))
        ($whole (str:concat "(read-file \"large\")\n" $text)))
   (nt:require what-is-outside-the-view-is-named-and-read-whole
     (and (and (tcc:mentions $shown "not run") (not (tcc:mentions $shown "source observation ž")))
          (and (and (tcc:mentions $shown "are outside this view; (task-history 0) lists them.")
                    (tcc:mentions $shown "Earlier source supports a conditional result"))
               (and (== (task:read $identity 0 100000) $whole)
                    (== (tcc:read-all $identity 0 173 (str:char-length $whole)) $whole))))))

; Every step outside the view is listed by its identity and read whole.
(= (tcc:listed $from)
   (let* (($page (task:history "guide" $from 7)) ($rows (cdr-atom (str:split "\n" $page))))
     (if (tcc:mentions $page ") goes on") (preq:append $rows (tcc:listed (+ $from 7))) $rows)))
!(let* (($_ (tcf:fresh "archive-index"))
        ($_ (map-atom (list:range 0 25) $i (tcf:call-turn (("read-file" (repr $i))) ((str:concat "result " (repr $i))))))
        ($ids (tcc:ids (tcc:transcript (tcc:projection "guide"))))
        ($rows (tcc:listed 0))
        ($wrong (filter-atom (list:range 0 25) $i
                  (not (and (== (index-atom $rows $i) (str:join "" ((repr $i) "  " (index-atom $ids $i) "  (read-file \"" (repr $i) "\")")))
                            (== (task:read (index-atom $ids $i) 0 8192) (str:join "" ("(read-file \"" (repr $i) "\")\nresult " (repr $i)))))))))
   (nt:require every-earlier-step-is-listed-and-read-whole
     (and (== (size-atom $rows) 25) (and (== $wrong ()) (tcc:mentions (tcc:shown-within "guide" 300) "(task-history 0) lists them.")))))

; A fresh process recovers the original request and the uncertainty of a
; command that never returned.
!(let* (($_ (tcf:fresh "uncertain"))
        ($_ (tcf:call-turn (("write-file" "artifact" "text")) (none)))
        ($view (tcc:projection-in-fresh-process "guide"))
        ($record (tcf:call "request-record" ("guide" 0))))
   (nt:require a-fresh-process-recovers-the-request-and-its-uncertainty
     (and (== (task:string (car-atom (tcc:transcript $view)) "disposition") "uncertain")
          (== (task:string (car-atom (tcc:requests $view)) "content")
              "Explain the API conditions; distinguish source inspection from compilation."))))

; Retrieval tells an absent occurrence from an unavailable store.
!(let* (($_ (tcf:fresh "retrieval"))
        ($_ (tcf:call-turn (("read-file" "source")) ("retained evidence")))
        ($pair (car-atom (tcc:transcript (tcc:projection "guide"))))
        ($id (task:string $pair "id"))
        ($want "(read-file \"source\")\nretained evidence")
        ($first (== (task:read $id 0 8192) $want))
        ($parts (str:split ":" $id))
        ($absent (task:read (str:join ":" ((index-atom $parts 0) (index-atom $parts 1) "999999")) 0 8192))
        ($_ (tcf:stop))
        ($unavailable (task:read $id 0 8192))
        ($_ (tcf:start "retrieval"))
        ($again (== (task:read $id 0 8192) $want)))
   (nt:require retrieval-tells-an-absent-occurrence-from-an-unavailable-store
     (and (and $first $again)
          (and (== $absent (Error task-read unknown-call-identity))
               (case $unavailable (((Error db:connect $why) True) ($other-failure False)))))))

; A new input does not inherit an autonomous goal's transcript.
!(let* (($_ (tcf:fresh "goal"))
        ($_ (tcf:accept "goal:old" "autonomous goal"))
        ($_ (tcf:begin "goal:old" "autonomous-trigger" none "" none))
        ($_ (tcf:turn (("read-file" "old-goal")) ("irrelevant goal observation") "goal:old" True))
        ($_ (tcf:accept-kind "new-message" "a new user task" "message"))
        ($_ (tcf:begin "new-message" "operator-event" "goal:old" "" none)))
   (nt:require a-new-input-does-not-inherit-a-goals-transcript
     (not (tcf:has (tcc:projection "new-message") "irrelevant goal"))))

; Task roots do not share tool history.
!(let* (($_ (tcf:fresh "roots"))
        ($_ (tcf:call-turn (("read-file" "private-a")) ("task A observation")))
        ($_ (tcf:accept "other" "unrelated task"))
        ($_ (tcf:begin "other" "operator-event" none "" none)))
   (nt:require task-roots-do-not-share-tool-history
     (not (tcf:has (tcc:projection "other") "task A observation"))))

; A large request is read whole, at once or page by page.
!(let* (($_ (tcf:fresh "large"))
        ($asked (str:trim (tcf:repeat "original constraint " 10000)))
        ($_ (tcf:accept "large" $asked))
        ($_ (tcf:begin "large" "operator-event" none "" none)))
   (nt:require a-large-request-is-read-whole
     (and (== (task:read "task-input:large" 0 1000000) $asked)
          (== (tcc:read-all "task-input:large" 0 39000 (str:char-length $asked)) $asked))))

!(let* (($_ (tcf:stop)) ($_ (nt:all-ran 17))) (println! UNIT_TASK_CONTEXT_CLAIMS_OK))
