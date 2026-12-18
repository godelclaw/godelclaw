; Pictures (src/pictures_cetta.metta): read-file shows them, as they were when
; read; the older ones are let go in groups; one the provider refuses goes out.
!(import! &self ../native_test_support.metta)
!(import! &self ../../src/file_io.metta)
!(import! &self ../../src/pictures_cetta.metta)
!(import! &self ../../src/llm_accounting_cetta.metta)
!(import! &self (library json))

!(match &self (= (pictures:folder) $body) (remove-atom &self (= (pictures:folder) $body)))
(= (pictures:folder) (path:join (nt:required-env "HOME") "pictures"))
(= (pt:at $name) (path:join (nt:required-env "HOME") $name))
; The smallest PNG there is, and one that shows something else.
(= (pt:png) "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==")
(= (pt:other) "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA60e6kgAAAABJRU5ErkJggg==")
(= (pt:put $name $data)
   (let* (($file (fs:open-write (pt:at $name) ("create" "truncate") 384)) ($written (fs:write-all $file (binary:from-raw-bytes (binary:base64-decode $data)))) ($_ (fs:close $file))) $written))
!(tools:speak "deepseek:deepseek-flash")

!(nt:require read-file-shows-what-the-file-held-at-that-moment
   (let* (($_ (pt:put "board.png" (pt:png))) ($first (read-file (pt:at "board.png"))) ($_ (pt:put "board.png" (pt:other))) ($second (read-file (pt:at "board.png")))
          ($_ (pt:put "board.png" (pt:png))) ($again (read-file (pt:at "board.png"))))
     (and (== $first (str:join "" ("[picture " (str:byte-slice (str:sha256 (pt:png)) 0 16) " (png, 1 KB) from " (pt:at "board.png") "]")))
     (and (== $first $again) (and (!= $first $second)
          (== (pictures:data (str:byte-slice (str:sha256 (pt:other)) 0 16)) (pt:other)))))))
!(nt:require each-kind-of-picture-is-known-by-its-first-bytes
   (== (map-atom ((pt:png) "/9j/4AAQSkZJRgABAQ==" "R0lGODlhAQABAIAAAA==" "UklGRiQAAABXRUJQVlA4" "UklGRiQAAABXQVZFZm10" "JVBERi0xLjcKJeLjz9M=" "") $data (pictures:kind $data))
       ("png" "jpeg" "gif" "webp" "" "" "")))
!(nt:require any-other-file-is-read-as-text
   (let* (($_ (fs:write (pt:at "notes.txt") "no picture")))
     (and (== (read-file (pt:at "notes.txt")) "no picture") (nt:contains (read-file (pt:at "gone.png")) "read failed: no such file"))))
!(nt:require what-cannot-be-shown-says-why
   (let* (($_ (tools:speak "deepseek:deepseek-v4-pro")) ($blind (read-file (pt:at "board.png"))) ($_ (tools:speak "deepseek:deepseek-flash"))
          ($_ (pt:put "big.png" (str:concat (str:byte-slice (pt:png) 0 64) (str:join "" (list:repeat 1000 (str:join "" (list:repeat 10000 "A"))))))))
     (and (nt:contains $blind "the model you are running on cannot be shown one") (nt:contains (read-file (pt:at "big.png")) "is a picture of more than 7325 KB; make a smaller copy"))))
!(nt:require only-the-newest-files-stay
   (let* (($_ (map-atom (list:range 1 70) $n (pictures:keep (str:join "" ((pt:png) (repr $n)))))) ($last (str:byte-slice (str:sha256 (str:join "" ((pt:png) "69"))) 0 16)))
     (and (== (size-atom (fs:entries (pictures:folder))) 60) (and (fs:exists (pictures:file $last)) (not (fs:exists (pictures:file (str:byte-slice (str:sha256 (pt:png)) 0 16))))))))

