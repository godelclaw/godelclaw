;configured at runtime:
!(import! &self ./src/websearch_cetta.metta)
!(import! &self ./src/webread_cetta.metta)
!(import! &self ./src/webbrowse_cetta.metta)
(= (commchannel) (empty))

;Connect all the channels. (configureChannel) is compiled into
;config/channel.metta by initialize.sh from config/local.toml [channel] kind
;(telegram | irc | mattermost); it keeps the configure argument a literal, which
;PeTTa requires for the specialization that follows to compile correctly:
(= (initChannels)
   (progn (println! "Initializing channels")
          (configureChannel)
          (if (== (commchannel) telegram)
              (println! (tg:start))
              ;; IRC and Mattermost connect in a service of their own
              ;; (run.sh chat-channel), which the loop meets in the chat spool.
              (println! (chat:started (commchannel))))))

;Receive the latest user message considering all communication channels:
!(import! &self ./src/input_scope_cetta.metta)
(= (receive-channel)
   (if (== (commchannel) telegram) (let $_ (channel:retry-prefix) (tg:activity-batch)) (chat:receive (commchannel))))

; Conversation arrivals retain their own acknowledgement path. Native mail
; is its own input, so settling a conversation cannot settle unrelated mail.
(= (receive)
   (let* (($_ (input-scope:reset)) ($_ (mail:reset)) ($_ (jobs:reset))
          ($came (case (collapse (once (catch (channel:arrived)))) ((($one) $one) ($nothing (Error receive "what arrived could not be read")))))
          ($ids (input-scope:ids)))
     (if (channel:hinders? $ids) (channel:plainly $ids $came) $came)))
(= (channel:arrived)
   (let $conversation (receive-channel)
     (if (mail:empty? $conversation)
       (channel:receive-mail-or-job)
       (channel:capture-conversation $conversation))))
; No single input may hold up all that comes behind it. Where the turn has failed
; three times in a row at the same one, the oldest of those waiting, the agent
; gets its plain words instead, cut short, and is told why.
!(bind! &channel-failing (new-state (FailingV1 "" 0 "")))
(= (channel:oldest $ids) (if (== $ids ()) "" (car-atom $ids)))
(= (channel:failed $why)
   (let* (($oldest (channel:oldest (input-scope:ids))) ((FailingV1 $before $times $_) (get-state &channel-failing)))
     (change-state! &channel-failing (FailingV1 $oldest (if (== $oldest $before) (+ $times 1) 1) $why))))
(= (channel:hinders? $ids) (if (channel:again? $ids) (let (FailingV1 $oldest $times $why) (get-state &channel-failing) (>= $times 3)) False))
; Whether the turn has failed at these already, so that this is another try.
(= (channel:again? $ids)
   (let (FailingV1 $oldest $times $why) (get-state &channel-failing) (if (== $ids ()) False (if (== $times 0) False (== (car-atom $ids) $oldest)))))
(= (channel:plainly $ids $came)
   (let* (((FailingV1 $oldest $times $why) (get-state &channel-failing)) ($reason (str:char-slice (format-args "{}" ($why)) 0 300))
          ($text (if (== (get-type $came) String) $came (format-args "{}" ($came)))) ($plain (json-stringify (JsonString (str:char-slice $text 0 2000)))))
     (str:join "" ("[arrived as " (str:join ", " $ids) "]\nYour turn failed " (repr $times) " times at this (" $reason "), so here are only its plain words, cut short where they are long. What comes after it goes on.\n" $plain))))
; A peer notification must not become the destination of a person's reply.
; A terminal-only session has a stable address across restarts.
(= (channel:console?)
   (or (system:env-nonempty? "GODELCLAW_CHAT") (get-state &mail-console-input)))
