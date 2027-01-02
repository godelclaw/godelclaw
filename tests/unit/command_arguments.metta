; Argument kinds at the dispatcher. A command whose arguments have the right
; count but a kind its own reader cannot use is refused before it runs, with
; one message naming the command, the argument and the value; every value the
; command can use passes the check unchanged. Calls are written as text and
; read with the loop's own reader, so a command here runs only when a case
; runs it on purpose.
!(import! &self ../native_test_support.metta)
!(import! &self ../../src/utils.metta)
!(import! &self ../../src/skills.metta)
!(import! &self ../../src/semantic_memory_cetta.metta)
!(import! &self ../../src/chatgpt_agent_cetta.metta)
!(import! &self (library list))

(= (ca:home) (nt:required-env "HOME"))
(= (ca:at $name) (path:join (ca:home) $name))
(= (ca:read $text) (sread $text))
(= (ca:number? $x) (if (== (get-metatype $x) Grounded) (== (get-type $x) Number) False))
(= (ca:error? $x)
   (if (== (get-metatype $x) Expression)
     (if (== (size-atom $x) 0) False (== (car-atom $x) Error)) False))
(= (ca:truth? $x) (if (== $x True) True (== $x False)))
(= (ca:gate $text) (let $command (ca:read $text) (dispatch:argument-error $command)))
(= (ca:invoke $text) (let $command (ca:read $text) (catch (dispatch:ordinary-invoke $command))))
(= (ca:direct $text) (let $command (ca:read $text) (catch (eval $command))))

