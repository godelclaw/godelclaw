; A conversation is read once more before the provider forgets it, as long as
; that pays (src/cache_warmth_cetta.metta).
!(import! &self ../native_test_support.metta)
!(import! &self ../../src/cache_warmth_cetta.metta)
!(import! &self (library json))

!(bind! &cw-now (new-state 1000))
!(bind! &cw-read (new-state ()))
!(bind! &cw-answer (new-state (http:response 200 "{\"model\":\"claude-opus-5-5\",\"content\":[],\"usage\":{\"input_tokens\":2,\"cache_creation_input_tokens\":0,\"cache_read_input_tokens\":500000,\"output_tokens\":0}}")))
!(match &self (= (system:wall-time) $body) (remove-atom &self (= (system:wall-time) $body)))
(= (system:wall-time) (get-state &cw-now))
!(match &self (= (warm:read $u $h $b) $body) (remove-atom &self (= (warm:read $u $h $b) $body)))
!(bind! &cw-headers (new-state ()))
(= (warm:read $url $headers $body) (let* (($_ (change-state! &cw-read (append (get-state &cw-read) (($url $body))))) ($_ (change-state! &cw-headers $headers))) (get-state &cw-answer)))
!(match &self (= (warm:file) $body) (remove-atom &self (= (warm:file) $body)))
!(bind! &cw-file (new-state (path:join (nt:required-env "HOME") "conversation-warmth.json")))
(= (warm:file) (get-state &cw-file))
; The process after this one, which has the file alone.
(= (cw:anew) (let* (($_ (change-state! &warm-written none)) ($_ (change-state! &warm unread))) anew))
!(match &self (= (effects:usage-path) $body) (remove-atom &self (= (effects:usage-path) $body)))
(= (effects:usage-path) (path:join (nt:required-env "HOME") "usage.jsonl"))
(= (cw:at $time) (let $_ (change-state! &cw-now $time) (warm:keep "claude-opus-5-5")))
; A turn's request for this conversation, and its answer.
(= (cw:asks $ttl) (warm:sent "claude-opus-5-5" "anthropic" "turn" $ttl "u" "h" (cw:body)))
(= (cw:turn) (let $_ (cw:asks "1h") (warm:answered)))
(= (cw:times) (size-atom (get-state &cw-read)))
(= (cw:body) "{\"model\": \"claude-opus-5-5\", \"max_tokens\": 128000, \"stream\": true, \"thinking\": {\"type\": \"adaptive\"}, \"messages\": [{\"role\": \"user\", \"content\": [{\"type\": \"text\", \"text\": \"hello\", \"cache_control\": {\"type\": \"ephemeral\", \"ttl\": \"1h\"}}]}]}")

!(nt:require only-a-conversation-kept-for-an-hour-is-read-again
   (let* (($_ (warm:sent "claude-opus-5-5" "anthropic" "compaction" "1h" "u" "h" (cw:body))) ($_ (warm:answered)) ($summary (get-state &warm))
          ($_ (cw:asks "5m")) ($_ (warm:answered)) ($minutes (get-state &warm)))
     (and (and (== $summary none) (== $minutes none)) (== (warm:cap 9000) 9000))))
!(nt:require nor-is-one-that-was-never-answered
   (let $_ (cw:asks "1h") (and (== (get-state &warm) none) (== (warm:cap 9000) 9000))))
!(nt:require a-turn-with-another-provider-lets-it-go
   (let* (($_ (cw:turn)) ($kept (get-state &warm)) ($_ (warm:sent "deepseek:deepseek-flash" "chat-completions" "turn" "1h" "v" "h" "{}")) ($_ (warm:answered)))
     (and (!= $kept none) (== (get-state &warm) none))))
!(nt:require so-does-another-model-chosen-meanwhile
   (let* (($_ (cw:turn)) ($_ (change-state! &cw-now 4310)) ($_ (warm:keep "deepseek:deepseek-flash")) ($left (get-state &warm)) ($_ (change-state! &cw-now 1000)))
     (and (== $left none) (== (cw:times) 0))))
!(nt:require the-wait-ends-where-the-next-reading-is-due
   (let $_ (cw:turn)
     (and (== (warm:cap 60) 60) (== (warm:cap 9000) 3300))))
!(nt:require nothing-is-read-before-that (let $_ (cw:at 4299) (== (cw:times) 0)))
!(nt:require then-the-same-request-is-read-asking-for-no-answer
   (let* (($_ (cw:at 4310)) ((($url $body)) (get-state &cw-read)) ($was (json-parse (cw:body))) ($is (json-parse $body)))
     (and (== $url "u")
     (and (== (json-object-get $is "max_tokens") (JsonNumber "0"))
     (and (== (json-object-get $is "stream") JsonNull)
     (and (== (json-object-get $is "messages") (json-object-get $was "messages")) (== (json-object-get $is "thinking") (json-object-get $was "thinking"))))))))
