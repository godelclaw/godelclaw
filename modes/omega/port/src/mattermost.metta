; Port of upstream Omega's channels/mattermost.py (88c84bee21): one Mattermost channel, its
; posts by websocket and everything else by REST.  The module runs in a process of its own
; (background.metta); its thread is mattermost._ws_loop.
!(import! &self (library str))
!(import! &self (library list))
!(import! &self (library system))
!(import! &self py.metta)
!(import! &self pyclass.metta)
!(import! &self logging.metta)
!(import! &self config.metta)
!(import! &self requests.metta)
!(import! &self background.metta)
!(import! &self websocket.metta)
!(import! &self delivery_queue.metta)
!(import! &self auth.metta)
!(import! &self channels.metta)
!(import! &self plugin.metta)

(= (mattermost.log $level $parts) (let $_ (logging.emit "mattermost" $level (str:join "" $parts)) None))
(= (mattermost.get $name) (py.global "mattermost" $name))
(= (mattermost.set! $name $value) (py.global! "mattermost" $name $value))
(= (mattermost.module)
   (let* (($_ (py.globals! "mattermost"
                ((_running False) (_ws None) (_last_message "") (_connected False) (_authenticated_user_id None) (_use_proxy True) (_headers ())
                 (MM_URL "https://chat.singularitynet.io") (CHANNEL_ID "8fjrmabjx7gupy7e5kjznpt5qh") (BOT_TOKEN "") (BOT_USER_ID None))))
          ($outbox (delivery_queue.PendingMessages)))
     (mattermost.set! _outbox $outbox)))
!(mattermost.module)
(= (mattermost.api $path) (str:join "" ((mattermost.get MM_URL) "/api/v4/" $path)))

; ---------------------------------------------------------------- received
(= (mattermost._set_last $msg)
   (let $last (mattermost.get _last_message) (mattermost.set! _last_message (if (== $last "") $msg (str:join " | " ($last $msg))))))
(= (mattermost.getLastMessage) (let* (($last (mattermost.get _last_message)) ($_ (mattermost.set! _last_message ""))) $last))
(= (mattermost._parse_auth_candidate $msg)
   (let* (($text (py.strip $msg)) ($lower (str:python-lower $text)))
     (if (str:starts-with $lower "auth ") (py.strip (str:char-slice $text 5 (str:char-length $text)))
       (if (str:starts-with $lower "/auth ") (py.strip (str:char-slice $text 6 (str:char-length $text))) $text))))
(= (mattermost._is_auth_command $msg)
   (let $lower (str:python-lower (py.strip $msg)) (if (str:starts-with $lower "auth ") True (str:starts-with $lower "/auth "))))
(= (mattermost._is_allowed_message $user_id $msg)
   (let* (($enabled (auth.is_auth_enabled)) ($known (mattermost.get _authenticated_user_id)))
     (if (py.raised? $enabled) $enabled
       (if (not $enabled) "allow"
         (if (!= $known None) (if (== $user_id $known) "allow" "ignore")
           (let $state (auth.authenticate_channel_user "MATTERMOST" $user_id (if (mattermost._is_auth_command $msg) (mattermost._parse_auth_candidate $msg) None))
             (if (py.raised? $state) $state
               (if (py.in $state ("auth_bound" "allow")) (let $_ (mattermost.set! _authenticated_user_id $user_id) $state) "ignore"))))))))
(= (mattermost.fetched $path) (let $r (requests.get (mattermost.api $path) (mattermost.get _headers)) (if (py.raised? $r) $r (requests.json $r))))
(= (mattermost._get_bot_user_id) (let $me (mattermost.fetched "users/me") (if (py.raised? $me) $me (py.item $me "id"))))
(= (mattermost._get_display_name $user_id)
   (let $u (mattermost.fetched (str:concat "users/" (py.str $user_id)))
     (if (py.raised? $u) $u
       (let $first (py.get $u "first_name" None)
         (if (py.raised? $first) $first
           (if (or (py.truthy $first) (py.truthy (py.get $u "last_name" None)))
               (py.strip (str:join " " ((py.str (py.get $u "first_name" "")) (py.str (py.get $u "last_name" "")))))
               (py.item $u "username")))))))