; ------------------------------------------------------------- what goes out
(= (pt:line) (str:join "" ("[result, 2026-12-18 17:40]\n" (read-file (pt:at "board.png")) "\n\n[now]\nFriday.")))
(= (pt:shown $body $protocol) (pictures:shown (preq:parse $body) $protocol))
(= (pt:json $text) (json-stringify (JsonString $text)))
(= (pt:same? $made $expected) (== (preq:render $made) (preq:render (preq:parse (str:join "" $expected)))))
!(nt:require each-provider-gets-the-picture-in-the-result-of-the-tool
   (let* (($line (pt:json (pt:line))) ($url (str:concat "data:image/png;base64," (pt:png)))
          ($chat (pt:shown (str:join "" ("{\"messages\":[{\"role\":\"user\",\"content\":" $line "},{\"role\":\"tool\",\"tool_call_id\":\"a\",\"content\":" $line "}]}")) "chat-completions"))
          ($responses (pt:shown (str:join "" ("{\"input\":[{\"type\":\"function_call_output\",\"call_id\":\"a\",\"output\":" $line "}]}")) "responses"))
          ($claude (pt:shown (str:join "" ("{\"messages\":[{\"role\":\"user\",\"content\":[{\"type\":\"tool_result\",\"tool_use_id\":\"a\",\"content\":" $line "},{\"type\":\"text\",\"text\":\"[now]\\nFriday.\"}]}]}")) "anthropic")))
     (and (pt:same? $chat ("{\"messages\":[{\"role\":\"user\",\"content\":" $line "},{\"role\":\"tool\",\"tool_call_id\":\"a\",\"content\":[{\"type\":\"text\",\"text\":" $line "},{\"type\":\"image_url\",\"image_url\":{\"url\":\"" $url "\"}}]}]}"))
     (and (pt:same? $responses ("{\"input\":[{\"type\":\"function_call_output\",\"call_id\":\"a\",\"output\":[{\"type\":\"input_text\",\"text\":" $line "},{\"type\":\"input_image\",\"image_url\":\"" $url "\"}]}]}"))
          (pt:same? $claude ("{\"messages\":[{\"role\":\"user\",\"content\":[{\"type\":\"tool_result\",\"tool_use_id\":\"a\",\"content\":[{\"type\":\"text\",\"text\":" $line "},{\"type\":\"image\",\"source\":{\"type\":\"base64\",\"media_type\":\"image/png\",\"data\":\"" (pt:png) "\"}}]},{\"type\":\"text\",\"text\":\"[now]\\nFriday.\"}]}]}"))))))
!(nt:require only-the-line-of-a-result-names-a-picture
   (== (map-atom ("[result]\n[picture 0123456789abcdef (png, 1 KB) from a]" "[result 2 of 3: read-file, 2026-12-18 17:40]\n[picture 0123456789abcdef (png, 1 KB) from a]"
                  "[result]\nI read: [picture 0123456789abcdef (png, 1 KB) from a]" "[picture 0123456789abcdef (png, 1 KB) from a]" "[result]\n") $text (pictures:named $text))
       ("0123456789abcdef" "0123456789abcdef" "" "" "")))

; ------------------------------------------------------- the older ones are let go
!(nt:require pictures-leave-in-groups-of-seven-and-sooner-when-they-are-large
   (and (== (map-atom (1 7 13 14 15 20 21 22 70) $n (pictures:left (list:repeat $n 1000))) (0 0 0 0 7 7 7 14 56))
        (== (map-atom (2 3 4 5) $n (pictures:left (list:repeat $n 5000000))) (0 0 0 2))))
!(nt:require at-most-fourteen-are-in-view (== (max-atom (map-atom (list:range 1 100) $n (- $n (pictures:left (list:repeat $n 1000))))) 14))
(= (pt:one $name) (str:join "" ("{\"role\":\"tool\",\"tool_call_id\":\"a\",\"content\":" (pt:json (str:join "" ("[result]\n[picture " $name " (png, 1 KB) from a]"))) "}")))
(= (pt:sent $names)
   (preq:items (pt:shown (str:join "" ("{\"messages\":[" (str:join "," (map-atom $names $name (pt:one $name))) "]}")) "chat-completions") "messages"))
(= (pt:says $message) (case (preq:field $message "content") (((JsonArray $parts) picture) ((JsonString $text) (last (str:split "\n" $text))))))
!(nt:require what-was-let-go-stays-so-and-keeps-its-line
   (let* (($name (pictures:keep (pt:png))) ($many (pt:sent (list:repeat 15 $name))) ($more (pt:sent (list:repeat 20 $name))))
     (and (== (map-atom $many $message (pt:says $message))
              (append (list:repeat 7 "(This picture is no longer shown; read the file again if you need it.)") (list:repeat 8 picture)))
          (== (list:take 15 $more) $many))))