; Ill-typed calls: (call, the refusal it must give). Each is printed with the
; gate's answer before any requirement, so a run on code without the check
; shows every case.
(= (ca:ill)
   ((IllV1 "(shell \"printf hi\" ,90)" "shell: the timeout must be a number of seconds; got ,90")
    (IllV1 "(shell \"printf hi\" \" 90\")" "shell: the timeout must be a number of seconds; got \" 90\"")
    (IllV1 "(shell 42)" "shell: the command must be text in quotes; got 42")
    (IllV1 "(shell ls -la)" "shell: the timeout must be a number of seconds; got -la")
    (IllV1 "(read-file notes txt)" "read-file: the max-bytes must be a whole number; got txt")
    (IllV1 "(background \"true\" \"90\")" "background: the timeout must be a number of seconds; got \"90\"")
    (IllV1 "(background 42)" "background: the command must be text in quotes; got 42")
    (IllV1 "(jobs \"5\")" "jobs: the count must be a number; got \"5\"")
    (IllV1 "(job-output \"7\" ,8000)" "job-output: the byte count must be a whole number; got ,8000")
    (IllV1 "(job-stop \"7\" \"9\")" "job-stop: the signal must be a number; got \"9\"")
    (IllV1 "(read-file \"notes.txt\" ,100)" "read-file: the max-bytes must be a whole number; got ,100")
    (IllV1 "(read-file 42)" "read-file: the path must be text in quotes; got 42")
    (IllV1 "(read-lines \"notes.txt\" 1 \"2.5\")" "read-lines: the count must be a whole number; got \"2.5\"")
    (IllV1 "(ls-tree \".\" two)" "ls-tree: the depth must be a whole number; got two")
    (IllV1 "(grep-files 42 \".\")" "grep-files: the pattern must be text in quotes; got 42")
    (IllV1 "(grep-files \"x\" \".\" ten)" "grep-files: the limit must be a whole number; got ten")
    (IllV1 "(write-file \"notes.txt\" 42)" "write-file: the content must be text in quotes; got 42")
    (IllV1 "(append-file \"notes.txt\" 42)" "append-file: the line must be text in quotes; got 42")
    (IllV1 "(edit-file \"notes.txt\" \"a\" 42)" "edit-file: the new string must be text in quotes; got 42")
    (IllV1 "(send 42)" "send: the message must be text in quotes; got 42")
    (IllV1 "(send-telegram-chat \"1\" 42)" "send-telegram-chat: the message must be text in quotes; got 42")
    (IllV1 "(pin 42)" "pin: the note must be text in quotes; got 42")
    (IllV1 "(unpin 42)" "unpin: the fragment must be text in quotes; got 42")
    (IllV1 "(remember 42)" "remember: the memory must be text in quotes; got 42")
    (IllV1 "(memory-edit \"m1\" 42)" "memory-edit: the replacement must be text in quotes; got 42")
    (IllV1 "(query \"phrase\" ,5)" "query: the count must be a number; got ,5")
    (IllV1 "(query 42)" "query: the phrase must be text in quotes; got 42")
    (IllV1 "(memory-node \"n\" task \"t\" \"x\" \"child\")" "memory-node: the children must be a list in parentheses, like (\"id\"); got \"child\"")
    (IllV1 "(memory-node \"n\" task \"t\" \"x\" () src)" "memory-node: the sources must be a list in parentheses, like (\"id\"); got src")
    (IllV1 "(memory-find 42)" "memory-find: the phrase must be text in quotes; got 42")
    (IllV1 "(memory-open \"n\" \"2\")" "memory-open: the depth must be a number; got \"2\"")
    (IllV1 "(memory-focus \"n\" two)" "memory-focus: the depth must be a number; got two")
    (IllV1 "(memory-window \"8000\")" "memory-window: the characters must be a number; got \"8000\"")
    (IllV1 "(memory-original \"n\" \"3\")" "memory-original: the revision must be a number; got \"3\"")
    (IllV1 "(request-page ,0)" "request-page: the offset must be a number; got ,0")
    (IllV1 "(request-read \"input:1\" ,4000)" "request-read: the offset must be a number; got ,4000")
    (IllV1 "(task-read \"call:1\" x)" "task-read: the offset must be a number; got x")
    (IllV1 "(task-history \"input:1\" \"0\" twenty)" "task-history: the count must be a number; got twenty")
    (IllV1 "(command-receipts 5)" "command-receipts: the cursor must be text in quotes; got 5")
    (IllV1 "(model-result \"r1\" \"0\")" "model-result: the offset must be a number; got \"0\"")
    (IllV1 "(rest ,90)" "rest: the duration must be a number of seconds; got ,90")
    (IllV1 "(rest \"1.5\" \"why\")" "rest: the duration must be a number of seconds; got \"1.5\"")
    (IllV1 "(delete-my-recent \"1\" \"3\")" "delete-my-recent: the message count must be a number; got \"3\"")
    (IllV1 "(recent-messages \"chat\" \"5\")" "recent-messages: the message count must be a number; got \"5\"")
    (IllV1 "(recent-messages \"chat\" 5 \"40\")" "recent-messages: the characters must be a number; got \"40\"")
    (IllV1 "(energy-set 12345 \"full\")" "energy-set: the sender must be text in quotes; got 12345")
    (IllV1 "(work 42)" "work: the task must be text in quotes; got 42")
    (IllV1 "(work-steer \"w1\" 42)" "work-steer: the guidance must be text in quotes; got 42")
    (IllV1 "(work-hold \"w1\" 42)" "work-hold: the reason must be text in quotes; got 42")
    (IllV1 "(work-archive \"w1\" 42)" "work-archive: the reason must be text in quotes; got 42")
    (IllV1 "(context-policy full)" "context-policy: the task_tokens must be a number of tokens or \"full\"; got full")
    (IllV1 "(chatgpt-login \"new\" \"8080\")" "chatgpt-login: the port must be a number; got \"8080\"")
    (IllV1 "(chatgpt-logout 42)" "chatgpt-logout: the registration must be text in quotes; got 42")
    (IllV1 "(attention-try \"baseline\" \"phrase\" ,5)" "attention-try: the count must be a number; got ,5")
    (IllV1 "(workspace-query \"all\" \"phrase\" ,5)" "workspace-query: the count must be a number; got ,5")))

