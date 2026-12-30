; Work sessions beside each other (src/coding_beside.metta). A real session
; runs against a scripted model; this test is the other session, work-other:
; it comes into the room itself, and what it does while the model decides is
; done by the model's peer, before it replies.
!(import! &self ../coding_native_world.metta)
!(import! &self ../../src/ledger_client.metta)
!(import! &self ../../src/process_identity_cetta.metta)
!(import! &self (library system))

(= (cb:json $pairs) (json:stringify (JsonObject (map-atom $pairs $pair (let ($key $value) $pair (JsonPair $key $value))))))
(= (cb:run $id $command) ($id "exec_command" (cb:json (("cmd" (JsonString $command))))))
(= (cb:tell $id $to $text) ($id "tell" (cb:json (("to" (JsonString $to)) ("text" (JsonString $text)) ("wait" (JsonBool True))))))
(= (cb:patch $id $lines) ($id "apply_patch" (cb:json (("patch" (JsonString (str:join "\n" (append (cons-atom "*** Begin Patch" $lines) ("*** End Patch")))))))))
(= (cb:socket (NativeProviderTestWorldV1 $root $sdk $core $directory $socket $base $peer $server $env-base $io_fixture)) $socket)
(= (cb:ledger $world $verb $arguments) (ledger-client:call (cb:socket $world) $verb $arguments))
(= (cb:folder $world) (nq:path $world "workspace"))
(= (cb:file $world $name) (path:join (cb:folder $world) $name))
(= (cb:quoted $text) (str:join "" ("'" $text "'")))
; A world with the session and work-other, which works in the same folder.
(= (cb:world $name)
   (let* (($world (cw:world $name)) ($_ (fs:make-directories (cb:folder $world) 448))
          ($_ (fs:write (cb:file $world "count") "0\n")) ($_ (fs:make-directories (nq:path $world "work-other") 448))
          ($_ (cw:session $world "Count." (cb:folder $world) "session"))
          ($_ (cb:ledger $world "room-come" ("work-other" (cb:folder $world) (process:owner) "" (system:wall-time) (system:uuid4-hex)))))
     $world))
(= (cb:session $world) (nq:path $world "session"))
; What the peer runs to use the ledger as work-other; NOW is the time then.
(= (cb:as-other $world $verb $arguments)
   (let* (($probe (nq:path $world (str:concat (system:uuid4-hex) ".metta")))
          ($_ (fs:write $probe (str:join "" ("!(import! &self (library lib_import))\n!(import! &self " (repr (path:join (cw:root) "src/ledger_client.metta"))
                 ")\n!(let $now (system:wall-time) (println! (ledger-client:call " (repr (cb:socket $world)) " " (repr $verb) " "
                 (str:join "$now" (str:split "NOW" (repr $arguments))) ")))\n")))))
     (str:join "" ("CETTA_ROOT=" (cb:quoted (cw:core)) " CETTA_STDLIB=" (cb:quoted (path:join (cw:core) "lib")) " " (cb:quoted (path:join (cw:core) "cetta"))
                   " --lang petta --import-mode ancestor-walk " (cb:quoted $probe) " > " (cb:quoted (str:concat $probe ".out")) " 2>&1\n"))))
(= (cb:other-changed $world $name)
   (cb:as-other $world "room-do" ("work-other" 0 () (("room" (End "patch-o1" ((cb:whole $world $name)) 0))) (system:wall-time) (system:uuid4-hex))))
(= (cb:other-does $world $writes) (cb:as-other $world "room-do" ("work-other" 0 () $writes NOW (system:uuid4-hex))))
; It begins a command that uses the file, after the end of the one before it.
(= (cb:other-uses $world $before $start $name)
   (cb:other-does $world (("room" (End $before () 0)) ("room" (Start $start ((cb:whole $world $name)))))))
; A line comes into the session's inbox: a word of work-other, or of the requester.
(= (cb:comes $world $line) (str:join "" ("printf '%s\\n' " (cb:quoted $line) " >> " (cb:quoted (path:join (cb:session $world) "inbox.jsonl")) "\n")))
(= (cb:other-says $world $text) (cb:comes $world (cb:json (("from" (JsonString "work-other")) ("text" (JsonString $text))))))
(= (cb:whole $world $name) (cb:whole-path (cb:file $world $name)))
(= (cb:whole-path $path) (case (fs:resolve-path $path non-strict) (((fs:resolved $whole) $whole) ($other $path))))
; What request N says after the model's last reply.
(= (cb:told $world $n)
   (let $messages (cw:messages (cw:request $world $n))
     (str:join "\n" (cb:tail (reverse $messages) ()))))
(= (cb:tail $messages $out)
   (if (== $messages ()) $out
     (let* (($message (car-atom $messages)) ($role (cw:plain (preq:get $message "role" (JsonString "")))))
       (if (== $role "assistant") $out
         (cb:tail (cdr-atom $messages) (cons-atom (let $content (cw:content $message) (if (== (get-type $content) String) $content "")) $out))))))
(= (cb:all? $text $needles) (== (filter-atom $needles $needle (not (nt:contains $text $needle))) ()))

