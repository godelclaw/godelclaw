; Port of upstream Omega's proxy/auth_state.py (88c84bee21): who owns each channel, and which
; groups are open, for agents that must not see the secret.  It runs beside nginx, which alone
; reaches its Unix socket, and takes a Telegram user's word only when the bot received it too.
!(import! &self (library str))
!(import! &self (library list))
!(import! &self (library fs))
!(import! &self (library path))
!(import! &self (library crypto))
!(import! &self (library host_io))
!(import! &self (library system))
!(import! &self py.metta)
!(import! &self pyclass.metta)
!(import! &self urllib.metta)

!(py.globals! "auth_state" ((DIRECTORY "/var/lib/omega-state/channel") (SOCKET "/opt/nginx/auth-state.sock") (API "https://api.telegram.org") (secret "")))
(= (auth_state.read_map $path)
   (let $text (py.read-text $path)
     (if (py.raised? $text) (if (py.exc-is $text "FileNotFoundError") (Dict ()) $text) (py.json-loads $text))))
; A map is whole on the disk before it takes the old one's place, and only its owner reads it.
(= (auth_state.write_map $path $records)
   (let* (($temporary (str:concat (str:char-slice $path 0 (- (str:char-length $path) 5)) ".tmp"))
          ($writer (fs:open-write $temporary ("create" "truncate") 384)))
     (if (py.fs-failed? $writer) (py.oserror $writer $temporary)
       (let* (($written (fs:write-all $writer (py.json-dumps-ascii $records))) ($synced (fs:sync $writer)) ($_ (fs:close $writer))
              ($moved (if (py.fs-failed? $written) $written (if (py.fs-failed? $synced) $synced (fs:rename $temporary $path)))))
         (if (py.fs-failed? $moved) (py.oserror-unnamed $moved) None)))))
(= (auth_state.field $data $key)
   (let $value (py.dict-get $data $key None)
     (if (if (== (py.type-name $value) "str") (!= (py.strip $value) "") False) (py.strip $value) (py.raise "ValueError" $key))))

; ---------------------------------------------------------------- what the bot received
; The answers hold no token, and neither does any error.
(= (auth_state.telegram_api $method)
   (let $token (system:getenv-or-default "TG_BOT_TOKEN" "")
     (if (== $token "") (py.raise "ValueError" "Telegram bot is not configured")
       (let* (($text (urllib.urlopen "GET" (str:join "" ((py.global "auth_state" API) "/bot" $token "/" $method)) () "" 3))
              ($payload (if (py.raised? $text) $text (py.json-loads $text))) ($ok (if (py.raised? $payload) $payload (py.get $payload "ok" None))))
         (if (py.raised? $ok) $ok
           (if (py.truthy $ok) (py.item $payload "result") (py.raise "OSError" "Telegram verification unavailable")))))))
(= (auth_state.bot_username)
   (let* (($me (auth_state.telegram_api "getMe")) ($name (if (py.raised? $me) $me (py.item $me "username")))) (if (py.raised? $name) $name (str:python-lower $name))))
; Whether the update that a request speaks of waits in the bot's queue, and says the same.  The
; agent has not acknowledged its batch yet, and reading it here moves nothing.
(= (auth_state.telegram_confirms $route $owner $target $secret $update_id $last_id)
   (if (if (== $route "/auth/bind") False (!= (py.type-name $update_id) "int")) False
     (let $pending (auth_state.telegram_api "getUpdates")
       (if (py.raised? $pending) $pending
         (auth_state.confirmed (if (== $route "/auth/bind") $pending (auth_state.since $pending $pending $update_id $last_id)) $route $owner $target $secret)))))
; The updates come in the order they were sent: those before the last one applied are past.
(= (auth_state.since $left $all $update_id $last_id)
   (let $rest (auth_state.from $left $last_id)
     (filter-atom (if (== $rest ()) $all $rest) $update (== (py.item $update "update_id") $update_id))))