; Calls the commands' readers accept: the gate lets every one through.
(= (ca:valid)
   ("(shell \"printf hi\")" "(shell \"printf hi\" 5)" "(shell \"printf hi\" \"5\")" "(shell \"printf hi\" 0.5)"
    "(shell \"printf hi\" \"1e1\")" "(shell \"printf hi\" (* 2 3))" "(shell printf)" "(shell \"printf hi\" -1)"
    "(watch \"news\" \"cmd\")" "(watch \"news\" \"cmd\" \"reply\")" "(send \"terminal\" \"hello\")"
    "(background \"true\")" "(background \"true\" 5)" "(jobs)" "(jobs 5)"
    "(job-output \"7\")" "(job-output 7 100)" "(job-output \"7\" \"100\")" "(job-stop \"7\")" "(job-stop \"7\" 9)"
    "(read-file \"notes.txt\")" "(read-file notes.txt)" "(read-file \"notes.txt\" 100)" "(read-file \"notes.txt\" \"100\")"
    "(read-file \"notes.txt\" \" 100 \")" "(read-file \"notes.txt\" 0)" "(read-file \"notes.txt\" 1.5)"
    "(read-lines \"notes.txt\" 1 2)" "(read-lines \"notes.txt\" \"1\" \"+2\")" "(ls-tree \".\" 1)" "(ls-tree \".\" \"1\" 10 0)"
    "(grep-files \"x\" \".\" 10 0)" "(grep-files x \".\" \"10\")"
    "(write-file \"notes.txt\" \"x\")" "(write-file \"notes.txt\" hello)" "(write-file \"notes.txt\" True)"
    "(append-file \"notes.txt\" \"x\")" "(edit-file \"notes.txt\" \"a\" \"b\")" "(edit-file \"notes.txt\" \"a\" (str:concat \"b\" \"c\"))"
    "(send \"hello\")" "(send hello)" "(send-telegram-chat 123 \"hello\")" "(pin \"note\")" "(pin note)" "(unpin \"note\")"
    "(remember \"fact\")" "(memory-edit \"m1\" \"fact\")" "(query \"phrase\")" "(query \"phrase\" 5)" "(query \"phrase\" \"5\")"
    "(query \"phrase\" 5 \"hybrid\")" "(memory-node \"n\" task \"t\" \"x\")" "(memory-node \"n\" task \"t\" \"x\" (\"c\"))"
    "(memory-node \"n\" task \"t\" \"x\" () (\"s\"))" "(memory-find \"phrase\")" "(memory-find phrase \"root\")"
    "(memory-open \"n\")" "(memory-open \"n\" 2)" "(memory-focus \"n\" 1)" "(memory-window 8000)" "(memory-original \"n\" 3)"
    "(request-page 0)" "(request-page \"0\")" "(request-page 0 \"8\")" "(request-read \"input:1\" \"4000\")" "(request-read \"input:1\" 0)"
    "(task-history)" "(task-history 5)" "(task-history 5 0)" "(task-read \"call:1\")" "(task-read \"call:1\" \"0\")" "(task-read \"call:1\" 0 8192)" "(task-history \"input:1\" 0 20)"
    "(task-history \"input:1\" \"0\" \"20\")" "(command-receipts)" "(command-receipts \"1:2\")" "(model-result \"r1\")" "(model-result \"r1\" 0)"
    "(rest)" "(rest 30)" "(rest \"30\")" "(rest 1.5)" "(rest 30 \"why\")" "(rest 30 (quote (pins)))" "(rest 30 \"why\" \"care: yes\")" "(rest 30 (quote (pins)) \"care: yes\")"
    "(delete-my-recent \"1\" 3)" "(recent-messages \"chat\" 5)" "(recent-messages 123 5 40)"
    "(energy-set \"default\" \"full\")" "(energy-set default \"full\")" "(work \"task\")" "(work fix-it \"/tmp\")"
    "(work-steer \"w1\" \"more\")" "(work-hold \"w1\" \"why\")" "(work-hold \"w1\" \"why\" \"2026-12-24\")" "(work-archive \"w1\" \"why\")"
    "(context-policy)" "(context-policy \"full\")" "(context-policy 0)" "(context-policy 40000)"
    "(chatgpt-login)" "(chatgpt-login \"new\" 0)" "(chatgpt-logout \"registration\")"
    "(attention-try \"baseline\" \"phrase\")" "(attention-try \"baseline\" \"phrase\" \"5\")" "(workspace-query \"all\" \"phrase\" 5 \"hybrid\")"
    ; Commands whose readers accept any value are not checked at all.
    "(llm-usage twenty)" "(tmux-peek \"s:1\" lines)" "(search 42)" "(metta 42)" "(help shell)" "(attention-focus ,5)"))

(= (ca:answer-of $case)
   (let (IllV1 $text $expected) $case
     (let $answer (ca:gate $text)
       (let $_ (println! (ARGCASE $text $answer)) (AnsV1 $text $expected $answer)))))
(= (ca:wrong-refusals $answers)
   (filter-atom $answers $row
     (let (AnsV1 $text $expected $answer) $row
       (not (== $answer (str:join "" ("COMMAND_ERROR: " $expected ". The command was not run; see (help \""
                                         (repr (car-atom (ca:read $text))) "\")")))))))
(= (ca:wrongly-refused $texts)
   (filter-atom $texts $text (not (== (ca:gate $text) ""))))
(= (ca:command-name $text) (repr (car-atom (ca:read $text))))

; Each command's ill-typed calls, by name, so each command has its own
; requirement.
(= (ca:named $answers $name)
   (filter-atom $answers $row (let (AnsV1 $text $expected $answer) $row (== (ca:command-name $text) $name))))
(= (ca:refused-for $answers $name)
   (let $rows (ca:named $answers $name)
     (if (== $rows ()) False (== (ca:wrong-refusals $rows) ()))))

