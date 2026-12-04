; Port of upstream Omega's channels/auth.py (88c84bee21): who owns a channel, and which
; groups the owner has opened.  The gateway keeps both when there is one; otherwise they
; are JSON lines in the memory directory, and the secret is the environment's.
!(import! &self (library str))
!(import! &self (library json))
!(import! &self (library crypto))
!(import! &self (library system))
!(import! &self py.metta)
!(import! &self pyclass.metta)
!(import! &self logging.metta)
!(import! &self config.metta)
!(import! &self omega.metta)
!(import! &self fileio.metta)
!(import! &self urllib.metta)

(= (auth.log $level $message) (let $_ (logging.emit "auth" $level $message) None))
(= (auth.warn $parts) (auth.log 30 (str:join "" $parts)))
; _proxy_url, _auth_enabled and _user_ID_processed.
!(bind! &auth (new-state (Auth None None False)))
(= (auth.processed) (let (Auth $url $enabled $processed) (get-state &auth) $processed))
(= (auth.process-user) (let (Auth $url $enabled $processed) (get-state &auth) (change-state! &auth (Auth $url $enabled True))))
; str(x or "").strip().
(= (auth.text $x) (if (py.truthy $x) (py.strip (py.str $x)) ""))

; ---------------------------------------------------------------- the gateway
(= (auth.get_proxy_url)
   (let (Auth $url $enabled $processed) (get-state &auth)
     (if (!= $url None) $url
       (let* (($configured (auth.text (config.config_get_by_key "GATEWAY_URL" "")))
              ($trimmed (str:trim-chars "/" right $configured))
              ($_ (change-state! &auth (Auth $trimmed $enabled $processed))))
         $trimmed))))
(= (auth.gateway?) (!= (auth.get_proxy_url) ""))
; The answer's JSON; a mutation the gateway refuses as malformed is ignored, since trying
; it again would hold up every Telegram update after it.  FIELDS are the payload's pairs.
(= (auth._gateway_request $route $channel_identifier $token $fields)
   (let* (($channel (py.strip (py.str $channel_identifier)))
          ($payload (py.json-dumps-ascii (py.dict-update (Dict (("channel_identifier" $channel))) (Dict $fields))))
          ($json (http:header "Content-Type" "application/json"))
          ($headers (if (== $token None) ($json) ($json (http:header "X-Auth-Token" (py.str $token)))))
          ($url (str:join "" ((auth.get_proxy_url) "/auth/" $route)))
          ($answer (urllib.urlopen "POST" $url $headers $payload 10)))
     (if (py.raised? $answer)
         (if (if (== $route "state") False (py.in (py.exc-attribute $answer code None) (400 413 414 422 431))) (Dict (("result" "ignore"))) $answer)
         (py.json-loads $answer))))
(= (auth.result $answer $key) (if (py.raised? $answer) $answer (py.item $answer $key)))
; GET of a route that answers {NAME: value}.
(= (auth.asked $route $headers $name)
   (let* (($answer (urllib.urlopen "GET" (str:join "" ((auth.get_proxy_url) "/auth/" $route)) $headers "" 5))
          ($data (if (py.raised? $answer) $answer (py.json-loads $answer))))
     (if (py.raised? $data) $data (py.get $data $name False))))

(= (auth.is_auth_enabled)
   (let (Auth $url $enabled $processed) (get-state &auth)
     (if (!= $enabled None) $enabled
       (let $value (if (auth.gateway?) (auth.asked "status" () "enabled") (crypto:env-trimmed-nonempty? "OMEGA_AUTH_SECRET"))
         (if (py.raised? $value)
             (let $_ (auth.warn ("Could not read auth status from proxy, requiring authentication: " (py.exc-text $value))) True)
             (let $_ (auth.keep-enabled $value) $value))))))
