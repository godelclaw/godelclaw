; The turn checkpoint of the native input ledger (src/checkpoint_ledger_cetta.metta),
; through its server. A checkpoint settles a notification it names, and
; commits the working set and the ids for any other request, a task, a goal,
; autonomous work or an unknown id, without settling it; ids with a NUL, CR LF
; or line separators are committed exactly, and their LF variant is not. A
; managed read falls back to the file only while no checkpoint is stored. One
; occurrence id with any other argument collides and changes nothing. A
; checkpoint whose reply is lost after the commit is retried by its own
; transport and committed once.
!(import! &self ../task_context_fixture.metta)
!(import! &self ../support/ledger_relay.metta)
!(import! &self ../../src/checkpoint_ledger_cetta.metta)
!(import! &self ../../src/working_state_cetta.metta)
!(import! &self (library db))
!(import! &self (library json))
!(import! &self (library list))

(= (cku:root) (nt:required-env "TEST_REPOSITORY"))
(= (cku:home) (nt:required-env "HOME"))
(= (cku:stop $label $seen) (let* (($_ (println! (CKU_STEP_FAILED $label $seen))) ($_ (tcf:stop))) (system:exit 1)))
(= (cku:same? $a $b) (== (repr $a) (repr $b)))
(= (cku:all? $results) (== (unique-atom $results) (True)))
(= (cku:yes? $answer) (case $answer ((True True) (true True) ($other False))))
(= (cku:failed? $answer) (case $answer (((ErFailure $c $m $d) True) ((Error $w $y) True) ($other False))))
(= (cku:record $id) (tcf:call "request-record" ($id 0)))
(= (cku:status-flag $id) (case (cku:record $id) (((record $i $k $c $st $p $n $t $l $d) ($st $p)) ($other $other))))
(= (cku:processed)
   (let* (($socket (tcf:socket)) ($db (db:connect $socket)) ($view (db:snapshot $db inputs))
          ($rows (list:sort (collapse (match $view (processed-input $id $time) ($id $time)))))
          ($_ (db:close $view)) ($_ (db:close $db)))
     $rows))
(= (cku:awkward)
   (case (json:parse-python (fs:read-text (path:join (cku:root) "tests/fixtures/input_ledger_awkward.json")))
     (((JsonObject $pairs) (case (car-atom (filter-atom $pairs $p (case $p (((JsonPair "strings" $v) True) ($o False)))))
                             (((JsonPair $name (JsonArray $items)) $items)))))))

; A checkpoint names its request: a notification is settled; any other kind,
; or an unknown id, is not, while the working set and the ids commit.
(= (cku:kinds)
   (let* (($_ (tcf:start "kinds"))
          ($_ (tcf:accept-kind "note:1" "a notification" "notification"))
          ($_ (tcf:accept "task-1" "a task"))
          ($_ (tcf:accept "goal:o:1:0" "a goal cycle"))
          ($_ (tcf:accept "autonomous" "Ongoing work"))
          ($notified (checkpoint:write "{\"step\":0}" ("n0") "note:1" 1.0))
          ($others (map-atom ("task-1" "goal:o:1:0" "autonomous" "nope") $request
                     (let* (($text (str:concat "{\"step\":\"" (str:concat $request "\"}"))) ($id (str:concat "id-" $request)))
                       (checkpoint:write $text ($id) $request 2.0))))
          ($working (checkpoint:read))
          ($flags (map-atom ("task-1" "goal:o:1:0" "autonomous") $id (cku:status-flag $id)))
          ($committed (tcf:call "committed" (("n0" "id-task-1" "id-goal:o:1:0" "id-autonomous" "id-nope"))))
          ($noted (cku:status-flag "note:1"))
          ($_ (tcf:stop)))
     (if (and (and (cku:yes? $notified) (cku:same? $noted ("processed" 1)))
              (and (and (cku:all? (map-atom $others $a (cku:yes? $a))) (cku:same? $flags (("active" 0) ("active" 0) ("active" 0))))
                   (and (cku:same? $working (1 "{\"step\":\"nope\"}")) (cku:yes? $committed))))
       True (cku:stop kinds ($notified $others $working $flags $committed)))))