; ---------------------------------------------------------------- sent
(= (mattermost._ready_to_send) (and (mattermost.get _connected) (py.truthy (mattermost.get CHANNEL_ID))))
(= (mattermost._deliver_outbound $text)
   (let $response (requests.post (mattermost.api "posts") (mattermost.get _headers) (Dict (("channel_id" (mattermost.get CHANNEL_ID)) ("message" $text))) 15)
     (if (py.raised? $response) $response (requests.raise_for_status $response))))
(= (mattermost._flush_outbox)
   (let $flushed (delivery_queue.flush (mattermost.get _outbox) mattermost._deliver_outbound mattermost._ready_to_send)
     (if (py.raised? $flushed) (mattermost.log 30 ("Mattermost send failed; retaining queued message: " (py.exc-text $flushed))) None)))
(= (mattermost.send_message $given)
   (let $text (str:join "" (str:split "\r" (str:join "\n" (str:split "\\n" (py.str $given)))))
     (if (== $text "") None (let $_ (delivery_queue.put (mattermost.get _outbox) $text) (mattermost._flush_outbox)))))

; ---------------------------------------------------------------- the session
(= (mattermost._ws_session)
   (let* (($url (mattermost.get MM_URL))
          ($address (if (mattermost.get _use_proxy) (str:join "ws" (str:split "http" $url)) (str:join "wss" (str:split "https" $url))))
          ($header (http:header "Authorization" (str:concat "Bearer " (mattermost.get BOT_TOKEN))))
          ($ws (websocket.connect (str:concat $address "/api/v4/websocket") 60000 16777216 ((headers ($header))))))
     (if (py.raised? $ws) $ws
       (let $me (mattermost._get_bot_user_id)
         (if (py.raised? $me) $me
           (let* (($_ (mattermost.set! BOT_USER_ID $me)) ($_ (mattermost.set! _ws $ws)) ($_ (mattermost.set! _connected True)) ($_ (mattermost._flush_outbox))
                  ($ended (mattermost.events $ws (system:monotonic-ns)))
                  ($_ (if (== (mattermost.get _ws) $ws) (mattermost.set! _ws None) None)) ($_ (mattermost.set! _connected False))
                  ($_ (websocket.close $ws)))
             $ended))))))
; A ping every 25 seconds, and the queue whenever a second has passed or an event was handled.
(= (mattermost.events $ws $pinged)
   (if (not (mattermost.get _running)) None
     (let* (($due (> (- (system:monotonic-ns) $pinged) 25000000000)) ($ping (if $due (websocket.ping $ws) None)) ($last (if $due (system:monotonic-ns) $pinged)))
       (if (py.raised? $ping) (mattermost.lost $ping)
         (case (websocket.recv $ws 1000)
           ((Waiting (let $_ (mattermost._flush_outbox) (mattermost.events $ws $last)))
            ((Message $text) (let $handled (mattermost.event $text) (if (py.raised? $handled) $handled (mattermost.events $ws $last))))
            ($closed (mattermost.lost $closed))))))))
; The client Omega uses reads a close frame as an empty event.
(= (mattermost.lost $closed)
   (if (== (py.exc-text $closed) "no close frame received or sent")
       (py.raise "WebSocketConnectionClosedException" "Connection to remote host was lost.") (py.json-loads "")))
(= (mattermost.event $raw)
   (let* (($event (py.json-loads $raw)) ($kind (if (py.raised? $event) $event (py.get $event "event" None)))
          ($handled (if (py.raised? $kind) $kind (if (== $kind "posted") (mattermost.posted $event) None))))
     (if (py.raised? $handled) $handled (mattermost._flush_outbox))))
