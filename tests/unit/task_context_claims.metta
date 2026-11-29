; What a task's context keeps (src/task_context_cetta.metta,
; src/task_context_views.metta), each scenario on a ledger of its own built by
; tests/task_context_fixture.metta: an input that fits is not cut; the latest
; receipt and a failure's tail survive compaction; early evidence survives;
; an interruption resumes its task; a new message starts its own root; a
; conversation spans frames without merging tasks; another ledger's
; conversation cannot be addressed; a correction survives a wait; denied and
; unexecuted commands have their own results; notes, pending work and exact
; sources survive compaction; the archive recovers every evicted pair; a
; fresh process recovers the request and its uncertainty; retrieval tells an
; absent occurrence from an unavailable store; a new input does not inherit a
; goal's transcript; roots do not share history; a large request uses a
; recoverable frame.
!(import! &self ../task_context_fixture.metta)
!(import! &self (library lib_import))
!(import! &self ../../src/task_context_cetta.metta)
!(import! &self ../../src/task_context_views.metta)

(= (tcc:requests $view) (task:items $view "requests"))
(= (tcc:transcript $view) (task:items $view "transcript"))
(= (tcc:field $item $key) (json-object-get $item $key))

; An input that fits is not cut to an arbitrary share of the window.
!(let* (($_ (tcf:fresh "fits"))
        ($body (str:join "" ((tcf:repeat "begin " 400) "CENTRAL_CONSTRAINT" (tcf:repeat "end " 400))))
        ($_ (tcf:accept-kind "input:fits" $body "message"))
        ($_ (tcf:begin "input:fits" "operator-event" none "" none))
        ($view (task:compact (task:projection "input:fits" "continuation-tick") 5000 1))
        ($first (car-atom (tcc:requests $view))))
   (nt:require an-input-that-fits-is-not-cut
     (and (nt:equal (tcc:field $first "content") (JsonString $body))
          (not (== (tcc:field $first "truncated") (JsonBool True))))))

(= (tcc:get $view $key) (json-object-get $view $key))
(= (tcc:text-of $value) (case $value (((JsonString $text) $text) ($not-text ""))))
(= (tcc:ids $items) (map-atom $items $item (task:string $item "id")))
(= (tcc:dispositions $items) (map-atom $items $item (task:string $item "disposition")))
(= (tcc:last $items) (index-atom $items (- (size-atom $items) 1)))
(= (tcc:truthy $value)
   (case $value ((JsonNull False) ((JsonBool False) False) ((JsonBool false) False) ((JsonString "") False)
                 ((JsonArray ()) False) ((JsonObject ()) False) ($present True))))
(= (tcc:bytes $view) (str:byte-length (state:encoded $view)))
(= (tcc:projection $request) (task:projection $request "continuation-tick"))
(= (tcc:conversation $request) (task:conversation-projection $request "continuation-tick" 0 0))
; Every page of a pair read SIZE characters at a time, joined.
(= (tcc:read-all $id $offset $size)
   (let* (($page (task:read $id $offset $size)) ($text (tcc:text-of (tcc:get $page "text"))))
     (case (tcc:get $page "next")
       ((JsonNull $text)
        ($next (str:concat $text (tcc:read-all $id (str:string->number (tcf:encoded $next)) $size)))))))
(= (tcc:same-json $a $b) (== (state:encoded $a) (state:encoded $b)))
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

; The latest effect receipt survives compaction of a nearly full input.
!(let* (($_ (tcf:fresh "near-full"))
        ($_ (tcf:accept-kind "input:near-full" (tcf:repeat "input " 500) "message"))
        ($_ (tcf:begin "input:near-full" "operator-event" none "" none))
        ($_ (tcf:turn (("write-file" "artifact")) ((tcf:repeat "Committed output; do not repeat. " 200)) "input:near-full" True))
        ($source (tcc:projection "input:near-full"))
        ($budget (+ (str:char-length (state:encoded (state:json-set $source "transcript" (JsonArray ())))) 100))
        ($view (task:compact $source $budget 1))
        ($kept (tcc:transcript $view)) ($all (tcc:transcript $source)))
   (nt:require a-nearly-full-input-keeps-the-latest-effect-receipt
     (and (not (== $kept ()))
          (if (== $kept ()) False
            (and (== (task:string (tcc:last $kept) "id") (task:string (tcc:last $all) "id"))
                 (and (== (task:string (tcc:last $kept) "disposition") "returned")
                      (<= (str:char-length (state:encoded $view)) $budget)))))))

; The latest preview keeps a failure's tail when the window allows it.
!(let* (($_ (tcf:fresh "failure-tail"))
        ($_ (tcf:call-turn (("compile" "source")) ((str:concat (tcf:repeat "compiler preamble " 1000) "FINAL_FAILURE: theorem remains unproved"))))
        ($kept (tcc:transcript (task:compact (tcc:projection "guide") 5500 1)))
        ($preview (if (== $kept ()) "" (task:string (tcc:last $kept) "result_preview"))))
   (nt:require the-latest-preview-keeps-the-failure-tail
     (and (case (str:find $preview "FINAL_FAILURE") (((TextNotFound $missing) False) ($found True)))
          (> (str:char-length $preview) 2000))))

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
        ($note (car-atom (task:items $view "notes")))
        ($read (json-parse (tcc:text-of (tcc:get (task:read $identity 0 8192) "text")))))
   (nt:require a-conversation-spans-frames-without-merging-tasks
     (and (and (== $root (task:string $first "root")) (and (== (task:string $view "task_root") "unrelated") (== (task:string $view "focus") "unrelated")))
          (and (and (== (map-atom $pairs $p (task:string $p "request")) ("guide" "guide" "unrelated" "unrelated"))
                    (== (size-atom (unique-atom (tcc:ids $pairs))) 4))
               (and (and (== $results ("same source observation" "same source observation")) (== (task:string $note "text") "Finding from A"))
                    (and (and (== (task:string (tcc:projection "unrelated") "root") "unrelated")
                              (== (task:checkpoint-number (task:history "guide" 0 20) "total") 1))
                         (and (== (task:checkpoint-number (task:history $root 0 20) "total") 4)
                              (== (task:string $read "result") "same source observation"))))))))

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

