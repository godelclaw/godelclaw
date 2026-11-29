; A ledger write carries a request id derived from its verb and inputs; the
; store keeps its first answer under that id. A reply lost after the server
; committed is retried by the agent's client (ledger-client:session), and the
; retry replays the first answer even when the state changed in between; a
; lost reply of every write verb comes back in that verb's own shape. Writes
; that change nothing leave no answer to replay; writes that differ in one
; input are different writes; a check with the same now replays and a later
; now is a new write. A restart or a crash of the server keeps the records
; and the answers. settle gives the value of a committed or replayed answer and
; keeps failures whole; an uncertain attempt is tried again with its request;
; request ids follow their derivation (golden ids of the independent
; derivation, a set for a batch, a fixed size) and different writes differ.
!(import! &self ../task_context_fixture.metta)
!(import! &self ../support/ledger_operations.metta)
!(import! &self ../support/ledger_clients.metta)
!(import! &self ../../src/input_ledger.metta)
!(import! &self (library db))
!(import! &self (library io))
!(import! &self (library list))

(= (rpu:root) (nt:required-env "TEST_REPOSITORY"))
(= (rpu:home) (nt:required-env "HOME"))
(= (rpu:stop $label $seen) (let* (($_ (println! (RPU_STEP_FAILED $label $seen))) ($_ (tcf:stop))) (system:exit 1)))
(= (rpu:same? $a $b) (== (repr $a) (repr $b)))
(= (rpu:all? $results) (== (unique-atom $results) (True)))
(= (rpu:pause $ms) (let (io:pending $id) (io:submit (timer:after $ms)) (io:wait $id 30000)))
(= (rpu:directory $name)
   (let* (($directory (path:join (rpu:home) $name)) ($_ (fs:make-directories $directory 448))) $directory))
(= (rpu:lines $path)
   (if (fs:exists $path) (filter-atom (str:split "\n" (fs:read-text $path)) $line (not (== $line ""))) ()))

;; ------------------------------------------------------------ records and the model

(= (rpu:dump-of $db)
   (let* (($view (db:snapshot $db inputs))
          ($notices (collapse (match $view (input-notice $t $u $l $s $c $m $p $d $st $k) (input-notice $t $u $l $s $c $m $p $d $st $k))))
          ($processed (collapse (match $view (processed-input $id $time) (processed-input $id $time))))
          ($_ (db:close $view)))
     (RpuDumpV1 (list:sort $notices) (list:sort $processed))))
(= (rpu:server-dump)
   (let* (($socket (tcf:socket)) ($db (db:connect $socket)) ($dump (rpu:dump-of $db)) ($_ (db:close $db))) $dump))
(= (rpu:model $name $operations)
   (let* (($db (db:open (path:join (rpu:home) (str:concat "model-" $name))))
          ($_ (input-ledger:ensure $db))
          ($answers (ltu:run (LtuLocal $db) $operations))
          ($dump (rpu:dump-of $db))
          ($_ (db:close $db)))
     (RpuModelV1 $answers $dump)))
(= (rpu:scenario $name) (ltu:scenario (rpu:root) $name))
; The scenario NAME through the server and through the model:
; (RpuRunV1 served-answers dump model-answers model-dump).
(= (rpu:both $name)
   (let* (($operations (rpu:scenario $name))
          ($_ (tcf:start $name))
          ($socket (tcf:socket))
          ($served (ltu:run (LtuServer $socket) $operations))
          ($dump (rpu:server-dump))
          ($_ (tcf:stop))
          ((RpuModelV1 $answers $model) (rpu:model $name $operations)))
     (RpuRunV1 $served $dump $answers $model)))
(= (rpu:agrees? (RpuRunV1 $served $dump $answers $model)) (and (rpu:same? $served $answers) (rpu:same? $dump $model)))
(= (rpu:notices (RpuDumpV1 $notices $processed)) $notices)
(= (rpu:processed (RpuDumpV1 $notices $processed)) $processed)
; (input-notice task update lane send created message processed delete state checked)
(= (rpu:field $row $name)
   (case $name
     ((task (index-atom $row 1)) (created (index-atom $row 5)) (message (index-atom $row 6)) (processed (index-atom $row 7))
      (delete (index-atom $row 8)) (state (index-atom $row 9)) (checked (index-atom $row 10)))))