(= (auth.keep-enabled $value) (let (Auth $url $enabled $processed) (get-state &auth) (change-state! &auth (Auth $url $value $processed))))
(= (auth.verify_token $candidate)
   (if (auth.gateway?)
       (let $match (auth.asked "verify" ((http:header "X-Auth-Token" (py.str $candidate))) "match")
         (if (py.raised? $match)
             (let $_ (auth.log 40 (str:concat "Token verification request failed, denying: " (py.exc-text $match))) False)
             $match))
       (crypto:env-trimmed-compare-digest "OMEGA_AUTH_SECRET" (py.str $candidate))))

; ---------------------------------------------------------------- the records
(= (auth.path $file) (str:join "/" ((py.pathlib-resolve (omega.root)) "memory/.channel" $file)))
(= (auth._channel_auth_user_path) (auth.path "authenticated-user.json"))
(= (auth._channel_auth_group_path) (auth.path "authenticated-group.json"))
; A record as one JSON line, the time first.
(= (auth.line $pairs)
   (let* (($now (system:format-time "%Y-%m-%dT%H:%M:%SZ" (py.floordiv (system:wall-time-ns) 1000000000) utc))
          ($data (py.json-data (Dict (cons-atom ("time" $now) $pairs)))))
     (str:concat (json:stringify-python-with $data ((separators "," ":"))) "\n")))
; str(record.get(name, "")).strip(), or the exception.
(= (auth.field $record $name) (let $value (py.get $record $name "") (if (py.raised? $value) $value (py.strip (py.str $value)))))
(= (auth.fields $record $names)
   (if (== $names ()) ()
     (let* (($value (auth.field $record (car-atom $names))) ($rest (if (py.raised? $value) $value (auth.fields $record (cdr-atom $names)))))
       (if (py.raised? $rest) $rest (cons-atom $value $rest)))))

; ---------------------------------------------------------------- the owner
; One owner a run: a second binding is refused.  The gateway's answer decides where there
; is one, and Telegram's update waits for a gateway that could not be reached.
(= (auth.store_channel_authenticated_user_id $channel_identifier $user_id $token)
   (if (if (auth.gateway?) False (auth.processed))
       (let $_ (auth.warn ("[" (py.str $channel_identifier) "] Warning: a user already was validated, ignoring")) False)
       (let* (($channel (auth.text $channel_identifier)) ($user (auth.text $user_id)))
         (if (== $channel "") (py.raise "ValueError" "channel_identifier is required")
           (if (== $user "") (py.raise "ValueError" "user_id is required")
             (if (auth.gateway?) (auth.bind-owner $channel (auth._gateway_request "bind" $channel $token (("user_id" $user))))
               (auth.keep-owner $channel $user)))))))
(= (auth.bind-owner $channel $answer)
   (if (py.raised? $answer)
       (if (if (== $channel "TELEGRAM") (py.exc-is $answer "OSError") False) $answer
         (if (if (py.exc-is $answer "OSError") True (py.exc-is $answer "ValueError"))
             (let $_ (auth.warn ("Gateway owner binding failed (" (py.exc-class $answer) ")")) False)
             $answer))
       (let $result (auth.result $answer "result") (if (py.raised? $result) $result (== $result "auth_bound")))))
(= (auth.keep-owner $channel $user)
   (let* (($path (auth._channel_auth_user_path)) ($made (py.os-makedirs (py.dirname $path) 511 True)))
     (if (py.raised? $made) $made
       (let $written (py.append-text $path (auth.line (("channel_identifier" $channel) ("user_id" $user))))
         (if (py.raised? $written) (py.raise "RuntimeError" "Failed to write channel authenticated user record")
           (let $_ (auth.process-user) True))))))

; The saved owner, None before anyone authenticated: the first record of the channel.
(= (auth.get_channel_authenticated_user_id $channel_identifier)
   (let $channel (auth.text $channel_identifier)
     (if (== $channel "") None
       (if (auth.gateway?) (auth.result (auth._gateway_request "state" $channel None ()) "owner_id")
         (let* (($text (py.read-text (auth._channel_auth_user_path)))
                ($owner (if (py.raised? $text) $text (auth.first-owner (py.lines $text) $channel))))
           (if (py.raised? $owner)
               (if (py.exc-is $owner "FileNotFoundError") None (py.raise "RuntimeError" "Failed to read channel authenticated user records"))
               $owner))))))