!(bind! &ca-answers (new-state ()))
!(let* (($answers (map-atom (ca:ill) $case (ca:answer-of $case)))
        ($_ (change-state! &ca-answers $answers))
        ($_ (nt:require every-ill-typed-case-was-judged (== (size-atom $answers) (size-atom (ca:ill)))))
        ($_ (nt:require shell-refuses-the-live-typo-before-running (ca:refused-for $answers "shell")))
        ($_ (nt:require background-refuses-ill-typed-arguments (ca:refused-for $answers "background")))
        ($_ (nt:require jobs-refuses-a-quoted-count (ca:refused-for $answers "jobs")))
        ($_ (nt:require job-output-refuses-a-symbol-byte-count (ca:refused-for $answers "job-output")))
        ($_ (nt:require job-stop-refuses-a-quoted-signal (ca:refused-for $answers "job-stop")))
        ($_ (nt:require read-file-refuses-ill-typed-arguments (ca:refused-for $answers "read-file")))
        ($_ (nt:require read-lines-refuses-a-fractional-count (ca:refused-for $answers "read-lines")))
        ($_ (nt:require ls-tree-refuses-a-word-depth (ca:refused-for $answers "ls-tree")))
        ($_ (nt:require grep-files-refuses-ill-typed-arguments (ca:refused-for $answers "grep-files")))
        ($_ (nt:require write-file-refuses-a-number-content (ca:refused-for $answers "write-file")))
        ($_ (nt:require append-file-refuses-a-number-line (ca:refused-for $answers "append-file")))
        ($_ (nt:require edit-file-refuses-a-number-string (ca:refused-for $answers "edit-file")))
        ($_ (nt:require send-refuses-a-number-message (ca:refused-for $answers "send")))
        ($_ (nt:require send-telegram-chat-refuses-a-number-message (ca:refused-for $answers "send-telegram-chat")))
        ($_ (nt:require pin-refuses-a-number (ca:refused-for $answers "pin")))
        ($_ (nt:require unpin-refuses-a-number (ca:refused-for $answers "unpin")))
        ($_ (nt:require remember-refuses-a-number (ca:refused-for $answers "remember")))
        ($_ (nt:require memory-edit-refuses-a-number (ca:refused-for $answers "memory-edit")))
        ($_ (nt:require query-refuses-ill-typed-arguments (ca:refused-for $answers "query")))
        ($_ (nt:require memory-node-refuses-lists-that-are-not-lists (ca:refused-for $answers "memory-node")))
        ($_ (nt:require memory-find-refuses-a-number-phrase (ca:refused-for $answers "memory-find")))
        ($_ (nt:require memory-open-refuses-a-quoted-depth (ca:refused-for $answers "memory-open")))
        ($_ (nt:require memory-focus-refuses-a-word-depth (ca:refused-for $answers "memory-focus")))
        ($_ (nt:require memory-window-refuses-a-quoted-size (ca:refused-for $answers "memory-window")))
        ($_ (nt:require memory-original-refuses-a-quoted-revision (ca:refused-for $answers "memory-original")))
        ($_ (nt:require request-page-refuses-a-symbol-offset (ca:refused-for $answers "request-page")))
        ($_ (nt:require request-read-refuses-a-symbol-offset (ca:refused-for $answers "request-read")))
        ($_ (nt:require task-read-refuses-a-word-offset (ca:refused-for $answers "task-read")))
        ($_ (nt:require task-history-refuses-ill-typed-arguments (ca:refused-for $answers "task-history")))
        ($_ (nt:require command-receipts-refuses-a-number-cursor (ca:refused-for $answers "command-receipts")))
        ($_ (nt:require model-result-refuses-a-quoted-offset (ca:refused-for $answers "model-result")))
        ($_ (nt:require rest-refuses-an-unreadable-duration (ca:refused-for $answers "rest")))
        ($_ (nt:require delete-my-recent-refuses-a-quoted-count (ca:refused-for $answers "delete-my-recent")))
        ($_ (nt:require recent-messages-refuses-quoted-numbers (ca:refused-for $answers "recent-messages")))
        ($_ (nt:require energy-set-refuses-a-number-sender (ca:refused-for $answers "energy-set")))
        ($_ (nt:require work-refuses-a-number-task (ca:refused-for $answers "work")))
        ($_ (nt:require work-steer-refuses-a-number-text (ca:refused-for $answers "work-steer")))
        ($_ (nt:require work-hold-refuses-a-number-reason (ca:refused-for $answers "work-hold")))
        ($_ (nt:require work-archive-refuses-a-number-reason (ca:refused-for $answers "work-archive")))
        ($_ (nt:require context-policy-refuses-a-bare-word (ca:refused-for $answers "context-policy")))
        ($_ (nt:require chatgpt-login-refuses-a-quoted-port (ca:refused-for $answers "chatgpt-login")))
        ($_ (nt:require chatgpt-logout-refuses-a-number-registration (ca:refused-for $answers "chatgpt-logout")))
        ($_ (nt:require attention-try-refuses-a-symbol-count (ca:refused-for $answers "attention-try")))
        ($_ (nt:require workspace-query-refuses-a-symbol-count (ca:refused-for $answers "workspace-query")))
        ($_ (nt:require every-refusal-is-the-exact-uniform-message (== (ca:wrong-refusals $answers) ())))
        ($_ (nt:require every-usable-call-passes-the-gate (== (ca:wrongly-refused (ca:valid)) ()))))
   (println! UNIT_COMMAND_ARGUMENTS_GATE_OK))

