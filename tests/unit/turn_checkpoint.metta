; The turn checkpoint around the atomic successor/input journal and the
; upstream ack. A checkpoint the ledger never received changes neither the
; working set nor the input settlement; one it committed survives a restart
; with its input settled and the next one not; an autonomous turn defers a
; notification and settles it without new activity, and the open requests
; stay as they were until it is addressed; without the observed strategy an
; input is never taken for settled, and the client's ack is not held.
!(import! &self ../task_context_fixture.metta)
!(import! &self (library list))
!(import! &self ../../src/working_state.metta)
!(import! &self ../../src/request_state_cetta.metta)
!(import! &self ../../src/activity_source_cetta.metta)

; A checkpoint transport that refuses the checkpoint verb while &tck-refuse is True.
!(bind! &tck-refuse (new-state False))
!(match &self (= (checkpoint:call $verb $arguments) $body) (add-atom &self (= (tck:real-call $verb $arguments) $body)))
!(match &self (= (checkpoint:call $verb $arguments) $body) (remove-atom &self (= (checkpoint:call $verb $arguments) $body)))
(= (checkpoint:call $verb $arguments)
   (if (and (get-state &tck-refuse) (== $verb "checkpoint")) (checkpoint:failure $verb refused-by-the-fixture)
     (tck:real-call $verb $arguments)))

(= (tck:processed $id) (case (tcf:call "request-record" ($id 0)) (((record $i $k $c $s $processed $n $t $l $d) $processed) ($other $other))))
(= (tck:status $id) (case (tcf:call "request-record" ($id 0)) (((record $i $k $c $status $p $n $t $l $d) $status) ($other $other))))
(= (tck:lastresults)
   (case (checkpoint:read)
     (((1 $text) (case (json-object-get (json-parse $text) "lastresults") (((JsonString $results) $results) ($other none))))
      ($other none))))
; The turn's delivery identities and its message request, as turn:begin records them.
(= (tck:stage $ids $request)
   (let* (($_ (turn:put "inputs" $ids)) ($_ (turn:put "message-focus" $request))) (working:turn-commit-stage 1 1 1)))

!(let* (($_ (tcf:start "refused"))
        ($_ (tcf:accept-kind "input:one" "message" "message"))
        ($staged (tck:stage ("101") "input:one"))
        ($_ (change-state! &tck-refuse True))
        ($saved (working:save 9 1 "not committed" 0 0 0 0))
        ($_ (change-state! &tck-refuse False)))
   (nt:require a-refused-checkpoint-rolls-back-the-successor-and-the-input-settlement-together
     (and (and (== $staged 1) (== $saved 0))
          (and (== (checkpoint:read) (0)) (and (== (activity-source:already-committed "101") 0) (== (tck:processed "input:one") 0))))))

!(let* (($_ (tcf:start "crash"))
        ($_ (tcf:accept-kind "input:one" "message" "message"))
        ($_ (tck:stage ("101") "input:one"))
        ($saved (working:save 9 1 "saved" 0 0 0 0))
        ; the ledger restarts before the channel acknowledged anything
        ($_ (tcf:start "crash")))
   (nt:require a-crash-after-the-checkpoint-keeps-the-input-settled-without-ack
     (and (and (== $saved 1) (== (tck:lastresults) "saved"))
          (and (== (map-atom ("101" "102") $id (activity-source:already-committed $id)) (1 0))
               (and (== (tck:processed "input:one") 1) (== (activity-source:committed "101,102") 0))))))

; The open requests, as task:conversation-projection's open-work view reads them.
(= (tck:open)
   (case (tcf:call "conversation-rows" ("input:newer" 0 40000))
     (((conversation-rows $requests $notes $pairs) (list:sort (map-atom $requests $row ((car-atom $row) (index-atom $row 1)))))
      ($other (unexpected $other)))))
(= (tck:before-and-after) (("autonomous" "active") ("input:completion" "deferred") ("input:later" "deferred") ("input:newer" "active") ("input:one" "active")))
!(let* (($_ (tcf:start "autonomous"))
        ($_ (tcf:accept-kind "input:one" "message" "message"))
        ($key "input:completion")
        ($_ (tcf:accept-kind $key "work completion" "notification"))
        ($_ (tcf:begin $key "channel-event" none "room" none))
        ($deferred (tcf:dispose $key "defer" "inspect the completed work later"))
        ($_ (tcf:accept-kind "input:newer" "new unfinished input" "notification"))
        ($_ (tcf:accept-kind "input:later" "genuine later work" "message"))
        ($settled (tcf:settle "input:later"))
        ($later (tcf:dispose "input:later" "defer" "not due yet"))
        ($_ (tcf:accept-kind "autonomous" "ongoing autonomous work" "autonomous"))
        ($_ (tcf:begin "autonomous" "autonomous-trigger" $key "" none))
        ($open-before (tck:open))
        ; The autonomous turn: no injected focus, the begin recovers the context's.
        ($_ (turn:begin 2 "autonomous-trigger" ""))
        ($again (turn:request-disposition $key "defer" "still later"))
        ($staged (working:turn-commit-stage 1 1 1))
        ($ready (working:turn-commit-ready))
        ($saved (working:save 9 1 "resumed result" 12 0 0 0))
        ($focus (turn:focus))
        ($during ((tck:processed $key) (tck:status $key)))
        ($open-during (tck:open))
        ($addressed (turn:request-disposition $key "addressed" "reviewed"))
        ($open-after (tck:open)))
   (nt:require an-autonomous-defer-settles-a-notification-without-new-activity
     (and (and (== ($deferred $settled $later) (ok True ok)) (== $open-before (tck:before-and-after)))
          (and (and (== $again "REQUEST_DISPOSITION_RECORDED") (== ($staged $ready $saved) (1 1 1)))
               (and (and (== $focus "autonomous") (== $during (1 "deferred")))
                    (and (and (== $open-during (tck:before-and-after)) (== $addressed "REQUEST_DISPOSITION_RECORDED"))
                         (and (== $open-after (("autonomous" "active") ("input:later" "deferred") ("input:newer" "active") ("input:one" "active")))
                              (and (== (tck:processed "input:newer") 0) (== (tck:status "input:later") "deferred")))))))))

; Without the observed strategy (a process of its own): the ack is not held,
; and no input is taken for settled.
!(let* (($root (nt:required-env "TEST_REPOSITORY"))
        ($argv ((path:join (nt:required-env "NATIVE_TEST_CORE") "cetta") "--lang" "petta" "--import-mode" "ancestor-walk"
                (path:join $root "tests/fixtures/settlement_guest.metta")))
        ($socket (tcf:socket))
        ($env (list:append (nt:environment (nt:required-env "HOME"))
                (("METTACLAW_OBSERVED_STRATEGY" "0") ("METTACLAW_INPUT_LEDGER_SOCKET" $socket))))
        ($out (case (proc:run $argv $root $env 60000 65536) (((proc:exited 0 $text $err) $text) ($failed (repr $failed))))))
   (nt:require unmanaged-input-is-never-mistaken-for-settled-input
     (tcf:has-text $out "(SETTLEMENT 1 0 false)")))

!(let* (($_ (tcf:stop)) ($_ (nt:all-ran 4))) (println! UNIT_TURN_CHECKPOINT_OK))
