; Pictures. (read-file "board.png") shows the picture: it is kept under the
; fingerprint of what it shows, since the file may hold another one a moment
; later, and the answer is a line that names it. Where that line stands in the
; conversation, the request carries the picture itself.
;
; A request carries the newest pictures only. They leave in groups, of seven or
; of eight million characters, and what has left stays away: so what a provider
; has read of the conversation changes once in a group, not with every picture.
; At most fourteen are in view; with more, providers allow only smaller ones.
;
; A picture no request with it was ever answered for is taken out when its
; request is refused, and the line says so: a broken one cannot stand in the
; way of every request after it.
!(import! &self (library binary))
!(import! &self (library fs))
!(import! &self (library list))
!(import! &self (library path))
!(import! &self (library re))
!(import! &self (library str))
!(import! &self (library system))
!(import! &self ./src/provider_request_cetta.metta)
!(import! &self ./src/tool_turns_cetta.metta)

(= (pictures:folder)
   (let $health (system:getenv-or-default "METTACLAW_COGNITIVE_HEALTH_PATH" "")
     (if (== $health "") "memory/pictures" (path:join (path:dirname $health) "pictures"))))
(= (pictures:file $name) (path:join (pictures:folder) (str:concat $name ".base64")))
; What the provider said when it refused the picture; the picture is then gone.
(= (pictures:refusal $name) (path:join (pictures:folder) (str:concat $name ".refused")))
; The strictest provider's limit for one picture, in characters as it is sent.
(= (pictures:largest) 10000000)
(= (pictures:group-count) 7)
(= (pictures:group-size) 8000000)
(= (pictures:files-kept) 60)

; ------------------------------------------------------------ reading a file
; The line for the picture at PATH, which the agent calls GIVEN, or "" when the
; file is none.
(= (pictures:read $given $path)
   (let $kind (pictures:kind (pictures:encoded $path 12))
     (if (== $kind "") ""
       (if (not (pictures:seen?)) (str:join "" ("read failed: " $given " is a picture, and the model you are running on cannot be shown one"))
         (let* (($data (pictures:encoded $path (pictures:largest))) ($size (str:byte-length $data)))
           (if (> $size (pictures:largest))
             (str:join "" ("read failed: " $given " is a picture of more than " (pictures:weight (pictures:largest)) "; make a smaller copy and read that"))
             (let $name (pictures:keep $data)
               (str:join "" ("[picture " $name " (" $kind ", " (pictures:weight $size) ") from " $given "]")))))))))
; The first COUNT bytes of a file, as they are sent.
(= (pictures:encoded $path $count)
   (case (catch (fs:open-read $path))
     (((NativeHandle $type $id)
       (let* (($file (NativeHandle $type $id)) ($read (fs:read-chunk $file $count)) ($_ (fs:close $file)))
         (case $read (((fs:chunk $bytes $offset) (binary:base64-encode (binary:raw-bytes $bytes))) ($none "")))))
      ($none ""))))
(= (pictures:kind $data)
   (if (str:starts-with $data "iVBORw0KGgo") "png"
     (if (str:starts-with $data "/9j/") "jpeg"
       (if (str:starts-with $data "R0lGOD") "gif"
         (if (and (str:starts-with $data "UklGR") (== (str:byte-slice $data 12 16) "RUJQ")) "webp" "")))))
(= (pictures:weight $size) (str:join "" ((repr (math:ceil (/ (* $size 3) 4096))) " KB")))
; Whether the model of this turn can be shown a picture.
(= (pictures:seen?) (and (tools:on?) (not (str:starts-with (get-state &tools-model) "deepseek:deepseek-v4"))))
(= (pictures:keep $data)
   (let* (($name (str:byte-slice (str:sha256 $data) 0 16)) ($_ (fs:make-directories (pictures:folder) 448))
          ($_ (fs:write (pictures:file $name) $data)) ($_ (pictures:remove (pictures:refusal $name))) ($_ (pictures:tidy)))
     $name))
