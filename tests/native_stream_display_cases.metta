; The stream display while a call is still in flight, against the native HTTP
; fixture peer holding a streamed reply after its first bytes. A coding call's
; reasoning summary is shown once before the reply completes, its tool
; arguments and encrypted reasoning never; the request streams with summaries;
; the attempt then ends completed, or interrupted when the reply fails.
; Anthropic and chat streams show their text while pending (Anthropic its
; thinking summary too, summarized and at the asked effort), never a signature
; or private reasoning, and still yield the terminal command.
!(import! &self ./native_commentary_cases.metta)
!(import! &self ../src/state_file_cetta.metta)
!(import! &self (library list))

(= (sd:body "coding") ("event: response.reasoning_summary_text.delta\ndata: {\"type\": \"response.reasoning_summary_text.delta\", \"item_id\": \"r\", \"output_index\": 0, \"summary_index\": 0, \"sequence_number\": 1, \"delta\": \"Checking ž 🐈\"}\n\nevent: response.reasoning_summary_text.delta\ndata: {\"type\": \"response.reasoning_summary_text.delta\", \"item_id\": \"r\", \"output_index\": 0, \"summary_index\": 0, \"sequence_number\": 1, \"delta\": \"Checking ž 🐈\"}\n\nevent: response.output_text.delta\ndata: {\"type\": \"response.output_text.delta\", \"item_id\": \"m\", \"output_index\": 1, \"content_index\": 0, \"delta\": \"Running the boundary checks.\"}\n\nevent: response.output_item.added\ndata: {\"type\": \"response.output_item.added\", \"output_index\": 2, \"item\": {\"type\": \"function_call\", \"id\": \"tool\", \"name\": \"metta\"}}\n\nevent: response.function_call_arguments.delta\ndata: {\"type\": \"response.function_call_arguments.delta\", \"item_id\": \"tool\", \"output_index\": 2, \"delta\": \"{\\\"program\\\":\\\"PRIVATE_ARGUMENT\"}\n\n:                                                                                                                                \n\n"
   "event: response.completed\ndata: {\"type\": \"response.completed\", \"response\": {\"id\": \"resp_fixture\", \"status\": \"completed\", \"output\": [{\"type\": \"reasoning\", \"id\": \"r\", \"summary\": [{\"type\": \"summary_text\", \"text\": \"Checking ž 🐈\"}], \"encrypted_content\": \"opaque — Ω\"}, {\"type\": \"message\", \"role\": \"assistant\", \"status\": \"completed\", \"content\": [{\"type\": \"output_text\", \"text\": \"Running the boundary checks.\", \"annotations\": []}]}, {\"type\": \"function_call\", \"id\": \"tool\", \"call_id\": \"c\", \"name\": \"metta\", \"arguments\": \"{\\\"program\\\":\\\"((nop))\\\"}\"}], \"usage\": {\"input_tokens\": 10, \"output_tokens\": 2}}}\n\n"))
(= (sd:body "coding-failed") ("event: response.reasoning_summary_text.delta\ndata: {\"type\": \"response.reasoning_summary_text.delta\", \"item_id\": \"r\", \"output_index\": 0, \"summary_index\": 0, \"sequence_number\": 1, \"delta\": \"Checking ž 🐈\"}\n\nevent: response.reasoning_summary_text.delta\ndata: {\"type\": \"response.reasoning_summary_text.delta\", \"item_id\": \"r\", \"output_index\": 0, \"summary_index\": 0, \"sequence_number\": 1, \"delta\": \"Checking ž 🐈\"}\n\nevent: response.output_text.delta\ndata: {\"type\": \"response.output_text.delta\", \"item_id\": \"m\", \"output_index\": 1, \"content_index\": 0, \"delta\": \"Running the boundary checks.\"}\n\nevent: response.output_item.added\ndata: {\"type\": \"response.output_item.added\", \"output_index\": 2, \"item\": {\"type\": \"function_call\", \"id\": \"tool\", \"name\": \"metta\"}}\n\nevent: response.function_call_arguments.delta\ndata: {\"type\": \"response.function_call_arguments.delta\", \"item_id\": \"tool\", \"output_index\": 2, \"delta\": \"{\\\"program\\\":\\\"PRIVATE_ARGUMENT\"}\n\n:                                                                                                                                \n\n"
   "event: response.failed\ndata: {\"type\": \"response.failed\", \"response\": {\"status\": \"failed\"}}\n\n"))