(= (channel:capture-conversation $conversation)
   (let $_
     (if (== (commchannel) telegram)
       (let $ids (tg:update-ids (tg:prepared-items)) (input-scope:prepare $ids))
       (input-scope:prepare (chat:presented-ids)))
     (if (input-scope:all-settled (input-scope:ids))
       (let $_ (input-scope:reset) (channel:receive-mail-or-job)) $conversation)))
; Transport diagnostics are observations, not fabricated deliveries. The
; direct receive APIs retain their diagnostic text; the loop logs it.
(= (channel:receive-mail-or-job)
   (let $mail (mail:receive)
     (if (mail:active?) $mail
       (let* (($_ (if (mail:empty? $mail) True (println! (MAIL_RECEIVE_UNAVAILABLE $mail))))
              ($job (jobs:receive)))
         (if (jobs:active?) $job
           (let $_ (if (mail:empty? $job) True (println! (JOB_RECEIVE_UNAVAILABLE $job))) ""))))))

;; Whether pending conversation may keep a parked agent waiting: see
;; tg:quiet-batch? and chat:quiet-batch?.
(= (channel:quiet-activity?)
   (if (== (commchannel) telegram) (tg:quiet-batch?) (chat:quiet-batch?)))
;; The turn that read a chat channel's messages is committed: they leave its
;; inbox. Telegram's batch is settled by tg:ack-activity-batch.
(= (channel:ack-chat)
   (if (== (commchannel) telegram) 1 (chat:ack (commchannel))))
;; Whether this wake may hand back the whole banked budget: see
;; tg:full-wake-batch?. Other channels and clients always may.
(= (channel:full-wake?)
   (if (== (commchannel) telegram) (tg:full-wake-batch?) True))
;; The arming allowance of the batch's routed sender.
(= (channel:wake-allowance)
   (tg:last-message-arm-loops))

; A subscription backoff may end on new human input. The failed turn still
; owns its presentation: neither poll nor receive here. NEXT only observes
; the service's queue; no seen mark, dispatch or acknowledgement is made.
(= (channel:retry-human?)
   (let* (($kind (commchannel))
          ($fresh (if (== $kind telegram)
                    (if (== (tg:socket) "") False (channel:retry-page))
                    (let $dir (chat:inbox $kind) (channel:retry-chat $dir (chat:names $dir))))))
     (if $fresh True (channel:retry-console))))
(= (channel:unpresented? $id)
   (if (or (== $id "") (is-alpha-member $id (input-scope:ids))) False
     (== (input-scope:settled $id) False)))
; Read the spool without chat:pending's cleanup of committed or broken files.
(= (channel:retry-chat $dir $names)
   (if (== $names ()) False
     (let* (($item (chat:item (path:join $dir (car-atom $names))))
            ($new (case $item
                    (((JsonObject $_) (if (is-alpha-member (chat:field $item "note") ("sender-wake" "addressed" "quiet"))
                                        (channel:unpresented? (chat:field $item "id")) False))
                     ($bad False)))))
       (if $new True (channel:retry-chat $dir (cdr-atom $names))))))
; Only accepted console submissions since the call started. A draft, an
; already presented id, a duplicate or an agent's mail cannot end the wait.
(= (channel:newer? $path $since)
   (case (fs:metadata $path no-follow-observed)
     (((fs:info-v2 $kind $_ $_ (fs:modified $s $ns) $_ $_ $_)
       (and (is-alpha-member $kind (directory regular)) (> (+ $s (/ $ns 1000000000.0)) $since)))
      ($other False))))
(= (channel:retry-console)
   (let* (($engine (system:getenv-or-default "METTACLAW_ENGINE_STATE_PATH" ""))
          ($since (health:stamp (health:read) "last_started_at")))
     (if (or (== $engine "") (<= $since 0)) False
       (let $dir (path:join (path:dirname $engine) "terminal-client/accepted")
         (if (channel:newer? $dir $since) (channel:accepted? $dir (chat:names $dir) $since) False)))))
