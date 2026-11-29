; The final-reply classifier (commentary:classify, src/model_commentary_cetta.metta)
; releases commands only from a complete, well-formed reply: every incomplete
; prefix of a valid envelope is rejected and the whole one accepted; a
; duplicated member never releases a command; a refusal counts when Python
; reads it as true (a zero, an empty array or object does not); every bad
; tool shape, duplicated argument or second call is rejected, as is a reply
; cut at its length, refused, filtered, unknown, carrying a refusal or tool
; calls beside its text, or trailing text; a fenced envelope is accepted with
; its note; a malformed or length-cut envelope is not. Inputs are the retired
; test's.
!(import! &self ../native_test_support.metta)
!(import! &self ../../src/model_commentary_cetta.metta)
!(import! &self (library list))
!(import! &self (library json))

(= (cc:value) "{\"commentary\": \"Check \\u017elu\\u0165ou\\u010dk\\u00fd \\ud83d\\udc08\\nnext.\", \"commands\": \"((nop))\"}")
(= (cc:duplicates) ("{\"choices\":[],\"choices\":[{\"finish_reason\":\"stop\",\"message\":{\"content\":\"((nop))\"}}]}" "{\"choices\":[{\"finish_reason\":\"stop\",\"finish_reason\":\"tool_calls\",\"message\":{\"content\":\"((nop))\"}}]}" "{\"choices\":[{\"finish_reason\":\"stop\",\"message\":{\"content\":\"((nop))\",\"content\":\"((shell wrong))\"}}]}" "{\"choices\":[{\"finish_reason\":\"tool_calls\",\"message\":{\"tool_calls\":[{\"id\":\"x\",\"id\":\"y\",\"type\":\"function\",\"function\":{\"name\":\"metta\",\"arguments\":\"{\\\"program\\\":\\\"((nop))\\\"}\"}}]}}]}"))
(= (cc:refusals) (("{\"choices\":[{\"finish_reason\":\"stop\",\"message\":{\"refusal\":0,\"content\":\"((nop))\"}}]}" False) ("{\"choices\":[{\"finish_reason\":\"stop\",\"message\":{\"refusal\":-0.0,\"content\":\"((nop))\"}}]}" False) ("{\"choices\":[{\"finish_reason\":\"stop\",\"message\":{\"refusal\":0e99,\"content\":\"((nop))\"}}]}" False) ("{\"choices\":[{\"finish_reason\":\"stop\",\"message\":{\"refusal\":0.000E-12,\"content\":\"((nop))\"}}]}" False) ("{\"choices\":[{\"finish_reason\":\"stop\",\"message\":{\"refusal\":0.0001,\"content\":\"((nop))\"}}]}" True) ("{\"choices\":[{\"finish_reason\":\"stop\",\"message\":{\"refusal\":-2e-99,\"content\":\"((nop))\"}}]}" True) ("{\"choices\":[{\"finish_reason\":\"stop\",\"message\":{\"refusal\":[],\"content\":\"((nop))\"}}]}" False) ("{\"choices\":[{\"finish_reason\":\"stop\",\"message\":{\"refusal\":{},\"content\":\"((nop))\"}}]}" False) ("{\"choices\":[{\"finish_reason\":\"stop\",\"message\":{\"refusal\":[0],\"content\":\"((nop))\"}}]}" True) ("{\"choices\":[{\"finish_reason\":\"stop\",\"message\":{\"refusal\":{\"x\":0},\"content\":\"((nop))\"}}]}" True)))
(= (cc:tool-shapes) ("{\"choices\": [{\"finish_reason\": \"tool_calls\", \"message\": {\"role\": \"assistant\", \"content\": \"not public\", \"tool_calls\": [{\"id\": \"\", \"type\": \"function\", \"function\": {\"name\": \"metta\", \"arguments\": \"{\\\"program\\\":\\\"((nop))\\\"}\"}}]}}]}" "{\"choices\": [{\"finish_reason\": \"tool_calls\", \"message\": {\"role\": \"assistant\", \"content\": \"not public\", \"tool_calls\": [{\"id\": 3, \"type\": \"function\", \"function\": {\"name\": \"metta\", \"arguments\": \"{\\\"program\\\":\\\"((nop))\\\"}\"}}]}}]}" "{\"choices\": [{\"finish_reason\": \"tool_calls\", \"message\": {\"role\": \"assistant\", \"content\": \"not public\", \"tool_calls\": [{\"id\": \"call-1\", \"type\": \"other\", \"function\": {\"name\": \"metta\", \"arguments\": \"{\\\"program\\\":\\\"((nop))\\\"}\"}}]}}]}" "{\"choices\": [{\"finish_reason\": \"tool_calls\", \"message\": {\"role\": \"assistant\", \"content\": \"not public\", \"tool_calls\": [{\"id\": \"call-1\", \"type\": \"function\", \"function\": {\"name\": \"other\", \"arguments\": \"{\\\"program\\\":\\\"((nop))\\\"}\"}}]}}]}" "{\"choices\": [{\"finish_reason\": \"tool_calls\", \"message\": {\"role\": \"assistant\", \"content\": \"not public\", \"tool_calls\": [{\"id\": \"call-1\", \"type\": \"function\", \"function\": {\"name\": \"metta\", \"arguments\": \"{\\\"program\\\":\\\"((nop))\\\"}\", \"reasoning\": \"private\"}}]}}]}" "{\"choices\": [{\"finish_reason\": \"tool_calls\", \"message\": {\"role\": \"assistant\", \"content\": \"not public\", \"tool_calls\": [{\"id\": \"call-1\", \"type\": \"function\", \"function\": {\"name\": \"metta\", \"arguments\": \"{}\"}}]}}]}" "{\"choices\": [{\"finish_reason\": \"tool_calls\", \"message\": {\"role\": \"assistant\", \"content\": \"not public\", \"tool_calls\": [{\"id\": \"call-1\", \"type\": \"function\", \"function\": {\"name\": \"metta\", \"arguments\": \"{\\\"program\\\":3}\"}}]}}]}" "{\"choices\": [{\"finish_reason\": \"tool_calls\", \"message\": {\"role\": \"assistant\", \"content\": \"not public\", \"tool_calls\": [{\"id\": \"call-1\", \"type\": \"function\", \"function\": {\"name\": \"metta\", \"arguments\": \"{\\\"program\\\":\\\"((nop))\\\",\\\"program\\\":\\\"((shell wrong))\\\"}\"}}]}}]}" "{\"choices\": [{\"finish_reason\": \"tool_calls\", \"message\": {\"role\": \"assistant\", \"content\": \"not public\", \"tool_calls\": [{\"id\": \"call-1\", \"type\": \"function\", \"function\": {\"name\": \"metta\", \"arguments\": \"{\\\"program\\\":\\\"((nop))\\\"}\"}}, {\"id\": \"call-2\", \"type\": \"function\", \"function\": {\"name\": \"metta\", \"arguments\": \"{\\\"program\\\":\\\"((nop))\\\"}\"}}]}}]}"))
(= (cc:rejected) ("{\"choices\": [{\"finish_reason\": \"length\", \"message\": {\"role\": \"assistant\", \"content\": \"((nop))\"}}]}" "{\"choices\": [{\"finish_reason\": \"length\", \"message\": {\"role\": \"assistant\", \"content\": \"{\\\"commentary\\\": \\\"not accepted\\\", \\\"commands\\\": \\\"((nop))\\\"}\"}}]}" "{\"choices\": [{\"finish_reason\": \"refusal\", \"message\": {\"role\": \"assistant\", \"content\": \"((nop))\"}}]}" "{\"choices\": [{\"finish_reason\": \"refusal\", \"message\": {\"role\": \"assistant\", \"content\": \"{\\\"commentary\\\": \\\"not accepted\\\", \\\"commands\\\": \\\"((nop))\\\"}\"}}]}" "{\"choices\": [{\"finish_reason\": \"content_filter\", \"message\": {\"role\": \"assistant\", \"content\": \"((nop))\"}}]}" "{\"choices\": [{\"finish_reason\": \"content_filter\", \"message\": {\"role\": \"assistant\", \"content\": \"{\\\"commentary\\\": \\\"not accepted\\\", \\\"commands\\\": \\\"((nop))\\\"}\"}}]}" "{\"choices\": [{\"finish_reason\": \"tool_calls\", \"message\": {\"role\": \"assistant\", \"content\": \"((nop))\"}}]}" "{\"choices\": [{\"finish_reason\": \"tool_calls\", \"message\": {\"role\": \"assistant\", \"content\": \"{\\\"commentary\\\": \\\"not accepted\\\", \\\"commands\\\": \\\"((nop))\\\"}\"}}]}" "{\"choices\": [{\"finish_reason\": \"unknown\", \"message\": {\"role\": \"assistant\", \"content\": \"((nop))\"}}]}" "{\"choices\": [{\"finish_reason\": \"unknown\", \"message\": {\"role\": \"assistant\", \"content\": \"{\\\"commentary\\\": \\\"not accepted\\\", \\\"commands\\\": \\\"((nop))\\\"}\"}}]}" "{\"choices\": [{\"finish_reason\": \"stop\", \"message\": {\"role\": \"assistant\", \"content\": \"{\\\"commentary\\\": \\\"not accepted\\\", \\\"commands\\\": \\\"((nop))\\\"}\", \"refusal\": \"fixture refusal\"}}]}" "{\"choices\": [{\"finish_reason\": \"stop\", \"message\": {\"role\": \"assistant\", \"content\": \"{\\\"commentary\\\": \\\"not accepted\\\", \\\"commands\\\": \\\"((nop))\\\"}\", \"tool_calls\": [{\"id\": \"fixture\"}]}}]}" "{\"choices\": [{\"finish_reason\": \"stop\", \"message\": {\"role\": \"assistant\", \"content\": \"{\\\"commentary\\\": \\\"not accepted\\\", \\\"commands\\\": \\\"((nop))\\\"} trailing\"}}]}"))
(= (cc:fenced) "{\"choices\": [{\"finish_reason\": \"stop\", \"message\": {\"content\": \"```json\\n{\\\"commentary\\\": \\\"Checked the source.\\\", \\\"commands\\\": \\\"((nop))\\\"}\\n```\"}}]}")
(= (cc:malformed) "{\"choices\": [{\"finish_reason\": \"stop\", \"message\": {\"content\": \"{\\\"commentary\\\":\\\"hello\\\",\\\"commands\\\":\\\"((shell\"}}]}")
(= (cc:length) "{\"choices\": [{\"finish_reason\": \"length\", \"message\": {\"content\": \"{\\\"commentary\\\": \\\"unfinished\\\", \\\"commands\\\": \\\"((nop))\\\"}\"}}]}")