; A message comes while the model decides. What the model decided without it is
; not run, nor what it decided together with that; what only reads still runs.
; What it would have told another is not said either.
!(let* (($world (cw:world "beside-guided")) ($_ (fs:make-directories (cb:folder $world) 448))
        ($_ (fs:write (cb:file $world "count") "0\n"))
        ($session (cw:session $world "Count." (cb:folder $world) "session"))
        ($_ (cw:before $world 1 (str:join "" ("printf '%s\\n' " (repr (cw:text "Count in the other file.")) " > " (cb:quoted (path:join $session "inbox.jsonl")) "\n"))))
        ($_ (cw:script $world
              ((cw:tool-reply "Counting." ((cb:run "c1" "echo 1 > count") ("c2" "update_plan" "{\"plan\": []}") (cb:tell "c3" "all" "Shall I count?") (cb:run "c4" "cat count; echo seen | tr e a")))
               (cw:tool-reply "The other file." ((cb:run "c5" "echo 1 > other"))) (cw:reply "Counted in the other file."))))
        ($_ (cw:run $world $session ())) ($told (cb:told $world 2))
        ($files ((fs:read-text (cb:file $world "count")) (fs:exists (cb:file $world "other"))))
        ($_ (nq:close $world)))
   (nt:require a-message-that-comes-while-the-model-decides-holds-back-what-it-decided
     (and (and (== $files ("0\n" True)) (== (cw:report $session) "Counted in the other file."))
          (cb:all? $told ("Not run: a message came after this was decided" "Not run: it was decided together with a call above" "0\nsaan"
                          "From the requester, mid-task: Count in the other file.")))))

; Another changes the file while the model decides to write it: the write is
; not run and says why; the model looks, decides again, and is let through.
; The other is told what the session changed, and not of its looking.
!(let* (($world (cb:world "beside-same-file")) ($session (cb:session $world))
        ($_ (cw:before $world 1 (str:join "" ("echo 5 > " (cb:quoted (cb:file $world "count")) "\n" (cb:other-changed $world "count")))))
        ($_ (cw:script $world ((cw:tool-reply "Counting." ((cb:run "c0" "sed -n 1p count") (cb:run "c1" "echo 1 > count"))) (cw:tool-reply "Again." ((cb:run "c2" "echo $(($(cat count) + 1)) > count")))
                               (cw:reply "Counted."))))
        ($_ (cw:run $world $session ())) ($held (cb:told $world 2)) ($ran (cb:told $world 3)) ($count (fs:read-text (cb:file $world "count")))
        ((News $entries-count $entries $here) (cb:ledger $world "room-read" ("work-other" 0)))
        ($files (collapse (let ($n $who $at (End $call $changed $more)) (superpose $entries) $changed)))
        ($expected (cb:whole $world "count")) ($_ (nq:close $world)))
   (nt:require a-change-by-another-holds-back-the-call-that-touches-it-once
     (and (and (== $count "6\n") (cb:all? $held ("Exit code: 0" "\n5\n" "Not run. This was not known when the call was decided:" "- work-other changed count (")))
          (and (and (nt:contains $ran "Exit code: 0") (not (nt:contains $ran "Not run"))) (== $files (($expected)))))))

; Another writes whenever the model decides. That holds back every second
; decision at most, so talk alone stalls nobody, and each word is told once.
; The requester's words hold back each time, and do not use up a turn.
!(let* (($world (cb:world "beside-talk")) ($session (cb:session $world))
        ($_ (map-atom ((1 "w1") (2 "w2") (3 "w3") (6 "w4")) $one (let ($n $word) $one (cw:before $world $n (cb:other-says $world $word)))))
        ($_ (map-atom ((4 "r1") (5 "r2")) $one (let ($n $word) $one (cw:before $world $n (cb:comes $world (cw:text $word))))))
        ($first ((cb:patch "p" ("*** Update File: count" "@@" "-0" "+1")) ("t" "tell" (cb:json (("to" (JsonString "work-other")) ("text" (JsonString "I count.")))))))
        ($then ((cb:run "c" "echo 2 >> count")))
        ($_ (cw:script $world (append (map-atom (1 2) $n (cw:tool-reply "Counting." $first)) (append (map-atom (3 4 5 6) $n (cw:tool-reply "And on." $then)) ((cw:reply "Counted."))))))
        ($_ (cw:run $world $session ())) ($told (map-atom (2 3 4 5 6 7) $n (cb:told $world $n)))
        ($held (map-atom $told $one (nt:contains $one "Not run: a message came after this was decided."))) ($all (fs:read-text (nq:path $world "request-7.body")))
        ($files (map-atom ((cb:file $world "count") (nq:path $world "work-other/inbox.jsonl")) $file (size-atom (str:split "\n" (fs:read-text $file))))) ($_ (nq:close $world)))
   (nt:require talk-holds-back-no-two-decisions-in-a-row-and-the-requesters-words-each
     (and (and (== $held (True False True True True False)) (== $files (3 2)))
          (and (cb:all? (index-atom $told 1) ("Success. Updated the following files:" "Told work-other." "From work-other, at work beside you: w2"))
               (== (map-atom ("w1" "w2" "w3" "w4" "r1" "r2") $word (size-atom (str:split (str:concat ": " $word) $all))) (2 2 2 2 2 2))))))

; A session was held back for a word, so now it is its turn. The other takes a
; line out of its block meanwhile, and changes the file once more after that.
; Each change is shown first: the patch, decided on the old file, would find the
; line all the same and put it back into the block.
!(let* (($world (cb:world "beside-lines")) ($session (cb:session $world)) ($file (cb:quoted (cb:file $world "count"))) ($_ (fs:write (cb:file $world "count") "if on:\n    a()\n    b()\n"))
        ($_ (cw:before $world 1 (cb:other-says $world "I shall change count.")))
        ($_ (cw:before $world 2 (str:join "" ("printf 'if on:\\n    a()\\nb()\\n' > " $file "\n" (cb:other-changed $world "count")))))
        ($_ (cw:before $world 3 (str:join "" ("printf 'if on:\\n    a(1)\\nb()\\n' > " $file "\n" (cb:other-changed $world "count")))))
        ($old (cb:patch "p" ("*** Update File: count" "@@" "-    b()" "+    b(2)"))) ($new (cb:patch "p" ("*** Update File: count" "@@" "-b()" "+b(2)")))
        ($_ (cw:script $world (append (map-atom ($old $old $new $new) $call (cw:tool-reply "Now." ($call))) ((cw:reply "Changed.")))))
        ($_ (cw:run $world $session ())) ($told (map-atom (2 3 4 5) $n (cb:told $world $n)))
        ($held (map-atom $told $one (nt:contains $one "Not run. This was not known when the call was decided:\n- work-other changed count (")))
        ($text (fs:read-text (cb:file $world "count"))) ($_ (nq:close $world)))
   (nt:require each-change-is-shown-before-a-patch-can-undo-it
     (and (and (== $held (False True True False)) (nt:contains (index-atom $told 0) "Not run: a message came after this was decided."))
          (and (== $text "if on:\n    a(1)\nb(2)\n") (nt:contains (index-atom $told 3) "Success. Updated the following files:")))))

