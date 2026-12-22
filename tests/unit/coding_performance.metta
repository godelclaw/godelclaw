; Drive the coding tools through their real dispatcher, with disposable
; executions and a local workspace. No model request is needed.
!(import! &self ../native_test_support.metta)
!(import! &self ../../src/coding_session.metta)

(= (cp:args $pairs) (JsonObject $pairs))
(= (cp:exec $dir $cwd $command $yield)
   (coding:tool $dir $cwd "exec_command"
     (cp:args ((JsonPair "cmd" (JsonString $command)) (JsonPair "yield_time_ms" (JsonNumber (repr $yield)))))))
(= (cp:id-args $id) (cp:args ((JsonPair "execution_id" (JsonString $id)))))
(= (cp:only-id)
   (case (collapse (match &self (CodingProcess $id $_ $_ $_ $_ $_ $_) $id))
     ((($id) $id) ($other ""))))
(= (cp:result $dir $cwd $name $id) (coding:tool $dir $cwd $name (cp:id-args $id)))
(= (cp:write $path $text) (fs:write $path $text))
(= (cp:spawn $home $script $arguments)
   (let $argv (append ("sh" "-c" $script "fixture") $arguments)
     (proc:spawn $argv ((env (nt:environment $home)) (max-bytes 4096) (lifetime owner)))))
(= (cp:case-directory $home $name)
   (let $dir (path:join $home $name) (progn (fs:make-directories $dir 448) $dir)))

!(let* (($home (nt:required-env "HOME"))
        ($dir (cp:case-directory $home "completion"))
        ($marker (path:join $home "occurrences"))
        ($command (str:join "" ("printf 'once\\n' >> " (repr $marker) "; printf 'retained 雪\\n'")))
        ($_ (cp:exec $dir $home $command 0))
        ($id (cp:only-id))
        ($result (cp:result $dir $home "exec_await" $id))
        ($repeat (cp:result $dir $home "exec_await" $id))
        ($_ (nt:require completion-retains-identity-result-and-one-effect
              (and (!= $id "")
                   (and (nt:contains $result "Exit code: 0")
                        (and (nt:contains $result "retained 雪")
                             (and (== $result $repeat) (== (fs:read-text $marker) "once\n"))))))))
   (println! CODING_COMPLETION_CHECKED))

; A read and a command mean the same file by the same relative name, whatever
; file of that name lies where the runtime itself runs.
(= (cp:exec-in $dir $cwd $workdir $command)
   (coding:tool $dir $cwd "exec_command"
     (cp:args ((JsonPair "cmd" (JsonString $command)) (JsonPair "workdir" (JsonString $workdir))))))
!(let* (($home (nt:required-env "HOME"))
        ($dir (cp:case-directory $home "relative"))
        ($task (cp:case-directory $home "task"))
        ($_ (cp:case-directory $task "inner"))
        ($_ (cp:write (path:join $task "README.md") "the task's own words"))
        ($_ (cp:write (path:join $task "inner/README.md") "the inner words"))
        ($_ (cp:write (path:join $home "README.md") "the home's words"))
        ($read (repr (coding:tool $dir $task "read_batch"
                 (cp:args ((JsonPair "requests" (JsonArray ((JsonObject ((JsonPair "kind" (JsonString "lines")) (JsonPair "path" (JsonString "README.md"))))))))))))
        ($_ (nt:require the-runtime-has-a-file-of-that-name (fs:exists "README.md")))
        ($_ (nt:require a-read-means-the-task-s-file (nt:contains $read "the task's own words")))
        ($_ (nt:require a-command-means-the-same-file (nt:contains (cp:exec-in $dir $task "." "cat README.md") "the task's own words")))
        ($_ (nt:require a-folder-is-one-of-the-task (nt:contains (cp:exec-in $dir $task "inner" "cat README.md") "the inner words")))
        ($_ (nt:require a-full-path-stays-itself (nt:contains (cp:exec-in $dir $task (path:join $task "inner") "cat README.md") "the inner words")))
        ($_ (nt:require a-tilde-is-the-home (nt:contains (cp:exec-in $dir $task "~" "cat README.md") "the home's words"))))
   (println! CODING_RELATIVE_FOLDER_CHECKED))

!(let* (($home (nt:required-env "HOME"))
        ($dir (cp:case-directory $home "steering"))
        ($inbox (coding:file $dir "inbox.jsonl"))
        ($_ (cp:exec $dir $home "printf 'began\\n'; sleep 2" 0))
        ($id (cp:only-id))
        ($publisher (cp:spawn $home "sleep 0.06; printf '%s\\n' '\"new direction\"' > \"$1\"" ($inbox)))
        ($wake (cp:result $dir $home "exec_await" $id))
        ($_ (nt:exit-ok (proc:await $publisher)))
        ($_ (proc:close $publisher))
        ((Folded $messages $cursor) (coding:fold-inbox $dir () 0))
        ($_ (nt:require steering-wakes-the-tool-with-its-owned-execution-retained
              (and (nt:contains $wake "Requester steering is ready")
                   (and (!= (coding:execution $id) ()) (== $cursor 1)))))
        ($_ (nt:require steering-remains-one-ordered-requester-message
              (and (== (size-atom $messages) 1)
                   (nt:contains (coding:text (coding:field (car-atom $messages) "content")) "new direction"))))
        ($_ (cp:write (coding:file $dir "state.json") "{\"inbox\":1}"))
        ($cancelled (cp:result $dir $home "exec_cancel" $id))
        ($_ (nt:require cancellation-observes-the-same-execution
              (and (nt:contains $cancelled "signaled") (== (coding:execution $id) ())))))
   (println! CODING_STEERING_CHECKED))

