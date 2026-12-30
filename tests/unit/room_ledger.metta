; The room in the native ledger: what sessions at work side by side know of
; each other (src/room_ledger.metta), run by the rules of src/Room.module.
!(import! &self ../task_context_fixture.metta)
!(import! &self ../../src/process_identity_cetta.metta)
!(import! &self (library db))

(= (rl:come $who $folder) (rl:come-as $who $folder (process:owner)))
(= (rl:come-as $who $folder $owner) (tcf:call "room-come" ($who $folder $owner "chat" 100 (tcf:rid))))
(= (rl:read $who $seen) (tcf:call "room-read" ($who $seen)))
(= (rl:do $who $seen $basis $writes) (tcf:call "room-do" ($who $seen $basis $writes 200 (tcf:rid))))
(= (rl:leave $who) (tcf:call "room-leave" ($who (tcf:rid))))
(= (rl:rows) (let $db (db:connect (tcf:socket))
   (let $view (db:snapshot $db room)
     (let $rows (collapse (match $view $row $row))
       (let* (($_ (db:close $view)) ($_ (db:close $db))) $rows)))))

!(let* (($_ (tcf:start "room"))
        ($first (rl:come "a" "/p"))
        ($alone (rl:do "a" 0 (("room" 0)) (("room" (start 1)))))
        ($quiet (rl:rows))
        ($second (rl:come "b" "/p/sub")))
   (nt:require a-session-alone-writes-nothing-and-the-next-one-meets-it
     (and (and (== $first (News 0 () ())) (== $alone Alone))
          (and (== (size-atom $quiet) 1) (== $second (News 0 () (("a" "/p" "chat" 100))))))))

; Both decide on the same view. One is done, the other gets what it did not
; know, and the same deed goes through on the view that has it.
!(let* (($a (rl:do "a" 0 (("room" 0)) (("room" (start 1)))))
        ($b (rl:do "b" 0 (("room" 0)) (("room" (start 2)))))
        ($again (rl:do "b" 1 (("room" 1)) (("room" (start 2)))))
        ($fact (rl:do "a" 1 () (("room" (end 1)))))
        ($later (rl:read "b" 2)))
   (nt:require a-deed-on-an-old-view-is-given-back-with-what-is-new
     (and (and (== $a (Did (News 1 () (("b" "/p/sub" "chat" 100)))))
               (== $b ((Again "room") (News 1 ((1 "a" 200 (start 1))) (("a" "/p" "chat" 100))))))
          (and (and (== $again (Did (News 2 () (("a" "/p" "chat" 100)))))
                    (== $fact (Did (News 3 ((2 "b" 200 (start 2))) (("b" "/p/sub" "chat" 100))))))
               (== $later (News 3 ((3 "a" 200 (end 1))) (("a" "/p" "chat" 100))))))))

; A right that can be used once: a repeated request answers what it answered,
; another request for it is given back.
!(let* (($rq (tcf:rid)) ($once ("a" 3 (("once" 0)) (("once" used) ("room" used)) 200 $rq))
        ($x (tcf:call "room-do" $once)) ($y (tcf:call "room-do" $once))
        ($z (rl:do "b" 3 (("once" 0)) (("once" used) ("room" used))))
        ($uses (filter-atom (rl:rows) $row (case $row (((Said "once" $n $e) True) ($other False))))))
   (nt:require what-can-be-done-once-is-done-once
     (and (and (== (car-atom $x) Did) (== $x $y))
          (and (== (car-atom $z) (Again "once")) (== (size-atom $uses) 1)))))

; A session whose process is gone is nobody's company, and the last to leave
; leaves nothing behind.
!(let* (($_ (rl:leave "b"))
        ($_ (rl:come-as "ghost" "/p" "1:1"))
        ($seen (rl:read "a" 4))
        ($alone (rl:do "a" 4 (("room" 4)) (("room" (start 3)))))
        ($_ (rl:leave "a"))
        ($left (rl:rows))
        ($new (rl:come "c" "/p")))
   (nt:require the-dead-are-no-company-and-the-last-one-clears-the-room
     (and (and (== $seen (News 4 () ())) (== $alone Alone))
          (and (== $left ()) (== $new (News 0 () ()))))))

!(let* (($_ (tcf:stop)) ($_ (nt:all-ran 4))) (println! UNIT_ROOM_LEDGER_OK))