; Another is applying a patch to the file during two decisions and one more
; during a third, and both fail. The session's own waits for them, also in its
; turn. One that began long ago and has not ended holds it back only once.
!(let* (($world (cb:world "beside-patching")) ($session (cb:session $world)) ($count (cb:whole $world "count"))
        ($_ (cw:before $world 1 (cb:other-does $world (("room" (Start "patch-o1" ($count)))))))
        ($_ (cw:before $world 3 (cb:other-does $world (("room" (End "patch-o1" () 0)) ("room" (Start "patch-o2" ($count)))))))
        ($_ (cw:before $world 4 (cb:other-does $world (("room" (End "patch-o2" () 0))))))
        ($long-ago (- (system:wall-time) 100))
        ($_ (cw:before $world 5 (cb:as-other $world "room-do" ("work-other" 0 () (("room" (Start "patch-o3" ($count)))) $long-ago (system:uuid4-hex)))))
        ($line (cw:tool-reply "Now." ((cb:patch "p" ("*** Update File: count" "@@" "-0" "+1"))))) ($more (cw:tool-reply "More." ((cb:patch "q" ("*** Update File: count" "@@" "-1" "+2")))))
        ($_ (cw:script $world ($line $line $line $line $more $more (cw:reply "Counted."))))
        ($_ (cw:run $world $session ())) ($told (map-atom (2 3 4 5 6 7) $n (cb:told $world $n))) ($text (fs:read-text (cb:file $world "count"))) ($_ (nq:close $world)))
   (nt:require no-two-patches-of-one-file-are-applied-at-once
     (and (== $text "2\n")
          (== (map-atom $told $one (nt:contains $one "Not run. This was not known when the call was decided:\n- work-other is patching count, since ")) (True True True False True False)))))

; The other speaks and begins a new command on the file during each decision,
; and changes nothing. It holds the session back for a word, and twice for a
; command, whatever call the session decides on. Then one runs.
!(let* (($world (cb:world "beside-busy")) ($session (cb:session $world))
        ($_ (map-atom (1 2 3 4 5 6) $n (cw:before $world $n (str:concat (cb:other-says $world "Still here.")
               (cb:other-uses $world (str:concat "o" (repr (- $n 1))) (str:concat "o" (repr $n)) "count")))))
        ($calls (map-atom ("rm count" "rm -f count" "rm -fv count" "rm -fv ./count" "rm -v -f count" "rm -v -f ./count") $line (cw:tool-reply "Away with it." ((cb:run "c" $line)))))
        ($_ (cw:script $world (append $calls ((cw:reply "Gone."))))) ($_ (cw:run $world $session ()))
        ($told (map-atom (2 3 4 5) $n (cb:told $world $n))) ($there (fs:exists (cb:file $world "count"))) ($_ (nq:close $world)))
   (nt:require one-who-is-only-busy-holds-back-three-decisions-at-most
     (and (== (map-atom $told $one (nt:contains $one "Not run")) (True True True False))
          (and (== (map-atom $told $one (nt:contains $one "- work-other is running a command that uses count, since ")) (False True True True)) (not $there)))))

; Which command lines surely only read. The rest counts as changing something.
!(let* (($world (cw:world "beside-readers"))
        ($reads ("cat a" "cat a; printf '\\n--- b ---\\n'; cat b" "sed -n '1,240p' a && ls -la 2>/dev/null | head -5" "git status --short && git diff -- a" "find . -type f -print | sort"
                 "grep -rn \"foo\" src 2>&1 | head" "cd /x && git -C /y log --oneline -5" "rg -n mean ." "wc -l < a" "sort -u a | uniq -c" "date +%T; cat a" "grep -c x a || true"))
        ($changes ("rm a" "cat a > b" "cat a >> b" "cat a >&1b" "cat a >/dev/nullb" "echo x | tee a" "echo x |& tee a" "find . -name a -delete" "find . '-delete'" "find . -exec rm {} ;" "find . -fprint a"
                   "sed -i s/a/b/ a" "sed -n 'w b' a" "sed -n 1p a '-i'" "sort -o a a" "sort a \"-oa\"" "sort --output=a a" "uniq a b" "git commit -m x" "git diff --output=a" "git -c alias.x=!rm x" "git branch -D x"
                   "cat $(rm a)" "cat `rm a`" "cat <(rm a)" "ls & rm a" "ls &" "ls && ./go.sh" "cat a | sh" "cat a\nrm a" "rg --pre ./x a" "FOO=1 rm a" "xargs rm < a" "(rm a)" "! rm a" "date -s 1" "python3 -m unittest"))
        ($forms (str:join "" ("!(println! (reads (map-atom " (repr $reads) " $line (beside:only-reads? $line))))\n!(println! (changes (map-atom " (repr $changes) " $line (beside:only-reads? $line))))\n")))
        ($out (cw:stdout (cw:probe $world $forms "coding_session.metta" (nq:path $world ".") ()))) ($_ (nq:close $world)))
   (nt:require what-surely-only-reads
     (cb:all? $out ((repr (cons-atom reads ((map-atom $reads $line True)))) (repr (cons-atom changes ((map-atom $changes $line False))))))))