!(let* (($home (nt:required-env "HOME"))
        ($dir (cp:case-directory $home "stop"))
        ($_ (cp:exec $dir $home "sleep 2" 0))
        ($id (cp:only-id))
        ($publisher (cp:spawn $home "sleep 0.06; : > \"$1\"" ((coding:file $dir "stop"))))
        ($wake (cp:result $dir $home "exec_await" $id))
        ($_ (nt:exit-ok (proc:await $publisher)))
        ($_ (proc:close $publisher))
        ($_ (nt:require stop-wakes-an-outstanding-command-wait
              (and (nt:contains $wake "Session stop requested.")
                   (!= (coding:execution $id) ()))))
        ($cancelled (cp:result $dir $home "exec_cancel" $id))
        ($_ (nt:require cancel-still-reaps-signaled-process-while-stop-is-set
              (and (nt:contains $cancelled "signaled") (== (coding:execution $id) ()))))
        ($_ (fs:remove (coding:file $dir "stop"))))
   (println! CODING_STOP_CHECKED))

!(let* (($home (nt:required-env "HOME"))
        ($root (nt:required-env "TEST_REPOSITORY"))
        ($dir (cp:case-directory $home "qualification"))
        ($slot (path:join $home "qualification.lock"))
        ($holder (fs:open-write $slot ("create" "append") 384))
        ($_ (nt:require fixture-owns-the-shared-qualification-slot (== (fs:lock $holder exclusive-nowait) fs:locked)))
        ($command (str:join "" ((repr (path:join $root "scripts/qualification_slot.sh")) " " (repr $slot)
          " -- sh -c 'printf \"FAIL first meaningful validation failure\\n\"; exit 7'")))
        ($_ (cp:exec $dir $home $command 0))
        ($id (cp:only-id))
        ($_ (nt:require the-gate-waits-for-the-slot
              (not (nt:contains (fs:read-text (cio:execution-path $dir $id ".log")) "QUALIFICATION_SLOT_ACQUIRED"))))
        ($_ (fs:close $holder))
        ($result (cp:result $dir $home "exec_await" $id))
        ($_ (nt:require slot-acquisition-and-failure-arrive-in-one-owned-result
              (and (nt:contains $result "Exit code: 7")
                   (and (nt:contains $result "QUALIFICATION_SLOT_ACQUIRED")
                        (nt:contains $result "FAIL first meaningful validation failure"))))))
   (println! CODING_QUALIFICATION_CHECKED))

!(let* (($home (nt:required-env "HOME"))
        ($dir (cp:case-directory $home "pages"))
        ($_ (cp:write (path:join $home "sample") "alpha\n雪 beta\ngamma\n"))
        ($_ (cp:exec $dir $home "printf 'first\\nsecond\\nthird\\n'" 5000))
        ($id (str:byte-slice (car-atom (filter-atom (fs:entries (path:join $dir "executions")) $name
                          (str:ends-with $name ".log"))) 0 32))
        ($body (str:join "" ("{\"requests\":[{\"kind\":\"lines\",\"path\":\"sample\",\"count\":1},"
                  "{\"kind\":\"lines\",\"path\":\"missing\",\"count\":1},"
                  "{\"kind\":\"lines\",\"path\":\"sample\",\"count\":1},"
                  "{\"kind\":\"grep\",\"path\":\"sample\",\"pattern\":\"beta\"},"
                  "{\"kind\":\"output\",\"execution_id\":\"" $id "\",\"start\":2,\"count\":1}]}")))
        ($result (coding:tool $dir $home "read_batch" (json-parse $body)))
        ($rows (json:array-items (json:parse-python $result)))
        ($_ (nt:require a-batch-keeps-order-duplicates-and-per-item-failures
              (and (== (size-atom $rows) 5)
                   (and (== (index-atom $rows 0) (index-atom $rows 2))
                        (== (sf:get (index-atom $rows 1) "status" "") "unavailable")))))
        ($_ (nt:require read-search-and-artifact-return-their-cursors
              (and (== (sf:get (index-atom $rows 0) "next_start" -1) 2)
              (and (nt:contains (sf:get (index-atom $rows 3) "text" "") "雪 beta")
              (and (== (sf:get (index-atom $rows 4) "next_start" -1) 3)
                   (nt:contains (sf:get (index-atom $rows 4) "text" "") "second")))))))
   (println! CODING_BATCH_CHECKED))

!(let* (($tools (coding:tools))
        ($first ((coding:message "system" "stable instructions") (coding:message "user" "stable request")))
        ($a (coding:request $first "high" $tools))
        ($b (coding:request (append $first ((coding:tool-message "completed" "retained result"))) "high" $tools))
        ($ma (coding:items (coding:field $a "messages")))
        ($mb (coding:items (coding:field $b "messages")))
        ($_ (nt:require a-tool-result-appends-after-identical-cacheable-request-items
              (and (== (coding:field $b "cache_messages") (JsonBool True))
              (and (== (json:stringify (coding:field $a "tools")) (json:stringify (coding:field $b "tools")))
              (and (== (json:stringify (index-atom $ma 0)) (json:stringify (index-atom $mb 0)))
                   (== (json:stringify (index-atom $ma 1)) (json:stringify (index-atom $mb 1)))))))))
   (println! UNIT_CODING_PERFORMANCE_OK))
