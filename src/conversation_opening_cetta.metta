; What stands at the beginning of a conversation stays as it was when the
; conversation began: who the agent is, how it acts, its commands, the tools it
; is offered. A provider reuses what it has read, and a model's thoughts stay
; valid, only behind the very same beginning. What has changed there since is
; told at the end, like everything else that stands
; (src/standing_facts_cetta.metta). After a fold, or with a model spoken to in
; another form, a conversation begins anew, with the texts of that day.
!(import! &self (library fs))
!(import! &self (library json))
!(import! &self (library path))
!(import! &self (library str))
!(import! &self ./src/identity_files_cetta.metta)
!(import! &self ./src/request_context.metta)
!(import! &self ./src/state_file_cetta.metta)
!(import! &self ./src/tool_turns_cetta.metta)

; The opening in use: (OpeningV1 KEY TEXT TOOLS), kept beside the health record
; for the process after this one. KEY names the conversation it opens.
!(bind! &opening (new-state none))
(= (opening:file)
   (let $health (system:getenv-or-default "METTACLAW_COGNITIVE_HEALTH_PATH" "")
     (if (== $health "") "" (path:join (path:dirname $health) "conversation-opening.json"))))
(= (opening:kept)
   (let $known (get-state &opening)
     (if (!= $known none) $known
       (let $file (opening:file)
         (if (== $file "") none
           (let $record (sf:object $file)
             (case ((sf:get $record "key" "") (sf:get $record "text" "") (sf:get $record "tools" ""))
               ; In use from here on, its tools too (opening:tools).
               ((((JsonString $key) (JsonString $text) (JsonString $tools)) (let $_ (change-state! &opening (OpeningV1 $key $text $tools)) (OpeningV1 $key $text $tools)))
                ($none none)))))))))
(= (opening:keep $key $text $tools)
   (let* (($file (opening:file))
          ($saved (if (== $file "") True
                    (sf:replace $file (sf:python-json (JsonObject ((JsonPair "key" (JsonString $key)) (JsonPair "text" (JsonString $text)) (JsonPair "tools" (JsonString $tools))))) 384 False)))
          ($_ (change-state! &opening (OpeningV1 $key $text $tools))))
     (OpeningV1 $key $text $tools)))

; A conversation is known by its first words, without what was told of the
; moment behind them.
(= (opening:key $history)
   (let $first (if (== $history ()) "" (car-atom (str:split "\n\n[now]\n" (car-atom (request:contents $history)))))
     (str:sha256 (str:join "\n" ((get-state &tools-model) $first)))))
(= (opening:in-use $history $text)
   (let* (($key (opening:key $history)) ($tools (if (tools:on?) (tools:list-text) "")) ($kept (opening:kept)))
     (case $kept
       (((OpeningV1 $opened $was $offered) (if (== $opened $key) $kept (opening:keep $key $text $tools)))
        ($none (opening:keep $key $text $tools))))))
(= (opening:tools)
   (case (get-state &opening) (((OpeningV1 $key $text $tools) (if (== $tools "") (tools:list-text) $tools)) ($none (tools:list-text)))))

; The size of what stands in every request besides the conversation: BASE, and the
; tools offered.
(= (opening:bytes $base) (+ (request:bytes $base) (opening:tool-bytes)))
(= (opening:tool-bytes) (if (tools:on?) (str:byte-length (opening:tools)) 0))

; What the present TEXT says otherwise than the one a conversation began with.
(= (opening:changed $was $text)
   (if (== $was $text) ""
     (let* (($then (str:split "\n" $was)) ($today (str:split "\n" $text)) ($new (identity:missing $today $then)) ($gone (identity:missing $then $today)))
       (str:join "\n" (append (opening:lines "These lines are new:" $new) (opening:lines "These no longer hold:" $gone))))))
(= (opening:lines $title $lines)
   (let $some (filter-atom $lines $line (!= (str:trim $line) "")) (if (== $some ()) () (cons-atom $title $some))))
