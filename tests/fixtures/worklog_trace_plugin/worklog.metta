; A worklog plugin that traces every transaction, for tests. Each status and
; add is appended to the file STUB_TRACE names; with STUB_STATUS_FAILS=1 the
; state cannot be read. An add is accepted only under the state's own epoch
; while sharing is on, and its note is appended to notes.jsonl. Values are
; read and answered as the native worklog reads them (json:parse-python).
!(import! &self (library fs))
!(import! &self (library json))
!(import! &self (library path))
!(import! &self (library str))
!(import! &self (library system))
(= (trace-plugin:trace $what)
   (fs:append-text (system:getenv-or-default "STUB_TRACE" "") (str:concat $what "\n")))
(= (trace-plugin:state $root) (json:parse-python (fs:read-text (path:join $root "state.json"))))
(= (worklog-plugin:transact $root $operation $text $epoch)
   (if (== $operation "status")
     (let $_ (trace-plugin:trace "status")
       (if (== (system:getenv-or-default "STUB_STATUS_FAILS" "") "1") (Error worklog-plugin:transact worklog-state-unreadable)
         (trace-plugin:state $root)))
     (if (== $operation "add")
       (let* (($_ (trace-plugin:trace "add")) ($state (trace-plugin:state $root)))
         (if (and (== $epoch (erv:int (erv:get $state "epoch" 0))) (erv:truth (erv:get $state "enabled" False)))
           (let $_ (fs:append-text (path:join $root "notes.jsonl") (str:concat (json:stringify-python (JsonObject ((JsonPair "text" $text)))) "\n"))
             (json:parse-python "{\"accepted\": true}"))
           (let $_ (trace-plugin:trace "add-rejected") (json:parse-python "{\"accepted\": false}"))))
       (Error worklog-plugin:transact (unknown-action $operation)))))