;; ------------------------------------------------------------ the relay that loses a reply

!(bind! &rpu-relay (new-state none))
(= (rpu:relay-binary)
   (case (get-state &rpu-relay)
     ((none
       (let* (($binary (path:join (rpu:home) "dropping-relay")) ($root (rpu:root)) ($env (nt:environment (rpu:home)))
              ($source (path:join $root "tests/fixtures/dropping_unix_relay.c"))
              ($built (proc:run ("cc" "-std=c11" "-O2" "-Wall" "-Wextra" "-Werror" $source "-o" $binary) $root $env 60000 65536)))
         (case $built
           (((proc:exited 0 $out $err) (let $_ (change-state! &rpu-relay $binary) $binary))
            ($failed (rpu:stop relay-build $failed))))))
      ($binary $binary))))
(= (rpu:wait-path $path $handle $left)
   (if (fs:exists $path) True
     (if (or (<= $left 0) (not (== (proc:status $handle) proc:pending))) False
       (let $_ (rpu:pause 10) (rpu:wait-path $path $handle (- $left 1))))))
; A relay NAME to the ledger that loses the first reply; it holds that client
; until its release file exists, made now when RELEASED.
(= (rpu:relay $name $released) (rpu:relay-dropping $name $released "1"))
; DROPS "0": a relay that only counts connections.
(= (rpu:relay-dropping $name $released $drops)
   (let* (($home (rpu:home)) ($binary (rpu:relay-binary))
          ($listen (path:join $home (str:concat $name ".sock")))
          ($events (path:join $home (str:concat $name ".events")))
          ($release (path:join $home (str:concat $name ".release")))
          ($_ (if $released (fs:write $release "") True))
          ($upstream (tcf:socket)) ($env (nt:environment $home))
          ($options ((cwd $home) (env $env) (lifetime owner)))
          ($handle (proc:spawn ($binary $listen $upstream $events $release "120" $drops) $options)))
     (if (rpu:wait-path $listen $handle 500) (RpuRelayV1 $handle $listen $events $release) (rpu:stop relay-not-listening $name))))
(= (rpu:end-relay (RpuRelayV1 $handle $listen $events $release))
   (let* (($_ (proc:cancel $handle)) ($_ (proc:wait $handle 5000))) (rpu:lines $events)))
(= (rpu:wait-line $path $line $left)
   (if (rpu:has-line? $path $line) True
     (if (<= $left 0) False (let $_ (rpu:pause 10) (rpu:wait-line $path $line (- $left 1))))))
(= (rpu:has-line? $path $line) (not (== (filter-atom (rpu:lines $path) $seen (== $seen $line)) ())))

; The reply of register is lost after the commit; cognition then processes the
; update, which a fresh register would answer with "". The client's own retry
; replays the first answer, the key; a later now is a new write and answers "".
(= (rpu:lost-then-replayed)
   (let* (($_ (tcf:start "lost"))
          ($relay (rpu:relay "r0" False))
          ((RpuRelayV1 $handle $listen $events $release) $relay)
          ($key (ltu:send-key "t1" "42.0"))
          ($directory (rpu:directory "lost-client"))
          ($client (lcl:client "lost" (parse "((0 (register \"t1\" \"u1\" \"42.0\" 100.0)))") $directory $listen))
          ($_ (fs:write (path:join $directory "go") ""))
          ($dropped (rpu:wait-line $events "dropped" 3000))
          ($marked (tcf:call "mark-processed" (120.0 ("u1"))))
          ($_ (fs:write $release ""))
          ($answers (lcl:answers-of lost $client))
          ($seen (rpu:end-relay $relay))
          ($later (tcf:call "register" ("t1" "u1" "42.0" $key 130.0)))
          ($dump (rpu:server-dump))
          ($_ (tcf:stop))
          ($notices (rpu:notices $dump)) ($row (car-atom $notices)))
     (if (and (and (and (and $dropped (lcl-yes? $marked)) (rpu:same? $answers ((0 $key))))
                   (and (rpu:same? $seen ("connection" "dropped" "connection")) (== $later "")))
              (and (and (== (size-atom $notices) 1) (rpu:same? (rpu:processed $dump) (parse "((processed-input \"u1\" 120.0))")))
                   (and (== (rpu:field $row task) "t1") (and (== (rpu:field $row created) 100.0) (== (rpu:field $row processed) 1)))))
       True (rpu:stop lost-then-replayed ($dropped $marked $answers $seen $later $dump)))))

