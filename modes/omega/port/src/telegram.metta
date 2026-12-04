; Port of upstream Omega's channels/telegram.py (88c84bee21): the Bot API by long polling.
; Received texts are "[chat] [message id] name: text", and a reply starting with the same
; brackets goes to that chat.  The module runs in a process of its own (background.metta);
; its polling thread is telegram._poll_loop.
!(import! &self (library str))
!(import! &self (library re))
!(import! &self (library list))
!(import! &self (library system))
!(import! &self py.metta)
!(import! &self pyclass.metta)
!(import! &self logging.metta)
!(import! &self config.metta)
!(import! &self urllib.metta)
!(import! &self background.metta)
!(import! &self delivery_queue.metta)
!(import! &self auth.metta)
!(import! &self channels.metta)
!(import! &self plugin.metta)

(= (telegram.log $level $parts) (let $_ (logging.emit "telegram" $level (str:join "" $parts)) None))
(= (telegram.info $parts) (telegram.log 20 $parts))
(= (telegram.warn $parts) (telegram.log 30 $parts))
(= (telegram.get $name) (py.global "telegram" $name))
(= (telegram.set! $name $value) (py.global! "telegram" $name $value))
(= (telegram.module)
   (let* (($_ (py.globals! "telegram"
                ((_running False) (_inbox ()) (_default_chat_id "") (_api_base "") (_bot_username "") (_poll_timeout 20) (_offset None) (_connected False)
                 (_admin_allowed_chats ()) (_owner_id None) (_authorized_groups ()) (_auto_bound_chat ""))))
          ($outbox (delivery_queue.PendingMessages)) ($deferred (delivery_queue.PendingMessages))
          ($_ (telegram.set! _outbox $outbox)))
     (telegram.set! _deferred_default_outbox $deferred)))
!(telegram.module)
; str(x or "").strip(), and a set's add and discard.
(= (telegram.text $x) (if (py.truthy $x) (py.strip (py.str $x)) ""))
(= (telegram.add! $name $item) (let $set (telegram.get $name) (if (py.in $item $set) None (telegram.set! $name (cons-atom $item $set)))))
(= (telegram.discard! $name $item) (telegram.set! $name (filter-atom (telegram.get $name) $x (!= $x $item))))

; ---------------------------------------------------------------- received
(= (telegram._enqueue_message $msg $chat_id $reply_to_id)
   (telegram.set! _inbox (list:append (telegram.get _inbox)
     (((py.str $chat_id) (if (== $reply_to_id None) "" (py.str $reply_to_id)) (py.str $msg))))))
(= (telegram.getLastMessage)
   (let $inbox (telegram.get _inbox)
     (if (== $inbox ()) ""
       (let* ((($chat $reply $message) (car-atom $inbox)) ($_ (telegram.set! _inbox (cdr-atom $inbox))))
         (str:join "" ("[" $chat "] [" $reply "] " $message))))))

; ---------------------------------------------------------------- replies
(= (telegram._ready_to_send) (telegram.get _connected))
(= (telegram._deliver_outbound ($target $reply $chunk))
   (telegram._api_call "sendMessage"
     (Dict (cons-atom ("chat_id" $target) (cons-atom ("text" $chunk)
       (if (== $reply "") ()
         (("reply_parameters" (str:join "" ("{\"message_id\":" (py.str (py.int-of $reply)) ",\"allow_sending_without_reply\":true}"))))))))
     15 True))
(= (telegram._flush_outbox)
   (let $flushed (delivery_queue.flush (telegram.get _outbox) telegram._deliver_outbound telegram._ready_to_send)
     (if (py.raised? $flushed) (telegram.warn ("Telegram send failed; retaining queued message: " (py.exc-text $flushed))) None)))
; Replies without a chat wait until the owner's is known.
(= (telegram._ready_to_route_deferred_default) (py.truthy (telegram.get _default_chat_id)))
(= (telegram._route_deferred_default ($reply $chunk))
   (let $target (telegram.text (telegram.get _default_chat_id))
     (if (== $target "") (py.raise "RuntimeError" "Telegram owner DM is not available")
       (delivery_queue.put (telegram.get _outbox) ($target $reply $chunk)))))
