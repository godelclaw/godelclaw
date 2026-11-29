; Delivery, retained commitments, workflow dispositions and bounded context in
; the native ledger. Processing drains an input without certifying a task; a
; processed focus continues and a late effect is kept; retained work moves
; through explicit dispositions and reopens, before or after its input is
; acknowledged; a workflow cannot override a configured checker or a goal, nor
; certify achievement; the protected view stays bounded while paging reaches
; every request; a refused disposition says why, and addressing a message
; settles it.
!(import! &self ../task_context_fixture.metta)
!(import! &self (library list))
!(import! &self ../../src/request_state_cetta.metta)

(= (rl:router) (JsonObject ((JsonPair "advertised" (tcf:strings ("tool"))) (JsonPair "executable" (tcf:strings ("tool")))
                            (JsonPair "permitted" (tcf:strings ("tool"))))))
(= (rl:record $id) (tcf:call "request-record" ($id 0)))
; (record id kind checker status processed note content length digest): (KIND STATUS PROCESSED CONTENT).
(= (rl:summary $id)
   (case (rl:record $id) (((record $i $kind $checker $status $processed $note $content $length $digest) ($kind $status $processed $content)) ($other $other))))
(= (rl:active) (map-atom (filter-atom (tcf:call "request-rows" (all)) $row (== (index-atom $row 3) "active")) $row (index-atom $row 1)))
(= (rl:statuses) (map-atom (tcf:call "request-rows" (all)) $row (index-atom $row 3)))
(= (rl:serial $captured) (case $captured (((captured $serial $revision $mode $owner) $serial) ($refused $refused))))
(= (rl:captured? $captured) (case $captured (((captured $serial $revision $mode $owner) True) ($refused False))))
(= (rl:refused? $answer) (case $answer (((refused $why) True) ($other False))))
(= (rl:invalid) (refused "use keep, waiting-user, defer, addressed or reopen with a short reason"))

!(let* (($_ (tcf:start "drains"))
        ($_ (tcf:accept "input:1" "a question"))
        ($_ (tcf:accept "work" "unfinished task"))
        ($settled ((tcf:settle "input:1") (tcf:settle "input:1") (tcf:settle "work"))))
   (nt:require processing-drains-an-input-without-certifying-a-task
     (and (and (== $settled (True False False)) (== (index-atom (rl:summary "input:1") 1) "processed"))
          (and (== (rl:active) ("work")) (not (preq:member? "achieved" (rl:statuses)))))))

!(let* (($_ (tcf:start "continues"))
        ($_ (tcf:accept "input:1" "multi-step work"))
        ($serial (rl:serial (tcf:capture "input:1" "context" (rl:router) "")))
        ($ticket (case (tcf:decide $serial "command" "tool" (tcf:encoded (tcf:strings ("tool")))) (((issued $t) $t) ($other $other))))
        ($_ (tcf:settle "input:1"))
        ($_ (tcf:restore))
        ($uncertain (index-atom (car-atom (tcf:actions)) 6))
        ($again (rl:captured? (tcf:capture "input:1" "context" (rl:router) "")))
        ($payload "actual late receipt")
        ($_ (tcf:report $ticket $payload))
        ($digest (tcf:digest (JsonString $payload)))
        ($_ (tcf:observe (($ticket $digest))))
        ($after (rl:captured? (tcf:capture "input:1" "context" (rl:router) "")))
        ($kept (index-atom (car-atom (tcf:actions)) 9)))
   (nt:require a-processed-focus-continues-and-a-late-effect-is-kept
     (and (and (== $uncertain "uncertain") $again) (and $after (== $kept $payload)))))

!(let* (($_ (tcf:start "dispositions"))
        ($_ (tcf:accept "input:1" "needed repair"))
        ($_ (tcf:settle "input:1"))
        ($keep (tcf:dispose "input:1" "keep" "Close after repair receipt is checked"))
        ($kept (rl:summary "input:1"))
        ($waiting (tcf:dispose "input:1" "waiting-user" "awaiting a preference"))
        ($active-while-waiting (rl:active))
        ($reopen (tcf:dispose "input:1" "reopen" "preference supplied"))
        ($addressed (tcf:dispose "input:1" "addressed" "reply and result reviewed"))
        ($final (rl:summary "input:1")))
   (nt:require retained-work-has-explicit-dispositions-and-reopens
     (and (and (== ($keep $waiting $reopen $addressed) (ok ok ok ok)) (== (car-atom $kept) "task"))
          (and (== $active-while-waiting ()) (== $final ("task" "addressed" 1 "needed repair"))))))