(= (channel:accepted? $dir $names $since)
   (if (== $names ()) False
     (let* (($name (car-atom $names)) ($path (path:join $dir $name))
            ($new (if (channel:newer? $path $since)
                    (let* (($row (sf:native-object $path)) ($record (sf:get $row "record" JsonNull))
                           ($receipt (sf:get $row "receipt" JsonNull)) ($id (sf:get $record "id" "")))
                      (if (and (== (sf:get $receipt "status" "") "accepted")
                               (and (== $name (str:concat $id ".json")) (== (sf:get $receipt "id" "") $id)))
                        (if (and (== (sf:get $record "recipient" "") (mail:name))
                                 (case (str:split "/" (mail:terminal))
                                   ((($_ $client) (== $client (sf:get $record "sender" ""))) ($missing False))))
                          (channel:unpresented? (str:concat "mail:" $id)) False) False)) False)))
       (if $new True (channel:accepted? $dir (cdr-atom $names) $since)))))
; Keep a private cursor, never the received bodies. NEXT after a pending
; tail is idle until something follows it. UNKNOWN means the cursor was
; answered meanwhile: start again, still within this tick's read budget.
!(bind! &retry-page (new-state NoRetryScan))
(= (channel:retry-page)
   (let $until (+ (system:monotonic-ns) 200000000)
     (case (get-state &retry-page)
       (((RetryScan $after $count $groups) (channel:retry-next $after $count $groups 256 $until))
        ($new (channel:retry-next "" 0 () 256 $until))))))
(= (channel:retry-next $after $count $groups $left $until)
   (if (or (<= $left 0) (>= (system:monotonic-ns) $until))
     (let $_ (change-state! &retry-page (RetryScan $after $count $groups)) False)
     (case (cwp:call (tg:socket) 1 $after "" 200)
       (((cwp:reply 65 $task $body)
         (let* (($note (if (tg:seen? $task) False (channel:retry-input $body)))
                ($more (case $note (((CountGroup $chat) (cons-atom $chat $groups)) ($other $groups))))
                ($wake (case $note (((CountGroup $chat) (>= (tg:count-of $chat $more) (tg:wake-every $chat))) ($other $other)))))
           (if $wake (let $_ (change-state! &retry-page (RetryFound $task $count)) True)
             (channel:retry-next $task (+ $count 1) $more (- $left 1) $until))))
        ((cwp:reply 68 $_ $_) (channel:retry-next "" 0 () (- $left 1) $until))
        ($idle (let $_ (change-state! &retry-page (RetryScan $after $count $groups)) False))))))
; Only receive owns intake. On a wake beyond its first page, let it process
; earlier pages first, never skip them or acknowledge anything in the wait.
(= (channel:retry-prefix)
   (case (get-state &retry-page)
     ((NoRetryScan True)
      ((RetryFound $task $count)
       (let* (($_ (change-state! &retry-page NoRetryScan)) ($_ (tg:set poll-after "")))
         (channel:earlier-pages $task $count)))
      ($other (let $_ (change-state! &retry-page NoRetryScan) True)))))
(= (channel:earlier-pages $task $count)
   (if (or (< $count 256) (tg:seen? $task)) True
     (let $_ (tg:poll) (channel:earlier-pages $task (- $count 256)))))
(= (channel:retry-input $body)
   (case (catch (json-parse $body))
     (((JsonArray ((JsonString "input") $_ (JsonString "message") (JsonString $role) $update))
       (let* (($id (tg:str (tg:at $update "update_id"))) (($kind $message) (tg:message-of $update))
              ($from (tg:at $message "from")) ($sender (tg:str (tg:at $from "id")))
              ($text (tg:message-text $message)) ($chat (tg:at $message "chat"))
              ($group (if (== (tg:str (tg:at $chat "type")) "private") "" (tg:str (tg:at $chat "id")))))
         (if (or (or (== $id "") (is-alpha-member $id (input-scope:ids)))
                 (or (or (== $sender "") (tg:truthy (tg:at $from "is_bot")))
                     (or (tg:local-control? $text $sender) (and (== $text "") (not (tg:attachment? $message)))))) False
           (case (ap:decide telegram $sender $group (tg:addressed-to-me? $message $text) $role)
             (((AccessDecisionV1 record $note $_ $_ $_)
               (if (or (== $note silent) (!= (input-scope:settled $id) False)) False
                 (if (and (== $note quiet) (> (tg:wake-every $group) 1))
                   (if (== $kind "message") (CountGroup $group) False) True)))
              ($dropped False))))))
      ($other False))))