; Each write verb through its own relay, which loses the reply after the commit
; and lets the retry through: the call answers what the verb answers on a
; commit, exactly one reply was lost, and the records are those of the verbs
; run once on the model's store.
(= (rpu:lost-reply $n $verb $arguments)
   (let* (($relay (rpu:relay (str:concat "rv" (repr $n)) True))
          ((RpuRelayV1 $handle $listen $events $release) $relay)
          ($answer (ledger-client:call $listen $verb $arguments))
          ($seen (rpu:end-relay $relay)))
     (if (rpu:same? $seen ("connection" "dropped" "connection")) $answer (Error rpu:lost-reply ($verb $seen $answer)))))
(= (rpu:every-verb)
   (let* (($_ (tcf:start "every-verb"))
          ($key (ltu:send-key "t1" "42.0"))
          ($delete (input-ledger:delete-key "42.0" $key))
          ($delivered (parse "(delivered 77)"))
          ($register (rpu:lost-reply 0 "register" ("t1" "u1" "42.0" $key 100.0)))
          ($submitted (rpu:lost-reply 1 "submitted" ("t1")))
          ($receipt (rpu:lost-reply 2 "receipt" ($key $delivered)))
          ($mark (rpu:lost-reply 3 "mark-processed" (150.0 ("u1" "u2"))))
          ($check (rpu:lost-reply 4 "check" ("t1" 200.0 172800)))
          ($answers ($register $submitted $receipt $mark $check))
          ($deleting (cons-atom delete ($delete 77)))
          ($expected ($key True 1 True $deleting))
          ($dump (rpu:server-dump))
          ($_ (tcf:stop))
          ((RpuModelV1 $model-answers $model) (rpu:model "every-verb" (rpu:scenario every-verb))))
     (if (and (rpu:same? $answers $expected) (rpu:same? $dump $model)) True
       (rpu:stop every-verb ($answers $expected $dump $model)))))

;; Only a lost connection or reply is run again: an answered refusal, here an
;; unknown request, takes the one connection it was sent on.
(= (rpu:refusal-not-retried)
   (let* (($_ (tcf:start "refusal"))
          ($relay (rpu:relay-dropping "rq" True "0"))
          ((RpuRelayV1 $handle $listen $events $release) $relay)
          ($answer (ledger-client:call $listen "no-such-verb" ()))
          ($seen (rpu:end-relay $relay))
          ($_ (tcf:stop)))
     (if (and (== $answer (Error input-ledger:run (unknown-request ("no-such-verb" ())))) (rpu:same? $seen ("connection"))) True
       (rpu:stop refusal-not-retried ($answer $seen)))))

;; ------------------------------------------------------------ writes that are not repeats

(= (rpu:spontaneous)
   (let* (($run (rpu:both spontaneous)) ((RpuRunV1 $served $dump $answers $model) $run) ($row (car-atom (rpu:notices $dump))))
     ; submitted and receipt before the notice existed changed nothing and left no answer:
     ; the same calls after register did their work instead of replaying.
     (if (and (rpu:agrees? $run)
              (and (== (rpu:field $row created) 100.0) (and (== (rpu:field $row message) 9) (== (rpu:field $row state) deleted))))
       True (rpu:stop spontaneous $run))))
(= (rpu:submitted-first)
   (let* (($run (rpu:both submitted-first)) ((RpuRunV1 $served $dump $answers $model) $run) ($row (car-atom (rpu:notices $dump))))
     (if (and (rpu:agrees? $run) (== (rpu:field $row state) submitted)) True (rpu:stop submitted-first $run))))
(= (rpu:one-input-differs)
   (let* (($run (rpu:both one-input-differs)) ((RpuRunV1 $served $dump $answers $model) $run)
          ($notices (rpu:notices $dump))
          ($ids (map-atom (rpu:processed $dump) $row (index-atom $row 1)))
          ($tasks (map-atom $notices $row (rpu:field $row task)))
          ($shapes (map-atom $notices $row (let* (($m (rpu:field $row message)) ($s (rpu:field $row state)) ($c (rpu:field $row checked))) ($m $s $c)))))
     (if (and (rpu:agrees? $run)
              (and (rpu:same? $ids ("a" "b" "c"))
                   (and (rpu:same? $tasks ("t1" "t2")) (rpu:same? $shapes (parse "((5 submitted 200.0) (6 submitted 200.0))")))))
       True (rpu:stop one-input-differs $run))))