(= (telegram._flush_deferred_default_outbox)
   (let $flushed (delivery_queue.flush (telegram.get _deferred_default_outbox) telegram._route_deferred_default
                                       telegram._ready_to_route_deferred_default)
     (if (py.raised? $flushed) (telegram.warn ("Telegram deferred send failed; retaining queued message: " (py.exc-text $flushed)))
       (telegram._flush_outbox))))

!(bind! &telegram-routed (new-state (re:compile "^\\s*\\[(-?\\d*)\\]\\s*\\[(\\d*)\\]\\s*((?s:.*))$")))
!(bind! &telegram-target (new-state (re:compile "^\\s*\\[(-?\\d+)\\]\\s*((?s:.*))$")))
; The target, the message replied to, the text, and whether the routing was explicit.
(= (telegram._parse_outbound_message $text)
   (case (re:captures (get-state &telegram-routed) $text)
     ((re:no-match
        (case (re:captures (get-state &telegram-target) $text)
          ((re:no-match ("" "" $text False))
           ($match ((re:group-text $match $text 1) "" (re:group-text $match $text 2) True)))))
      ($match2 ((re:group-text $match2 $text 1) (re:group-text $match2 $text 2) (re:group-text $match2 $text 3) True)))))
(= (telegram._is_allowed_outbound_target $chat_id)
   (let $chat (telegram.text $chat_id)
     (if (== $chat "") False
       (let $enabled (auth.is_auth_enabled)
         (if (py.raised? $enabled) $enabled
           (if $enabled (if (== $chat (if (py.truthy (telegram.get _owner_id)) (py.str (telegram.get _owner_id)) "")) True
                          (py.in $chat (telegram.get _authorized_groups)))
             (if (!= (telegram.get _admin_allowed_chats) ()) (py.in $chat (telegram.get _admin_allowed_chats))
               (py.in $chat ((telegram.get _default_chat_id) (telegram.get _auto_bound_chat))))))))))

(= (telegram.send_message $text) (telegram.send_message $text None None))
(= (telegram.send_message $given $target_chat $reply_to_id)
   (let* (($text (str:join "" (str:split "\r" (str:join "\n" (str:split "\\n" (py.str $given))))))
          ($trusted (telegram.text $target_chat)))
     (if (== $text "") False
       (if (!= $trusted "") (telegram.queue $trusted (telegram.text $reply_to_id) $text)
         (let* ((($parsed $reply $body $routed) (telegram._parse_outbound_message $text))
                ($allowed (if (if $routed (!= $parsed "") False) (telegram._is_allowed_outbound_target $parsed) True)))
           (if (py.raised? $allowed) $allowed
             (if $allowed (telegram.queue (if (!= $parsed "") $parsed (telegram.text (telegram.get _default_chat_id))) $reply $body)
               (let $_ (telegram.warn ("Telegram send rejected: target chat " $parsed " is not authorized")) False))))))))
(= (telegram.queue $target $reply $text)
   (if (== $text "") (let $_ (telegram.warn ("Telegram send skipped: routed message body is empty")) False)
     (let $chunks (telegram.chunks $text 0 (str:char-length $text))
       (if (== $target "")
           (let* (($_ (delivery_queue.extend (telegram.get _deferred_default_outbox) (map-atom $chunks $chunk ($reply $chunk))))
                  ($_ (telegram.info ("Telegram send deferred until an owner DM is available")))) True)
           (let* (($_ (delivery_queue.extend (telegram.get _outbox) (map-atom $chunks $chunk2 ($target $reply $chunk2))))
                  ($_ (telegram._flush_outbox))) True)))))
(= (telegram.chunks $text $from $length)
   (if (>= $from $length) ()
     (let* (($chunk (str:char-slice $text $from (min $length (+ $from 3900)))) ($rest (telegram.chunks $text (+ $from 3900) $length)))
       (cons-atom $chunk $rest))))

