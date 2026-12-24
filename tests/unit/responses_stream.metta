; The Responses stream decoder (src/responses_stream_cetta.metta) and the
; subscription wire profile (src/chatgpt_plan_cetta.metta), on the retired
; test's own inputs (tests/fixtures/responses_stream_cases.metta). A
; completion keeps the whole response; framing (CRLF, multi-line data, a
; byte-order mark, comments) does not matter; completed items recover an
; empty or null terminal output in index order but still need the
; completion; bad item indexes, conflicts and gaps are named; text that is
; cut or only provisional is never a completed response; a failure keeps the
; provider's code; incomplete, invalid and conflicting events are named; a
; completion needs its completed status and nothing after it; data-only
; events and an optional [DONE] decode. The profile changes only the wire's
; explicit differences, keeps history and opaque tool identities, and
; reports what it cannot carry instead of dropping it.
!(import! &self ../native_test_support.metta)
!(import! &self ../../src/responses_stream_cetta.metta)
!(import! &self ../../src/chatgpt_plan_cetta.metta)
!(import! &self ../../src/provider_request_cetta.metta)
!(import! &self ../fixtures/responses_stream_cases.metta)
!(import! &self (library llm))

(= (rs:text $name)
   (case (collapse (match &self (rs-text $name $text) $text)) ((($text) $text) ($other (RsMissing $name)))))
(= (rs:decode $name) (responses:stream (rs:text $name)))
(= (rs:shows? $name $part) (nt:contains (repr (rs:decode $name)) $part))
(= (rs:json $name) (preq:canonical (preq:parse (rs:text $name))))
(= (rs:complete $name)
   (case (rs:decode $name)
     (((ResponsesComplete $value) (preq:canonical (preq:parse (llm:v1:render $value)))) ($other (RsNotComplete $other)))))
(= (rs:wire $name) (chatgpt:wire (rs:text $name)))
(= (rs:same $object $request $key)
   (nt:equal (preq:canonical (preq:get $object $key JsonNull)) (preq:canonical (preq:get $request $key JsonNull))))

!(nt:require a-completion-keeps-the-whole-response
   (nt:equal (rs:complete "whole-body") (rs:json "whole-expected")))
!(nt:require crlf-multi-line-data-a-byte-order-mark-and-comments-decode
   (rs:shows? "crlf-body" "(ResponsesComplete "))
!(nt:require completed-items-recover-an-empty-or-null-terminal-output-in-index-order
   (and (nt:equal (rs:complete "recover-empty") (rs:json "recover-expected"))
        (nt:equal (rs:complete "recover-null") (rs:json "recover-expected"))))
!(nt:require completed-items-still-need-the-completion
   (and (rs:shows? "items-only" "missing-completion")
        (and (rs:shows? "items-failed" "provider-failed") (not (rs:shows? "items-failed" "ResponsesComplete")))))
!(nt:require bad-item-indexes-conflicts-and-gaps-are-named
   (and (and (and (rs:shows? "index-negative" "invalid-output-item") (rs:shows? "index-fraction" "invalid-output-item"))
             (and (rs:shows? "index-text" "invalid-output-item") (rs:shows? "index-null" "invalid-output-item")))
        (and (rs:shows? "conflict" "conflicting-output-item") (rs:shows? "gap" "missing-output-item"))))
!(nt:require cut-or-provisional-text-is-never-a-completed-response
   (and (nt:equal (rs:decode "delta-only") (ResponsesStreamError missing-completion))
        (nt:equal (rs:decode "truncated-event") (ResponsesStreamError truncated-event))))
!(nt:require a-failure-after-deltas-keeps-the-providers-code
   (and (rs:shows? "failed-after-delta" "subscription_sharing_usage_limit_exceeded")
        (not (rs:shows? "failed-after-delta" "ResponsesComplete"))))
!(nt:require incomplete-invalid-and-conflicting-events-are-named
   (and (rs:shows? "incomplete" "provider-incomplete")
        (and (rs:shows? "invalid-json" "ResponsesStreamError") (rs:shows? "conflicting-type" "conflicting-event-type"))))