(= (pictures:remove $file) (if (fs:exists $file) (fs:remove $file) True))
; Only the newest files stay.
(= (pictures:tidy)
   (let* (($files (map-atom (fs:entries (pictures:folder)) $name (path:join (pictures:folder) $name)))
          ($spare (- (size-atom $files) (pictures:files-kept))))
     (if (<= $spare 0) True
       (let $oldest (list:take $spare (sort (map-atom $files $file ((pictures:written-at $file) $file))))
         (map-atom $oldest $one (fs:remove (index-atom $one 1)))))))

(= (pictures:written-at $file)
   (case (catch (fs:metadata $file follow-modified)) (((fs:info $kind $size $identity (fs:modified $s $ns)) (+ (* $s 1000000000) $ns)) ($gone 0))))

; -------------------------------------------------------------- what goes out
!(bind! &pictures-line (new-state (re:compile "^\\[result[^\\]\\n]*\\]\\n\\[picture ([0-9a-f]{16}) ")))
; The pictures of the last request, and of the last one that was answered, with
; the model that answered.
!(bind! &pictures-sent (new-state ()))
!(bind! &pictures-answered (new-state (AnsweredV1 "" ())))

; The picture a tool's result TEXT is, by name, or "".
(= (pictures:named $text)
   (let $head (str:char-slice $text 0 (min 160 (str:char-length $text)))
     (case (re:captures (get-state &pictures-line) $head)
       ((re:no-match "") ($found (re:group-text $found $head 1))))))
; The result of a tool stands in a field of its message, by protocol.
(= (pictures:field $message $protocol)
   (if (== $protocol "responses") (if (== (preq:field $message "type") (preq:string "function_call_output")) "output" "")
     (if (== $protocol "anthropic") (if (== (preq:field $message "type") (preq:string "tool_result")) "content" "")
       (if (== (preq:field $message "role") (preq:string "tool")) "content" ""))))
(= (pictures:of $message $protocol)
   (let $field (pictures:field $message $protocol)
     (if (== $field "") "" (case (preq:field $message $field) (((JsonString $text) (pictures:named $text)) ($blocks ""))))))

!(bind! &pictures-named (new-state (GrownV1 () ())))
(= (pictures:names $results $protocol) (filter-atom (map-atom $results $one (pictures:of $one $protocol)) $name (!= $name "")))

; How many of the first pictures are no longer shown: all groups but two.
(= (pictures:left $sizes) (pictures:groups $sizes 0 0 ()))
(= (pictures:groups $sizes $count $size $groups)
   (if (== $sizes ()) (let $all (if (== $count 0) $groups (cons-atom $count $groups)) (foldl-atom (list:drop 2 $all) 0 $sum $one (+ $sum $one)))
     (let* (($next (+ $count 1)) ($with (+ $size (car-atom $sizes))))
       (if (or (>= $next (pictures:group-count)) (>= $with (pictures:group-size)))
         (pictures:groups (cdr-atom $sizes) 0 0 (cons-atom $next $groups))
         (pictures:groups (cdr-atom $sizes) $next $with $groups)))))
(= (pictures:size $name) (case (catch (fs:metadata (pictures:file $name) follow)) (((fs:info regular $size $identity) $size) ($none 0))))

; The request BODY with its pictures in place. A model that cannot be shown one
; gets their lines.
(= (pictures:shown $body $protocol)
   (let* (($key (if (== $protocol "responses") "input" "messages")) ($messages (preq:items $body $key))
          ($results (if (== $protocol "anthropic") (pictures:blocks $messages) $messages))
          ($names (preq:grown &pictures-named $results (|-> ($some) (pictures:names $some $protocol)) append))
          ($left (pictures:left (map-atom $names $name (pictures:size $name))))
          ($_ (change-state! &pictures-sent (filter-atom (list:drop $left $names) $name (> (pictures:size $name) 0)))))
     (if (or (== $names ()) (not (pictures:seen?))) (let $_ (change-state! &pictures-sent ()) $body)
       (let (PicturesV1 $shown $count) (pictures:over $messages $protocol $left 0 ())
         (preq:put $body $key (preq:array $shown))))))