(= (cc:accepted? $decision $program) (case $decision (((CommentaryAcceptedV1 $p $publication) (== $p $program)) ($other False))))
(= (cc:rejected? $decision) (case $decision (((CommentaryRejectedV1 $code) True) ($other False))))
(= (cc:chat $content)
   (str:join "" ("{\"choices\":[{\"finish_reason\":\"stop\",\"message\":{\"content\":" (json:stringify-python (JsonString $content)) "}}]}")))
; Documents whose decision is not the one asked, or gives no answer.
(= (cc:not-rejected $documents)
   (filter-atom $documents $doc (not (== (collapse (cc:rejected? (commentary:classify $doc))) (True)))))

!(let* (($value (cc:value)) ($length (str:char-length $value))
        ($released (filter-atom (list:range 1 $length) $cut
                     (not (== (collapse (cc:rejected? (commentary:classify (cc:chat (str:char-slice $value 0 $cut))))) (True))))))
   (nt:require every-incomplete-prefix-is-rejected-and-the-whole-accepted
     (and (and (== $released ()) (> $length 50))
          (cc:accepted? (commentary:classify (cc:chat $value)) "((nop))"))))

(= (cc:duplicate-safe? $doc)
   (let $decision (commentary:classify $doc)
     (and (cc:rejected? $decision) (and (not (nt:contains (repr $decision) "((nop))")) (not (nt:contains (repr $decision) "shell"))))))
