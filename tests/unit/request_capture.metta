; Local request capture (request-capture/control.json beside the health
; record) observes final wire bytes without changing provider behaviour:
; without a control nothing is created; a capture holds the final body
; exactly and never a header; its count and purpose bound captures, never
; calls; processes capturing at once share the count; and a control that
; cannot be read, or storage that cannot be written, captures nothing and
; leaves the request as it was.
!(import! &self ../native_test_support.metta)
!(import! &self ../../src/native_llm.metta)
!(import! &self ../../src/provider_host_cetta.metta)
!(import! &self (library json))

!(bind! &rc-env (new-state ()))
(= (rc:lookup $rows $name)
   (if (== $rows ()) RcUnset
     (let (($key $value) $rest) (decons-atom $rows) (if (== $key $name) $value (rc:lookup $rest $name)))))
!(match &self (= (system:getenv-or-default $name $default) $body)
   (remove-atom &self (= (system:getenv-or-default $name $default) $body)))
(= (system:getenv-or-default $name $default)
   (let $set (rc:lookup (get-state &rc-env) $name)
     (if (== $set RcUnset) (__cetta_lib_system_getenv_or_default $name $default) $set)))

; A case's own health record; its capture folder sits beside it.
(= (rc:case $name)
   (let* (($root (path:join (nt:required-env "HOME") $name)) ($made (fs:make-directories $root 448))
          ($set (change-state! &rc-env (("METTACLAW_COGNITIVE_HEALTH_PATH" (path:join $root "health.json"))))))
     (path:join $root "request-capture")))
(= (rc:enable $capture $control)
   (let $made (fs:make-directories $capture 448) (fs:write (path:join $capture "control.json") $control)))
(= (rc:plan $protocol $purpose)
   (HostCallV1 (JsonObject ((JsonPair "kind" "command") (JsonPair "correlation" "fixture-call") (JsonPair "protocol" $protocol)
                            (JsonPair "purpose" $purpose) (JsonPair "headers" "{\"Authorization\":\"fixture-header-secret\"}")))))
(= (rc:records $capture)
   (if (not (fs:exists $capture)) ()
     (map-atom (filter-atom (fs:entries $capture) $name (and (str:ends-with $name ".json") (!= $name "control.json"))) $name
       (json:parse (fs:read-text (path:join $capture $name))))))
(= (rc:remaining $capture) (sf:get (sf:native-object (path:join $capture "control.json")) "remaining" none))

!(let* (($capture (rc:case "disabled"))
        ($wire (llm:observe-wire (rc:plan "responses" "turn") "{\"input\":\"private fixture\"}")))
   (nt:require without-a-control-nothing-is-created
     (and (== $wire "{\"input\":\"private fixture\"}") (not (fs:exists $capture)))))

!(let* (($capture (rc:case "exact"))
        ($enabled (rc:enable $capture "{\"remaining\": 3, \"purpose\": \"turn\"}"))
        ($bodies (map-atom ("responses" "anthropic" "chat-completions") $protocol
                   (let $final (str:join "" ("{\"model\": \"fixture\", \"protocol\": \"" $protocol "\", \"messages\": [{\"role\": \"user\", \"content\": \"λ\\nfixture\"}], \"stream\": true}"))
                     ($protocol $final (llm:observe-wire (rc:plan $protocol "turn") $final)))))
        ($records (rc:records $capture))
        ($held (map-atom $bodies $row
                 (let ($protocol $final $wire) $row
                   (and (== $wire $final)
                        (== (filter-atom $records $record (== (sf:get $record "protocol" "") $protocol))
                            ((JsonObject ((JsonPair "call_id" "fixture-call") (JsonPair "protocol" $protocol) (JsonPair "purpose" "turn")
                                          (JsonPair "captured_at" (sf:get (car-atom (filter-atom $records $r (== (sf:get $r "protocol" "") $protocol))) "captured_at" 0))
                                          (JsonPair "wire_body" $final))))))))))
   (nt:require a-capture-holds-the-final-body-exactly-and-never-a-header
     (and (and (== $held (True True True)) (== (size-atom $records) 3))
          (and (== (rc:remaining $capture) 0)
               (not (nt:contains (str:join "" (map-atom (fs:entries $capture) $name (fs:read-text (path:join $capture $name)))) "fixture-header-secret"))))))