(= (rpu:check-repeat)
   (let* (($_ (tcf:start "check-repeat"))
          ($key (ltu:send-key "t1" "42.0"))
          ($delete (input-ledger:delete-key "42.0" $key))
          ($delivered (parse "(delivered 5)"))
          ($_ (tcf:call "register" ("t1" "u1" "42.0" $key 100.0)))
          ($_ (tcf:call "receipt" ($key $delivered)))
          ($first (tcf:call "check" ("t1" 200.0 172800)))
          ($_ (tcf:call "mark-processed" (210.0 ("u1"))))
          ; The same now is the same write: its first answer, though the notice is processed since.
          ($same-now (tcf:call "check" ("t1" 200.0 172800)))
          ($later (tcf:call "check" ("t1" 201.0 172800)))
          ($later-again (tcf:call "check" ("t1" 201.0 172800)))
          ($other-age (tcf:call "check" ("t1" 201.0 172801)))
          ($dump (rpu:server-dump))
          ($_ (tcf:stop))
          ((RpuModelV1 $answers $model) (rpu:model "check-repeat" (rpu:scenario check-repeat)))
          ($deleting (cons-atom delete ($delete 5))))
     (if (and (and (== $first wait) (== $same-now wait))
              (and (and (rpu:same? $later $deleting) (rpu:same? $later-again $deleting))
                   (and (rpu:same? $other-age $deleting) (rpu:same? $dump $model))))
       True (rpu:stop check-repeat ($first $same-now $later $later-again $other-age $dump $model)))))

;; ------------------------------------------------------------ restart and crash

(= (rpu:end-server $signal)
   (let* (($pid (tcf:server-pid)) ($env (nt:environment (rpu:home)))
          ($_ (proc:run ("kill" "-s" $signal $pid) "/" $env 10000 4096))
          ($ended (proc:wait (get-state &tcf-ledger) 10000))
          ($_ (tcf:stop)))
     (case $ended
       (((proc:result (proc:exited 0) $how $out $err $capture) (== $signal "TERM"))
        ((proc:result $other $how $out $err $capture) (and (== $signal "KILL") (not (== $other (proc:exited 0)))))
        ($else False)))))
(= (rpu:after-restart $signal)
   (let* (($name (str:concat "restart-" $signal))
          ($_ (tcf:start $name))
          ($key (ltu:send-key "t1" "42.0"))
          ($registered (tcf:call "register" ("t1" "u1" "42.0" $key 100.0)))
          ($marked (tcf:call "mark-processed" (50.0 ("u9"))))
          ($ended (rpu:end-server $signal))
          ($_ (tcf:start $name))
          ($committed (tcf:call "committed" (("u9"))))
          ($unmarked (tcf:call "committed" (("u1"))))
          ($due (tcf:call "due" (5)))
          ($mark (tcf:call "mark-processed" (120.0 ("u1"))))
          ; The receipt of the first register survived: it replays the key, where running it again answers "".
          ($replay (tcf:call "register" ("t1" "u1" "42.0" $key 100.0)))
          ($fresh (tcf:call "register" ("t1" "u1" "42.0" $key 101.0)))
          ($dump (rpu:server-dump))
          ($_ (tcf:stop))
          ((RpuModelV1 $answers $model) (rpu:model $name (rpu:scenario restart))))
     (if (and (and (and (== $registered $key) $ended) (and (lcl-yes? $committed) (lcl-no? $unmarked)))
              (and (and (== (size-atom $due) 1) (lcl-yes? $mark)) (and (and (== $replay $key) (== $fresh "")) (rpu:same? $dump $model))))
       True (rpu:stop (restart $signal) ($registered $marked $ended $committed $unmarked $due $mark $replay $fresh $dump $model)))))
(= (lcl-yes? $answer) (case $answer ((True True) (true True) ($other False))))
(= (lcl-no? $answer) (case $answer ((False True) (false True) ($other False))))
(= (rpu:restarts) (and (rpu:after-restart "TERM") (rpu:after-restart "KILL")))