(= (rs:item $at $id) (str:join "" ("data: {\"type\":\"response.output_item.done\",\"output_index\":" (repr $at) ",\"item\":{\"id\":\"" $id "\",\"type\":\"message\"}}\n\n")))
(= (rs:broken-off $items $output)
   (str:join "" (append $items ((str:join "" ("data: {\"type\":\"response.incomplete\",\"response\":{\"status\":\"incomplete\",\"output\":" $output "}}\n\n"))))))
(= (rs:held $body)
   (case (responses:stream $body)
     (((ResponsesStreamError (provider-incomplete $response $came))
        (case (llm:v1:get $came "output") (((JsonArray $all) (map-atom $all $one (let (JsonString $id) (llm:v1:get $one "id") $id))) ($other $other))))
      ($other $other))))
!(nt:require a-broken-off-answer-holds-what-had-come-of-it-up-to-the-first-gap
   (let* (($first (rs:item 0 "a")) ($second (rs:item 1 "b")) ($third (rs:item 2 "c")))
     (and (and (== (rs:held (rs:broken-off ($second $first) "[]")) ("a" "b")) (== (rs:held (rs:broken-off ($first $third) "null")) ("a")))
          (and (== (rs:held (rs:broken-off ($first) "[{\"id\":\"its-own\"}]")) ("its-own")) (== (rs:held (rs:broken-off () "[]")) ())))))
!(nt:require a-completion-needs-its-status-and-nothing-after-it
   (and (rs:shows? "in-progress" "invalid-completed-response") (rs:shows? "late-data" "data-after-completion")))
!(nt:require data-only-events-and-an-optional-done-decode
   (and (and (rs:shows? "data-only-done" "ResponsesComplete") (rs:shows? "data-only-bom" "ResponsesComplete"))
        (rs:shows? "done-only" "missing-completion")))

!(let* (($request (preq:parse (rs:text "wire-request")))
        ($actual (preq:parse (rs:wire "wire-request"))))
   (nt:require the-profile-changes-only-the-explicit-wire-differences
     (and (and (not (preq:has $actual "max_output_tokens"))
               (and (nt:equal (preq:get $actual "stream" JsonNull) (JsonBool True)) (nt:equal (preq:get $actual "store" JsonNull) (JsonBool False))))
          (and (nt:equal (preq:canonical (preq:get $actual "input" JsonNull)) (preq:canonical (preq:parse "[{\"role\": \"user\", \"content\": \"user text\"}]")))
               (and (and (rs:same $actual $request "model") (rs:same $actual $request "instructions"))
                    (and (rs:same $actual $request "reasoning")
                         (and (rs:same $actual $request "include") (rs:same $actual $request "prompt_cache_key"))))))))
!(nt:require the-profile-keeps-history-and-opaque-tool-identities
   (nt:equal (preq:canonical (preq:get (preq:parse (rs:wire "history-request")) "input" JsonNull)) (rs:json "history-expected")))
!(nt:require the-profile-reports-what-it-cannot-carry
   (and (and (nt:equal (rs:wire "unsupported-previous_response_id") (llm:v1:failure (unsupported-chatgpt-field "previous_response_id")))
             (nt:equal (rs:wire "unsupported-conversation") (llm:v1:failure (unsupported-chatgpt-field "conversation"))))
        (and (nt:equal (rs:wire "unsupported-temperature") (llm:v1:failure (unsupported-chatgpt-field "temperature")))
             (nt:equal (rs:wire "unsupported-metadata") (llm:v1:failure (unsupported-chatgpt-field "metadata"))))))
!(nt:require duplicate-keys-and-missing-input-are-reported
   (and (rs:shows? "duplicate-keys" "invalid-or-ambiguous-json")
        (and (nt:equal (chatgpt:wire "{}") (llm:v1:failure expected-input-array))
             (nt:equal (chatgpt:wire "{") (llm:v1:failure invalid-or-ambiguous-json)))))

!(println! UNIT_RESPONSES_STREAM_OK)