(= (sd:body "anthropic") ("event: message_start\ndata: {\"type\": \"message_start\", \"message\": {\"id\": \"m\", \"role\": \"assistant\", \"content\": [], \"usage\": {}}}\n\nevent: content_block_start\ndata: {\"type\": \"content_block_start\", \"index\": 0, \"content_block\": {\"type\": \"thinking\", \"thinking\": \"\", \"signature\": \"\"}}\n\nevent: content_block_delta\ndata: {\"type\": \"content_block_delta\", \"index\": 0, \"delta\": {\"type\": \"thinking_delta\", \"thinking\": \"Checking boundaries\"}}\n\nevent: content_block_delta\ndata: {\"type\": \"content_block_delta\", \"index\": 0, \"delta\": {\"type\": \"signature_delta\", \"signature\": \"OPAQUE_SIGNATURE\"}}\n\nevent: content_block_stop\ndata: {\"type\": \"content_block_stop\", \"index\": 0}\n\nevent: content_block_start\ndata: {\"type\": \"content_block_start\", \"index\": 1, \"content_block\": {\"type\": \"text\", \"text\": \"\"}}\n\nevent: content_block_delta\ndata: {\"type\": \"content_block_delta\", \"index\": 1, \"delta\": {\"type\": \"text_delta\", \"text\": \"Running checks.\"}}\n\nevent: content_block_stop\ndata: {\"type\": \"content_block_stop\", \"index\": 1}\n\n:                                                                                                                                \n\n"
   "event: content_block_start\ndata: {\"type\": \"content_block_start\", \"index\": 2, \"content_block\": {\"type\": \"tool_use\", \"id\": \"c\", \"name\": \"metta\", \"input\": {}}}\n\nevent: content_block_delta\ndata: {\"type\": \"content_block_delta\", \"index\": 2, \"delta\": {\"type\": \"input_json_delta\", \"partial_json\": \"{\\\"program\\\":\\\"((nop))\\\"}\"}}\n\nevent: content_block_stop\ndata: {\"type\": \"content_block_stop\", \"index\": 2}\n\nevent: message_delta\ndata: {\"type\": \"message_delta\", \"delta\": {\"stop_reason\": \"tool_use\"}, \"usage\": {\"output_tokens\": 5}}\n\nevent: message_stop\ndata: {\"type\": \"message_stop\"}\n\n"))
(= (sd:body "chat") ("data: {\"id\": \"r\", \"choices\": [{\"index\": 0, \"delta\": {\"role\": \"assistant\", \"content\": \"Running checks.\", \"reasoning_content\": \"PRIVATE_REASONING\"}, \"finish_reason\": null}]}\n\n:                                                                                                                                \n\n"
   "data: {\"id\": \"r\", \"choices\": [{\"index\": 0, \"delta\": {\"tool_calls\": [{\"index\": 0, \"id\": \"c\", \"type\": \"function\", \"function\": {\"name\": \"metta\", \"arguments\": \"{\\\"program\\\":\\\"((nop))\\\"}\"}}]}, \"finish_reason\": \"tool_calls\"}]}\n\ndata: [DONE]\n\n"))

(= (sd:world $root $sdk $core $artifacts $fixture $name)
   (let* (($world (nq:world $root $sdk $core $artifacts $fixture (str:concat "display-" $name)))
          (($first $rest) (sd:body $name))
          ($_ (fs:write (nq:path $world "response.body") (str:concat $first $rest)))
          ($_ (fs:write (nq:path $world "prefix-bytes") (repr (str:byte-length $first)))))
     $world))
(= (sd:spawn $world $model $forms)
   (let* (((NativeProviderTestWorldV1 $root $sdk $core $directory $socket $base $peer $server $env-base $io_fixture) $world)
          ($entry (nt:join $directory "display-guest.metta"))
          ($_ (fs:write $entry (str:join "" ("!(import! &self " (repr (nt:join $root "src/native_llm.metta")) ")\n" $forms "\n"))))
          ($env (nq:guest-env $world $model (("METTACLAW_STREAM_DIR" (nq:path $world "display")) ("METTACLAW_MODEL_COMMENTARY" "1")
                                             ("METTACLAW_ACTIVITY_CALL_SCOPE" "coding-test") ("METTACLAW_CODING_SESSION" "1")))))
     (proc:spawn ((nt:join $sdk "cetta") "--lang" "petta" "--profile" "extended" "--import-mode" "ancestor-walk" "--quiet" $entry)
                 ((cwd $root) (env $env) (max-bytes 1048576) (lifetime owner)))))
; Every display record so far, each a JSON line.
(= (sd:lines $directory $names)
   (if (== $names ()) ()
     (let* (($head (str:split "\n" (fs:read-text (nt:join $directory (car-atom $names)))))
            ($tail (sd:lines $directory (cdr-atom $names))))
       (list:append $head $tail))))
(= (sd:records $world)
   (let $directory (nq:path $world "display")
     (if (not (fs:exists $directory)) ()
       (filter-atom (map-atom (filter-atom (sd:lines $directory (fs:entries $directory)) $line (!= $line "")) $line (json:parse $line)) $record
         (case $record (((JsonObject $_) True) ($other False)))))))
(= (sd:texts $world) (map-atom (sd:records $world) $record (sf:get $record "text" "")))
(= (sd:shown? $world $text) (not (== (filter-atom (sd:texts $world) $t (== $t $text)) ())))
(= (sd:until-shown $owner $world $text $left)
   (if (sd:shown? $world $text) True
     (if (<= $left 0) False (let $_ (proc:wait $owner 20) (sd:until-shown $owner $world $text (- $left 1))))))