(= (auth_state.from $updates $id)
   (if (== $updates ()) () (if (== (py.item (car-atom $updates) "update_id") $id) $updates (auth_state.from (cdr-atom $updates) $id))))
(= (auth_state.confirmed $updates $route $owner $target $secret)
   (if (== $updates ()) False
     (let $said (auth_state.says (car-atom $updates) $route $owner $target $secret)
       (if (== $said None) (auth_state.confirmed (cdr-atom $updates) $route $owner $target $secret) $said))))
(= (auth_state.part $x $name) (let $part (py.get $x $name None) (if (py.truthy $part) $part None)))
; True or False for an update about the target, or None.
(= (auth_state.says $update $route $owner $target $secret)
   (let* (($new (auth_state.part $update "message")) ($edited (if (== $new None) (auth_state.part $update "edited_message") $new)) ($msg (if (== $edited None) (Dict ()) $edited))
          ($parts (py.split (py.strip (py.get $msg "text" "")) 1)))
     (if (or (!= (py.str (py.get (py.get $msg "from" (Dict ())) "id" "")) $owner) (== $parts ())) None
       (let* (($words (str:split "@" (str:python-lower (car-atom $parts)))) ($command (car-atom $words)) ($marked (!= (cdr-atom $words) ()))
              ($username (str:join "@" (cdr-atom $words))) ($chat (py.item $msg "chat")) ($type (if (py.raised? $chat) $chat (py.item $chat "type")))
              ($argument (if (== (cdr-atom $parts) ()) None (car-atom (cdr-atom $parts)))))
         (if (py.raised? $type) $type
           (if (== $route "/auth/bind")
               (if (and (and (== $type "private") (== (py.str (py.item $chat "id")) $owner)) (and (not $marked) (and (py.in $command ("auth" "/auth")) (!= $argument None))))
                   (if (crypto:compare-digest $argument $secret) True None) None)
               (auth_state.group-says $route $target $type $chat $command $argument $marked $username)))))))
(= (auth_state.group-says $route $target $type $chat $command $argument $marked $username)
   (let* (($action (if (py.in $command ("/bind" "/authorize_group")) "/auth/group/authorize" (if (py.in $command ("/unbind" "/unauthorize_group")) "/auth/group/revoke" None)))
          ($group (if (== $type "private") (if (== $action "/auth/group/revoke") $argument None) (if (py.in $type ("group" "supergroup")) (py.str (py.item $chat "id")) None))))
     (if (or (== $action None) (or (== $group None) (!= $group $target))) None
       (if (not $marked) (== $action $route)
         (let $name (auth_state.bot_username) (if (py.raised? $name) $name (if (== $username $name) (== $action $route) None)))))))

; ---------------------------------------------------------------- the requests
; One at a time, also with another such server on the same folder.
(= (auth_state.handle $directory $route $data $token $secret)
   (let $channel (auth_state.field $data "channel_identifier")
     (if (py.raised? $channel) $channel
       (let $lock (fs:open-write (path:join $directory ".lock") ("create" "append") 384)
         (if (py.fs-failed? $lock) (py.oserror $lock (path:join $directory ".lock"))
           (let* (($_ (fs:lock $lock exclusive)) ($answer (auth_state.locked $directory $route $data $token $secret $channel)) ($_ (fs:close $lock))) $answer))))))
(= (auth_state.result $result) (Dict (("result" $result))))
(= (auth_state.locked $directory $route $data $token $secret $channel)
   (let* (($path (path:join $directory "authenticated-user.json")) ($owners (auth_state.read_map $path)))
     (if (py.raised? $owners) $owners
       (let $owner (py.dict-get $owners $channel None)
         (if (== $route "/auth/bind") (auth_state.bind $path $owners $owner $data $token $secret $channel)
           (auth_state.groups (path:join $directory "authenticated-group.json") $route $data $channel $owner))))))