(= (channel:listen $seconds $enabled $resume)
   (tg:listen $seconds $enabled $resume))
(= (channel:sleep-until-message $seconds $enabled)
   (tg:sleep-until-message $seconds $enabled))

(= (lastMessageIsHuman)
   (if (or (mail:active?) (jobs:active?)) False
   (if (== (commchannel) telegram)
       (== (tg:last-message-is-human) 1)
       True)))

; One operation, whether the author is a model or a watch.
(= (channel:person)
   (if (channel:console?) "terminal"
     (if (== (commchannel) telegram)
       (let $chat (if (== (tg:primary) "") (tg:get personal-chat "") (tg:primary))
         (if (or (== $chat "") (str:starts-with $chat "-")) ""
           (str:concat "telegram:" $chat)))
       (repr (commchannel)))))
(= (channel:for-request $chat)
   (if (== $chat "terminal") "terminal"
     (if (and (== (get-type $chat) String) (== (commchannel) telegram))
       (if (tg:private? $chat) (str:concat "telegram:" $chat) (channel:person))
       (channel:person))))
(= (channel:default)
   (if (== (system:getenv-or-default "METTACLAW_OBSERVED_STRATEGY" "0") "1")
     (let $focus (turn:focus)
       (case (state:ledger "request-context" ($focus))
         (((context $chat $_) (channel:for-request $chat))
          ($other (channel:person)))))
     (channel:person)))
(= (channel:route $place)
   (case $place
     (("terminal" (ViaMail "terminal"))
      ("telegram" (if (== (tg:primary) "") NoRoute (ViaTelegram (tg:primary))))
      ($other (if (and (not (== (commchannel) telegram)) (== $place (repr (commchannel))))
                (ViaChat (commchannel))
                (if (and (str:starts-with $place "telegram:") (> (str:char-length (str:trim $place)) 9))
                  (ViaTelegram (str:char-slice $place 9 (str:char-length $place)))
                  (if (and (str:starts-with $place "mail:") (> (str:char-length $place) 5))
                    (ViaMail (str:char-slice $place 5 (str:char-length $place)))
                    (case (str:split "/" $place)
                      ((($account $agent) (ViaMail $place)) ($bad NoRoute))))))))))
(= (channel:known? $place)
   (case (channel:route $place)
     (((ViaMail $who) (if (mail:enabled?)
         (case (mail:route $who) (((mail:route-to $_ $_) True) ($bad False))) False))
      ((ViaTelegram $id) (and (!= (str:trim $id) "") (!= (tg:socket) "")))
      ((ViaChat $kind) True)
      ($other False))))
(= (channel:available)
   (str:join ", " (filter-atom
     ((if (and (mail:enabled?) (not (== (mail:terminal) ""))) "terminal" "")
      (if (== (tg:socket) "") "" "telegram:CHAT_ID")
      (if (== (commchannel) telegram) "" (repr (commchannel)))
      (if (mail:enabled?) "mail:NAME" "")) $name (not (== $name "")))))
(= (channel:missing $place)
   (let $places (channel:available)
     (str:join "" ("send failed: " (if (== $place "") "no personal reply destination" (str:concat "unknown destination " $place))
       (if (== $places "") "" (str:concat "; available: " $places))))))