; Ids with a NUL, a CR LF and line separators commit exactly; the LF variant
; of the CR LF id is another id.
(= (cku:exact-ids)
   (let* (($_ (tcf:start "exact-ids"))
          ($strings (cku:awkward))
          ($nul (index-atom $strings 0)) ($crlf (index-atom $strings 1)) ($lf (index-atom $strings 2)) ($separators (index-atom $strings 3))
          ($written (checkpoint:write "{}" ($nul $crlf $separators) "" 3.0))
          ($all (tcf:call "committed" (($nul $crlf $separators))))
          ($variant (tcf:call "committed" (($lf))))
          ($ids (map-atom (cku:processed) $row (index-atom $row 0)))
          ($_ (tcf:stop)))
     (if (and (and (cku:yes? $written) (cku:yes? $all)) (and (not (cku:yes? $variant)) (cku:same? $ids (list:sort ($nul $crlf $separators)))))
       True (cku:stop exact-ids ($written $all $variant $ids)))))

; Managed reads fall back to the file only while the store has no checkpoint.
(= (cku:fallback)
   (let* (($_ (tcf:start "fallback"))
          ($_ (fs:write (working-state:path) "{\"loops\":4,\"from\":\"file\"}"))
          ($before (working-state:read))
          ($_ (checkpoint:write "{\"loops\":5,\"from\":\"checkpoint\"}" () "" 4.0))
          ($after (working-state:read))
          ($_ (tcf:stop)))
     (if (and (cku:same? $before (json:parse-python "{\"loops\":4,\"from\":\"file\"}"))
              (cku:same? $after (json:parse-python "{\"loops\":5,\"from\":\"checkpoint\"}")))
       True (cku:stop fallback ($before $after)))))

; One occurrence id is one write: the same id with any one argument changed
; fails and changes nothing.
(= (cku:collisions)
   (let* (($_ (tcf:start "collisions"))
          ($text "{\"loops\":1}")
          ($first (checkpoint:write-with-id $text ("a") "" 1.0 "ck1.x"))
          ($replay (checkpoint:write-with-id $text ("a") "" 1.0 "ck1.x"))
          ($_ (tcf:accept-kind "input:x" "a message" "message"))
          ($changed ((checkpoint:write-with-id $text ("a" "z") "" 1.0 "ck1.x")
                     (checkpoint:write-with-id $text ("a") "input:x" 1.0 "ck1.x")
                     (checkpoint:write-with-id $text ("a") "" 1.5 "ck1.x")
                     (checkpoint:write-with-id (str:concat $text " ") ("a") "" 1.0 "ck1.x")))
          ($working (checkpoint:read))
          ($processed (cku:processed))
          ($message (cku:status-flag "input:x"))
          ($_ (tcf:stop)))
     (if (and (and (cku:yes? $first) (cku:yes? $replay))
              (and (cku:all? (map-atom $changed $a (cku:failed? $a)))
                   (and (cku:same? $working (1 $text)) (and (cku:same? $processed (("a" 1.0))) (cku:same? $message ("active" 0))))))
       True (cku:stop collisions ($first $replay $changed $working $processed $message)))))

; A reply lost after the commit: the transport retries with the same
; occurrence and the checkpoint is committed once.
(= (cku:lost-reply)
   (let* (($_ (tcf:start "lost-checkpoint"))
          ($relay (lrl:relay "ck" (tcf:socket) True "1"))
          ($text "{\"loops\":7}")
          ($deadline (+ (system:monotonic-ns) 20000000000))
          ($answer (checkpoint:exchange (lrl:socket $relay) "checkpoint" ($text ("i1" "i2") "" 5.0 "ck1.lost") $deadline 6))
          ($seen (lrl:end $relay))
          ($working (checkpoint:read))
          ($processed (cku:processed))
          ($_ (tcf:stop)))
     (if (and (and (cku:yes? $answer) (cku:same? $seen (lrl:lost-once)))
              (and (cku:same? $working (1 $text)) (cku:same? $processed (("i1" 5.0) ("i2" 5.0)))))
       True (cku:stop lost-reply ($answer $seen $working $processed)))))

!(nt:require a-checkpoint-settles-only-a-notification-and-commits-for-any-request (cku:kinds))
!(nt:require ids-with-nul-cr-lf-and-separators-commit-exactly (cku:exact-ids))
!(nt:require a-managed-read-falls-back-to-the-file-only-without-a-checkpoint (cku:fallback))
!(nt:require one-occurrence-with-another-argument-collides-and-changes-nothing (cku:collisions))
!(nt:require a-checkpoint-whose-reply-is-lost-is-committed-once (cku:lost-reply))

!(let $_ (nt:all-ran 5) (println! UNIT_INPUT_LEDGER_CHECKPOINTS_OK))