!(nt:require the-hour-begins-again-and-the-cost-is-recorded
   (let* (($_ (cw:at 4400)) ($line (json-parse (str:trim (fs:read-text (effects:usage-path))))))
     (and (== (cw:times) 1) (and (== (warm:cap 9000) 3210)
     (and (== (json-object-get $line "purpose") (JsonString "keep-warm"))
     (and (== (json-object-get $line "cached_tokens") (JsonNumber "500000")) (== (json-object-get $line "input_tokens") (JsonNumber "500002"))))))))
!(nt:require a-reading-that-comes-too-late-is-not-made (let $_ (cw:at 9000) (and (== (cw:times) 1) (== (get-state &warm) none))))
(= (cw:rest $left $time) (if (== $left 0) (cw:times) (let $_ (cw:at $time) (cw:rest (- $left 1) (+ $time 3300)))))
!(nt:require it-ends-when-the-readings-have-cost-what-reading-anew-costs
   (let* (($_ (change-state! &cw-read ())) ($_ (change-state! &cw-now 0)) ($_ (cw:turn)) ($made (cw:rest 60 3300)))
     (and (== $made 40) (== (get-state &warm) none))))
!(nt:require a-provider-that-refuses-is-not-asked-again
   (let* (($_ (change-state! &cw-read ())) ($_ (change-state! &cw-now 0)) ($_ (change-state! &cw-answer (http:response 529 "overloaded"))) ($_ (cw:turn)))
     (== (cw:rest 3 3300) 1)))
; A program started anew during a rest goes on with it, at the same time.
(= (cw:headers) ((http:header "anthropic-version" "2023-06-01") (http:credential "OBSERVE_ANTHROPIC")))
!(nt:require a-rest-outlasts-the-process
   (let* (($_ (change-state! &cw-read ())) ($_ (change-state! &cw-now 1000)) ($_ (change-state! &cw-answer (http:response 200 "{\"model\":\"m\",\"usage\":{\"input_tokens\":2,\"output_tokens\":0}}")))
          ($_ (warm:sent "claude-opus-5-5" "anthropic" "turn" "1h" "u" (cw:headers) (cw:body))) ($_ (warm:answered)) ($_ (warm:cap 9000))
          ($_ (cw:anew)) ($_ (change-state! &cw-now 2000)) ($wait (warm:cap 9000)) ($_ (cw:at 4290)) ($before (cw:times)) ($_ (cw:at 4310)) ((($url $body)) (get-state &cw-read)))
     (and (== ($wait $before) (2300 0))
     (and (== (json-object-get (json-parse $body) "messages") (json-object-get (json-parse (cw:body)) "messages"))
          (== (get-state &cw-headers) (cw:headers))))))
!(nt:require and-the-reading-before-counts-in-it
   (let* (($_ (warm:cap 9000)) ($_ (cw:anew)) ($_ (change-state! &cw-now 5000)) ((WarmV1 $model $url $headers $body $at $times) (warm:now))) (== ($at $times) (4310 1))))
!(nt:require a-short-wait-writes-nothing
   (let* (($_ (change-state! &cw-now 6000)) ($_ (cw:turn)) ($_ (warm:cap 10)) ($_ (cw:anew)) ((WarmV1 $model $url $headers $body $at $times) (warm:now))) (== $at 4310)))
!(nt:require without-a-file-there-is-nothing-to-keep
   (let* (($_ (fs:remove (warm:file))) ($_ (cw:anew))) (and (== (warm:now) none) (== (warm:cap 9000) 9000))))
; A reminder that could not be written is written with the next rest.
!(nt:require what-could-not-be-written-is-written-with-the-next-rest
   (let* (($good (get-state &cw-file)) ($_ (fs:write (path:join (nt:required-env "HOME") "in-the-way") "a file")) ($_ (change-state! &cw-file (path:join (nt:required-env "HOME") "in-the-way/warmth.json")))
          ($_ (change-state! &cw-now 7000)) ($_ (cw:turn)) ($_ (warm:cap 9000)) ($_ (change-state! &cw-file $good)) ($before (fs:exists $good))
          ($_ (warm:cap 9000)) ($_ (cw:anew)) ($entry (warm:now)))
     (and (== $before False) (case $entry (((WarmV1 $model $url $headers $body $at $times) (== $at 7000)) ($none False))))))
; One that was let go is taken out of the file too, so that no later process
; goes on with it.
!(nt:require what-was-let-go-does-not-come-back
   (let* (($_ (warm:sent "deepseek:deepseek-flash" "chat-completions" "turn" "5m" "v" "h" "{}")) ($_ (warm:answered)) ($_ (warm:cap 9000)) ($_ (cw:anew)))
     (and (== (warm:now) none) (not (fs:exists (warm:file))))))
!(let $_ (nt:all-ran 17) (println! UNIT_CACHE_WARMTH_OK))