(= (channel:body $msg)
   (utils:decode-safe (string-replace $msg "\n" "\\n")))
(= (send $msg) (send (channel:default) $msg))
(= (send $place $msg) (channel:deliver $place (channel:body $msg) ""))
(= (channel:deliver $place $body $key)
   (case (channel:route $place)
     (((ViaMail $to) (if (== $key "") (mail:send $to $body)
                        (mail:send-id $to $body (str:byte-slice (str:sha256 $key) 0 32))))
      ((ViaTelegram $id) (if (== $key "") (tg:send-effect $body $id) (tg:send $body $id)))
      ((ViaChat $kind) (chat:send $kind $body))
      ($unknown (channel:missing $place)))))
(= (channel:positive-receipt? $result)
   (or (str:starts-with $result "MAILED ")
       (or (str:starts-with $result "sent message ") (str:starts-with $result "durably queued: "))))
(= (send-telegram-chat $chat_id $msg)
   (send (str:concat "telegram:" (format-args "{}" (cons-atom $chat_id ()))) $msg))

;; Clean up after a test send: delete your own last k messages to a chat,
;; newest first, using the ids recorded when they were sent. Only your own
;; messages, only within Telegram's 48h window.
(= (delete-my-recent $chat_id $k)
   (tg:delete-my-recent (format-args "{}" (cons-atom $chat_id ())) $k))

;; Exact-address cleanup for a receipt-backed bot-owned Telegram message.
;; Legacy ids absent from the own-send ledger require the authenticated
;; operator's /delete fast path; group-admin deletion authority is not exposed
;; through the model skill.
(= (delete-message-exact $chat_id $message_id)
   (tg:delete-recorded (format-args "{}" (cons-atom $chat_id ())) $message_id))

;Search the internet: one query, or up to six in one command, searched
;together and merged fairly (each result tagged with its query, Q1..Q6).
(= (search $msg)
   (let $query (utils:decode-safe $msg)
        (search:lines $query)))
(= (search:decoded $queries) (map-atom $queries $q (utils:decode-safe $q)))
(= (search $a $b) (search:batch (search:decoded ($a $b))))
(= (search $a $b $c) (search:batch (search:decoded ($a $b $c))))
(= (search $a $b $c $d) (search:batch (search:decoded ($a $b $c $d))))
(= (search $a $b $c $d $e) (search:batch (search:decoded ($a $b $c $d $e))))
(= (search $a $b $c $d $e $f) (search:batch (search:decoded ($a $b $c $d $e $f))))

;Read a web page as text (JavaScript runs); with a second argument, only the
;passages around each match of that text.
(= (read-url $url) (web:read (utils:decode-safe $url) ""))
(= (find-in-url $url $phrase) (web:read (utils:decode-safe $url) (utils:decode-safe $phrase)))

;Browse like a person: (browse "open" URL), then click, fill, press, back,
;scroll, text, snapshot and close, on elements by reference (@e1, ...).
(= (browse $verb) (browse:command (utils:decode-safe $verb) "" ""))
(= (browse $verb $a) (browse:command (utils:decode-safe $verb) (utils:decode-safe $a) ""))
(= (browse $verb $a $b) (browse:command (utils:decode-safe $verb) (utils:decode-safe $a) (utils:decode-safe $b)))
(= (read-url $url $find) (web:read (utils:decode-safe $url) (utils:decode-safe $find)))

(= (search-tavily $msg)
   (let $query (utils:decode-safe $msg)
        (search:run "tavily" $query)))

(= (search-ddg $msg)
   (let $query (utils:decode-safe $msg)
        (search:run "ddg" $query)))

;; On-demand short-term recall for any chat the bot is in: last $k messages
;; (both sides) from the local update log, matched by chat title or id.
(= (recent-messages $chat $k)
   (tg:recent-activity $k $chat 0))

(= (recent-messages $chat $k $chars)
   (tg:recent-activity $k $chat $chars))