; ---------------------------------------------------------------- authorization
(= (telegram._parse_auth_candidate $msg)
   (let* (($text (py.strip $msg)) ($lower (str:python-lower $text)))
     (if (str:starts-with $lower "auth ") (py.strip (str:char-slice $text 5 (str:char-length $text)))
       (if (str:starts-with $lower "/auth ") (py.strip (str:char-slice $text 6 (str:char-length $text))) $text))))
(= (telegram._is_auth_command $msg)
   (let $lower (str:python-lower (py.strip $msg)) (if (str:starts-with $lower "auth ") True (str:starts-with $lower "/auth "))))
(= (telegram._first_token $msg)
   (let $words (py.split $msg 1) (if (== $words ()) "" (str:python-lower (car-atom $words)))))
; A command in a group may name the bot it is for.
(= (telegram._is_targeted_command $msg $commands)
   (let* (($parts (str:split "@" (telegram._first_token $msg))) ($username (str:join "@" (cdr-atom $parts))))
     (if (not (py.in (car-atom $parts) $commands)) False
       (if (== (cdr-atom $parts) ()) True
         (if (== (telegram.get _bot_username) "") False (== $username (telegram.get _bot_username)))))))
(= (telegram._is_bind_command $msg) (telegram._is_targeted_command $msg ("/bind" "/authorize_group")))
(= (telegram._is_unbind_command $msg) (telegram._is_targeted_command $msg ("/unbind" "/unauthorize_group")))
(= (telegram._command_argument $msg)
   (let $parts (py.split (if (py.truthy $msg) (py.str $msg) "") 1)
     (if (== (size-atom $parts) 2) (py.strip (car-atom (cdr-atom $parts))) "")))

(= (telegram._is_allowed_message $chat_id $user_id $chat_type $msg $update_id)
   (let $enabled (auth.is_auth_enabled)
     (if (py.raised? $enabled) $enabled
       (if $enabled (telegram.authorized $chat_id $user_id (== $chat_type "private") $msg $update_id (telegram.get _owner_id))
         (telegram.open $chat_id)))))
; Without authentication: the configured chats, or the first that writes.
(= (telegram.open $chat)
   (if (!= (telegram.get _admin_allowed_chats) ()) (if (py.in $chat (telegram.get _admin_allowed_chats)) "allow" "ignore")
     (let $bound (telegram.get _auto_bound_chat)
       (if (== $bound "") (let* (($_ (telegram.set! _auto_bound_chat $chat)) ($_ (telegram.set! _default_chat_id $chat))) "allow")
         (if (== $chat $bound) "allow" "ignore")))))
; The owner authenticates in private, where only the owner is heard, and opens groups.
(= (telegram.authorized $chat $user $private $msg $update_id $owner)
   (let* (($bootstrap (if (== $owner None) (if $private (telegram._is_auth_command $msg) False) False))
          ($of-owner (if (== $owner None) False (== $user $owner)))
          ($admin (telegram.get _admin_allowed_chats))
          ($binds (if (if $of-owner (not $private) False) (telegram._is_bind_command $msg) False)))
     (if (if (== $admin ()) False (not (if (py.in $chat $admin) True (if $bootstrap True (if (if $private $of-owner False) True $binds))))) "ignore"
       (if (== $owner None) (if $bootstrap (telegram.bootstrap $chat $user $msg) "ignore")
         (if $private
             (if (if $of-owner (telegram._is_unbind_command $msg) False) (telegram.unbind-named $user $msg $update_id)
               (if $of-owner "allow" "ignore"))
             (if (telegram._is_unbind_command $msg) (if $of-owner (telegram.unbind $chat $user $update_id) "ignore")
               (if (py.in $chat (telegram.get _authorized_groups)) "allow"
                 (if $binds (telegram.bind $chat $user $update_id) "ignore"))))))))
(= (telegram.bootstrap $chat $user $msg)
   (let $state (auth.authenticate_channel_user "TELEGRAM" $user (telegram._parse_auth_candidate $msg))
     (if (py.raised? $state) $state
       (if (py.in $state ("auth_bound" "allow"))
           (let* (($_ (telegram.set! _owner_id $user)) ($_ (telegram.set! _default_chat_id $chat))) "auth_bound")
           $state))))