(= (auth.first-owner $lines $channel)
   (if (== $lines ()) None
     (let* (($record (py.json-loads (car-atom $lines)))
            ($saved (if (py.raised? $record) $record (auth.fields $record ("channel_identifier" "user_id"))))
            ($rest (cdr-atom $lines)))
       (if (py.raised? $saved)
           (if (auth.malformed? $saved)
               (let $_ (auth.warn ("Skipping malformed channel authenticated user record: " (py.exc-text $saved))) (auth.first-owner $rest $channel))
               $saved)
           (let ($its-channel $user) $saved
             (if (if (== $its-channel $channel) (!= $user "") False) $user (auth.first-owner $rest $channel)))))))
(= (auth.malformed? $raised) (if (py.exc-is $raised "JSONDecodeError") True (py.exc-is $raised "AttributeError")))

(= (auth.get_channel_saved_user_id $channel_identifier $user_id)
   (if (auth.processed)
       (let $_ (auth.warn ("[" (py.str $channel_identifier) "] Warning: a user was already validated, ignoring")) False)
       (let $saved (auth.get_channel_authenticated_user_id $channel_identifier)
         (if (py.raised? $saved) $saved
           (if (== $saved (auth.text $user_id)) (let $_ (auth.process-user) True) False)))))

; "allow" for the saved owner, "auth_bound" for the one the secret makes the owner, else
; "ignore": a saved owner always wins over a secret that can be used again.
(= (auth.authenticate_channel_user $channel_identifier $user_id $auth_candidate)
   (let* (($channel (auth.text $channel_identifier)) ($user (auth.text $user_id)) ($saved (auth.get_channel_authenticated_user_id $channel)))
     (if (py.raised? $saved) $saved
       (if (!= $saved None) (if (== $saved $user) "allow" "ignore")
         (if (if (== $auth_candidate None) False (if (auth.gateway?) True (auth.verify_token $auth_candidate)))
             (auth.bound $channel (auth.store_channel_authenticated_user_id $channel $user $auth_candidate))
             "ignore")))))
(= (auth.bound $channel $stored)
   (if (py.raised? $stored) $stored
     (let $label (str:join "" ("[" (str:python-upper $channel) "] "))
       (if $stored (let $_ (auth.log 20 (str:concat $label "Saved authenticated user ID")) "auth_bound")
         (let $_ (auth.log 40 (str:concat $label "ERROR -- Unable to save user ID")) "ignore")))))

; ---------------------------------------------------------------- groups
; A line added to a file whose last line may lack its end.
(= (auth._append_json_line $path $line)
   (let $made (py.os-makedirs (py.dirname $path) 511 True)
     (if (py.raised? $made) $made
       (let $start (fileio._line_separator $path) (py.append-text $path (str:concat $start $line))))))
; The owner and the groups open now, as (owner (group ...)); records that cannot be read,
; or that another user wrote, are passed over.
(= (auth.load_channel_auth_state $channel_identifier)
   (let $channel (auth.text $channel_identifier)
     (if (== $channel "") (py.raise "ValueError" "channel_identifier is required")
       (if (auth.gateway?) (auth.gateway-state (auth._gateway_request "state" $channel None ()))
         (let $users (auth.read-records (auth._channel_auth_user_path) "channel authenticated user")
           (if (py.raised? $users) $users
             (let* (($owner (auth.record-owner $users $channel))
                    ($records (auth.read-records (auth._channel_auth_group_path) "channel authenticated group")))
               (if (py.raised? $records) $records
                 (let (Dict $states) (auth.group-states $records $channel $owner (Dict ()))
                   ($owner (map-atom (filter-atom $states $state (car-atom (cdr-atom $state))) $open (car-atom $open))))))))))))
(= (auth.gateway-state $state)
   (let* (($owner (auth.result $state "owner_id")) ($groups (if (py.raised? $owner) $owner (auth.result $state "groups"))))
     (if (py.raised? $groups) $groups ($owner (unique-atom $groups)))))