;; ------------------------------------------------------------ settle and the verbs' shapes

(= (rpu:text $label $got $expected)
   (if (== (repr $got) $expected) True (let $_ (println! (RPU_CASE $label (repr $got) $expected)) False)))
(= (rpu:settle 0) (rpu:text s0 (collapse (input-ledger:settle none v "r" none 1 none (db:replayed "r" ("K")))) "(\"K\")"))
(= (rpu:settle 1) (rpu:text s1 (collapse (input-ledger:settle none v "r" none 1 none (db:committed "r" ("K")))) "(\"K\")"))
(= (rpu:settle 2) (rpu:text s2 (collapse (input-ledger:settle none v "r" none 1 none (db:replayed "r" (done)))) "(done)"))
(= (rpu:settle 3) (rpu:text s3 (collapse (input-ledger:settle none v "r" none 1 none (db:replayed "r" (1)))) "(1)"))
(= (rpu:settle 4) (rpu:text s4 (collapse (input-ledger:settle none v "r" none 1 none (db:replayed "r" (0)))) "(0)"))
(= (rpu:settle 5) (rpu:text s5 (collapse (input-ledger:settle none v "r" none 1 none (db:replayed "r" (wait)))) "(wait)"))
(= (rpu:settle 6) (rpu:text s6 (collapse (input-ledger:settle none v "r" none 1 none (db:replayed "r" ((delete "k\"é 日本" 5)))))
                             "((delete \"k\\\"é 日本\" 5))"))
(= (rpu:settle 7) (rpu:text s7 (collapse (input-ledger:settle none v "r" none 1 none (db:replayed "r" ((delete "k" 5))))) "((delete \"k\" 5))"))
(= (rpu:settle 8) (rpu:text s8 (collapse (input-ledger:settle none v "r" none 1 none (Error db:transaction (StoreRefused conflict))))
                             "((Error db:transaction (StoreRefused conflict)))"))
(= (rpu:settle 9) (rpu:text s9 (collapse (input-ledger:settle none v "r" none 1 none (db:uncertain "r" inputs v))) "((db:uncertain \"r\" inputs v))"))
(= (rpu:settle 10) (rpu:text s10 (collapse (input-ledger:settle none v "r" none 1 none (Error db:transaction unavailable)))
                               "((Error db:transaction unavailable))"))
(= (rpu:settle 11) (rpu:text s11 (collapse (input-ledger:settle none v "r" none 1 (db:uncertain "r" inputs v) (Error db:transaction unavailable)))
                               "((db:uncertain \"r\" inputs v))"))
(= (rpu:settle 12) (rpu:text s12 (collapse (input-ledger:settle none v "r" none 1 (db:uncertain "r" inputs v) (Error db:transaction (StoreRefused conflict))))
                               "((db:uncertain \"r\" inputs v))"))
(= (rpu:settle 13) (rpu:text s13 (collapse (input-ledger:settle none v "r" none 1 none (db:aborted "r"))) "((db:aborted \"r\"))"))
(= (rpu:settles) (rpu:all? (map-atom (0 1 2 3 4 5 6 7 8 9 10 11 12 13) $n (rpu:settle $n))))

(= (rpu:shape 0) (rpu:text n0 (collapse (input-ledger:register-answer (input-ledger:settle none v "r" none 1 none (db:replayed "r" ("K"))) "K")) "(\"K\")"))
(= (rpu:shape 1) (rpu:text n1 (collapse (input-ledger:register-answer (input-ledger:settle none v "r" none 1 none (db:replayed "r" (""))) "K")) "(\"\")"))
(= (rpu:shape 2) (rpu:text n2 (collapse (input-ledger:register-answer (input-ledger:settle none v "r" none 1 none (db:replayed "r" ("other"))) "K"))
                           "((Error input-ledger:register \"other\"))"))
(= (rpu:shape 3) (rpu:text n3 (collapse (input-ledger:receipt-answer (input-ledger:settle none v "r" none 1 none (db:replayed "r" (1))))) "(1)"))
(= (rpu:shape 4) (rpu:text n4 (collapse (input-ledger:receipt-answer (input-ledger:settle none v "r" none 1 none (db:replayed "r" (7)))))
                           "((Error input-ledger:receipt 7))"))