; The session is alone when its command begins; the other comes while it runs,
; and is told afterwards what it changed.
!(let* (($world (cw:world "beside-came")) ($_ (fs:make-directories (cb:folder $world) 448)) ($_ (fs:make-directories (nq:path $world "work-other") 448))
        ($session (cw:session $world "Count." (cb:folder $world) "session"))
        ($come (cb:as-other $world "room-come" ("work-other" (cb:folder $world) (process:owner) "" (system:wall-time) (system:uuid4-hex))))
        ($_ (cw:script $world ((cw:tool-reply "Counting." ((cb:run "c1" (str:concat $come "echo 1 > count")))) (cw:reply "Counted."))))
        ($_ (cw:run $world $session ())) ($expected (cb:whole $world "count")) ($report (cw:report $session))
        ((News $n $entries $here) (cb:ledger $world "room-read" ("work-other" 0))) ($_ (nq:close $world)))
   (nt:require who-comes-while-a-command-runs-is-told-what-it-changed
     (and (== $report "Counted.")
          (== (collapse (let ($at $who $when (End $call $files $more)) (superpose $entries) ($who (is-member $expected $files)))) (("session" True))))))

; A change of another file disturbs nobody: the call runs, and the model is
; told who is here and what changed at its next step.
!(let* (($world (cb:world "beside-other-file")) ($session (cb:session $world))
        ($_ (cw:before $world 1 (cb:other-changed $world "notes")))
        ($_ (cw:script $world ((cw:tool-reply "Counting." ((cb:run "c1" "echo 1 > count"))) (cw:reply "Counted."))))
        ($_ (cw:run $world $session ())) ($first (cb:told $world 1)) ($told (cb:told $world 2)) ($count (fs:read-text (cb:file $world "count")))
        ($_ (nq:close $world)))
   (nt:require a-change-elsewhere-holds-nothing-back-and-is-told-at-the-next-step
     (and (and (== $count "1\n") (nt:contains $first "- work-other is at work in the same folder, since "))
          (cb:all? $told ("Exit code: 0" "From the sessions at work beside you:" "- work-other changed notes (")))))

; The other works for another conversation and was alone when it began a
; command that uses the file. The session is held back and told by whom and
; where, but neither the other's task nor what it runs.
!(let* (($world (cw:world "beside-running")) ($_ (fs:make-directories (cb:folder $world) 448)) ($_ (fs:write (cb:file $world "count") "0\n"))
        ($other (nq:path $world "work-other")) ($_ (fs:make-directories (path:join $other "executions") 448))
        ($_ (fs:write (path:join $other "task.json") "{\"task\":\"PRIVATE_TASK\",\"chat\":\"theirs\"}"))
        ($_ (fs:write (path:join $other "executions/1.json") "{\"id\":\"1\",\"command\":\"cat count; : PRIVATE_COMMAND\",\"status\":\"dispatching\",\"started\":1}"))
        ($_ (cb:ledger $world "room-come" ("work-other" (cb:folder $world) (process:owner) "theirs" (system:wall-time) (system:uuid4-hex))))
        ($session (cw:session $world "Count." (cb:folder $world) "session"))
        ($_ (fs:write (path:join $session "task.json") (cb:json (("task" (JsonString "Count.")) ("workdir" (JsonString (cb:folder $world)))
                                                                 ("effort" (JsonString "default")) ("chat" (JsonString "ours"))))))
        ($_ (cw:script $world ((cw:tool-reply "Counting." ((cb:run "c1" "echo 1 > count"))) (cw:tool-reply "Still." ((cb:run "c2" "echo 1 > count"))) (cw:reply "Counted."))))
        ($_ (cw:run $world $session ())) ($first (cb:told $world 1)) ($held (cb:told $world 2)) ($count (fs:read-text (cb:file $world "count")))
        ($all (str:join "" (map-atom (1 2 3) $n (fs:read-text (nq:path $world (format-args "request-{}.body" ($n)))))))
        ((News $n $entries $here) (cb:ledger $world "room-read" ("work-other" 0))) ($_ (nq:close $world)))
   (nt:require what-another-is-asked-and-runs-stays-with-it
     (and (and (nt:contains $first "- work-other is at work in the same folder for another conversation, since ")
               (nt:contains $held "- work-other is running a command that uses count, since "))
          (and (and (== $count "1\n") (not (nt:contains $all "PRIVATE_"))) (not (nt:contains (repr $entries) "echo"))))))