!(bind! &telegram-group (new-state (re:compile "^-[1-9][0-9]{0,18}$")))
(= (telegram.unbind-named $user $msg $update_id)
   (let $group (telegram._command_argument $msg)
     (if (== (re:captures (get-state &telegram-group) $group) re:no-match) "ignore" (telegram.unbind $group $user $update_id))))
(= (telegram.unbind $group $user $update_id)
   (let $state (auth.revoke_channel_group "TELEGRAM" $group $user $update_id)
     (if (== $state "group_unbound")
         (let* (($_ (telegram.discard! _authorized_groups $group)) ($_ (telegram.discard! _admin_allowed_chats $group))) $state)
         $state)))
(= (telegram.bind $group $user $update_id)
   (let $state (auth.authorize_channel_group "TELEGRAM" $group $user $update_id)
     (if (py.raised? $state) $state
       (if (py.in $state ("allow" "group_bound"))
           (let* (($_ (telegram.add! _authorized_groups $group)) ($_ (telegram.add! _admin_allowed_chats $group))) $state)
           $state))))

(= (telegram.field $x $name) (py.strip (py.str (py.get $x $name ""))))
(= (telegram._display_name $user $chat)
   (let* (($username (telegram.field $user "username"))
          ($full (py.strip (str:join " " ((telegram.field $user "first_name") (telegram.field $user "last_name")))))
          ($title (telegram.field $chat "title")))
     (if (!= $username "") (str:concat "@" $username) (if (!= $full "") $full (if (!= $title "") $title "telegram_user")))))

; ---------------------------------------------------------------- the API
(= (telegram._api_call $method $params $timeout $use_post)
   (if (== (telegram.get _api_base) "") (py.raise "RuntimeError" "Telegram adapter not initialized")
     (let* (($url (str:join "/" ((telegram.get _api_base) $method))) ($encoded (urllib.urlencode $params))
            ($answer (if $use_post (urllib.urlopen "POST" $url ((http:header "Content-Type" "application/x-www-form-urlencoded")) $encoded $timeout)
                       (urllib.urlopen "GET" (if (== $encoded "") $url (str:join "?" ($url $encoded))) () "" $timeout)))
            ($payload (if (py.raised? $answer) $answer (py.json-loads $answer)))
            ($ok (if (py.raised? $payload) $payload (py.get $payload "ok" None))))
       (if (py.raised? $ok) $ok
         (if (py.truthy $ok) (py.get $payload "result" None)
           (py.raise "RuntimeError" (py.str (py.get $payload "description" (str:concat $method " failed")))))))))
(= (telegram._initialize_bot_identity)
   (let* (($result (telegram._api_call "getMe" (Dict ()) 10 False))
          ($username (if (py.raised? $result) $result
                       (if (!= (py.type-name $result) "dict") (py.raise "RuntimeError" "Telegram getMe returned an invalid response")
                         (str:python-lower (str:trim-chars "@" left (telegram.field $result "username"))))))
          ($known (if (== $username "") (py.raise "RuntimeError" "Telegram getMe did not return the bot username") $username)))
     (if (py.raised? $known)
         (let* (($_ (telegram.set! _bot_username "")) ($_ (telegram.warn ("Could not read Telegram bot identity: " (py.exc-text $known))))) False)
         (let $_ (telegram.set! _bot_username $known) True))))

; ---------------------------------------------------------------- updates
(= (telegram._process_update $update)
   (let $done (telegram.process $update) (if (py.raised? $done) $done None)))
(= (telegram.process $update)
   (let* (($new (py.get $update "message" None))
          ($message (if (py.raised? $new) $new (if (py.truthy $new) $new (py.get $update "edited_message" None)))))
     (if (py.raised? $message) $message
       (if (!= (py.type-name $message) "dict") None
         (let $text (py.get $message "text" None)
           (if (py.truthy $text)
               (telegram.process-message $message $text (telegram.part $message "chat") (telegram.part $message "from") (py.get $update "update_id" None))
               None))))))