!(nt:require a-model-that-cannot-see-gets-the-line-and-the-picture-waits
   (let* (($name (pictures:keep (pt:png))) ($_ (tools:speak "deepseek:deepseek-v4-pro")) ($blind (pt:sent ($name))) ($refused (pictures:refused "")) ($_ (tools:speak "deepseek:deepseek-flash")))
     (and (not $refused) (and (== (map-atom $blind $message (preq:field $message "content")) ((JsonString (str:join "" ("[result]\n[picture " $name " (png, 1 KB) from a]")))))
          (== (map-atom (pt:sent ($name)) $message (pt:says $message)) (picture))))))

; --------------------------------------------------------- refused by a provider
!(nt:require a-refused-picture-goes-out-and-those-answered-for-stay
   (let* (($good (pictures:keep (pt:png))) ($bad (pictures:keep (pt:other))) ($_ (pt:sent ($good))) ($_ (pictures:answered))
          ($_ (pt:sent ($good $bad))) ($taken (pictures:refused "It is corrupted.")) ($then (pt:sent ($good $bad))) ($again (pictures:refused "Once more.")) ($still (pt:sent ($good $bad))))
     (and (== ($taken $again) (True False)) (and (== $then $still)
          (== (map-atom $then $message (pt:says $message)) (picture "(Not shown: the provider refused the request with this picture in it. It is corrupted.)"))))))
; What a failed call leads to: the seconds to wait, whether a correction is
; waited for, and whether the picture is still shown.
!(match &self (= (health:path) $body) (remove-atom &self (= (health:path) $body)))
(= (health:path) (pt:at "health.json"))
(= (pt:after $status $said $names)
   (let* (($_ (if (fs:exists (health:path)) (fs:remove (health:path)) True)) ($_ (pt:sent $names)) ($now (system:wall-time))
          ($_ (account:settle "command" "turn" (CallFailureV1 "failed" "RuntimeError" $status False -1) (CallStated "invalid_request_error" $said) ""))
          ($record (health:read)))
     ((math:round (- (sf:get $record "retry_at" 0) $now)) (gate:holds? $record) (pt:says (last (pt:sent $names))))))
!(nt:require the-request-goes-out-again-at-once-without-the-picture
   (let* (($bad (pictures:keep (pt:other))) ($first (pt:after 400 "invalid image" ($bad))) ($second (pt:after 400 "invalid image" ($bad))))
     (and (and (== (index-atom $first 0) 0) (and (== (index-atom $first 1) False) (!= (index-atom $first 2) picture)))
          (== (index-atom $second 1) True))))
!(nt:require no-other-failure-takes-a-picture-out
   (let $name (pictures:keep (pt:other))
     (== (map-atom ((500 "") (429 "") (401 "") (0 "") (400 "prompt is too long")) $failure (index-atom (pt:after (index-atom $failure 0) (index-atom $failure 1) ($name)) 2))
         (picture picture picture picture picture))))
!(nt:require another-model-decides-anew
   (let* (($good (pictures:keep (pt:png))) ($_ (pt:sent ($good))) ($_ (pictures:answered)) ($_ (tools:speak "kimi:k3.1-pro")) ($_ (pt:sent ($good))) ($taken (pictures:refused ""))
          ($_ (tools:speak "deepseek:deepseek-flash")))
     $taken))
!(nt:require a-picture-read-again-is-shown-again
   (let* (($bad (pictures:keep (pt:other))) ($_ (pt:sent ($bad))) ($_ (pictures:refused "")) ($_ (pictures:keep (pt:other)))) (== (map-atom (pt:sent ($bad)) $message (pt:says $message)) (picture))))
!(nt:require without-a-picture-a-refusal-is-the-requests-own (let $_ (pt:sent ()) (not (pictures:refused ""))))
!(let* (($_ (tools:speak "")) ($_ (nt:all-ran 17))) (println! UNIT_PICTURES_OK))