; The other runs one command after another that uses the file and changes
; nothing. The first holds the call back. When the call is sent again the next
; one is told with its result, or not at all when it has ended by then. Another
; call is held back afresh, and after a word from the other the same call is
; too: here the other says that it is done with the file, and begins to use it
; once more while the model decides to delete it.
!(let* (($world (cb:world "beside-uses")) ($session (cb:session $world)) ($inbox (cb:quoted (path:join $session "inbox.jsonl")))
        ($_ (cw:before $world 1 (cb:other-uses $world "o0" "o1" "count"))) ($_ (cw:before $world 2 (cb:other-uses $world "o1" "o2" "count")))
        ($_ (cw:before $world 3 (str:concat (cb:other-uses $world "o2" "o3" "count") (str:join "" ("touch " (cb:quoted (cb:file $world "last")) "\n")))))
        ($_ (cw:before $world 4 (cb:other-uses $world "o3" "o4" "count")))
        ($_ (cw:before $world 5 (str:join "" ("echo '{\"from\":\"work-other\",\"text\":\"I am done with count.\"}' > " $inbox "\n"))))
        ($_ (cw:before $world 6 (cb:other-uses $world "o4" "o5" "count")))
        ($look (str:join "" ("cat count\n[ -e last ] || exit 0\n" (cb:other-does $world (("room" (End "o3" () 0)))))))
        ($_ (cw:script $world ((cw:tool-reply "Looking." ((cb:run "c1" $look))) (cw:tool-reply "Again." ((cb:run "c2" $look)))
                               (cw:tool-reply "And again." ((cb:run "c3" $look))) (cw:tool-reply "Away with it." ((cb:run "c4" "rm count")))
                               (cw:tool-reply "Still there?" ((cb:run "c5" "cat count"))) (cw:tool-reply "Now then." ((cb:run "c6" "rm count"))) (cw:reply "Left it."))))
        ($_ (cw:run $world $session ())) ($told (map-atom (2 3 4 5 6 7) $n (cb:told $world $n)))
        ($report (cw:report $session)) ($there (fs:exists (cb:file $world "count"))) ($_ (nq:close $world)))
   (nt:require that-another-uses-a-file-holds-the-same-call-back-once-until-it-says-something
     (let (($held $along $ended $other-call $word $again) $uses $not) ($told "- work-other is running a command that uses count, since " "Not run. This was not known")
       (and (and (cb:all? $held ($not $uses)) (and (cb:all? $along ("Exit code: 0" $uses)) (not (nt:contains $along $not))))
            (and (and (nt:contains $ended "Exit code: 0") (not (nt:contains $ended $uses)))
                 (and (and (cb:all? $other-call ($not $uses)) (nt:contains $word "From work-other, at work beside you: I am done with count."))
                      (and (cb:all? $again ($not $uses)) (== ($report $there) ("Left it." True)))))))))

; One command of the other uses two files, and one changed three, of which one
; lies elsewhere. A call hears of the files that it names. What it did not hear
; of stays news: the next step tells the rest of the folder, and a call that
; names one of the others is held back for it.
!(let* (($world (cb:world "beside-part")) ($_ (fs:make-directories (nq:path $world "away") 448)) ($_ (fs:write (nq:path $world "away/far") "0\n"))
        ($_ (map-atom ("manual" "plan") $name (fs:write (cb:file $world $name) "0\n")))
        (($manual $count $plan $notes $far) (map-atom ("manual" "count" "plan" "notes" "../away/far") $name (cb:whole $world $name)))
        ($_ (cw:before $world 1 (cb:other-does $world (("room" (End "o0" ($plan $notes $far) 0)) ("room" (Start "o1" ($manual $count)))))))
        ($_ (cw:script $world ((cw:tool-reply "Looking." ((cb:run "c1" "cat manual plan > both"))) (cw:tool-reply "Counting." ((cb:run "c2" "cat ../away/far > count")))
                               (cw:tool-reply "Counting." ((cb:run "c3" "cat ../away/far > count"))) (cw:reply "Counted."))))
        ($_ (cw:run $world (cb:session $world) ())) (($first $second $third) (map-atom (2 3 4) $n (cb:told $world $n))) ($_ (nq:close $world)))
   (nt:require what-was-not-named-stays-news
     (and (cb:all? $first ("Not run." "- plan changed while work-other ran a command (" "- work-other is running a command that uses manual, since "
                           "From the sessions at work beside you:\n- notes changed while work-other ran a command ("))
          (and (cb:all? $second ("Not run." (str:join "" ("- " $far " changed while work-other ran a command (")) "- work-other is running a command that uses count, since "))
               (and (nt:contains $third "Exit code: 0") (not (nt:contains $third "Not run")))))))

; A command of the other runs while the session patches two files, writes the
; same into one of them again, and names both when it ends. The one that nobody
; has written since the patch is no news. The other is, and is told without a
; word on who did it.
!(let* (($world (cb:world "beside-own")) (($mine $lost) (map-atom ("mine" "lost") $name (cb:whole $world $name)))
        ($_ (cw:before $world 1 (cb:other-does $world (("room" (Start "o1" ()))))))
        ($_ (cw:before $world 2 (str:join "" ("echo '1 λ' > " (cb:quoted $lost) "\n" (cb:other-does $world (("room" (End "o1" ($mine $lost) 0))))))))
        ($patch "*** Begin Patch\n*** Add File: mine\n+1 λ\n*** Add File: lost\n+1 λ\n*** End Patch")
        ($_ (cw:script $world ((cw:tool-reply "Writing." (("c1" "apply_patch" (cb:json (("patch" (JsonString $patch)))))))
                               (cw:tool-reply "Checking." ((cb:run "c2" "cat mine lost > both"))) (cw:reply "Written."))))
        ($_ (cw:run $world (cb:session $world) ())) (($wrote $held) (map-atom (2 3) $n (cb:told $world $n))) ($_ (nq:close $world)))
   (nt:require what-nobody-wrote-since-the-own-patch-is-no-news
     (and (nt:contains $wrote "Success. Updated the following files:")
          (and (cb:all? $held ("Not run." "- lost changed while work-other ran a command (")) (not (nt:contains $held "mine"))))))