; End to end: the refused call runs nothing, the next command of the batch
; still runs, and a usable call gives exactly what it gave before the gate.
(= (ca:marker) (ca:at "ran-marker"))
(= (ca:quoted $text) (json-stringify (JsonString $text)))
(= (ca:same-through-gate $text)
   (let* (($through (ca:invoke $text)) ($direct (ca:direct $text)))
     (if (== $through $direct) True (let $_ (println! (DIFFERS $text $through $direct)) False))))
!(let* (($_ (fs:write (ca:at "lifecycle.json") "{\"schema\": 1, \"state\": \"running\"}"))
        ($notes (ca:at "notes.txt"))
        ($_ (fs:write $notes "alpha\nbeta\ngamma\n"))
        ($touch (str:join "" ("(shell " (ca:quoted (str:concat "touch " (ca:marker))) " ,90)")))
        ($refused (ca:invoke $touch))
        ($_ (nt:require shell-typo-is-refused-and-never-runs
              (if (str:starts-with $refused "COMMAND_ERROR: shell: the timeout must be a number of seconds; got ,90")
                (not (fs:exists (ca:marker))) False)))
        ($_ (nt:require shell-typo-is-a-raw-engine-error-without-the-gate
              (ca:error? (ca:direct "(shell \"printf hi\" ,90)"))))
        ($batch (ca:read (str:join "" ("(" $touch " (shell \"printf ok\" 5))"))))
        ; Records hold commands: compare their text, never re-read them as code.
        ($records (repr (run-command-batch-once 9101 3 $batch)))
        ($expected (repr (ca:read (str:join "" ("((COMMAND_RETURN: (" $touch " "
                      (ca:quoted "COMMAND_ERROR: shell: the timeout must be a number of seconds; got ,90. The command was not run; see (help \"shell\")")
                      ")) (COMMAND_RETURN: ((shell \"printf ok\" 5) \"ok\")))")))))
        ($_ (nt:require batch-refuses-the-typo-and-runs-the-next-command (== $records $expected)))
        ($_ (nt:require batch-typo-left-no-trace (not (fs:exists (ca:marker)))))
        ($_ (nt:require valid-shell-calls-give-what-they-gave
              (and (and (== (ca:invoke "(shell \"printf hi\")") "hi") (== (ca:invoke "(shell \"printf hi\" 5)") "hi"))
                   (and (== (ca:invoke "(shell \"printf hi\" \"5\")") "hi") (== (ca:invoke "(shell \"printf hi\" (* 2 3))") "hi")))))
        ($read (str:join "" ("(read-file " (ca:quoted $notes) " 100)")))
        ($lines (str:join "" ("(read-lines " (ca:quoted $notes) " \"2\" 1)")))
        ($tree (str:join "" ("(ls-tree " (ca:quoted (ca:home)) " \"1\")")))
        ($grep (str:join "" ("(grep-files \"beta\" " (ca:quoted (ca:home)) " 10 0)")))
        ($_ (nt:require valid-file-reads-are-identical-through-the-gate
              (and (and (ca:same-through-gate $read) (ca:same-through-gate $lines))
                   (and (ca:same-through-gate $tree) (ca:same-through-gate $grep)))))
        ($_ (nt:require a-quoted-byte-limit-still-reads-the-file
              (== (ca:invoke (str:join "" ("(read-file " (ca:quoted $notes) " \" 100 \")"))) "alpha\nbeta\ngamma\n")))
        ($_ (nt:require ill-typed-read-file-is-a-raw-error-without-the-gate
              (ca:error? (ca:direct (str:join "" ("(read-file " (ca:quoted $notes) " ,100)"))))))
        ($written (ca:invoke (str:join "" ("(write-file " (ca:quoted $notes) " 42)"))))
        ($_ (nt:require refused-write-leaves-the-file
              (if (str:starts-with $written "COMMAND_ERROR: write-file: the content must be text in quotes; got 42")
                (== (fs:read-text $notes) "alpha\nbeta\ngamma\n") False)))
        ($_ (nt:require valid-writes-write-through-the-gate
              (let* (($w (ca:invoke (str:join "" ("(write-file " (ca:quoted $notes) " \"one\")"))))
                     ($a (ca:invoke (str:join "" ("(append-file " (ca:quoted $notes) " \"two\")"))))
                     ($e (ca:invoke (str:join "" ("(edit-file " (ca:quoted $notes) " \"one\" (str:concat \"o\" \"ne!\"))")))))
                (if (str:starts-with $w "WROTE ")
                  (if (str:starts-with $a "WROTE ")
                    (if (str:starts-with $e "WROTE ") (== (fs:read-text $notes) "one!two\n") False) False) False))))
        ($_ (nt:require refused-background-starts-no-job
              (if (str:starts-with (ca:invoke "(background \"true\" \"90\")") "COMMAND_ERROR: background:")
                (== (if (fs:exists (ca:at "jobs")) (fs:entries (ca:at "jobs")) ()) ()) False))))
   (println! UNIT_COMMAND_ARGUMENTS_RUN_OK))