(= (auth_state.bind $path $owners $owner $data $token $secret $channel)
   (let $user (auth_state.field $data "user_id")
     (if (py.raised? $user) $user
       (if (or (!= $owner None) (or (== $secret "") (not (crypto:compare-digest $token $secret)))) (auth_state.result "ignore")
         (let $confirmed (if (== $channel "TELEGRAM") (auth_state.telegram_confirms "/auth/bind" $user None $secret None None) True)
           (if (py.raised? $confirmed) $confirmed
             (if (not $confirmed) (auth_state.result "ignore")
               (let $written (auth_state.write_map $path (py.dict-put $owners $channel $user)) (if (py.raised? $written) $written (auth_state.result "auth_bound"))))))))))
; A channel's groups were once a list, and are now the open ones with the last update applied to each.
(= (auth_state.groups $path $route $data $channel $owner)
   (let $groups (auth_state.read_map $path)
     (if (py.raised? $groups) $groups
       (let* (($records (py.dict-get $groups $channel ())) ($new (== (py.type-name $records) "dict"))
              ($active (unique-atom (if $new (py.item $records "active") $records))) ($last (if $new (py.item $records "last_updates") (Dict ()))))
         (if (== $route "/auth/state") (Dict (("owner_id" $owner) ("groups" (list:sort-by auth_state.before $active))))
           (let* (($group (auth_state.field $data "group_id")) ($requester (if (if (py.raised? $group) True (!= $channel "TELEGRAM")) None (auth_state.field $data "requester_user_id"))))
             (if (py.raised? $group) $group
               (if (py.raised? $requester) $requester
                 (if (or (== $requester None) (!= $requester $owner)) (auth_state.result "ignore")
                   (auth_state.change $path $route $groups $channel $owner $group $active $last (py.dict-get $data "update_id" None)))))))))))
(= (auth_state.before $a $b) (<= (str:compare $a $b) 0))
(= (auth_state.change $path $route $groups $channel $owner $group $active $last $update_id)
   (let $confirmed (auth_state.telegram_confirms $route $owner $group "" $update_id (py.dict-get $last $group None))
     (if (py.raised? $confirmed) $confirmed
       (if (or (not $confirmed) (not (py.in $route ("/auth/group/authorize" "/auth/group/revoke")))) (auth_state.result "ignore")
         (let* (($open (py.in $group $active)) ($others (filter-atom $active $one (!= $one $group))) ($opens (== $route "/auth/group/authorize"))
                ($now (list:sort-by auth_state.before (if $opens (cons-atom $group $others) $others)))
                ($written (auth_state.write_map $path (py.dict-put $groups $channel (Dict (("active" $now) ("last_updates" (py.dict-put $last $group $update_id))))))))
           (if (py.raised? $written) $written (auth_state.result (if $opens (if $open "allow" "group_bound") "group_unbound"))))))))

; ---------------------------------------------------------------- the server
; (status body) for a POST, or None where Python's server would end without an answer.
(= (auth_state.do_POST $path $length $token $body)
   (let* (($size (py.int-of $length))
          ($data (if (py.raised? $size) $size
                   (if (or (<= $size 0) (> $size 8192)) (py.raise "ValueError" "invalid body length") (py.json-loads (str:byte-slice $body 0 (min $size (str:byte-length $body)))))))
          ($result (if (py.raised? $data) $data
                     (if (!= (py.type-name $data) "dict") (py.raise "ValueError" "expected object")
                       (auth_state.handle (py.global "auth_state" DIRECTORY) $path $data $token (py.global "auth_state" secret))))))
     (if (py.raised? $result)
         (if (py.exc-is $result "OSError") (503 "") (if (py.exc-is $result "ValueError") (400 "") None))
         (200 (py.json-dumps-ascii $result)))))
; One request a connection, one connection at a time.
(= (auth_state.connection $peer)
   (let* (($request (auth_state.request $peer "" (+ (system:monotonic-ns) 30000000000)))
          ($answer (case $request (((Request $line ("POST" $path $version) $length $token $body) (auth_state.do_POST $path $length $token $body))
                                   ((Request $line $words $length $token $body) (501 ""))
                                   ($none None))))
          ($_ (case $answer ((($status $text) (let $logged (auth_state.logged $request $status) (auth_state.write $peer (auth_state.response $status $text) 0)))
                             ($unanswered None)))))
     (host:close $peer)))