; The session's command works in a folder where nobody is at home, and changes a
; file there that it does not name. It tells the others of it, and what another
; changes there from then on is news to it.
!(let* (($world (cb:world "beside-away")) ($away (nq:path $world "away")) ($_ (fs:make-directories $away 448))
        (($built $other) (map-atom ("built" "other") $name (cb:whole-path (path:join $away $name)))) ($_ (fs:write (path:join $away "make.sh") "echo 1 > built\n"))
        ($_ (cw:before $world 2 (cb:other-does $world (("room" (End "patch-o1" ($built $other) 0))))))
        ($_ (cw:script $world ((cw:tool-reply "Building." (("c1" "exec_command" (cb:json (("cmd" (JsonString "sh make.sh")) ("workdir" (JsonString $away)))))))
                               (cw:tool-reply "Planning." (("c2" "update_plan" "{\"plan\": []}"))) (cw:reply "Built."))))
        ($_ (cw:run $world (cb:session $world) ())) ($told (cb:told $world 3)) ((News $n $entries $here) (cb:ledger $world "room-read" ("work-other" 0))) ($_ (nq:close $world))
        ($ends (collapse (let ($at "session" $when (End $call $changed $more)) (superpose $entries) $changed))))
   (nt:require what-changes-where-a-call-worked-is-news
     (and (is-member ($built) $ends)
          (cb:all? $told ("From the sessions at work beside you:" (str:join "" ("- work-other changed " $built ", " $other " (")))))))

; Where it only reads it works too, though it says so to nobody: who is there
; and what changes there is told before the session changes anything itself.
!(let* (($world (cb:world "beside-looks")) ($away (nq:path $world "away")) ($_ (fs:make-directories $away 448)) ($_ (fs:write (path:join $away "plan") "0\n"))
        ($plan (cb:whole-path (path:join $away "plan"))) ($third (nq:path $world "work-third")) ($_ (fs:make-directories $third 448))
        ($_ (cb:ledger $world "room-come" ("work-third" $away (process:owner) "" (system:wall-time) (system:uuid4-hex))))
        ($_ (cw:before $world 2 (cb:other-does $world (("room" (End "patch-o1" ($plan) 0))))))
        ($_ (cw:script $world ((cw:tool-reply "Looking." ((cb:run "c1" (str:join "" ("cd " (cb:quoted $away) " && cat plan")))))
                               (cw:tool-reply "Planning." (("c2" "update_plan" "{\"plan\": []}"))) (cw:reply "Seen."))))
        ($_ (cw:run $world (cb:session $world) ())) (($first $second $last) (map-atom (1 2 3) $n (cb:told $world $n)))
        ((News $n $entries $here) (cb:ledger $world "room-read" ("work-other" 0))) ($_ (nq:close $world)))
   (nt:require where-a-session-reads-it-hears-of-the-others
     (and (and (not (nt:contains $first "work-third")) (cb:all? $second ("Exit code: 0" "- work-third is at work in ")))
          (and (nt:contains $last (str:join "" ("- work-other changed " $plan " ("))) (== (collapse (let ($at "session" $when $what) (superpose $entries) $what)) ())))))

; A question that is waited for: what rests on it answers it. While the
; session waits, the question lies in the other's inbox.
(= (cb:when-asked $world $then)
   (let $inbox (cb:quoted (nq:path $world "work-other/inbox.jsonl"))
     (str:join "" ("( for i in $(seq 600); do [ -s " $inbox " ] && break; sleep 0.1; done\n"
                   "  ask=$(sed -n 's/.*\"asks\": *\"\\([^\"]*\\)\".*/\\1/p' " $inbox ")\n  " $then ") > /dev/null 2>&1 &\n"))))
!(let* (($world (cb:world "beside-asks")) ($session (cb:session $world))
        ($_ (cw:before $world 1 (cb:when-asked $world (str:join "" ("printf '{\"from\":\"work-other\",\"text\":\"Go on.\",\"answers\":[\"%s\"]}\\n' \"$ask\" > "
                                                                    (cb:quoted (path:join $session "inbox.jsonl")) "\n")))))
        ($_ (cw:script $world ((cw:tool-reply "Asking." ((cb:tell "c1" "work-other" "May I push?"))) (cw:reply "Pushed."))))
        ($_ (cw:run $world $session ())) ($told (cb:told $world 2)) ($asked (fs:read-text (nq:path $world "work-other/inbox.jsonl")))
        ($_ (nq:close $world)))
   (nt:require who-asks-and-waits-goes-on-with-the-answer
     (and (cb:all? $asked ("\"from\":\"session\"" "\"text\":\"May I push?\""))
          (cb:all? $told ("Told work-other. Everyone asked has answered or ended." "From work-other, at work beside you: Go on.")))))
; Two that wait for each other hear of it. Neither goes on waiting without a
; word, and an empty text is no answer.
!(let* (($world (cb:world "beside-both-wait")) ($session (cb:session $world))
        ($_ (cw:before $world 1 (cb:when-asked $world (str:join "" ("printf '{\"from\":\"work-other\",\"text\":\"\",\"asks\":\"q9\",\"answers\":[]}\\n' > "
                                                                    (cb:quoted (path:join $session "inbox.jsonl")) "\n")))))
        ($_ (cw:script $world ((cw:tool-reply "Waiting." ((cb:tell "c1" "work-other" "")))
                               (cw:tool-reply "Still waiting." ((cb:tell "c2" "work-other" "") (cb:tell "c3" "all" "") ("c4" "tell" (cb:json (("to" (JsonString "work-other")) ("text" (JsonString " ")))))))
                               (cw:tool-reply "It waits too." (("c5" "tell" (cb:json (("to" (JsonString "work-other")) ("text" (JsonString "Go on.")))))))
                               (cw:reply "Done."))))
        ($_ (cw:run $world $session ())) ($told (cb:told $world 2)) ($again (cb:told $world 3))
        ($asked (str:split "\n" (str:trim (fs:read-text (nq:path $world "work-other/inbox.jsonl"))))) ($_ (nq:close $world)))
   (nt:require two-that-wait-for-each-other-hear-of-it
     (and (and (cb:all? $told ("Told work-other that you wait. Not answered yet: work-other. What came follows below."
                               "From work-other, at work beside you: it waits until you write to it: use tell."))
               (not (nt:contains $told "To go on waiting")))
          (and (and (== (size-atom (str:split "Not waiting: your answer to work-other is still due. Write it first." $again)) 3) (nt:contains $again "Not told: the text is empty."))
               (and (== (size-atom $asked) 2)
                    (and (cb:all? (index-atom $asked 0) ("\"text\":\"\"" "\"answers\":[]"))
                         (nt:contains (index-atom $asked 1) "\"text\":\"Go on.\",\"asks\":\"\",\"answers\":[\"q9\"]")))))))