; The gate reads argument syntax and never evaluates an argument; a rest
; continuation passes the same gate; the dry run reports what the gate does.
!(let* (($deferred (str:join "" ("(read-file (fs:write " (ca:quoted (ca:marker)) " \"x\"))")))
        ($_ (nt:require an-expression-argument-is-not-judged (== (ca:gate $deferred) "")))
        ($mixed (str:join "" ("(shell (fs:write " (ca:quoted (ca:marker)) " \"x\") ,90)")))
        ($_ (nt:require the-gate-never-evaluates-an-argument
              (if (str:starts-with (ca:gate $mixed) "COMMAND_ERROR: shell: the timeout") (not (fs:exists (ca:marker))) False)))
        ($rest (ca:read (str:join "" ("(rest ,90 (quote (fs:write " (ca:quoted (ca:marker)) " \"x\")))"))))
        ($_ (nt:require a-rest-continuation-with-an-unreadable-duration-is-refused
              (if (str:starts-with (dispatch:invoke $rest) "COMMAND_ERROR: rest: the duration must be a number of seconds; got ,90")
                (if (not (fs:exists (ca:marker))) (== (working-state:rest-pending) "no-continuation") False) False)))
        ($_ (nt:require check-reports-the-refusal
              (== (check "(shell \"printf hi\" ,90)")
                  "ARGUMENT: shell: the timeout must be a number of seconds; got ,90 — the loop refuses this call without running it")))
        ($_ (nt:require check-of-an-unquoted-shell-command-reports-the-refusal
              (== (check "(shell ls -la)")
                  "ARGUMENT: shell: the timeout must be a number of seconds; got -la — the loop refuses this call without running it")))
        ($_ (nt:require check-of-a-registered-command-reports-the-refusal
              (str:starts-with (check "(attention-try \"baseline\" \"phrase\" ,5)") "ARGUMENT: attention-try: the count must be a number")))
        ($_ (nt:require check-of-a-usable-call-is-unchanged
              (and (== (check "(shell \"printf hi\" 90)") "OK: (shell …) with 2 args — valid call, not executed")
                   (== (check "(shell \"a\" \"b\" \"c\")") "ARITY: (shell …) got 3 args, takes 1-2 — this is the error the loop reports as a format failure")))))
   (println! UNIT_COMMAND_ARGUMENTS_GATE_PATHS_OK))

; Each kind is the domain of the reader it names: on every value below the
; kind accepts exactly what the reader can use. Values are read from text by
; the loop's reader; expressions are left out (they are never judged).
(= (ca:values) (ca:read "(90 0 -3 1.5 \"90\" \"0\" \"-3\" \"+5\" \"1.5\" \"1e3\" \".5\" \" 90\" \"90 \" \"\\t90\" \"90\\n\" \"\" \"abc\" \"0x10\" \"1_000\" \"٣\" ,90 .5 5. abc True False)"))
(= (ca:mismatches $kind $values $reader)
   (filter-atom $values $value
     (not (== (collapse (cargs:accepts? $kind $value)) (collapse (ca:reader-ok $reader $value))))))