(= (pictures:blocks $turns)
   (if (== $turns ()) () (append (preq:items (car-atom $turns) "content") (pictures:blocks (cdr-atom $turns)))))
(= (pictures:over $items $protocol $left $count $done)
   (if (== $items ()) (PicturesV1 (list:reverse $done) $count)
     (let* (($item (car-atom $items)) ((PicturesV1 $new $next) (pictures:in $item $protocol $left $count)))
       (pictures:over (cdr-atom $items) $protocol $left $next (cons-atom $new $done)))))
(= (pictures:in $item $protocol $left $count)
   (if (and (== $protocol "anthropic") (== (preq:field $item "role") (preq:string "user")))
     (let (PicturesV1 $blocks $next) (pictures:over (preq:items $item "content") $protocol $left $count ())
       (PicturesV1 (preq:put $item "content" (preq:array $blocks)) $next))
     (let $name (pictures:of $item $protocol)
       (if (== $name "") (PicturesV1 $item $count)
         (let* (($field (pictures:field $item $protocol)) ((JsonString $text) (preq:field $item $field))
                ($data (if (< $count $left) (PictureGoneV1) (pictures:data $name))))
           (PicturesV1 (preq:put $item $field (pictures:content $text $data $protocol)) (+ $count 1)))))))
(= (pictures:data $name)
   (if (fs:exists (pictures:file $name)) (fs:read-text (pictures:file $name))
     (if (fs:exists (pictures:refusal $name)) (PictureRefusedV1 (fs:read-text (pictures:refusal $name))) (PictureGoneV1))))
(= (pictures:content $text $data $protocol)
   (case $data
     (((PictureGoneV1) (preq:string (str:concat $text "\n(This picture is no longer shown; read the file again if you need it.)")))
      ((PictureRefusedV1 $said) (preq:string (str:join "" ($text "\n(Not shown: the provider refused the request with this picture in it. " $said ")"))))
      ($picture (pictures:both $text (str:concat "image/" (pictures:kind $data)) $data $protocol)))))
(= (pictures:both $text $type $data $protocol)
   (let $url (str:join "" ("data:" $type ";base64," $data))
     (preq:array (case $protocol
       (("anthropic"
          ((preq:object ((preq:pair "type" (preq:string "text")) (preq:pair "text" (preq:string $text))))
           (preq:object ((preq:pair "type" (preq:string "image"))
             (preq:pair "source" (preq:object ((preq:pair "type" (preq:string "base64")) (preq:pair "media_type" (preq:string $type)) (preq:pair "data" (preq:string $data)))))))))
        ("responses"
          ((preq:object ((preq:pair "type" (preq:string "input_text")) (preq:pair "text" (preq:string $text))))
           (preq:object ((preq:pair "type" (preq:string "input_image")) (preq:pair "image_url" (preq:string $url))))))
        ($chat
          ((preq:object ((preq:pair "type" (preq:string "text")) (preq:pair "text" (preq:string $text))))
           (preq:object ((preq:pair "type" (preq:string "image_url")) (preq:pair "image_url" (preq:object ((preq:pair "url" (preq:string $url))))))))))))))

; ---------------------------------------------------------- answered or refused
(= (pictures:answered) (change-state! &pictures-answered (AnsweredV1 (get-state &tools-model) (get-state &pictures-sent))))
; The last request was refused, with the words SAID: whether pictures were in it
; that this model has never answered for. They are taken out, and the next
; request goes without.
(= (pictures:refused $said)
   (let* (((AnsweredV1 $model $known) (get-state &pictures-answered)) ($before (if (== $model (get-state &tools-model)) $known ()))
          ($new (filter-atom (get-state &pictures-sent) $name (not (is-alpha-member $name $before)))))
     (if (== $new ()) False
       (let $_ (map-atom $new $name (pictures:take-out $name $said)) True))))
(= (pictures:take-out $name $said) (let $_ (fs:write (pictures:refusal $name) $said) (pictures:remove (pictures:file $name))))