(= (sd:finished $world)
   (map-atom (filter-atom (sd:records $world) $record (== (sf:get $record "kind" "") "attempt.finished")) $record (sf:get $record "status" "")))

(= (sd:coding $root $sdk $core $artifacts $fixture $name $status)
   (let* (($world (sd:world $root $sdk $core $artifacts $fixture $name))
          ($owner (sd:spawn $world "openai:fixture"
                    "!(let $plan (llm:structured-plan (json-parse \"{\\\"max_tokens\\\":512,\\\"reasoning\\\":{\\\"effort\\\":\\\"high\\\"},\\\"messages\\\":[{\\\"role\\\":\\\"user\\\",\\\"content\\\":\\\"inspect\\\"}]}\") \"coding\") (println! (RESULT (catch (llm:run $plan)))))"))
          ($_ (nt:require (str:concat "display-prefix-sent:" $name) (cm:until-file $owner (nq:path $world "prefix-sent") 400)))
          ($_ (nt:require (str:concat "summary-shown-once-before-completion:" $name)
                (and (sd:until-shown $owner $world "Checking ž 🐈" 200)
                (and (== (size-atom (filter-atom (sd:texts $world) $t (== $t "Checking ž 🐈"))) 1)
                     (== (proc:status $owner) proc:pending)))))
          ($shown (str:join "\n" (map-atom (sd:records $world) $record (json:stringify-python $record))))
          ($_ (nt:require (str:concat "arguments-and-encrypted-reasoning-never-shown:" $name)
                (and (not (nt:contains $shown "PRIVATE_ARGUMENT")) (not (nt:contains $shown "opaque")))))
          ($request (preq:parse (fs:read-text (nq:path $world "request-1.body"))))
          ($_ (nt:require (str:concat "coding-request-streams-with-summaries:" $name)
                (and (nt:equal (preq:get $request "stream" JsonNull) (JsonBool True))
                     (nt:equal (preq:get (preq:get $request "reasoning" JsonNull) "summary" JsonNull) (preq:string "auto")))))
          ($_ (fs:write (nq:path $world "release-prefix") "release"))
          ($out (cm:output $owner))
          ($_ (nt:require (str:concat "attempt-ends:" $name)
                (and (nt:contains $out "(RESULT ") (== (car-atom (list:drop (- (size-atom (sd:finished $world)) 1) (sd:finished $world))) $status))))
          ($_ (nq:close $world)))
     True))

(= (sd:other $root $sdk $core $artifacts $fixture $name $model)
   (let* (($world (sd:world $root $sdk $core $artifacts $fixture $name))
          ($owner (sd:spawn $world $model (str:join "" ("!(println! (RESULT (llm:command " (repr $model) " 512 \"high\" \"inspect\")))"))))
          ($_ (nt:require (str:concat "display-prefix-sent:" $name) (cm:until-file $owner (nq:path $world "prefix-sent") 400)))
          ($_ (nt:require (str:concat "text-shown-while-pending:" $name)
                (and (sd:until-shown $owner $world "Running checks." 200) (== (proc:status $owner) proc:pending))))
          ($shown (str:join "\n" (map-atom (sd:records $world) $record (json:stringify-python $record))))
          ($_ (nt:require (str:concat "signature-and-private-reasoning-never-shown:" $name)
                (and (not (nt:contains $shown "OPAQUE_SIGNATURE")) (not (nt:contains $shown "PRIVATE_REASONING")))))
          ($request (preq:parse (fs:read-text (nq:path $world "request-1.body"))))
          ($_ (nt:require (str:concat "thinking-summary-shown-summarized-at-the-effort:" $name)
                (if (== $name "anthropic")
                  (and (sd:shown? $world "Checking boundaries")
                       (and (nt:equal (preq:get (preq:get $request "thinking" JsonNull) "display" JsonNull) (preq:string "summarized"))
                            (nt:equal (preq:get (preq:get $request "output_config" JsonNull) "effort" JsonNull) (preq:string "high"))))
                  True)))
          ($_ (fs:write (nq:path $world "release-prefix") "release"))
          ($out (cm:output $owner))
          ($_ (nt:require (str:concat "terminal-command-kept:" $name) (nt:contains $out "((nop))")))
          ($_ (nq:close $world)))
     True))

(= (sd:run $root $sdk $core $artifacts $fixture)
   (let* (($_ (sd:coding $root $sdk $core $artifacts $fixture "coding" "completed"))
          ($_ (sd:coding $root $sdk $core $artifacts $fixture "coding-failed" "interrupted"))
          ($_ (sd:other $root $sdk $core $artifacts $fixture "anthropic" "claude-opus-5-5"))
          ($_ (sd:other $root $sdk $core $artifacts $fixture "chat" "fixture-model")))
     NativeStreamDisplayCasesPassedV1))