(= (telegram.part $message $name) (let $part (py.get $message $name None) (if (py.truthy $part) $part (Dict ()))))
(= (telegram.process-message $message $text $chat $user $update_id)
   (let* (($chat_id (telegram.field $chat "id")) ($user_id (telegram.field $user "id")) ($message_id (py.get $message "message_id" None)))
     (if (or (== $chat_id "") (== $user_id "")) None
       (let* (($state (telegram._is_allowed_message $chat_id $user_id (telegram.field $chat "type") $text $update_id))
              ($name (telegram._display_name $user $chat)))
         (case $state
           (("allow" (let* (($_ (telegram._flush_deferred_default_outbox))) (telegram._enqueue_message (str:join ": " ($name (py.str $text))) $chat_id $message_id)))
            ("auth_bound"
              (let* (($_ (telegram.send_message
                           (str:join "" ("Authentication successful. " $name " is now the bot owner. "
                                         "Send /bind in a group to open it to everyone there.")) $chat_id $message_id)))
                (telegram._flush_deferred_default_outbox)))
            ("group_bound" (telegram.send_message "This group is now authorized. All members can talk to the bot here." $chat_id $message_id))
            ("group_unbound" (telegram.send_message "This group is no longer authorized." $chat_id $message_id))
            ($other (if (py.raised? $other) $other None))))))))

; The thread: an update counts as read once it was processed, so a failure reads it again.
(= (telegram._poll_loop)
   (let* (($_ (telegram.info ("Polling started"))) ($_ (telegram.polling)) ($_ (telegram.set! _connected False))) (telegram.info ("Polling stopped"))))
(= (telegram.polling)
   (if (telegram.get _running) (let $_ (if (telegram.poll-once) None (background.sleep 2)) (telegram.polling)) None))
(= (telegram.poll-once)
   (let $polled (telegram.poll)
     (if (py.raised? $polled)
         (let* (($_ (telegram.set! _connected False)) ($_ (telegram.warn ("Poll error: " (py.exc-text $polled))))) False)
         True)))
(= (telegram.poll)
   (let* (($timeout (telegram.get _poll_timeout)) ($offset (telegram.get _offset))
          ($params (cons-atom ("timeout" $timeout) (if (== $offset None) () (("offset" $offset)))))
          ($updates (telegram._api_call "getUpdates" (Dict $params) (+ $timeout 10) False)))
     (if (py.raised? $updates) $updates
       (let* (($_ (telegram.set! _connected True)) ($_ (telegram._flush_outbox)))
         (telegram.process-updates (if (py.truthy $updates) $updates ()))))))
(= (telegram.process-updates $updates)
   (if (== $updates ()) None
     (let* (($update (car-atom $updates)) ($update_id (py.get $update "update_id" None))
            ($processed (if (py.raised? $update_id) $update_id (telegram._process_update $update))))
       (if (py.raised? $processed) $processed
         (let $_ (if (== (py.type-name $update_id) "int") (telegram.read-to (+ $update_id 1)) None) (telegram.process-updates (cdr-atom $updates)))))))
(= (telegram.read-to $next)
   (let $offset (telegram.get _offset) (if (if (== $offset None) True (> $next $offset)) (telegram.set! _offset $next) None)))

; ---------------------------------------------------------------- starting
(= (telegram._parse_admin_allowed_chats $chat_id_config $allowed_config)
   (let $listed (map-atom (str:split "," (if (py.truthy $allowed_config) (py.str $allowed_config) "")) $part (py.strip $part))
     (unique-atom (filter-atom (cons-atom (telegram.text $chat_id_config) $listed) $chat (!= $chat "")))))
(= (telegram.start_telegram $chat_id $allowed_chat_ids $poll_timeout)
   (let $ready (telegram.prepare $chat_id $allowed_chat_ids $poll_timeout)
     (if (py.raised? $ready) $ready
       (let $_ (telegram._initialize_bot_identity) (background.thread! telegram._poll_loop)))))