(= (rpu:shape 5) (rpu:text n5 (collapse (input-ledger:done-answer input-ledger:submitted (input-ledger:settle none v "r" none 1 none (db:replayed "r" (done)))))
                           "(true)"))
(= (rpu:shape 6) (rpu:text n6 (collapse (input-ledger:done-answer input-ledger:mark-processed (input-ledger:settle none v "r" none 1 none (db:replayed "r" (1)))))
                           "((Error input-ledger:mark-processed 1))"))
(= (rpu:shape 7) (rpu:text n7 (collapse (input-ledger:check-answer (input-ledger:settle none v "r" none 1 none (db:replayed "r" ((delete "k" 5))))))
                           "((delete \"k\" 5))"))
(= (rpu:shape 8) (rpu:text n8 (collapse (input-ledger:check-answer (input-ledger:settle none v "r" none 1 none (db:replayed "r" (expired))))) "(expired)"))
(= (rpu:shape 9) (rpu:text n9 (collapse (input-ledger:check-answer (input-ledger:settle none v "r" none 1 none (db:replayed "r" ((delete 1 5))))))
                           "((Error input-ledger:check (delete 1 5)))"))
(= (rpu:shape 10) (rpu:text n10 (collapse (input-ledger:check-answer (input-ledger:settle none v "r" none 1 none (db:uncertain "r" inputs v))))
                             "((Error input-ledger:check (db:uncertain \"r\" inputs v)))"))
(= (rpu:shape 11) (rpu:text n11 (collapse (input-ledger:receipt-answer (input-ledger:unchanged (input-ledger:settle none v "r" none 1 none (db:aborted "r")) 0)))
                             "(0)"))
(= (rpu:shape 12) (rpu:text n12 (collapse (input-ledger:done-answer input-ledger:submitted (input-ledger:settle none v "r" none 1 none (db:aborted "r"))))
                             "()"))
(= (rpu:shapes) (rpu:all? (map-atom (0 1 2 3 4 5 6 7 8 9 10 11 12) $n (rpu:shape $n))))

; On a store of this process, as the server runs every write: an attempt
; whose outcome is uncertain, for a write that did commit, is tried again
; with its request and gives the first answer (its body never runs); with no
; attempt left the uncertain outcome is returned whole; an uncertain write
; that did not commit is applied by its retry.
(= (rpu:uncertain-retried)
   (let* (($db (db:open (path:join (rpu:home) "uncertain")))
          ($_ (input-ledger:ensure $db))
          ($commit (collapse (input-ledger:write $db input-ledger:mark-processed "il1.synthetic"
                                (|-> ($space) (let $_ (add-atom $space (processed-input "synthetic" 1.0)) done)) 3 none)))
          ($retried (collapse (input-ledger:settle $db input-ledger:mark-processed "il1.synthetic"
                                 (|-> ($space) (let $_ (add-atom $space (processed-input "never" 2.0)) done)) 3 none
                                 (db:uncertain "il1.synthetic" inputs input-ledger:mark-processed))))
          ($exhausted (collapse (input-ledger:settle $db input-ledger:mark-processed "il1.synthetic"
                                   (|-> ($space) (let $_ (add-atom $space (processed-input "never" 2.0)) done)) 1 none
                                   (db:uncertain "il1.synthetic" inputs input-ledger:mark-processed))))
          ($fresh (collapse (input-ledger:settle $db input-ledger:mark-processed "il1.unseen"
                               (|-> ($space) (let $_ (add-atom $space (processed-input "never" 2.0)) done)) 3 none
                               (db:uncertain "il1.synthetic" inputs input-ledger:mark-processed))))
          ($dump (rpu:dump-of $db))
          ($_ (db:close $db)))
     (if (and (and (rpu:same? $commit (parse "(done)")) (rpu:same? $retried (parse "(done)")))
              (and (rpu:same? $exhausted (parse "((db:uncertain \"il1.synthetic\" inputs input-ledger:mark-processed))"))
                   (and (rpu:same? $fresh (parse "(done)"))
                        (rpu:same? (rpu:processed $dump) (parse "((processed-input \"never\" 2.0) (processed-input \"synthetic\" 1.0))")))))
       True (rpu:stop uncertain-retried ($commit $retried $exhausted $fresh $dump)))))