; http.server's lines on the standard error.
(= (auth_state.logged (Request $line $words $length $token $body) $status)
   (let $_ (if (< $status 400) None (auth_state.log (str:join "" ("code " (py.str $status) ", message " (py.http-reason $status)))))
     (auth_state.log (str:join "" ("\"" $line "\" " (py.str $status) " -")))))
(= (auth_state.log $text)
   (let $_ (system:write stderr (str:join "" ("nginx - - [" (system:format-time "%d/%b/%Y %H:%M:%S" (system:wall-time) "local") "] " $text "\n"))) None))
(= (auth_state.response $status $text)
   (str:join "\r\n" ((str:join "" ("HTTP/1.0 " (py.str $status) " " (py.http-reason $status))) "Content-Type: application/json"
                     (str:concat "Content-Length: " (py.str (str:byte-length $text))) "" $text)))
(= (auth_state.write $peer $text $offset)
   (case (host:write $peer $text $offset)
     (((HostWritten $count) (if (>= (+ $offset $count) (str:byte-length $text)) None (auth_state.write $peer $text (+ $offset $count))))
      (HostPending (let $_ (host:wait (($peer write)) 1000) (auth_state.write $peer $text $offset)))
      ($closed None))))
(= (auth_state.request $peer $text $deadline)
   (let $parsed (auth_state.parse $text False)
     (if (!= $parsed Incomplete) $parsed
       (if (>= (system:monotonic-ns) $deadline) None
         (case (host:read $peer 65536)
           (((HostBytes $bytes) (let $more (str:concat $text $bytes) (auth_state.request $peer $more $deadline)))
            (HostPending (let $_ (host:wait (($peer read)) 1000) (auth_state.request $peer $text $deadline)))
            ($ended (auth_state.parse $text True))))))))
; Its body may be shorter than it says only when nothing more comes.
(= (auth_state.parse $text $ended)
   (let* (($halves (str:split "\r\n\r\n" $text)) ($lines (str:split "\r\n" (car-atom $halves))) ($words (str:split " " (car-atom $lines)))
          ($body (str:join "\r\n\r\n" (cdr-atom $halves))) ($length (auth_state.header $lines "content-length" "0")) ($size (py.int-of $length)))
     (if (== (cdr-atom $halves) ()) (if $ended None Incomplete)
       (if (if (or $ended (py.raised? $size)) False (and (<= $size 8192) (< (str:byte-length $body) $size))) Incomplete
         (Request (car-atom $lines) $words $length (auth_state.header $lines "x-auth-token" "") $body)))))
(= (auth_state.header $lines $name $default)
   (let $found (filter-atom $lines $line (str:starts-with (str:python-lower $line) (str:concat $name ":")))
     (if (== $found ()) $default (str:trim (str:char-slice (car-atom $found) (+ 1 (str:char-length $name)) (str:char-length (car-atom $found)))))))
(= (auth_state.serve $listener)
   (let $_ (case (host:accept $listener) (((HostAccepted $peer $who) (auth_state.connection $peer)) ($none (host:wait (($listener read)) 60000))))
     (auth_state.serve $listener)))
(= (auth_state.main)
   (let* (($secret (system:getenv-or-default "OMEGA_AUTH_SECRET" ""))
          ($_ (py.global! "auth_state" secret (if (== $secret "") (system:getenv-or-default "OMEGACLAW_AUTH_SECRET" "") $secret))))
     (case (host:listen-recover (py.global "auth_state" SOCKET) 5)
       (((HostFailure $operation $code $why) (py.raise (py.errno-class $code) (str:join "" ("[Errno " (py.str $code) "] " $why))))
        ($listener (auth_state.serve $listener))))))