(= (ca:reader-ok rd-shell $value) (ca:number? (catch (shell-io:number $value))))
(= (ca:reader-ok rd-offset $value) (ca:number? (catch (turn:argument-number $value))))
(= (ca:reader-ok rd-rest $value) (ca:number? (catch (rest:duration $value))))
(= (ca:reader-ok rd-attention $value) (ca:number? (catch (am:number $value))))
(= (ca:reader-ok rd-arithmetic $value) (ca:truth? (catch (< $value 0))))
(= (ca:reader-ok rd-read-text $value) (not (ca:error? (catch (fs:read-text-result (ca:at "kinds.txt") $value "replace")))))
(= (ca:reader-ok rd-line-start $value) (not (ca:error? (catch (fs:line-window (ca:at "kinds.txt") $value 1)))))
(= (ca:reader-ok rd-line-count $value) (not (ca:error? (catch (fs:line-window (ca:at "kinds.txt") 1 $value)))))
(= (ca:reader-ok rd-tail $value) (not (ca:error? (catch (fs:tail-text (ca:at "kinds.txt") $value)))))
(= (ca:reader-ok rd-tree $value) (not (ca:error? (catch (fs:tree-page (ca:home) $value 10 0 ())))))
(= (ca:reader-ok rd-grep $value) (not (ca:error? (catch (fs:grep-page "x" (ca:home) $value 0 ())))))
(= (ca:reader-ok rd-native-text $value) (not (ca:error? (catch (fs:read-text-result $value 10 "replace")))))
(= (ca:reader-ok rd-str-text $value) (not (ca:error? (catch (str:trim $value)))))
(= (ca:text-values) (ca:read "(\"x\" x True 42 1.5 -3)"))
; How many of the values a kind accepts, so an agreement is never vacuous:
; the readers accept different spellings, and each kind keeps its own.
(= (ca:accepted-count $kind $values)
   (size-atom (filter-atom $values $value (== (collapse (cargs:accepts? $kind $value)) (True)))))
(= (ca:exact? $kind $values $reader $accepted)
   (if (== (ca:mismatches $kind $values $reader) ()) (== (ca:accepted-count $kind $values) $accepted) False))
!(let* (($values (ca:values))
        ($_ (fs:write (ca:at "kinds.txt") "one\n"))
        ($_ (nt:require the-value-matrix-is-complete (== (size-atom $values) 26)))
        ($_ (nt:require quoted-number-is-what-shell-reads (ca:exact? quoted-number $values rd-shell 11)))
        ($_ (nt:require spelled-number-is-what-offsets-read (ca:exact? spelled-number $values rd-offset 13)))
        ($_ (nt:require python-int-is-what-rest-reads (ca:exact? python-int $values rd-rest 14)))
        ($_ (nt:require parsed-number-is-what-memory-counts-read (ca:exact? parsed-number $values rd-attention 14)))
        ($_ (nt:require number-is-what-arithmetic-takes (ca:exact? number $values rd-arithmetic 4)))
        ($_ (nt:require count-is-what-each-file-native-reads
              (and (and (ca:exact? count $values rd-read-text 12) (ca:exact? count $values rd-line-start 12))
                   (and (and (ca:exact? count $values rd-line-count 12) (ca:exact? count $values rd-tail 12))
                        (and (ca:exact? count $values rd-tree 12) (ca:exact? count $values rd-grep 12))))))
        ($texts (ca:text-values))
        ($_ (nt:require text-is-what-text-natives-read
              (and (ca:exact? text $texts rd-native-text 3) (ca:exact? text $texts rd-str-text 3))))
        ($_ (nt:require a-list-argument-that-is-no-list-is-silently-dropped-without-the-gate
              (== (map-atom (ca:read "(\"child\" child 42)") $v (unique-atom $v)) (() () ()))))
        ($_ (nt:require the-literal-of-an-alternative-is-accepted
              (and (cargs:accepts? (OrLiteralV1 "full" number) "full")
                   (not (cargs:accepts? (OrLiteralV1 "full" number) "Full"))))))
   (println! UNIT_COMMAND_ARGUMENTS_KINDS_OK))

; A call that could not be read says why, before its arguments are counted.
!(nt:require a-call-that-could-not-be-read-says-why
   (and (== (ca:gate "(edit-file (refused \"edit-file takes path\"))") "COMMAND_ERROR: edit-file takes path. Nothing was run.")
        (== (ca:gate "(command (refused \"it could not be read\"))") "COMMAND_ERROR: it could not be read. Nothing was run.")))

; The declarations name known commands, fit their arity, use known kinds and
; are declared once.
(= (ca:kinds) (any text words list number quoted-number count spelled-number python-int parsed-number))
(= (ca:known-kind? $kind)
   (case $kind
     (((OrLiteralV1 $literal $inner) (ca:known-kind? $inner))
      ($plain (is-alpha-member $plain (ca:kinds))))))