(= (telegram.prepare $chat_id $allowed_chat_ids $poll_timeout)
   (let* (($proxy (auth.get_proxy_url)) ($token (py.strip (system:getenv-or-default "TG_BOT_TOKEN" ""))))
     (if (and (== $proxy "") (== $token "")) (py.raise "ValueError" "TG_BOT_TOKEN is required")
       (let* (($_ (telegram.set! _api_base (if (== $proxy "") (str:concat "https://api.telegram.org/bot" $token) (str:concat $proxy "/telegram"))))
              ($_ (telegram.set! _admin_allowed_chats (telegram._parse_admin_allowed_chats $chat_id $allowed_chat_ids)))
              ($_ (telegram.set! _auto_bound_chat ""))
              ($enabled (auth.is_auth_enabled))
              ($saved (if (py.raised? $enabled) $enabled (if $enabled (auth.load_channel_auth_state "TELEGRAM") (None ())))))
         (if (py.raised? $saved) $saved (telegram.begin $chat_id $poll_timeout $enabled $saved))))))
(= (telegram.begin $chat_id $poll_timeout $enabled ($owner $groups))
   (let* (($_ (telegram.set! _owner_id $owner)) ($_ (telegram.set! _authorized_groups $groups))
          ($_ (map-atom $groups $group (telegram.add! _admin_allowed_chats $group)))
          ; a private chat's id is its user's, so a saved owner can be written to at once
          ($_ (telegram.set! _default_chat_id (if (if $enabled (py.truthy $owner) False) (telegram.text $owner) (telegram.text $chat_id))))
          ($_ (telegram.set! _inbox ()))
          ($_ (delivery_queue.clear (telegram.get _outbox)))
          ($_ (delivery_queue.clear (telegram.get _deferred_default_outbox)))
          ($seconds (py.int-of $poll_timeout))
          ($_ (if (py.raised? $seconds)
                  (telegram.warn ("Invalid poll_timeout " (py.repr $poll_timeout) ", falling back to 20: " (py.exc-text $seconds))) None))
          ($_ (telegram.set! _poll_timeout (if (py.raised? $seconds) 20 (max 1 $seconds))))
          ($_ (telegram.set! _offset None)) ($_ (telegram.set! _running True)) ($_ (telegram.set! _connected False))
          ($chats (telegram.get _admin_allowed_chats)))
     (telegram.info (if (== $chats ()) ("Starting adapter with no admin chat restriction")
                      ("Starting adapter, admin-restricted to chats: " (py.repr (list:sort-by telegram.before $chats)))))))
(= (telegram.before $a $b) (<= (str:compare $a $b) 0))
(= (telegram.stop_telegram) (telegram.set! _running False))

!(py.class! "TelegramChannel" "CommChannel")
!(py.method! "TelegramChannel" "start" telegram.TelegramChannel.start)
!(py.method! "TelegramChannel" "stop" telegram.TelegramChannel.stop)
!(py.method! "TelegramChannel" "receive" telegram.TelegramChannel.receive)
!(py.method! "TelegramChannel" "send" telegram.TelegramChannel.send)
(= (telegram.TelegramChannel.start $self)
   (let $seconds (py.int-of (config.config_get_by_key "TG_POLL_TIMEOUT" 20))
     (if (py.raised? $seconds) $seconds
       (let $started (telegram.start_telegram (config.config_get_by_key "TG_CHAT_ID" "") (config.config_get_by_key "TG_ALLOWED_CHAT_IDS" "") $seconds)
         (if (py.raised? $started) $started None)))))
(= (telegram.TelegramChannel.stop $self) (telegram.stop_telegram))
(= (telegram.TelegramChannel.receive $self) (telegram.getLastMessage))
(= (telegram.TelegramChannel.send $self $message) (let $sent (telegram.send_message $message) (if (py.raised? $sent) $sent None)))
(= (telegram.loadOmegaPlugin) (channels.registerCommChannel "telegram" (background.channel "TelegramChannel")))
!(plugin.module! "telegram" "channels/telegram.py" telegram.loadOmegaPlugin)