!(let* (($_ (tcf:start "before-ack"))
        ($_ (tcf:accept "input:1" "multi-step commitment"))
        ($_ (tcf:dispose "input:1" "keep" "Close after reviewing the repair"))
        ($settled (tcf:settle "input:1")))
   ; the disposition settled the delivery with itself, so the later settle has nothing left
   (nt:require retaining-work-before-the-input-is-acknowledged-keeps-the-commitment
     (and (== $settled False) (== (rl:summary "input:1") ("task" "active" 1 "multi-step commitment")))))

; The workflow's moves are five, each with a short reason; a configured checker
; and a goal are not overridden.
!(let* (($_ (tcf:start "checkers"))
        ($_ (tcf:call "request-accept" ("verified" "exact output" "sha256:expected" "task" "exact output"
                                        (tcf:digest (JsonString "exact output")) (tcf:rid))))
        ($_ (tcf:accept "goal:1" "a scheduled goal"))
        ($checked (tcf:dispose "verified" "addressed" "looks done"))
        ($goal (tcf:dispose "goal:1" "addressed" "looks done"))
        ($achieved (tcf:dispose "verified" "achieved" "looks done"))
        ($unreasoned (tcf:dispose "goal:1" "keep" ""))
        ($long (tcf:dispose "goal:1" "keep" (tcf:repeat "x" 801)))
        ($unknown (tcf:dispose "nope" "achieved" "x")))
   (nt:require a-workflow-cannot-override-a-checker-or-a-goal-nor-certify-achievement
     (and (and (rl:refused? $checked) (== $goal (refused "goal cycles are not disposed; retire the goal with goal-drop")))
          (and (and (== $achieved (rl:invalid)) (== $unreasoned (rl:invalid)))
               (and (== $long (rl:invalid)) (and (== $unknown (rl:invalid)) (== (index-atom (rl:summary "verified") 1) "active")))))))

; Two hundred long tasks: the protected view lists eight and counts the rest,
; within its bound; the request index pages through all of them.
; A page that names no next offset (a failed read) ends the walk, so the
; count below fails instead of the walk starting over.
(= (rl:pages $offset $seen)
   (case $offset
     ((JsonNull $seen)
      ((JsonNumber $n)
       (let* (($page (json-parse (turn:request-page (str:string->number $n) 50)))
              ($ids (map-atom (case (json-object-get $page "records") (((JsonArray $rows) $rows) ($none ()))) $row (json-object-get $row "id"))))
         (rl:pages (json-object-get $page "next_offset") (list:append $seen $ids))))
      ($unreadable (let $_ (println! (RL_PAGE_UNREADABLE $unreadable)) $seen)))))
!(let* (($_ (tcf:start "bounded"))
        ($_ (map-atom (list:range 0 200) $n (let $id (str:concat "task:" (repr $n)) (tcf:accept $id (str:concat "unique:" (str:concat (repr $n) (tcf:repeat "x" 2000)))))))
        ($_ (turn:put "focus" "task:0"))
        ($text (turn:view))
        ($view (json-parse $text))
        ($unfinished (case (json-object-get $view "unfinished") (((JsonArray $rows) $rows) ($none ()))))
        ($seen (rl:pages (JsonNumber "0") ())))
   (nt:require waiting-and-bounded-views-do-not-erase-old-work
     (and (and (== (size-atom $unfinished) 8) (== (json-object-get (car-atom $unfinished) "id") (JsonString "task:0")))
          (and (and (== (json-object-get $view "omitted_active") (JsonNumber "192")) (< (str:char-length $text) 6000))
               (and (== (size-atom (unique-atom $seen)) 200) (tcf:has-text (index-atom (rl:summary "task:0") 3) "unique:0"))))))

; The cognition's disposition command says why a disposition is withheld, and
; addressing a fresh message is recorded and settles its delivery.
!(let* (($_ (tcf:start "refusals"))
        ($unknown (turn:request-disposition "nope" "keep" "x"))
        ($_ (tcf:accept "goal:o:1:0" "Goal g, cycle 0."))
        ($goal (turn:request-disposition "goal:o:1:0" "defer" "later"))
        ($_ (tcf:accept-kind "input:fresh" "hello" "message"))
        ($addressed (turn:request-disposition "input:fresh" "addressed" "done")))
   (nt:require refusals-say-why-and-addressing-a-message-settles-it
     (and (and (tcf:has-text $unknown "unknown ID nope") (tcf:has-text $goal "retire the goal with goal-drop"))
          (and (== $addressed "REQUEST_DISPOSITION_RECORDED") (== (rl:summary "input:fresh") ("message" "addressed" 1 "hello"))))))

!(let* (($_ (tcf:stop)) ($_ (nt:all-ran 7))) (println! UNIT_REQUEST_LIFECYCLE_OK))