(= (ca:spec-ok? $spec)
   (case $spec
     (((ArgV1 $name $kind) (if (== (get-type $name) String) (ca:known-kind? $kind) False))
      ((ArgV1 $name2 $kind2 $wanted) (if (== (get-type $name2) String) (if (== (get-type $wanted) String) (ca:known-kind? $kind2) False) False))
      ($bad False))))
(= (ca:most $name)
   (case (api:command $name)
     (((CommandSpec 1 $owner $key $min $max $usage $description $settings) $max)
      ($unregistered (case (arity:bounds $name) (((ArityBoundsV1 $lo $hi) $hi) ($unknown -1)))))))
(= (ca:declaration-ok? $row)
   (let (DeclV1 $name $specs) $row
     (if (> (size-atom $specs) (ca:most $name)) (let $_ (println! (TOO_MANY $name)) False)
       (if (== (filter-atom $specs $spec (not (ca:spec-ok? $spec))) ()) True
         (let $_ (println! (BAD_SPEC $name)) False)))))
; The list of commands and the help pages call an argument what its tool calls it.
; A word with | between its parts stands for the values themselves; task-history
; and context-policy take an argument of either of two kinds.
!(bind! &ca-form (new-state (re:compile "\\(([a-z][a-z0-9-]*)((?: (?:\\[[^()]*\\]|\"[^\"]*\"|[^\\s()\"\\[\\]]+))*)\\)")))
!(bind! &ca-word (new-state (re:compile "\"([^\"]*)\"|([^\\s\\[\\]\"]+)")))
(= (ca:found $found) (case $found (((re:matches $matches) (ca:found $matches)) (LNil ()) ((LCons $match $others) (let $rest (ca:found $others) (cons-atom $match $rest))))))
(= (ca:plain $word) (str:join " " (str:split "-" $word)))
(= (ca:words $arguments)
   (map-atom (ca:found (re:find-all (get-state &ca-word) $arguments)) $match
     (let $quoted (re:group-text $match $arguments 1) (if (== (get-type $quoted) String) $quoted (re:group-text $match $arguments 2)))))
(= (ca:names $command) (map-atom (tools:specs $command) $spec (tools:spec-name $spec)))
(= (ca:same? $words $names)
   (if (== $words ()) True (if (== $names ()) False
     (if (if (nt:contains (car-atom $words) "|") True (== (ca:plain (car-atom $words)) (ca:plain (car-atom $names)))) (ca:same? (cdr-atom $words) (cdr-atom $names)) False))))
(= (ca:other-words $text)
   (filter-atom (map-atom (ca:found (re:find-all (get-state &ca-form) $text)) $match
       (let* (($command (re:group-text $match $text 1)) ($words (ca:words (re:group-text $match $text 2))) ($names (if (== (size-atom $words) 2) (tools:send-order $command (ca:names $command)) (ca:names $command))))
         (if (or (== $names ()) (or (is-alpha-member $command ("task-history" "context-policy")) (ca:same? $words $names))) "" ($command $words))))
     $one (!= $one "")))
(= (ca:usage-lines) (str:join "\n" (filter-atom (str:split "\n" (str:join "\n" (map-atom (help:page-rows) $row (let (HelpPageV1 $name $text) $row $text)))) $line (str:starts-with $line "usage:"))))
!(nt:require the-list-and-the-pages-use-the-words-of-the-tools
   (let ($list $pages) ((ca:other-words (str:join "\n" (getLegacySkills))) (ca:other-words (ca:usage-lines)))
     (if (and (== $list ()) (== $pages ())) (== (ca:other-words "(send \"text\") (shell \"command\" [timeout])") (("send" ("text")))) (let $_ (println! (OTHER_WORDS $list $pages)) False))))

!(let* (($rows (collapse (match &self (CommandArgumentsV1 $n $s) (DeclV1 $n $s))))
        ($names (map-atom $rows $row (let (DeclV1 $name $specs) $row $name)))
        ($_ (nt:require every-declaration-was-loaded (== (size-atom $rows) 47)))
        ($_ (nt:require each-command-is-declared-once (== (size-atom (unique-atom $names)) (size-atom $names))))
        ($_ (nt:require declarations-name-known-commands-and-fit-their-arity
              (== (filter-atom $rows $row (not (ca:declaration-ok? $row))) ())))
        ($_ (nt:all-ran 80)))
   (println! UNIT_COMMAND_ARGUMENTS_TABLE_OK))