(= (auth.read-records $path $label)
   (let $text (py.read-text-replacing $path)
     (if (py.raised? $text)
         (if (py.exc-is $text "FileNotFoundError") () (py.raise "RuntimeError" (str:join "" ("Failed to read " $label " records"))))
         (auth.records (py.lines $text) 1 $label))))
(= (auth.records $lines $number $label)
   (if (== $lines ()) ()
     (let* (($line (car-atom $lines)) ($rest (cdr-atom $lines)) ($next (+ $number 1))
            ($record (if (== (py.strip $line) "") None (py.json-loads $line)))
            ($problem (if (== (py.strip $line) "") None
                        (if (py.raised? $record) (py.exc-text $record) (if (== (py.type-name $record) "dict") None "expected a JSON object"))))
            ($_ (if (== $problem None) None
                  (auth.warn ("Skipping malformed " $label " record at line " (py.str $number) ": " $problem))))
            ($others (auth.records $rest $next $label)))
       (if (if (== (py.strip $line) "") True (!= $problem None)) $others (cons-atom $record $others)))))
(= (auth.record-owner $records $channel)
   (if (== $records ()) None
     (let ($its-channel $user) (auth.fields (car-atom $records) ("channel_identifier" "user_id"))
       (if (if (== $its-channel $channel) (!= $user "") False) $user (auth.record-owner (cdr-atom $records) $channel)))))
; Each group's last word, from the records the owner wrote.
(= (auth.group-states $records $channel $owner $states)
   (if (== $records ()) $states
     (let* (($record (car-atom $records)) ($rest (cdr-atom $records))
            (($its-channel $group $by) (auth.fields $record ("channel_identifier" "group_id" "authorized_by")))
            ($its-own (if (== $its-channel $channel) (!= $group "") False))
            ($owned (if $its-own (if (== $owner None) False (== $by $owner)) False))
            ($_ (if (if $its-own (not $owned) False)
                    (auth.warn ("[" (str:python-upper $channel) "] Skipping group authorization for " $group ": record is not owned by the authenticated user"))
                    None))
            ($open (not (py.truthy (py.dict-get $record "revoked" False))))
            ($next (if $owned (py.dict-put $states $group $open) $states)))
       (auth.group-states $rest $channel $owner $next))))

(= (auth.store_channel_authenticated_group_id $channel_identifier $group_id $authorized_by_user_id)
   (let* (($channel (auth.text $channel_identifier)) ($group (auth.text $group_id)) ($by (auth.text $authorized_by_user_id)))
     (if (== $channel "") (py.raise "ValueError" "channel_identifier is required")
       (if (== $group "") (py.raise "ValueError" "group_id is required")
         (if (== $by "") (py.raise "ValueError" "authorized_by_user_id is required")
           (if (auth.gateway?)
               (let $result (auth.authorize_channel_group $channel $group $by None)
                 (if (py.raised? $result) $result (py.in $result ("group_bound" "allow"))))
               (auth.written (auth._append_json_line (auth._channel_auth_group_path)
                               (auth.line (("channel_identifier" $channel) ("group_id" $group) ("authorized_by" $by))))
                             "Failed to write channel authenticated group record" True)))))))
(= (auth.written $outcome $message $value)
   (if (py.raised? $outcome) (if (py.exc-is $outcome "OSError") (py.raise "RuntimeError" $message) $outcome) $value))
; Whether the owner has opened the group: its last word in the file.
(= (auth.get_channel_saved_group_id $channel_identifier $group_id)
   (let* (($channel (auth.text $channel_identifier)) ($group (auth.text $group_id)))
     (if (if (== $channel "") True (== $group "")) False
       (if (auth.gateway?)
           (let $state (auth.load_channel_auth_state $channel)
             (if (py.raised? $state) $state (let ($owner $groups) $state (py.in $group $groups))))
           (let $owner2 (auth.get_channel_authenticated_user_id $channel)
             (if (py.raised? $owner2) $owner2
               (if (== $owner2 None) False (auth.saved-group $channel $group $owner2))))))))