(= (mattermost.posted $event)
   (let* (($data (py.item $event "data")) ($text (if (py.raised? $data) $data (py.item $data "post"))) ($post (if (py.raised? $text) $text (py.json-loads $text)))
          ($channel (if (py.raised? $post) $post (py.item $post "channel_id"))))
     (if (py.raised? $channel) $channel
       (if (!= $channel (mattermost.get CHANNEL_ID)) None
         (let $user_id (py.item $post "user_id")
           (if (py.raised? $user_id) $user_id
             (if (== $user_id (mattermost.get BOT_USER_ID)) None (mattermost.heard $user_id (py.get $post "message" "")))))))))
(= (mattermost.heard $user_id $message)
   (let $state (mattermost._is_allowed_message $user_id $message)
     (if (py.raised? $state) $state
       (if (py.in $state ("allow" "auth_bound"))
           (let $name (mattermost._get_display_name $user_id)
             (if (py.raised? $name) $name
               (if (== $state "allow") (mattermost._set_last (str:join ": " ((py.str $name) (py.str $message))))
                 (mattermost.send_message (str:join "" ("Authentication successful for " (py.str $name) "."))))))
           None))))

(= (mattermost._ws_loop) (mattermost.sessions 1))
(= (mattermost.sessions $backoff)
   (if (not (mattermost.get _running)) None
     (let* (($ended (mattermost._ws_session)) ($running (mattermost.get _running))
            ($_ (if (and $running (py.raised? $ended)) (mattermost.log 30 ("Mattermost connection error: " (py.exc-text $ended))) None))
            ($seconds (if (py.raised? $ended) $backoff 1)))
       (if (not $running) None
         (let* (($_ (mattermost.log 20 ("Reconnecting Mattermost in " (py.str $seconds) "s"))) ($_ (background.sleep $seconds)))
           (mattermost.sessions (min 30 (* 2 $seconds))))))))
(= (mattermost.start_mattermost $url $channel)
   (let* (($proxy (auth.get_proxy_url)) ($token (if (== $proxy "") (py.strip (system:getenv-or-default "MM_BOT_TOKEN" "")) "proxy"))
          ($_ (py.globals! "mattermost"
                ((MM_URL (if (== $proxy "") $url (str:concat $proxy "/mattermost"))) (BOT_TOKEN $token) (_use_proxy (!= $proxy "")) (CHANNEL_ID $channel)
                 (_running True) (_connected False))))
          ($_ (mattermost.set! _headers (if (or (!= $proxy "") (== $token "")) () ((http:header "Authorization" (str:concat "Bearer " $token)))))))
     (background.thread! mattermost._ws_loop)))
(= (mattermost.stop_mattermost)
   (let* (($_ (mattermost.set! _running False)) ($ws (mattermost.get _ws))) (if (== $ws None) None (websocket.close $ws))))

!(py.class! "MattermostChannel" "CommChannel")
!(py.method! "MattermostChannel" "start" mattermost.MattermostChannel.start)
!(py.method! "MattermostChannel" "stop" mattermost.MattermostChannel.stop)
!(py.method! "MattermostChannel" "receive" mattermost.MattermostChannel.receive)
!(py.method! "MattermostChannel" "send" mattermost.MattermostChannel.send)
(= (mattermost.MattermostChannel.start $self)
   (mattermost.start_mattermost (py.str (config.config_get_by_key "MM_URL" (mattermost.get MM_URL)))
                                (py.str (config.config_get_by_key "MM_CHANNEL_ID" (mattermost.get CHANNEL_ID)))))
(= (mattermost.MattermostChannel.stop $self) (mattermost.stop_mattermost))
(= (mattermost.MattermostChannel.receive $self) (mattermost.getLastMessage))
(= (mattermost.MattermostChannel.send $self $message) (mattermost.send_message $message))
(= (mattermost.loadOmegaPlugin) (channels.registerCommChannel "mattermost" (background.channel "MattermostChannel")))
!(plugin.module! "mattermost" "channels/mattermost.py" mattermost.loadOmegaPlugin)
