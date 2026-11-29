; The transcript records execution; it does not choose or throttle actions.
; Every process of one store names the same owner, before and after the first
; capture; requests page to an end; metadata changes keep a response; a
; duplicate response and result are recorded once; a restart records the
; unknown without blocking fresh work; only a stop blocks a capture; a tool's
; return does not complete its request, a checked finish does, once; a failed
; provider leaves no cooldown on the host.
!(import! &self ../task_context_fixture.metta)
!(import! &self (library list))

(= (ost:serial $captured) (case $captured (((captured $serial $revision $mode $owner) $serial) ($refused $refused))))
(= (ost:issued $decided) (case $decided (((issued $ticket) $ticket) ($other $other))))
(= (ost:captured? $captured) (case $captured (((captured $serial $revision $mode $owner) True) ($refused False))))
(= (ost:fresh $name) (let* (($_ (tcf:start $name)) ($_ (tcf:accept "task" "requested work"))) $name))
(= (ost:issue)
   (let $serial (ost:serial (tcf:capture "task" "context" (JsonObject ()) ""))
     (ost:issued (tcf:decide $serial "command" "shell" (tcf:encoded (tcf:strings ("shell" "fixed command")))))))
(= (ost:status $request) (case (tcf:call "request-record" ($request 0)) (((record $i $k $c $status $p $n $t $l $d) $status) ($other $other))))
(= (ost:record $id) (tcf:call "request-record" ($id 0)))
; The ids of every page from OFFSET, thirteen at a time; each page counts all 41.
(= (ost:pages $offset $seen)
   (case (tcf:call "request-page" ($offset 13))
     (((page $total $rows)
       (if (not (== $total 41)) (wrong-total $total)
         (let* (($ids (map-atom $rows $row (car-atom $row))) ($next (+ $offset (size-atom $rows))) ($all (list:append $seen $ids)))
           (if (< $next $total) (if (> $next $offset) (ost:pages $next $all) (stuck $offset)) $all))))
      ($other (unexpected $other)))))
(= (ost:owner-of $candidate)
   (let $_ (tcf:call "owner" ($candidate (tcf:rid))) (tcf:state-value "owner")))

!(let* (($_ (ost:fresh "owners"))
        ($first (ost:owner-of "first-process"))
        ($second (ost:owner-of "second-process"))
        ($ticket (ost:issue))
        ($after (ost:owner-of "third-process")))
   (nt:require every-process-names-one-owner-before-and-after-the-first-capture
     (and (and (== $first "first-process") (== $second $first))
          (and (str:starts-with $ticket (str:concat $first ":")) (== $after $first)))))

!(let* (($_ (ost:fresh "pages"))
        ($_ (map-atom (list:range 0 40) $n (tcf:accept (str:concat "legacy-" (repr $n)) (str:concat "retained input " (repr $n)))))
        ($walk (ost:pages 0 ()))
        ($whole (tcf:call "request-page" (0 100))))
   (nt:require requests-are-readable-and-paging-reaches-an-end
     (and (and (== (size-atom (unique-atom $walk)) 41) (== (index-atom (ost:record "legacy-0") 7) "retained input 0"))
          (case $whole (((page 41 $rows) (== (size-atom $rows) 41)) ($other False))))))

!(let* (($_ (ost:fresh "metadata"))
        ($serial (ost:serial (tcf:capture "task" "context" (JsonObject ()) "")))
        ($_ (tcf:accept "new" "new input"))
        ($_ (tcf:control "other" none "edited"))
        ($decided (tcf:decide $serial "command" "unknown" "")))
   (nt:require metadata-changes-do-not-discard-a-response
     (case $decided (((issued $ticket) True) ($other False)))))

!(let* (($_ (ost:fresh "duplicates"))
        ($ticket (ost:issue))
        ($serial (index-atom (car-atom (tcf:actions)) 3))
        ($again (tcf:decide $serial "command" "shell" ""))
        ($first (tcf:report $ticket "result"))
        ($second (tcf:report $ticket "second result")))
   (nt:require a-duplicate-response-and-result-are-recorded-once
     (and (and (== $again ignored) (== ($first $second) (True False))) (== (size-atom (tcf:actions)) 1))))

!(let* (($_ (ost:fresh "restart"))
        ($ticket (ost:issue))
        ($_ (tcf:restore))
        ($status (index-atom (car-atom (tcf:actions)) 6))
        ($fresh (ost:issue))
        ($late (tcf:report $ticket "late result")))
   (nt:require a-restart-records-the-unknown-without-blocking-fresh-work
     (and (and (== $status "uncertain") (not (== $fresh $ticket))) (== $late True))))

!(let* (($_ (ost:fresh "stop"))
        ($_ (tcf:control none True none))
        ($stopped (tcf:capture "task" "context" (JsonObject ()) ""))
        ($_ (tcf:control none False none))
        ($resumed (ost:captured? (tcf:capture "task" "context" (JsonObject ()) ""))))
   (nt:require only-a-stop-blocks-a-capture
     (and (== $stopped paused) $resumed)))

!(let* (($_ (ost:fresh "completion"))
        ($ticket (ost:issue))
        ($payload "result")
        ($digest (tcf:digest (JsonString $payload)))
        ($_ (tcf:call "report" ($ticket $payload "returned" "success" $digest (str:char-length $payload) (tcf:rid))))
        ($returned (ost:status "task"))
        ($_ (tcf:observe (($ticket $digest))))
        ($finished (tcf:call "finish" ("task" $ticket (tcf:rid))))
        ($again (tcf:call "finish" ("task" $ticket (tcf:rid)))))
   (nt:require a-tool-return-does-not-complete-its-request-and-a-checked-finish-does-once
     (and (and (== $returned "active") (== $finished True)) (and (not (== $again True)) (== (ost:status "task") "achieved")))))

!(let* (($_ (ost:fresh "provider-failure"))
        ($serial (ost:serial (tcf:capture "task" "context" (JsonObject ()) "")))
        ($_ (tcf:decide $serial "failure" "" ""))
        ($after (ost:captured? (tcf:capture "task" "context" (JsonObject ()) ""))))
   (nt:require a-failed-provider-has-no-host-cooldown $after))

!(let* (($_ (tcf:stop)) ($_ (nt:all-ran 8))) (println! UNIT_OBSERVED_STRATEGY_OK))