;; ------------------------------------------------------------ request ids

(= (rpu:awkward) "a\"b\\c é 日本 🙂 '; ) (")
(= (rpu:key) "42.0.00000000000000000001")
(= (rpu:pad4 $n) (let $text (repr $n) (if (< $n 10) (str:concat "000" $text) (if (< $n 100) (str:concat "00" $text) (if (< $n 1000) (str:concat "0" $text) $text)))))
(= (rpu:batch-from $n $total) (if (>= $n $total) () (let* (($id (str:concat "id-" (str:concat (rpu:pad4 $n) " é"))) ($rest (rpu:batch-from (+ $n 1) $total))) (cons-atom $id $rest))))
(= (rpu:long-batch) (rpu:batch-from 0 1500))
(= (rpu:submitted-id $task) (input-ledger:request input-ledger:submitted (input-ledger:field $task)))
(= (rpu:receipt-id $key $outcome) (input-ledger:request input-ledger:receipt (str:concat (input-ledger:field $key) (input-ledger:field $outcome))))
(= (rpu:check-id $task $now $max-age)
   (input-ledger:request input-ledger:check (str:concat (input-ledger:field $task) (str:concat (input-ledger:field $now) (input-ledger:field $max-age)))))
(= (rpu:mark-id $ids $now) (input-ledger:request input-ledger:mark-processed (str:concat (input-ledger:field $now) (input-ledger:batch-fields $ids))))
(= (rpu:register-id $task $update $lane $key $now)
   (input-ledger:request input-ledger:register
     (str:concat (input-ledger:field $task) (str:concat (input-ledger:field $update)
       (str:concat (input-ledger:field $lane) (str:concat (input-ledger:field $key) (input-ledger:field $now)))))))
; The derivation of the remote test, independent of the module, gave these.
(= (rpu:golden)
   ("il1.input-ledger:submitted.3fed60bdf0c829584ac1765eec7e732b8110533b03e2bf7822e5e1577a0bf15b"
    "il1.input-ledger:submitted.cc7c69a4ced05a0e7f01b0465c831a5cedab0bb87d171101d5696de14168321c"
    "il1.input-ledger:receipt.5efbd08ff53f5ad37203cee0b263880f601b713530885156959c30dc926e0fd5"
    "il1.input-ledger:receipt.7b35e852042e8235844b5125c0756262f02a7c9bbace3bc45eaff6a4eb99fe74"
    "il1.input-ledger:receipt.1131f560e7ce420cd2d9a4b89552ae57dbbe97b04441d439b9bdb11b9c3c9c47"
    "il1.input-ledger:check.800bc5af8265a24678dbdf05e0da1ac64d85fe6ac594a994656b133c6959d2c5"
    "il1.input-ledger:check.d26805cca94e025a519295a12ad3db4c8d09ebc89624d543a06be6930ed443c0"
    "il1.input-ledger:mark-processed.fa3917083efdd4efa3d2aad3edc58ca407c53d876dd756b297d03e9cb009c678"
    "il1.input-ledger:mark-processed.fa3917083efdd4efa3d2aad3edc58ca407c53d876dd756b297d03e9cb009c678"
    "il1.input-ledger:mark-processed.46f1540ff0e4f3e1b60f2e23b391e9716a8949d6c8ae6f756e724bc57aa85d25"
    "il1.input-ledger:mark-processed.46f1540ff0e4f3e1b60f2e23b391e9716a8949d6c8ae6f756e724bc57aa85d25"
    "il1.input-ledger:register.2af41d7591e913e68e5ed066c253c23848bb203f95d894ad60a456c4887ac01f"))
