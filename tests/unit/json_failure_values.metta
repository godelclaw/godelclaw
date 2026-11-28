; Text that is not JSON is a failure wherever it is read, never a value:
; json:parse answers it with a JsonFailureV1 value rather than an Error, and
; the failure test the turn code shares treats both alike. So the agent's
; gateway client refuses such input as data (invalid-request) instead of
; failing while it encodes the request; a mode input file that is not JSON
; leaves the provider-rejection context as if it were absent; and a turn's
; recovery never takes a stored result that is not JSON as recovered. A
; provider's rejection body that is not JSON is named as such and never shown;
; a stored receipt that is not JSON is reported unreadable, with its text; a
; stored model result that is not JSON is shown as it was stored, never as
; empty assistant text; and a component's input that is not JSON is refused
; before anything runs.
!(import! &self ../native_test_support.metta)
!(import! &self ../../src/turn_frame_cetta.metta)
!(import! &self ../../src/gateway_client_cetta.metta)
!(import! &self ../../src/provider_rejection_cetta.metta)
!(import! &self ../../src/model_receipts_cetta.metta)
!(import! &self (library json))

!(nt:require a-parse-or-write-failure-is-a-failure
   (and (and (turn:failed? (catch (json:parse "not json"))) (turn:failed? (catch (json:parse ""))))
        (and (not (turn:failed? (catch (json:parse "{\"a\": 1}")))) (not (turn:failed? (catch (json:parse "[]")))))))

!(nt:require the-gateway-client-refuses-input-that-is-not-json-as-data
   (and (== (gateway:start "bad" "echo" "not json") "{\"ok\": false, \"error\": \"invalid-request\"}")
        (== (gateway:start "empty" "echo" "") "{\"ok\": false, \"error\": \"invalid-request\"}")))

!(let* (($home (nt:required-env "HOME"))
        ($path (path:join $home "offered-input.json"))
        ($written (fs:write $path "{not json"))
        ($read (rejection:read-value $path))
        ($base (JsonObject ((JsonPair "model" "m")))))
   (nt:require a-mode-input-that-is-not-json-leaves-the-rejection-context-as-if-absent
     (and (== $read RejectionUnavailableV1) (== (rejection:mode-fact $base "runtime" $read) $base))))

!(let* (($command (JsonObject ((JsonPair "tool" "echo"))))
        ($text "{\"tool\": \"echo\"}"))
   (nt:require a-recovery-never-takes-a-result-that-is-not-json
     (and (== (turn:recover-results ((attempt ticket 0 $text "not json" 0)) ($command) 0 ()) IncompleteRecoveryV1)
          (== (turn:recover-results ((attempt ticket 0 $text "{\"ok\": true}" 0)) ($command) 0 ())
              (RecoveredV1 ((JsonObject ((JsonPair "ok" True)))))))))

!(nt:require a-rejection-body-that-is-not-json-is-named-and-never-shown
   (and (== (rejection:error-fields "<html>private text</html>") ("" "Non-JSON provider rejection"))
        (== (rejection:error-fields "{\"error\": {\"code\": \"bad_request\", \"message\": \"bad field\"}}") ("bad_request" "bad field"))))

(= (jfv:row $command $result)
   (case (turn:receipt-row (attempt "ticket" 0 $command $result 7))
     (((ReceiptRowV1 $order $id $record) (json:parse (turn:json $record))) ($bad $bad))))
!(let* (($bad (jfv:row "{not json" "not json"))
        ($good (jfv:row "{\"tool\": \"echo\"}" "{\"ok\": true}")))
   (nt:require a-stored-receipt-that-is-not-json-is-reported-unreadable-with-its-text
     (and (and (== (sf:get (sf:get $bad "result" JsonNull) "disposition" "") "unreadable")
               (and (== (sf:get (sf:get $bad "result" JsonNull) "stored" "") "not json")
                    (== (sf:get (sf:get $bad "command" JsonNull) "stored" "") "{not json")))
          (and (== (sf:get (sf:get $good "result" JsonNull) "ok" False) True)
               (== (sf:get (sf:get $good "command" JsonNull) "tool" "") "echo")))))

!(let* (($repo (nt:required-env "TEST_REPOSITORY")) ($home (nt:required-env "HOME"))
        ($dir (path:join $home "component")) ($made (fs:make-directories $dir 448))
        ($module (path:join $dir "c.metta")) ($m (fs:write $module "(= (jfv:never) 1)\n"))
        ($input (path:join $dir "c.input")) ($i (fs:write $input "{not json"))
        ($output (path:join $dir "c.output"))
        ($ran (proc:run ((system:executable) "--no-results" "--lang" "petta" "--profile" "extended" "--import-mode" "ancestor-walk"
                         (path:join $repo "modes/component_worker_cetta.metta") "--" "run" $module $input $output)
                        $repo (nt:environment $home) 60000 65536))
        ($answer (sf:native-object $output)))
   (nt:require a-component-input-that-is-not-json-is-refused-before-anything-runs
     (and (== (sf:get $answer "ok" True) False) (nt:contains (sf:get $answer "error" "") "input-not-json"))))

; Last: the ledger is replaced by two stored results.
!(match &self (= (state:ledger $verb $arguments) $body) (remove-atom &self (= (state:ledger $verb $arguments) $body)))
(= (state:ledger "llm-result" ("stored-not-json")) ("completed" "{not json" "command-output:x" "turn"))
(= (state:ledger "llm-result" ("stored-boundary"))
   ("completed" "{\"items\": [{\"kind\": \"message\", \"role\": \"assistant\", \"parts\": [{\"kind\": \"text\", \"text\": \"hello\"}]}]}"
    "command-output:x" "turn"))
!(let* (($bad (json:parse (model-receipts:result "stored-not-json")))
        ($good (json:parse (model-receipts:result "stored-boundary"))))
   (nt:require a-stored-model-result-that-is-not-json-is-shown-as-stored
     (and (and (== (sf:get $bad "representation" "") "canonical") (== (sf:get $bad "result" "") "{not json"))
          (and (== (sf:get $good "representation" "") "assistant-text") (== (sf:get $good "result" "") "hello")))))

!(println! UNIT_JSON_FAILURE_VALUES_OK)