; Compaction keeps notes, pending work and exact source recovery.
!(let* (($_ (tcf:fresh "notes-pending"))
        ($text (tcf:repeat "ž🙂 source observation " 500))
        ($_ (tcf:call-turn (("read-file" "large")) ($text)))
        ($_ (tcf:call-turn (("read-file" "small") ("send" "not executed")) ("newest result")))
        ($identity (task:string (car-atom (tcc:transcript (tcc:projection "guide"))) "id"))
        ($_ (tcf:note "guide" "Earlier source supports a conditional result, not unconditional success." (tcf:encoded (tcf:strings ($identity)))))
        ($view (task:compact (tcc:projection "guide") 4500 1))
        ($recovered (json-parse (tcc:read-all $identity 0 173))))
   (nt:require compaction-keeps-notes-pending-work-and-exact-sources
     (and (and (<= (tcc:bytes $view) 4500) (tcc:truthy (tcc:get $view "archive")))
          (and (and (== (task:string (tcc:last (tcc:transcript $view)) "disposition") "not_run") (tcc:truthy (tcc:get $view "notes")))
               (== (task:string $recovered "result") $text)))))

; The archive index recovers every evicted pair.
(= (tcc:recover-index $root $offset $original $index)
   (if (== $offset none) ()
     (let* (($page (task:history $root $offset 7))
            ($entries (task:items $page "entries"))
            ($checked (tcc:recover-entries $entries $original $index))
            ($next (case (tcc:get $page "next") ((JsonNull none) ($more (str:string->number (tcf:encoded $more)))))))
       (preq:append $checked (tcc:recover-index $root $next $original (+ $index (size-atom $entries)))))))
(= (tcc:recover-entries $entries $original $index)
   (if (== $entries ()) ()
     (let* (($entry (car-atom $entries))
            ((JsonArray ((JsonString $verb) (JsonString $id) $from)) (tcc:get $entry "retrieve"))
            ($page (task:read $id 0 8192))
            ($whole (and (== $verb "task-read") (== (tcc:get $page "next") JsonNull)))
            ($same (tcc:same-json (json-parse (tcc:text-of (tcc:get $page "text"))) (index-atom $original $index))))
       (cons-atom ((task:string $entry "id") (and $whole $same))
         (tcc:recover-entries (cdr-atom $entries) $original (+ $index 1))))))
!(let* (($_ (tcf:fresh "archive-index"))
        ($_ (map-atom (list:range 0 25) $i (tcf:call-turn (("read-file" (repr $i))) ((str:concat "result " (repr $i))))))
        ($original (tcc:projection "guide"))
        ($view (task:compact $original 1300 1))
        ((JsonArray ((JsonString $verb) (JsonString $root) $start)) (tcc:get (tcc:get $view "archive") "retrieve"))
        ($recovered (tcc:recover-index $root (str:string->number (tcf:encoded $start)) (tcc:transcript $original) 0)))
   (nt:require the-archive-index-recovers-every-evicted-pair
     (and (and (<= (tcc:bytes $view) 1300) (== $verb "task-history"))
          (and (== (map-atom $recovered $r (car-atom $r)) (tcc:ids (tcc:transcript $original)))
               (== (filter-atom $recovered $r (not (== (index-atom $r 1) True))) ())))))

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
        ($first (tcc:same-json (json-parse (tcc:text-of (tcc:get (task:read $id 0 8192) "text"))) $pair))
        ($parts (str:split ":" $id))
        ($absent (task:read (str:join ":" ((index-atom $parts 0) (index-atom $parts 1) "999999")) 0 8192))
        ($_ (tcf:stop))
        ($unavailable (task:read $id 0 8192))
        ($_ (tcf:start "retrieval"))
        ($again (tcc:same-json (json-parse (tcc:text-of (tcc:get (task:read $id 0 8192) "text"))) $pair)))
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

; A large request uses a recoverable frame and never overflows.
!(let* (($_ (tcf:fresh "large"))
        ($_ (tcf:accept "large" (tcf:repeat "original constraint " 10000)))
        ($_ (tcf:begin "large" "operator-event" none "" none))
        ($original (tcc:projection "large"))
        ($view (task:compact $original 1800 1))
        ($frame (json-parse (tcc:read-all "task-frame:large" 0 8192))))
   (nt:require a-large-request-uses-a-recoverable-frame
     (and (<= (tcc:bytes $view) 1800)
          (and (== (tcc:get (tcc:get $view "frame") "compacted") (JsonBool True))
               (tcc:same-json (tcc:get $frame "requests") (tcc:get $original "requests"))))))

!(let* (($_ (tcf:stop)) ($_ (nt:all-ran 17))) (println! UNIT_TASK_CONTEXT_CLAIMS_OK))