(= (rpu:derived)
   (let* (($awkward (rpu:awkward)) ($key (rpu:key)) ($batch (rpu:long-batch)) ($reversed (list:reverse $batch))
          ($seven (parse "(delivered 7)")) ($half (parse "(delivered 7.5)")) ($text (parse "(delivered \"7\")"))
          ($i0 (rpu:submitted-id "t")) ($i1 (rpu:submitted-id $awkward))
          ($i2 (rpu:receipt-id $awkward $seven)) ($i3 (rpu:receipt-id $key $half)) ($i4 (rpu:receipt-id $key $text))
          ($i5 (rpu:check-id "t" 200.0 172800)) ($i6 (rpu:check-id "t" 201.5 172800))
          ($i7 (rpu:mark-id ("b" "a" $awkward "") 5.5)) ($i8 (rpu:mark-id ("" $awkward "a" "b") 5.5))
          ($i9 (rpu:mark-id $batch 5.5)) ($i10 (rpu:mark-id $reversed 5.5))
          ($i11 (rpu:register-id "t1" "u1" "42.0" $key 100.0)))
     ($i0 $i1 $i2 $i3 $i4 $i5 $i6 $i7 $i8 $i9 $i10 $i11)))
(= (rpu:id-of $spec)
   (case $spec
     (((check $task $now $max-age) (rpu:check-id $task $now $max-age))
      ((register $task $update $lane $now) (rpu:register-id $task $update $lane (rpu:key) $now))
      ((receipt $outcome) (rpu:receipt-id (rpu:key) $outcome))
      ((mark $ids $now) (rpu:mark-id $ids $now))
      ((submitted $task) (rpu:submitted-id $task)))))
(= (rpu:distinct)
   (let* (($specs (parse "((check \"t\" 200.0 172800) (check \"t\" 200.5 172800) (check \"t\" 200.0 5) (check \"u\" 200.0 172800) (register \"ab\" \"c\" \"42.0\" 1.0) (register \"a\" \"bc\" \"42.0\" 1.0) (register \"ab\" \"c\" \"42.0\" 2.0) (register \"a\" \"bc\" \"42.0\" 2.0) (receipt (delivered 7)) (receipt (delivered 8)) (receipt (delivered 7.0)) (receipt (delivered \"7\")) (mark (\"a\") 1.0) (mark (\"a\") 2.0) (mark (\"a\" \"b\") 1.0) (mark (\"a b\") 1.0) (mark (\"ab\") 1.0) (submitted \"t\") (submitted \"t \"))"))
          ($ids (map-atom $specs $spec (rpu:id-of $spec)))
          ($as-check (input-ledger:request input-ledger:check (input-ledger:field "t"))))
     ; An id carries its verb: the same fields under another verb are another id.
     (and (and (== (size-atom $ids) 19) (== (size-atom (unique-atom $ids)) 19)) (not (== (rpu:submitted-id "t") $as-check)))))
(= (rpu:request-ids)
   (let* (($derived (rpu:derived)) ($long (index-atom $derived 9))
          ($prefix "il1.input-ledger:mark-processed."))
     (if (and (and (== $derived (rpu:golden)) (rpu:distinct))
              (and (== (str:byte-length $long) (+ (str:byte-length $prefix) 64)) (str:starts-with $long $prefix)))
       True (rpu:stop request-ids ($derived)))))

!(nt:require a-reply-lost-after-the-commit-is-retried-by-the-client-and-replays-the-first-answer (rpu:lost-then-replayed))
!(nt:require a-lost-reply-of-every-write-verb-comes-back-in-the-verbs-own-shape (rpu:every-verb))
!(nt:require only-a-lost-reply-is-run-again-and-an-answered-refusal-is-not (rpu:refusal-not-retried))
!(nt:require a-write-that-finds-nothing-to-do-is-not-remembered (rpu:spontaneous))
!(nt:require submitted-before-the-notice-exists-does-not-swallow-the-one-after-it (rpu:submitted-first))
!(nt:require writes-that-differ-in-one-input-are-different-writes (rpu:one-input-differs))
!(nt:require a-check-with-the-same-now-replays-and-a-later-now-is-a-new-write (rpu:check-repeat))
!(nt:require a-restart-or-a-crash-keeps-the-records-and-the-answers (rpu:restarts))
!(nt:require settle-gives-the-value-of-a-committed-or-replayed-answer-and-keeps-failures-whole (rpu:settles))
!(nt:require every-verb-shapes-a-replayed-answer-as-a-committed-one (rpu:shapes))
!(nt:require an-uncertain-attempt-is-tried-again-with-its-request-and-gives-the-first-answer (rpu:uncertain-retried))
!(nt:require request-ids-follow-their-derivation-and-different-writes-differ (rpu:request-ids))

!(let $_ (nt:all-ran 12) (println! UNIT_INPUT_LEDGER_REPLAY_OK))