!(let* (($world (cb:world "beside-gone")) ($session (cb:session $world))
        ($_ (cw:before $world 1 (cb:when-asked $world (cb:as-other $world "room-leave" ("work-other" (system:uuid4-hex))))))
        ($_ (cw:script $world ((cw:tool-reply "Asking." ((cb:tell "c1" "all" "May I push?"))) (cw:tool-reply "And now?" ((cb:tell "c2" "all" "Anyone?") (cb:tell "c3" "work-other" "And you?"))) (cw:reply "Alone."))))
        ($_ (cw:run $world $session ())) ($told (cb:told $world 2)) ($alone (cb:told $world 3)) ($_ (nq:close $world)))
   (nt:require nobody-waits-for-one-who-has-ended
     (and (nt:contains $told "work-other ended without an answer.")
          (cb:all? $alone ("Not told: nobody is at work beside you." "Not told: work-other is not at work beside you.")))))

; A ledger that does not answer says nothing: neither that nobody is there nor
; that somebody has ended. It holds a call back once; the next runs. Once it
; answers again the session comes in, is told of each change once, and tells
; what is not told yet.
!(let* (($world (cb:world "beside-silent")) ($folder (cb:folder $world)) ($link (nq:path $world "link.sock"))
        ($_ (cb:ledger $world "room-come" ("work-third" $folder (process:owner) "" (system:wall-time) (system:uuid4-hex))))
        ($call (str:join "" ((repr $folder) " \"exec_command\" (JsonObject ((JsonPair \"cmd\" (JsonString \"echo 1 > count\"))))")))
        ($forms (str:join "" (
           "!(match &self (= (beside:patience) $n) (remove-atom &self (= (beside:patience) $n)))\n(= (beside:patience) 1)\n"
           "(= (answers) (proc:run (\"ln\" \"-s\" " (repr (cb:socket $world)) " " (repr $link) ") \"/\" inherit 5000 4096))\n"
           "(= (is-silent) (fs:remove " (repr $link) "))\n"
           "(= (before) (beside:before " $call "))\n"
           "(= (other $end) (ledger-client:call " (repr (cb:socket $world)) " \"room-do\" (\"work-other\" 0 () ((\"room\" $end)) 1.0 (system:uuid4-hex))))\n"
           "!(println! (one (beside:enter " (repr (cb:session $world)) " " (repr $folder) ") (before) (car-atom (before))))\n"
           "!(let* (($_ (answers)) ($_ (other (End \"o0\" (" (repr (cb:whole $world "notes")) ") 0))) ($_ (beside:after " $call " none (system:wall-time) ()))\n"
           "        ($told (beside:fold " (repr (cb:session $world)) " ())) ($_ (other (End \"o1\" (" (repr (cb:whole $world "count")) ") 0))))\n"
           "   (println! (two $told (before))))\n"
           "!(let* (((Go $start $since) (before)) ($_ (fs:write " (repr (cb:file $world "count")) " \"1\\n\")) ($_ (add-atom &beside (Asked \"work-other\" \"q1\"))) ($_ (is-silent))\n"
           "        ($_ (beside:after " $call " $start $since ())) ($waited (beside:wait " (repr (cb:session $world)) " 0 600)))\n"
           "   (println! (three $waited (beside:fold " (repr (cb:session $world)) " ()) (collapse (match &beside (Asked $who $question) $who)) (before))))\n"
           "(= (tell $to $text) (beside:tell " (repr (cb:session $world)) " (JsonObject ((JsonPair \"to\" (JsonString $to)) (JsonPair \"text\" (JsonString $text)) (JsonPair \"wait\" (JsonBool True)))) 0))\n"
           "!(println! (tells (tell \"work-third\" \"\") (tell \"work-third\" \"Go on.\") (tell \"work-other\" \"\") (collapse (match &beside (Asked $who $question) $who))))\n"
           "!(let $_ (beside:drop (Asked \"work-other\" $question)) (println! (tells-all (tell \"all\" \"\"))))\n"
           "!(add-atom &beside (Asked \"work-other\" \"q1\"))\n"
           "!(let* (($_ (answers)) ($told (beside:fold " (repr (cb:session $world)) " ()))) (println! (four $told (collapse (match &beside (Mine $s $r $t $c $f) $s)))))\n")))
        ($out (cw:stdout (cw:probe $world $forms "coding_session.metta" $folder (("METTACLAW_INPUT_LEDGER_SOCKET" $link)))))
        ((News $n $entries $here) (cb:ledger $world "room-read" ("work-other" 0))) ($expected (cb:whole $world "count")) ($_ (nq:close $world))
        ($ends (collapse (let ($at $who $when (End $start $files $more)) (superpose $entries) ($who $files))))
        ($unknown "\"Not told: The agent's ledger does not answer. Who is at work beside you is not known just now.\""))
   (nt:require a-silent-ledger-holds-a-call-back-once-and-ends-nobody
     (and (and (cb:all? $out ("(one Unread (Hold \"Not run. The agent's ledger does not answer." "Sent again, the call runs.\") Go)"
                              "- work-other is at work in the same folder, since " "- count changed while work-other ran a command ("))
          (and (== (size-atom (str:split "- notes changed while work-other ran a command (" $out)) 2)
               (cb:all? $out ("(three \"Not answered yet: work-other. The agent's ledger does not answer. Whether they are still at work is not known just now."
                              "\" () (\"work-other\") (Hold \"Not run. The agent's ledger does not answer." "(four () ())"
                              (str:join "" ("(tells " $unknown " " $unknown " \"Not answered yet: work-other. The agent's ledger does not answer."))
                              (str:join "" ("(tells-all " $unknown ")"))))))
          (== $ends (("session" ($expected)))))))