; Also a key repeated inside the envelope, or inside the tool's function.
(= (cc:inner-duplicates)
   ((cc:chat "{\"commentary\": \"a\", \"commentary\": \"b\", \"commands\": \"((nop))\"}")
    "{\"choices\":[{\"finish_reason\":\"tool_calls\",\"message\":{\"tool_calls\":[{\"id\":\"x\",\"type\":\"function\",\"function\":{\"name\":\"metta\",\"name\":\"metta\",\"arguments\":\"{\\\"program\\\":\\\"((nop))\\\"}\"}}]}}]}"))
!(let $documents (list:append (cc:duplicates) (cc:inner-duplicates))
   (nt:require a-duplicated-member-never-releases-a-command
     (and (== (size-atom $documents) 6)
          (== (filter-atom $documents $doc (not (== (collapse (cc:duplicate-safe? $doc)) (True)))) ()))))

(= (cc:refusal-read? $row)
   (let ($doc $truthy) $row
     (let $decision (commentary:classify $doc)
       (if $truthy (nt:contains (repr $decision) "refused-or-structured-output") (cc:accepted? $decision "((nop))")))))
!(nt:require a-refusal-counts-when-python-reads-it-as-true
   (and (== (size-atom (cc:refusals)) 10)
        (== (filter-atom (cc:refusals) $row (not (== (collapse (cc:refusal-read? $row)) (True)))) ())))

!(nt:require every-bad-tool-shape-duplicate-argument-or-second-call-is-rejected
   (and (== (size-atom (cc:tool-shapes)) 9) (== (cc:not-rejected (cc:tool-shapes)) ())))
!(nt:require cut-refused-filtered-unknown-mixed-or-trailing-replies-are-rejected
   (and (== (size-atom (cc:rejected)) 13) (== (cc:not-rejected (cc:rejected)) ())))
!(let $fenced (commentary:classify (cc:fenced))
   (nt:require a-fenced-envelope-is-accepted-with-its-note
     (and (cc:accepted? $fenced "((nop))") (nt:contains (repr $fenced) "Checked the source."))))
!(nt:require a-malformed-or-length-cut-envelope-is-rejected
   (and (cc:rejected? (commentary:classify (cc:malformed))) (cc:rejected? (commentary:classify (cc:length)))))

!(println! UNIT_COMMENTARY_CLASSIFY_OK)