(= (auth.saved-group $channel $group $owner)
   (let* (($text (py.read-text-replacing (auth._channel_auth_group_path)))
          ($saved (if (py.raised? $text) $text (auth.last-word (py.lines $text) ($channel $group $owner) False))))
     (if (py.raised? $saved)
         (if (py.exc-is $saved "FileNotFoundError") False (py.raise "RuntimeError" "Failed to read channel authenticated group records"))
         $saved)))
(= (auth.last-word $lines $wanted $authorized)
   (if (== $lines ()) $authorized
     (let* (($record (py.json-loads (car-atom $lines)))
            ($saved (if (py.raised? $record) $record (auth.fields $record ("channel_identifier" "group_id" "authorized_by"))))
            ($rest (cdr-atom $lines)))
       (if (py.raised? $saved)
           (if (auth.malformed? $saved)
               (let $_ (auth.warn ("Skipping malformed channel authenticated group record: " (py.exc-text $saved))) (auth.last-word $rest $wanted $authorized))
               $saved)
           (let $next (if (== $saved $wanted) (not (py.truthy (py.dict-get $record "revoked" False))) $authorized)
             (auth.last-word $rest $wanted $next))))))

; The saved owner opens a group to all its members, and closes it again.
(= (auth.authorize_channel_group $channel_identifier $group_id $requester_user_id $update_id)
   (if (auth.gateway?) (auth.change-group "group/authorize" $channel_identifier $group_id $requester_user_id $update_id)
     (let $saved (auth.get_channel_saved_group_id $channel_identifier $group_id)
       (if (py.raised? $saved) $saved
         (if $saved "allow" (auth.open-group $channel_identifier $group_id $requester_user_id))))))
(= (auth.change-group $route $channel $group_id $requester_user_id $update_id)
   (auth.result (auth._gateway_request $route $channel None
                  (("group_id" (auth.or-empty $group_id)) ("requester_user_id" (auth.or-empty $requester_user_id)) ("update_id" $update_id))) "result"))
(= (auth.or-empty $x) (if (py.truthy $x) (py.str $x) ""))
(= (auth.open-group $channel_identifier $group_id $requester_user_id)
   (let $owner (auth.get_channel_authenticated_user_id $channel_identifier)
     (if (py.raised? $owner) $owner
       (if (if (== $owner None) True (!= (auth.text $requester_user_id) $owner)) "ignore"
         (let* (($stored (auth.store_channel_authenticated_group_id $channel_identifier $group_id $owner))
                ($label (str:join "" ("[" (str:python-upper (py.str $channel_identifier)) "] "))))
           (if (py.raised? $stored) $stored
             (if $stored (let $_ (auth.log 20 (str:concat $label "Saved authorized group ID")) "group_bound")
               (let $_ (auth.log 40 (str:concat $label "ERROR -- Unable to save group ID")) "ignore"))))))))
(= (auth.revoke_channel_group $channel_identifier $group_id $requester_user_id $update_id)
   (let* (($channel (auth.text $channel_identifier)) ($group (auth.text $group_id)) ($requester (auth.text $requester_user_id)))
     (if (if (== $channel "") True (== $group "")) "ignore"
       (if (auth.gateway?) (auth.change-group "group/revoke" $channel $group $requester $update_id)
         (let* (($owner (auth.get_channel_authenticated_user_id $channel))
                ($saved (if (py.raised? $owner) $owner
                          (if (if (== $owner None) True (!= $requester $owner)) False (auth.get_channel_saved_group_id $channel $group)))))
           (if (py.raised? $saved) $saved (if $saved (auth.close-group $channel $group $owner) "ignore")))))))
(= (auth.close-group $channel $group $owner)
   (let* (($line (auth.line (("channel_identifier" $channel) ("group_id" $group) ("authorized_by" $owner) ("revoked" True))))
          ($written (auth.written (auth._append_json_line (auth._channel_auth_group_path) $line) "Failed to write channel group revocation record" None)))
     (if (py.raised? $written) $written
       (let $_ (auth.log 20 (str:join "" ("[" (str:python-upper $channel) "] Removed authorized group ID " $group))) "group_unbound"))))