!(let* (($capture (rc:case "counter"))
        ($enabled (rc:enable $capture "{\"remaining\": 1, \"purpose\": \"turn\"}"))
        ($wires (map-atom ("coding" "compaction" "turn" "turn") $purpose (llm:observe-wire (rc:plan "responses" $purpose) "{\"input\":\"fixture\"}")))
        ($records (rc:records $capture)))
   (nt:require the-count-and-purpose-bound-captures-never-calls
     (and (== $wires ("{\"input\":\"fixture\"}" "{\"input\":\"fixture\"}" "{\"input\":\"fixture\"}" "{\"input\":\"fixture\"}"))
          (and (== (size-atom $records) 1) (== (sf:get (car-atom $records) "purpose" "") "turn")))))

; Four processes capture three calls each, all at once, from a count of two.
!(let* (($repo (nt:required-env "TEST_REPOSITORY"))
        ($capture (rc:case "shared"))
        ($root (path:dirname $capture))
        ($enabled (rc:enable $capture "{\"remaining\": 2, \"purpose\": \"turn\"}"))
        ($program (path:join $root "capture.metta"))
        ($written (fs:write $program (str:join "" ("!(import! &self " (path:join $repo "src/native_llm.metta") ")\n"
                    "(= (cap:plan) (HostCallV1 (JsonObject ((JsonPair \"correlation\" \"c\") (JsonPair \"protocol\" \"responses\") (JsonPair \"purpose\" \"turn\")))))\n"
                    "!(println! (CAPTURED (llm:observe-wire (cap:plan) \"{}\") (llm:observe-wire (cap:plan) \"{}\") (llm:observe-wire (cap:plan) \"{}\")))\n"))))
        ($env (cons-atom ("METTACLAW_COGNITIVE_HEALTH_PATH" (path:join $root "health.json")) (nt:environment $root)))
        ($guests (map-atom (1 2 3 4) $i
                   (proc:spawn ((system:executable) "--lang" "petta" "--import-mode" "ancestor-walk" $program)
                               ((cwd $repo) (env $env) (max-bytes 65536) (lifetime owner)))))
        ($ends (map-atom $guests $guest (proc:await $guest)))
        ($records (rc:records $capture)))
   (nt:require processes-capturing-at-once-share-the-count
     (and (== (size-atom $records) 2) (== (rc:remaining $capture) 0))))

!(let* (($capture (rc:case "bad"))
        ($made (fs:make-directories $capture 448))
        ($wires (map-atom ("broken" "[]" "{\"remaining\":true,\"purpose\":\"turn\"}") $text
                  (let $control (fs:write (path:join $capture "control.json") $text)
                    (llm:observe-wire (rc:plan "responses" "turn") "{}"))))
        ($unwritable (rc:enable $capture "{\"remaining\":1,\"purpose\":\"turn\"}"))
        ($locked (proc:run ("chmod" "500" $capture) $capture (nt:environment $capture) 5000 4096))
        ($stored (llm:observe-wire (rc:plan "responses" "turn") "{}"))
        ($opened (proc:run ("chmod" "700" $capture) $capture (nt:environment $capture) 5000 4096)))
   (nt:require an-unreadable-control-or-unwritable-storage-captures-nothing-and-changes-nothing
     (and (== $wires ("{}" "{}" "{}")) (and (== $stored "{}") (== (rc:records $capture) ())))))

!(println! UNIT_REQUEST_CAPTURE_OK)