; An agent without a ledger cannot know who is at work.
!(let* (($world (cb:world "beside-none")) ($folder (cb:folder $world))
        ($forms (str:join "" ("!(beside:enter " (repr (cb:session $world)) " " (repr $folder) ")\n"
                              "!(println! (beside:tell " (repr (cb:session $world)) " (JsonObject ((JsonPair \"to\" (JsonString \"all\")) (JsonPair \"text\" (JsonString \"May I push?\")) (JsonPair \"wait\" (JsonBool True)))) 0))\n")))
        ($out (cw:stdout (cw:probe $world $forms "coding_session.metta" $folder (("METTACLAW_INPUT_LEDGER_SOCKET" ""))))) ($_ (nq:close $world)))
   (nt:require without-a-ledger-nobody-is-said-to-be-absent
     (nt:contains $out "Not told: This agent has no ledger. Who is at work beside you is not known just now.")))
; Both work in a folder that takes too long to search, as a home folder does,
; and a command in a project there. What changed in the project is told,
; without what git ignores; a folder that git ignores is not even searched, and
; the large one once at most. A file that the call names is told wherever it
; is, also when it is gone; a patch is told by the files that it names, and one
; that did nothing by none.
!(let* (($world (cb:world "beside-large")) ($folder (cb:folder $world)) ($bin (nq:path $world "slow"))
        ($project (path:join $folder "project")) ($_ (fs:make-directories $bin 448)) ($_ (fs:make-directories (path:join $project "built") 448))
        ($_ (fs:write (path:join $project ".gitignore") "built/\n"))
        ($_ (fs:write (path:join $bin "find") (str:join "" ("#!/bin/bash\nif [ \"$1\" = . ] && { [ -d project ] || [[ \"$*\" != *./built* ]]; }; then\n"
                                                           "  echo \"${PWD##*/}\" >> " (cb:quoted (nq:path $world "searches")) "; exec sleep 60\nfi\nexec /usr/bin/find \"$@\"\n"))))
        ($_ (fs:set-mode (path:join $bin "find") 493))
        ($path (str:concat $bin (str:concat ":" (system:getenv-or-default "PATH" "/usr/bin:/bin"))))
        ($_ (proc:run ("git" "init" "-q" ".") $project (nt:environment (nt:required-env "HOME")) 10000 4096))
        ($forms (str:join "" (
           "(= (at $file) (path:join " (repr $folder) " $file))\n"
           "(= (does $what) (case $what (((new $file) (fs:write (at $file) \"new\\n\")) ((gone $file) (fs:remove (at $file))))))\n"
           "(= (call $name $key $text $all) (let* (($args (JsonObject ((JsonPair $key (JsonString $text))))) ((Go $start $since) (beside:before " (repr $folder) " $name $args))\n"
           "      ($_ (map-atom $all $what (does $what)))) (beside:after " (repr $folder) " $name $args $start $since ())))\n"
           "!(println! (came (beside:enter " (repr (cb:session $world)) " " (repr $folder) ")))\n"
           "!(println! (ran (call \"exec_command\" \"cmd\" \"cd project && make\" ((new \"project/out\") (new \"project/built/part\") (new \"stray\")))))\n"
           "!(println! (ran (call \"exec_command\" \"cmd\" \"make -C project > stray\" ((new \"project/more\") (new \"stray\")))))\n"
           "!(println! (ran (call \"exec_command\" \"cmd\" \"cp count 'my notes'\" ((new \"my notes\")))))\n"
           "!(println! (ran (call \"exec_command\" \"cmd\" \"rm \\\"my notes\\\"\" ((gone \"my notes\")))))\n"
           "!(println! (ran (call \"apply_patch\" \"patch\" \"*** Begin Patch\\n*** Delete File: stray\\n*** Update File: count\\n-0\\n+1\\n*** End Patch\"\n"
           "                      ((gone \"stray\") (new \"count\") (new \"project/late\")))))\n"
           "!(println! (ran (call \"apply_patch\" \"patch\" \"*** Begin Patch\\n*** Add File: never\\n+1\\n*** End Patch\" ())))\n")))
        ($out (cw:stdout (cw:probe $world $forms "coding_session.metta" $folder (("PATH" $path) ("METTACLAW_INPUT_LEDGER_SOCKET" (cb:socket $world))))))
        ((News $n $entries $here) (cb:ledger $world "room-read" ("work-other" 0)))
        ($ends (collapse (let ($at $who $when (End $start $files $more)) (superpose $entries) (msort $files))))
        ($expected (map-atom (("project/out") ("project/more" "stray") ("my notes") ("my notes") ("count" "stray") ()) $names (map-atom $names $name (cb:whole $world $name))))
        ($searches (fs:read-text (nq:path $world "searches"))) ($_ (nq:close $world)))
   (nt:require what-a-call-changed-is-told-from-where-it-worked
     (and (== $ends $expected) (== $searches "workspace\n"))))
!(let* (($_ (cw:remove-outside)) ($_ (nt:all-ran 21))) (println! UNIT_CODING_BESIDE_OK))
