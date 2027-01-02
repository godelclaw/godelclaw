; Lila's Telegram client, in MeTTa.
;
; The CeTTa Telegram channel service owns the bot: it polls, routes, records
; every update before anyone sees it, sends, and answers operator commands.
; This client is Lila's side of it. It reads the service's tasks through
; lib/cwp, turns messages into her activity, keeps her conversation ledger,
; arms her loop by sender, sends and deletes through the service, rests until
; she is woken, and answers the operator commands the service asks about.
;
; One store: an incoming message stays pending in the service until the
; turn that read it is in history (tg:ack-activity-batch). A restart reads
; it again from the service; there is no offset or receipt file here.
;
; Attachments and uploads go through channels/telegram_files.metta, which
; calls the Bot API directly. Python still provides, through
; channels/telegram.py, the readers her Python context code uses, which read
; state this client publishes there. Arming energy is channels/energy.metta's.

!(import! &self str)
!(import! &self json)
!(import! &self fs)
!(import! &self cwp)
!(import! &self system)
!(import! &self (library path))
!(import! &self ./src/progress_receipt_cetta.metta)
!(import! &self ./src/message_head.metta)
!(import! &self ./src/working_state_cetta.metta)
!(import! &self ./src/boot_state_cetta.metta)
!(import! &self ./channels/energy.metta)
!(import! &self ./channels/access_policy.metta)
!(import! &self ./channels/telegram_control_input.metta)
!(import! &self ./channels/telegram_notice_cleanup.metta)
!(import! &self ./channels/telegram_files.metta)
!(import! &self ./src/job_io)
!(import! &self ./src/activity_source_cetta.metta)
!(import! &self ./src/runtime_events_cetta.metta)
!(import! &self ./src/state_file_cetta.metta)
!(import! &self ./src/mail)
; The native idle provider initializes native memory.
!(import! &self ./src/idle_cetta)
!(import! &self ./src/lifecycle_cetta.metta)
!(import! &self ./src/text_cetta.metta)

;; ---------------------------------------------------------------- lists
;; A list built by cons-atom onto a computed tail may be an open PeTTa cell.
;; car-atom and cdr-atom read both kinds; decons-atom inside an equation and
;; native operations such as str:join do not on every engine path. So lists
;; are taken apart with tg:uncons, and a list built here is made flat with
;; tg:list before a native operation reads it.
(= (tg:uncons $items)
   (let $head (car-atom $items)
     (let $tail (cdr-atom $items) ($head $tail))))
(= (tg:items $items)
   (if (== $items ()) (empty)
     (superpose ((car-atom $items) (tg:items (cdr-atom $items))))))
(= (tg:list $items) (collapse (tg:items $items)))

;; ---------------------------------------------------------------- state
;; add-atom stores its argument as data: every value is bound with let
;; before it is added.

(= (tg:get $name $default)
   (case (collapse (match &self (tg:var $name $value) $value))
     ((() $default)
      (($value) $value)
      ($many (car-atom $many)))))

(= (tg:set $name $value)
   (let $old (collapse (match &self (tg:var $name $v) $v))
     (let $gone (tg:drop-vars $name $old)
       (let $added (add-atom &self (tg:var $name $value)) $value))))

(= (tg:drop-vars $name $values)
   (if (== $values ()) ()
     (let ($head $tail) (tg:uncons $values)
       (let $gone (remove-atom &self (tg:var $name $head))
         (tg:drop-vars $name $tail)))))

(= (tg:next-number $name)
   (let $n (+ (tg:get $name 0) 1) (tg:set $name $n)))

;; -------------------------------------------------------- configuration

(= (tg:env $name $default) (system:getenv-or-default $name $default))

(= (tg:split-ids $raw)
   (tg:nonempty (tg:trim-all (str:split "," $raw))))
(= (tg:trim-all $items)
   (if (== $items ()) ()
     (let ($head $tail) (tg:uncons $items)
       (let $trimmed (str:trim $head)
         (let $rest (tg:trim-all $tail) (cons-atom $trimmed $rest))))))
(= (tg:nonempty $items)
   (if (== $items ()) ()
     (let ($head $tail) (tg:uncons $items)
       (let $rest (tg:nonempty $tail)
         (if (== $head "") $rest (cons-atom $head $rest))))))

(= (tg:member $x $items)
   (if (== $items ()) False
     (let ($head $tail) (tg:uncons $items)
       (if (== $x $head) True (tg:member $x $tail)))))

; Comma-separated ids, compared as text.
(= (tg:csv $raw) (str:join "" (str:split " " $raw)))
(= (tg:csv-member? $id $raw)
   (let $haystack (format-args ",{}," ((tg:csv $raw)))
     (let $needle (format-args ",{}," ($id))
       (case (str:find $haystack $needle)
         (((TextNotFound $n) False)
          ($at True))))))
(= (tg:csv-empty? $raw) (== (str:join "" (str:split "," (tg:csv $raw))) ""))

(= (tg:socket) (tg:env "METTACLAW_TELEGRAM_SERVICE_SOCKET" ""))
(= (tg:ledger) (tg:env "METTACLAW_TELEGRAM_LOG_PATH" ""))
(= (tg:primary) (str:trim (tg:env "METTACLAW_TELEGRAM_PRIMARY_CHAT_ID" "")))
(= (tg:timeout-ms)
   (let $s (tg:env "METTACLAW_TELEGRAM_SERVICE_TIMEOUT" "30")
     (let $n (parse $s) (if (< $n 1) 1000 (* 1000 $n)))))

; An owner: an operator, or an owner the access policy names.
(= (tg:operator? $id)
   (if (== $id "") False (ap:owner-of? telegram $id)))

;; ------------------------------------------------------------ json data
;; Compatibility JSON values: (JsonObject ((JsonPair key value) ...)),
;; (JsonArray (...)), (JsonString s), (JsonNumber lexeme), (JsonBool b),
;; JsonNull. A missing field is JsonNull.

(= (tg:at $object $key)
   (case $object
     (((JsonObject $pairs) (tg:pair $pairs $key))
      ($other JsonNull))))
(= (tg:pair $pairs $key)
   (if (== $pairs ()) JsonNull
     (let ($head $tail) (tg:uncons $pairs)
       (case $head
         (((JsonPair $key $value) $value)
          ($other (tg:pair $tail $key)))))))

; The value as Python's str() of a JSON scalar would show it; "" if absent.
(= (tg:str $value)
   (case $value
     (((JsonString $s) $s)
      ((JsonNumber $n) $n)
      ((JsonBool $b) (if $b "True" "False"))
      ($other ""))))

; Python truthiness of a JSON value.
(= (tg:truthy $value)
   (case $value
     ((JsonNull False)
      ((JsonBool $b) (if $b True False))
      ((JsonString "") False)
      ((JsonNumber "0") False)
      ((JsonObject ()) False)
      ((JsonArray ()) False)
      ($other True))))

(= (tg:jstr $s) (JsonString $s))
(= (tg:jbool $b) (if $b (JsonBool True) (JsonBool False)))
(= (tg:jnum $n) (JsonNumber (format-args "{}" ($n))))
(= (tg:quote $s) (json-stringify (JsonString $s)))

;; ------------------------------------------------------------ transport

(= (tg:call $code $name $body)
   (let $path (tg:socket) (cwp:call $path $code $name $body 5000)))

; Pending tasks after the given task, oldest first, up to limit.
(= (tg:tasks-after $after $limit)
   (if (== $limit 0) ()
     (case (tg:call 1 $after "")
       (((cwp:reply 65 $task $body)
         (let $rest (tg:tasks-after $task (- $limit 1))
           (cons-atom ($task $body) $rest)))
        ($other ())))))

(= (tg:acknowledge $task)
   (case (tg:call 2 $task "[]")
     (((cwp:reply 66 $n $b) True)
      ((cwp:reply 68 $n $b) True)
      ($other False))))

(= (tg:answer-task $task $text)
   (let $cut (if (> (str:char-length $text) 3800) (str:char-slice $text 0 3800) $text)
     (let $body (json-stringify (JsonArray ((JsonString "answer") (JsonString $cut))))
       (case (tg:call 2 $task $body)
         (((cwp:reply 66 $n $b) True)
          ((cwp:reply 68 $n $b) True)
          ((cwp:reply 69 $n $b) True)
          ($other False))))))

;; --------------------------------------------------------------- clocks

; Clocks and keys are native.
!(import! &self ./channels/telegram_clock.metta)
(= (tg:now-iso)
   (tg-clock:now-iso))
(= (tg:now) (tg-clock:now))
(= (tg:clock $epoch)
   (if (== $epoch "") ""
     (tg-clock:local-clock $epoch)))
(= (tg:sleep $seconds)
   (tg-clock:sleep $seconds))
(= (tg:pad20 $number)
   (tg-clock:pad20 $number))
(= (tg:rest-notice-text $left)
   (tg-clock:rest-notice-text $left (tg-clock:now)))

;; ------------------------------------------------------------ formatting

; Lengths and cuts count Unicode scalars (str:char-*), as Python does; the
; byte-based str:byte-length and str:byte-slice could split a UTF-8 sequence.
(= (tg:compact $text $limit)
   (let $flat (str:join " " (str:split-whitespace $text))
     (if (> (str:char-length $flat) $limit)
       (let $head (str:char-slice $flat 0 (- $limit 1)) (str:concat $head "…"))
       $flat)))

; key="value" for a present value, () when empty.
(= (tg:field $key $text)
   (let $value (tg:compact $text 160)
     (if (== $value "") ()
       (let $quoted (tg:quote $value) ((format-args "{}={}" ($key $quoted)))))))
(= (tg:flag $key $truth)
   ((format-args "{}={}" ($key (if $truth "true" "false")))))

(= (tg:display-user $user)
   (if (not (tg:truthy $user)) ""
     (let $username (tg:str (tg:at $user "username"))
       (if (not (== $username "")) (str:concat "@" $username)
         (let $first (tg:str (tg:at $user "first_name"))
           (if (not (== $first "")) $first (tg:str (tg:at $user "id"))))))))

(= (tg:display-chat $chat)
   (if (not (tg:truthy $chat)) ""
     (let $title (tg:str (tg:at $chat "title"))
       (if (not (== $title "")) $title
         (let $username (tg:str (tg:at $chat "username"))
           (if (not (== $username "")) (str:concat "@" $username)
             (let $first (tg:str (tg:at $chat "first_name"))
               (if (not (== $first "")) $first (tg:str (tg:at $chat "id"))))))))))

(= (tg:message-text $message)
   (let $text (tg:str (tg:at $message "text"))
     (if (not (== $text "")) $text (tg:str (tg:at $message "caption")))))

(= (tg:excerpt $message)
   (if (not (tg:truthy $message)) "" (tg:compact (tg:message-text $message) 180)))

(= (tg:append $front $back)
   (if (== $front ()) $back
     (let ($head $tail) (tg:uncons $front)
       (let $rest (tg:append $tail $back) (cons-atom $head $rest)))))
(= (tg:concat-lists $lists)
   (if (== $lists ()) ()
     (let ($head $tail) (tg:uncons $lists)
       (let $rest (tg:concat-lists $tail) (tg:append $head $rest)))))

(= (tg:forward-fields $message)
   (let $origin (tg:at $message "forward_origin")
     (if (tg:truthy $origin)
       (let $type (tg:str (tg:at $origin "type"))
         (let $who
              (if (== $type "user")
                (let $user (tg:at $origin "sender_user")
                  (tg:concat-lists ((tg:field "forward_from" (tg:display-user $user))
                                    (tg:field "forward_from_id" (tg:str (tg:at $user "id"))))))
                (if (== $type "hidden_user")
                  (tg:field "forward_from" (tg:str (tg:at $origin "sender_user_name")))
                  (if (or (== $type "chat") (== $type "channel"))
                    (let $c1 (tg:at $origin "sender_chat")
                      (let $chat (if (tg:truthy $c1) $c1 (tg:at $origin "chat"))
                        (tg:concat-lists ((tg:field "forward_from_chat" (tg:display-chat $chat))
                                          (tg:field "forward_from_chat_id" (tg:str (tg:at $chat "id")))))))
                    ())))
           (tg:concat-lists ((tg:flag "forwarded" True) (tg:field "forward_type" $type) $who
                             (tg:field "forward_message_id" (tg:str (tg:at $origin "message_id")))
                             (tg:field "forward_signature" (tg:str (tg:at $origin "author_signature")))))))
       (let $user (tg:at $message "forward_from")
         (let $chat (tg:at $message "forward_from_chat")
           (let $name (tg:str (tg:at $message "forward_sender_name"))
             (if (or (tg:truthy $user) (or (tg:truthy $chat) (not (== $name ""))))
               (let $shown (tg:display-user $user)
                 (tg:concat-lists ((tg:flag "forwarded" True)
                                   (tg:field "forward_from" (if (== $shown "") $name $shown))
                                   (tg:field "forward_from_id" (tg:str (tg:at $user "id")))
                                   (tg:field "forward_from_chat" (tg:display-chat $chat))
                                   (tg:field "forward_from_chat_id" (tg:str (tg:at $chat "id")))
                                   (tg:field "forward_signature" (tg:str (tg:at $message "author_signature"))))))
               (tg:flag "forwarded" False))))))))

(= (tg:reply-fields $message)
   (let $reply (tg:at $message "reply_to_message")
     (let $external (tg:at $message "external_reply")
       (let $quote (tg:at $message "quote")
         (let $own
              (if (tg:truthy $reply)
                (let $sender (tg:at $reply "from")
                  (tg:concat-lists ((tg:flag "is_reply" True)
                                    (tg:field "reply_to_message_id" (tg:str (tg:at $reply "message_id")))
                                    (tg:field "reply_to_from" (tg:display-user $sender))
                                    (tg:field "reply_to_from_id" (tg:str (tg:at $sender "id")))
                                    (tg:field "reply_to_chat" (tg:display-chat (tg:at $reply "chat")))
                                    (tg:field "reply_to_excerpt" (tg:excerpt $reply)))))
                (tg:flag "is_reply" False))
           (let $ext
                (if (tg:truthy $external)
                  (tg:concat-lists ((tg:field "external_reply_origin" (json-stringify (tg:at $external "origin")))
                                    (tg:field "external_reply_excerpt" (tg:excerpt $external))))
                  ())
             (let $q (if (tg:truthy $quote) (tg:field "quote" (tg:str (tg:at $quote "text"))) ())
               (tg:concat-lists ($own $ext $q)))))))))

(= (tg:format-message $update $kind $message $text)
   (tg:format-message $update $kind $message $text ""))
; PROVENANCE, the access policy's label for a sender who is not trusted, is
; shown with the sender.
(= (tg:format-message $update $kind $message $text $provenance)
   (let $chat (tg:at $message "chat")
     (let $sender (tg:at $message "from")
       (let $sender-chat (tg:at $message "sender_chat")
         (let $via (tg:at $message "via_bot")
           (let $header
                (tg:concat-lists (("telegram")
                                  (tg:field "update_id" (tg:str (tg:at $update "update_id")))
                                  (tg:field "kind" $kind)
                                  (tg:field "chat_id" (tg:str (tg:at $chat "id")))
                                  (tg:field "chat_type" (tg:str (tg:at $chat "type")))
                                  (tg:field "chat_title" (tg:display-chat $chat))
                                  (tg:field "message_id" (tg:str (tg:at $message "message_id")))
                                  (tg:field "sent_at" (tg:clock (tg:str (tg:at $message "date"))))
                                  (tg:field "edited_at" (tg:clock (tg:str (tg:at $message "edit_date"))))
                                  (tg:field "thread_id" (tg:str (tg:at $message "message_thread_id")))
                                  (tg:flag "is_topic" (tg:truthy (tg:at $message "is_topic_message")))
                                  (tg:field "from" (tg:display-user $sender))
                                  (tg:field "name" (tg:str (tg:at $sender "first_name")))
                                  (tg:field "from_id" (tg:str (tg:at $sender "id")))
                                  (tg:flag "from_is_bot" (tg:truthy (tg:at $sender "is_bot")))
                                  (tg:field "provenance" $provenance)
                                  (tg:field "sender_chat" (tg:display-chat $sender-chat))
                                  (tg:field "sender_chat_id" (tg:str (tg:at $sender-chat "id")))
                                  (tg:field "via_bot" (tg:display-user $via))
                                  (tg:flag "automatic_forward" (tg:truthy (tg:at $message "is_automatic_forward")))
                                  (tg:forward-fields $message)
                                  (tg:reply-fields $message)))
             (let $line (str:join " " (tg:list $header))
               (let $words (heard:words $text) (format-args "[{}]\n{}" ($line $words))))))))))

;; -------------------------------------------------------------- ledger
;; The append-only conversation ledger, one JSON object per line, in the
;; format the Python readers (conversation window, recent activity) expect.

(= (tg:ledger-append $record)
   (let $path (tg:ledger)
     (if (== $path "") True
       (let $line (json-stringify $record)
         (let $done (fs:append-text $path (str:concat $line "\n")) True)))))

(= (tg:log-update $update $kind $message $allowed $queued $note)
   (tg:log-update $update $kind $message $allowed $queued $note ""))
(= (tg:log-update $update $kind $message $allowed $queued $note $provenance)
   (let $chat (tg:at $message "chat")
     (let $sender (tg:at $message "from")
       (let $stamp (tg:now-iso)
         (tg:ledger-append
           (tg:labelled $provenance
           (JsonObject ((JsonPair "received_at" (JsonString $stamp))
                        (JsonPair "update_id" (tg:at $update "update_id"))
                        (JsonPair "kind" (JsonString $kind))
                        (JsonPair "allowed" (tg:jbool $allowed))
                        (JsonPair "queued" (tg:jbool $queued))
                        (JsonPair "note" (JsonString $note))
                        (JsonPair "chat_id" (JsonString (tg:str (tg:at $chat "id"))))
                        (JsonPair "chat_type" (JsonString (tg:str (tg:at $chat "type"))))
                        (JsonPair "chat_title" (JsonString (tg:display-chat $chat)))
                        (JsonPair "message_id" (tg:at $message "message_id"))
                        (JsonPair "from" (JsonString (tg:display-user $sender)))
                        (JsonPair "from_id" (JsonString (tg:str (tg:at $sender "id"))))
                        (JsonPair "from_is_bot" (tg:jbool (tg:truthy (tg:at $sender "is_bot"))))
                        (JsonPair "text" (if $allowed (tg:at $message "text") JsonNull))
                        (JsonPair "caption" (if $allowed (tg:at $message "caption") JsonNull))
                        (JsonPair "raw" (if $allowed $update JsonNull))))))))))
; A ledger record with the provenance label, when there is one, last.
(= (tg:labelled $provenance $record)
   (if (== $provenance "") $record
     (case $record
       (((JsonObject $pairs)
         (JsonObject (collapse (superpose ((tg:items $pairs) (JsonPair "provenance" (JsonString $provenance)))))))
        ($other $other)))))

(= (tg:log-outbound $chat $text $message-id)
   (let $stamp (tg:now-iso)
     (let $title (tg:chat-title $chat)
       (tg:ledger-append
         (JsonObject ((JsonPair "received_at" (JsonString $stamp))
                      (JsonPair "kind" (JsonString "outbound"))
                      (JsonPair "allowed" (tg:jbool True))
                      (JsonPair "queued" (tg:jbool False))
                      (JsonPair "note" (JsonString "own_send"))
                      (JsonPair "chat_id" (JsonString $chat))
                      (JsonPair "chat_title" (JsonString $title))
                      (JsonPair "from" (JsonString "me"))
                      (JsonPair "from_is_bot" (tg:jbool True))
                      (JsonPair "message_id" (if (== $message-id None) JsonNull (tg:jnum $message-id)))
                      (JsonPair "text" (JsonString $text))))))))

(= (tg:log-own-delete $chat $message-id $note)
   (let $stamp (tg:now-iso)
     (tg:ledger-append
       (JsonObject ((JsonPair "received_at" (JsonString $stamp))
                    (JsonPair "kind" (JsonString "outbound_delete"))
                    (JsonPair "allowed" (tg:jbool True))
                    (JsonPair "queued" (tg:jbool False))
                    (JsonPair "note" (JsonString $note))
                    (JsonPair "chat_id" (JsonString $chat))
                    (JsonPair "from" (JsonString "me"))
                    (JsonPair "from_is_bot" (tg:jbool True))
                    (JsonPair "message_id" (tg:jnum $message-id))
                    (JsonPair "text" JsonNull))))))

(= (tg:chat-title $chat)
   (case (collapse (match &self (tg:title $chat $title) $title))
     ((($title) $title)
      ($other $chat))))

(= (tg:remember-title $chat $title)
   (if (== $title "") ()
     (let $old (collapse (match &self (tg:title $chat $t) $t))
       (let $gone (tg:drop-titles $chat $old)
         (let $added (add-atom &self (tg:title $chat $title))
           (tg:write-published))))))
(= (tg:drop-titles $chat $titles)
   (if (== $titles ()) ()
     (let ($head $tail) (tg:uncons $titles)
       (let $gone (remove-atom &self (tg:title $chat $head)) (tg:drop-titles $chat $tail)))))

;; ------------------------------------------------------------- energy
;; Per-sender arming tiers: channels/energy.metta.

(= (tg:tier? $tier) (energy:tier? $tier))
(= (tg:tier-for $sender-id) (energy:tier-for $sender-id))
(= (tg:tier-loops $tier) (energy:tier-loops $tier))

;; ----------------------------------------------------------- activity

(= (tg:activity-add $task $chat $text $from-bot $tier $update-id $wake)
   (let $seq (tg:next-number activity-seq)
     (let $added (add-atom &self (tg:pending $seq $task $chat $text $from-bot $tier $update-id))
       (let $epoch (tg:next-number activity-epoch)
         (let $published (tg:publish "activity_epoch" $epoch)
           (if (== $wake False) True (tg:wake-request $wake)))))))

; A message from intake also records its kind and whether its sender wakes the
; agent, for the group wake count below. Other activity carries no such note.
; Notes: sender-wake for the operator or a wake peer, addressed for a message
; that mentions or replies to this bot, quiet otherwise.
(= (tg:activity-add-kind $kind $task $chat $text $from-bot $tier $update-id $wake)
   (let $note (if (not (== $wake False)) sender-wake (if (== $kind addressed) addressed quiet))
     (let $meta (add-atom &self (tg:item-meta $update-id $kind $note))
       (tg:activity-add $task $chat $text $from-bot $tier $update-id $wake))))

; NOTE is the access policy's: sender-wake, addressed, quiet, or silent for a
; message that never wakes the agent by itself.
(= (tg:activity-add-noted $note $kind $task $chat $text $from-bot $tier $update-id $reason)
   (let $meta (add-atom &self (tg:item-meta $update-id $kind $note))
     (tg:activity-add $task $chat $text $from-bot $tier $update-id (if (== $note sender-wake) $reason False))))

(= (tg:count-kind $kind $message $text)
   (if (tg:addressed-to-me? $message $text) addressed $kind))
(= (tg:addressed-to-me? $message $text)
   (let $me (str:lower (tg:env "METTACLAW_TELEGRAM_BOT_USERNAME" ""))
     (if (== $me "") False
       (or (case (str:find (str:lower $text) (str:concat "@" $me))
             (((TextNotFound $_) False) ($at True)))
           (== (str:lower (tg:str (tg:at (tg:at (tg:at $message "reply_to_message") "from") "username")))
               $me)))))

;; -------------------------------------------------------- group wakes
;; METTACLAW_TELEGRAM_GROUP_WAKE_EVERY lists CHAT:N pairs. While the agent is
;; parked, ordinary messages in such a group keep waiting until N new ones are
;; pending there. Edits wait with them but do not count. A message from a wake
;; sender (the operator or a wake peer) and any other activity wake it as before.
(= (tg:wake-every $chat)
   (tg:wake-every-in (str:split "," (tg:env "METTACLAW_TELEGRAM_GROUP_WAKE_EVERY" "")) $chat))
(= (tg:wake-every-in $pairs $chat)
   (if (== $pairs ()) 1
     (let ($head $tail) (tg:uncons $pairs)
       (let $parts (str:split ":" (str:trim $head))
         (if (and (== (size-atom $parts) 2) (== (str:trim (car-atom $parts)) $chat))
           (tg:positive-count (str:trim (car-atom (cdr-atom $parts))))
           (tg:wake-every-in $tail $chat))))))
(= (tg:positive-count $text)
   (if (or (== $text "") (not (str:is-all-in digit $text))) 1
     (max 1 (str:string->number $text))))

; True when every pending item is a quiet message in a counted group, and no
; such group has reached its count, or a silent one, which never wakes the
; agent by itself.
(= (tg:quiet-batch?)
   (let $items (tg:uncommitted (tg:pending-items))
     (if (== $items ()) False (tg:quiet-items $items ()))))
(= (tg:quiet-items $items $counted)
   (if (== $items ()) (tg:below-counts $counted $counted)
     (let ($head $tail) (tg:uncons $items)
       (let ($seq $task $chat $text $bot $tier $uid) $head
         (let $meta (collapse (match &self (tg:item-meta $uid $kind $wake) ($kind $wake)))
           (if (== $meta ()) False
             (let ($kind $wake) (car-atom $meta)
               (if (== $wake silent) (tg:quiet-items $tail $counted)
                 (if (or (not (== $wake quiet)) (<= (tg:wake-every $chat) 1)) False
                   (tg:quiet-items $tail
                     (if (== $kind "message") (cons-atom $chat $counted) $counted)))))))))))
; True when the pending batch may hand back the whole banked budget: it is
; empty (mail or a job woke the agent), or holds a message from the operator
; or a wake peer, or activity with no intake note (a runtime event).
(= (tg:full-wake-batch?)
   (let $items (tg:uncommitted (tg:pending-items))
     (if (== $items ()) True (tg:any-full-wake $items))))
(= (tg:any-full-wake $items)
   (if (== $items ()) False
     (let ($head $tail) (tg:uncons $items)
       (let ($seq $task $chat $text $bot $tier $uid) $head
         (let $meta (collapse (match &self (tg:item-meta $uid $kind $note) $note))
           (if (or (== $meta ()) (== (car-atom $meta) sender-wake)) True
             (tg:any-full-wake $tail)))))))

(= (tg:below-counts $chats $all)
   (if (== $chats ()) True
     (let ($head $tail) (tg:uncons $chats)
       (if (>= (tg:count-of $head $all) (tg:wake-every $head)) False
         (tg:below-counts $tail $all)))))
(= (tg:count-of $x $items)
   (if (== $items ()) 0
     (let ($head $tail) (tg:uncons $items)
       (+ (if (== $head $x) 1 0) (tg:count-of $x $tail)))))

(= (tg:forget-meta $uid)
   (let* (($_ (iq:forget operator-event $uid))
          ($notes (collapse (match &self (tg:item-meta $uid $kind $wake) (tg:item-meta $uid $kind $wake)))))
     (tg:remove-notes $notes)))
(= (tg:remove-notes $notes)
   (if (== $notes ()) ()
     (let ($head $tail) (tg:uncons $notes)
       (let $gone (remove-atom &self $head) (tg:remove-notes $tail)))))

(= (tg:pending-items)
   (collapse (match &self (tg:pending $seq $task $chat $text $bot $tier $uid)
               ($seq $task $chat $text $bot $tier $uid))))

(= (tg:prepared-items)
   (let $upto (tg:get prepared-upto 0)
     (tg:upto (tg:pending-items) $upto)))
(= (tg:upto $items $limit)
   (if (== $items ()) ()
     (let ($head $tail) (tg:uncons $items)
       (let $rest (tg:upto $tail $limit)
         (let ($seq $task $chat $text $bot $tier $uid) $head
           (if (<= $seq $limit) (cons-atom $head $rest) $rest))))))

(= (tg:sorted-items $items) (sort-atom $items))

(= (tg:texts $items)
   (if (== $items ()) ()
     (let ($head $tail) (tg:uncons $items)
       (let ($seq $task $chat $text $bot $tier $uid) $head
         (let $rest (tg:texts $tail) (cons-atom $text $rest))))))

(= (tg:update-ids $items)
   (if (== $items ()) ()
     (let ($head $tail) (tg:uncons $items)
       (let ($seq $task $chat $text $bot $tier $uid) $head
         (let $rest (tg:update-ids $tail)
           (if (== $uid "") $rest (cons-atom $uid $rest)))))))

; A later group message can arm the turn without displacing a personal reply.
(= (tg:batch-person $items)
   (let $people (unique-atom (collapse (let ($_ $_ $chat $_ $bot $_ $_) (superpose $items)
          (if (or $bot (or (== $chat "runtime") (not (tg:private? $chat)))) (empty) $chat))))
     (case $people ((() "") (($one) $one) ($many "multiple")))))
(= (tg:remember-person $items)
   (let* (($chat (tg:batch-person $items)) ($_ (tg:set batch-person $chat)))
     (if (== $chat "") () (tg:set personal-chat (if (== $chat "multiple") "" $chat)))))

; Reply routing and arming follow the newest human message, else the newest
; message; a batch of runtime events only arms a burst.
(= (tg:route-batch $items $human $newest $runtime)
   (if (== $items ())
     (if (not (== $human ())) $human
       (if (not (== $newest ())) $newest
         (if (not (== $runtime ())) (runtime $runtime) ())))
     (let ($head $tail) (tg:uncons $items)
       (let ($seq $task $chat $text $bot $tier $uid) $head
         ;; A runtime item from a peer (a sibling's mail) leaves the batch
         ;; non-human unless another runtime item in it is not from a peer.
         (if (== $chat "runtime")
           (tg:route-batch $tail $human $newest
             (if $bot (if (== $runtime ()) (peer $tier) $runtime) $tier))
           (tg:route-batch $tail (if $bot $human ($chat $bot $tier)) ($chat $bot $tier) $runtime))))))

(= (tg:ledger-size)
   (let $path (tg:ledger)
     (if (== $path "") 0 (tg:file-size $path))))
; A file's size in bytes; 0 when there is none.
(= (tg:file-size $path) (let $size (fs:size $path) (if (== (get-type $size) Number) $size 0)))

(= (tg:activity-batch)
   (let $recovered (tg:recover-committed (tg:pending-items))
   (let $polled (tg:poll)
       ;; A fresh request includes all input that is now pending. Keeping an
       ;; older nonempty presentation forever would deadlock the stale-input
       ;; guard when steering arrives during a failed provider turn. Pending
       ;; input remains durable; acknowledgement uses this turn's fixed mark.
       (let $items
              (let $pending (tg:sorted-items (tg:uncommitted (tg:pending-items)))
                (if (== $pending ()) ()
                  (let ($last) (tg:last-seq $pending)
                    (let $set (tg:set prepared-upto $last)
                      (let $frontier (tg:ledger-size)
                        (let $ids (str:join "," (tg:list (tg:update-ids $pending)))
                          (let $epoch (tg:get activity-epoch 0)
                            (let $f1 (tg:set context-frontier $frontier)
                            (let $f2 (tg:set batch-ids $ids)
                            (let $f3 (tg:set context-epoch $epoch)
                            (let $published (tg:publish-all (("context_frontier" $frontier) ("batch_update_ids" $ids)
                                                             ("context_epoch" $epoch)))
                              $pending)))))))))))
         (if (== $items ())
           (let $a (tg:set last-human 0)
             (let $b (tg:set last-tier "full")
               (let $frontier-2 (tg:ledger-size)
                (let $f1-2 (tg:set context-frontier $frontier-2)
                (let $f2-2 (tg:set batch-ids "")
                 (let $epoch-2 (tg:get activity-epoch 0)
                   (let $f3-2 (tg:set context-epoch $epoch-2)
                     (let $published-2 (tg:publish-all (("context_frontier" $frontier-2) ("batch_update_ids" "")
                                                      ("context_epoch" $epoch-2))) ""))))))))
           (let $routed (tg:route-batch $items () () ())
             (let* (($applied (tg:apply-route $routed)) ($_ (tg:remember-person $items)))
               (let $published-3 (tg:publish-counts)
                 (str:join "\n" (tg:list (tg:texts $items)))))))))))

(= (tg:uncommitted $items)
   (if (== $items ()) ()
     (let ($head $tail) (tg:uncons $items)
       (let ($seq $task $chat $text $bot $tier $uid) $head
         (let $rest (tg:uncommitted $tail)
           (if (== (activity-source:already-committed $uid) 1) $rest
             (cons-atom $head $rest)))))))
(= (tg:recover-committed $items)
   (if (== $items ()) 1
     (let ($head $tail) (tg:uncons $items)
       (let ($seq $task $chat $text $bot $tier $uid) $head
         (let $_ (if (== (activity-source:already-committed $uid) 1)
                   (if (tg:ack-all ($head))
                     (if (== (tg:safe-source-ack $uid) 1)
                         (tg:forget-items ($head)) ()) ()) ())
           (tg:recover-committed $tail))))))

(= (tg:last-seq $items)
   (let ($head $tail) (tg:uncons $items)
     (let ($seq $task $chat $text $bot $tier $uid) $head
       (if (== $tail ()) ($seq) (tg:last-seq $tail)))))

(= (tg:private? $chat)
   (and (!= $chat "") (not (str:starts-with $chat "-"))))
(= (tg:apply-route $routed)
   (case $routed
     ((() True)
      ((runtime (peer $tier))
       (let $a (tg:set last-human 0) (let $b (tg:set last-tier $tier) True)))
      ((runtime $tier)
       (let $a (tg:set last-human 1) (let $b (tg:set last-tier $tier) True)))
      (($chat $bot $tier)
       (let* (($a (tg:set reply-chat $chat))
              ($_ (if (or $bot (not (tg:private? $chat))) () (tg:set personal-chat $chat))))
         (let $p (tg:publish "reply_chat" $chat)
           (let $b (tg:set last-human (if $bot 0 1))
             (let $c (tg:set last-tier (if $bot "full" $tier)) True))))))))

(= (tg:safe-source-ack $ids)
   (case (catch (activity-source:ack $ids))
     ((1 1) ($other 0))))

(= (tg:ack-activity-batch)
   (let $prepared (tg:sorted-items (tg:prepared-items))
     (if (== $prepared ()) 1
       (if (if (== (activity-source:committed (str:join "," (tg:list (tg:update-ids $prepared)))) 1)
                (tg:log-activity-ack (tg:list (tg:update-ids $prepared))) False)
         (if (tg:ack-all $prepared)
           (let $handover (tg:safe-source-ack (str:join "," (tg:list (tg:update-ids $prepared))))
             (if (== $handover 1)
             (let $gone (tg:forget-items $prepared)
               (let $reset (tg:set prepared-upto 0)
                 (let $b (tg:set batch-ids "")
                   (let $p (tg:publish-all (("batch_update_ids" "") ("pending_count" (tg:pending-count))
                                            ("prepared_count" (tg:prepared-count))))
                     1))))
               0))
           0)
         0))))

; The Python client's acknowledgement record, so either client, and a
; switch between them, reads the ledger the same way.
(= (tg:log-activity-ack $ids)
   (if (== $ids ()) True
     (let $stamp (tg:now-iso)
       (tg:ledger-append
         (JsonObject ((JsonPair "received_at" (JsonString $stamp))
                      (JsonPair "kind" (JsonString "activity_ack"))
                      (JsonPair "update_ids" (JsonArray (tg:list (tg:json-strings $ids))))))))))
(= (tg:json-strings $items)
   (if (== $items ()) ()
     (let ($head $tail) (tg:uncons $items)
       (let $rest (tg:json-strings $tail) (cons-atom (JsonString $head) $rest)))))

(= (tg:ack-all $items)
   (if (== $items ()) True
     (let ($head $tail) (tg:uncons $items)
       (let ($seq $task $chat $text $bot $tier $uid) $head
         (if (if (== $task "") True (tg:acknowledge $task))
           (tg:ack-all $tail)
           False)))))

(= (tg:forget-items $items)
   (if (== $items ()) ()
     (let ($head $tail) (tg:uncons $items)
       (let ($seq $task $chat $text $bot $tier $uid) $head
         (let $gone (remove-atom &self (tg:pending $seq $task $chat $text $bot $tier $uid))
           (let $noted (tg:forget-meta $uid)
             (let $unseen (tg:unsee $task) (tg:forget-items $tail))))))))

(= (tg:pending-count) (size-atom (tg:pending-items)))
(= (tg:prepared-count) (size-atom (tg:prepared-items)))

(= (tg:publish-counts)
   (tg:publish-all (("pending_count" (tg:pending-count)) ("prepared_count" (tg:prepared-count)))))

(= (tg:last-message-is-human) (tg:get last-human 0))
(= (tg:last-message-arm-loops)
   (let $tier (tg:get last-tier "full")
     (tg:tier-loops (if (tg:tier? $tier) $tier "full"))))

;; ---------------------------------------------------------- the service

(= (tg:seen? $task) (== (collapse (match &self (tg:seen $task) True)) (True)))
(= (tg:see $task) (add-atom &self (tg:seen $task)))
(= (tg:unsee $task)
   (if (== $task "") () (remove-atom &self (tg:seen $task))))

; Read every task not yet seen and act on it. Messages stay pending until
; their turn is acknowledged; everything else is answered here.
(= (tg:last-pending $tasks)
   (if (== $tasks ()) ""
     (let* ((($head $tail) (tg:uncons $tasks))
            ($later (tg:last-pending $tail)))
       (if (not (== $later "")) $later
         (let ($task $body) $head
           (case (tg:call 3 $task "")
             (((cwp:reply 67 $name $reply) $task) ($other ""))))))))

(= (tg:poll)
   (let* (($tasks (tg:tasks-after (tg:get poll-after "") 256))
          ($done (tg:handle-tasks $tasks))
          ($cursor (if (== (size-atom (tg:list $tasks)) 256) (tg:last-pending $tasks) ""))
          ($_ (tg:set poll-after $cursor))
          ($files (tg:collect-attachments))
          ($events (tg:drain-runtime-events))
          ($now (tg:now)))
     (tg:health-merge ((JsonPair "poll_status" "ok") (JsonPair "last_poll_ok_at" $now)) False)))

(= (tg:handle-tasks $tasks)
   (if (== $tasks ()) ()
     (let ($head $tail) (tg:uncons $tasks)
       (let ($task $body) $head
         (let $done (if (tg:seen? $task) () (tg:handle-guarded $task $body))
           (tg:handle-tasks $tail))))))

; A task whose handling raises is tried again on the next polls, and never
; holds up the tasks behind it. The third failure writes the task and the
; failure to her ledger and acknowledges it, so the service's queue moves on
; and nothing is lost unrecorded.
(= (tg:failures $task)
   (case (collapse (match &self (tg:failed $task $n) $n))
     ((() 0)
      (($n) $n)
      ($other 0))))

(= (tg:handle-guarded $task $body)
   (case (catch (tg:handle $task (json-parse $body)))
     (((Error $call $why)
       (let $unseen (tg:unsee $task)
         (let $n (+ 1 (tg:failures $task))
           (let $cleared (collapse (match &self (tg:failed $task $old) (remove-atom &self (tg:failed $task $old))))
             (if (< $n 3)
               (add-atom &self (tg:failed $task $n))
               (let $logged (tg:log-client-error $task $body $why)
                 (tg:acknowledge $task)))))))
      ($ok $ok))))

(= (tg:log-client-error $task $body $why)
   (let $stamp (tg:now-iso)
     (let $reason (format-args "{}" ($why))
       (tg:ledger-append
         (JsonObject ((JsonPair "received_at" (JsonString $stamp))
                      (JsonPair "kind" (JsonString "client_error"))
                      (JsonPair "task" (JsonString $task))
                      (JsonPair "note" (JsonString (tg:compact $reason 300)))
                      (JsonPair "observation" (JsonString (tg:compact $body 4000)))))))))

; A receipt for a send that is not this client's: a notice's cleanup, or the
; receipt notice itself, which the responder sent.
(= (tg:foreign-receipt $value)
   (if (nc:receipt $value) True
     (tg:input-receipt (state:canonical $value))))
(= (tg:input-receipt $value)
   (case $value
     (((JsonArray ("delivery" $key 0 1 $outcome))
       (if (== (get-type $key) String)
         (state:ledger "receipt" ($key (tg:receipt-outcome $outcome))) 0))
      ($other 0))))
(= (tg:receipt-outcome $value)
   (case $value
     (((JsonArray ("delivered" $id))
       (if (== (get-type $id) Number) (delivered $id) failed))
      ($other failed))))

(= (tg:handle $task $value)
   (case $value
     (((JsonArray ((JsonString "input") (JsonString $lane) (JsonString $kind) (JsonString $role) $update))
       (let $uid (tg:str (tg:at $update "update_id"))
         (if (== (activity-source:already-committed $uid) 1)
           (tg:acknowledge $task)
           (let $seen (tg:see $task) (tg:intake $task $lane $kind $role $update)))))
      ((JsonArray ((JsonString "delivery") (JsonString $key) (JsonNumber $pos) (JsonNumber $count) $result))
       (let $position (parse $pos)
         (let $outcome (tg:result $result)
           (let $r (if (tg:own-key? $key) (add-atom &self (tg:receipt $key $position $outcome))
                     (tg:foreign-receipt $value))
             (tg:acknowledge $task)))))
      ((JsonArray ((JsonString "rejected") (JsonString $key) (JsonString $reason)))
       (let $r (if (tg:own-key? $key) (add-atom &self (tg:receipt $key -1 (rejected $reason)))
                 (tg:foreign-receipt $value))
         (tg:acknowledge $task)))
      ((JsonArray ((JsonString "released") (JsonString $lane) (JsonString $key) (JsonNumber $pos)))
       (let $position (parse $pos)
         (let $r (if (tg:own-key? $key) (add-atom &self (tg:receipt $key $position (released)))
                   (tg:foreign-receipt $value))
           (tg:acknowledge $task))))
      ; Commands and taps on their menus are the responder's
      ; (channels/telegram_control.metta), except /delete, which acts through
      ; this client's sends and receipts. Answering one here would take it
      ; from the responder.
      ((JsonArray ((JsonString "command") (JsonString $key) (JsonString "/delete") (JsonString $args) (JsonString $lane)))
       (let $seen (tg:see $task) (tg:command $task "/delete" $args $lane)))
      ((JsonArray ((JsonString "command") (JsonString $key) (JsonString $name) (JsonString $args) (JsonString $lane)))
       ())
      ((JsonArray ((JsonString "callback") (JsonString $key) (JsonString $data) (JsonString $lane) $message))
       ())
      ((JsonArray ((JsonString "input-too-large") (JsonString $lane) (JsonString $kind) (JsonString $role)))
       (tg:acknowledge $task))
      ($other (tg:acknowledge $task)))))

(= (tg:own-key? $key) (== (collapse (match &self (tg:own-key $key) True)) (True)))

(= (tg:result $value)
   (case $value
     (((JsonArray ((JsonString "delivered") (JsonNumber $id))) (delivered $id))
      ((JsonArray ((JsonString "failed") (JsonNumber $code))) (failed $code))
      ((JsonArray ((JsonString "not-sent"))) (not-sent))
      ((JsonArray ((JsonString "uncertain") (JsonString $why))) (uncertain $why))
      ($other (uncertain "unreadable")))))

;; --------------------------------------------------------------- intake

(= (tg:message-of $update)
   (let $m (tg:at $update "message")
     (if (tg:truthy $m) ("message" $m)
       (let $e (tg:at $update "edited_message")
         (if (tg:truthy $e) ("edited_message" $e)
           (let $c (tg:at $update "channel_post")
             (if (tg:truthy $c) ("channel_post" $c)
               (let $ec (tg:at $update "edited_channel_post")
                 (if (tg:truthy $ec) ("edited_channel_post" $ec) ("unsupported" JsonNull))))))))))

; The service takes an operator's commands and the taps on their buttons, so
; neither reaches this client. What it leaves as input is never a question
; for her: a command addressed to another bot, an edit of a command, a bare
; one in a group whose service does not take them. It is logged under the
; note the ledger has always given it.
(= (tg:local-control? $text $sender-id)
   (if (not (ti:control-text? $text)) False
     (let $head (car-atom (str:split-whitespace $text))
       (or (tg:operator? $sender-id) (> (size-atom (str:split "@" $head)) 1)))))
(= (tg:control-note $text $sender-id)
   (let $parts (str:split "@" (str:lower (car-atom (str:split-whitespace $text))))
     (let $name (car-atom $parts)
       (if (== (size-atom $parts) 1) (tg:own-control-note $name $sender-id)
         (let $bot (car-atom (cdr-atom $parts))
           (if (== $bot (str:lower (tg:env "METTACLAW_TELEGRAM_BOT_USERNAME" "")))
             (tg:own-control-note $name $sender-id)
             (str:concat "slash_command_other_bot:" $bot)))))))
(= (tg:own-control-note $name $sender-id)
   (if (tg:operator? $sender-id) (str:concat "slash_command:" $name) "slash_command_unknown"))

(= (tg:intake $task $lane $kind $role $update)
   (let ($mkind $message) (tg:message-of $update)
       (if (== $mkind "unsupported")
         (let $l (tg:log-update $update $mkind JsonNull False False "unsupported_update") (tg:acknowledge $task))
         (let $chat (tg:at $message "chat")
           (let $chat-id (tg:str (tg:at $chat "id"))
             (let $t (tg:remember-title $chat-id (tg:display-chat $chat))
               (let $text (tg:message-text $message)
                 (let $sender-id (tg:str (tg:at (tg:at $message "from") "id"))
                   (let $group (if (== (tg:str (tg:at $chat "type")) "private") "" $chat-id)
                     (case (ap:decide telegram $sender-id $group (tg:addressed-to-me? $message $text) $role)
                       (((AccessDecisionV1 record $note $reason $tier $provenance)
                         (tg:intake-recorded $task $update $mkind $message $chat-id $text $sender-id
                                             $note $reason $tier $provenance $role))
                        ; Dropped: nothing of it enters her history or wakes her.
                        ($dropped
                         (let $l (tg:log-update $update $mkind $message False False "access_dropped")
                           (tg:acknowledge $task))))))))))))))

; A private sender selection is independent of send routing. Only absence
; falls back to the primary chat. An empty or invalid selection opts out.
(= (tg:inquiry-sender)
   (let $path (path:join (path:dirname (iq:path)) "telegram-sender")
     (case (catch (fs:read-text-result $path 0 "raw"))
       ((("missing" $_) (tg:primary))
        (("ok" $raw)
          (let $id (str:strip-python $raw)
            (if (and (!= $id "") (str:is-all-in digit $id)) $id "")))
        ($other "")))))
; A route can change while a batch waits. Never reuse the previous
; sender's prepared text for the newly selected audience.
(= (tg:inquiry-batch? $ids)
   (let* (($items (tg:prepared-items)) ($sender (tg:inquiry-sender)))
     (and (!= $sender "") (and (== (size-atom $ids) (size-atom $items))
       (and (== $ids (tg:update-ids $items))
         (foldl-atom $items True $ok $item
           (let ($_ $_ $chat $_ $bot $_ $_) $item (and $ok (and (not $bot) (== $chat $sender))))))))))

; Capture only a selected operator's own words. Forwarding, quoted context,
; display names and the message envelope cannot supply a cue.
(= (tg:inquiry-input $uid $kind $message $chat $sender $bot $text $role)
   (if (and (iq:enabled?) (and (== $kind "message") (not $bot)))
     (if (and (and (!= $sender "") (== $chat $sender))
              (and (== $chat (tg:inquiry-sender)) (or (== $role "operator") (tg:operator? $sender))))
       (if (and (== (tg:str (tg:at (tg:at $message "chat") "type")) "private")
                (not (tg:any-field? $message ("forward_origin" "forward_date" "forward_from"
                                              "forward_from_chat" "forward_sender_name" "via_bot" "sender_chat"))))
         (iq:prepare operator-event $uid $text) ()) ()) ()))

; A message the access policy records, with how it may wake her (NOTE and
; REASON), her arming TIER for it ("" for its sender's own) and its sender's
; PROVENANCE.
(= (tg:intake-recorded $task $update $mkind $message $chat-id $text $sender-id $note $reason $tier $provenance $role)
   (if (and (not (== $text "")) (tg:local-control? $text $sender-id))
     (let $l (tg:log-update $update $mkind $message True False (tg:control-note $text $sender-id))
       (tg:acknowledge $task))
     (let $arming (if (== $tier "") (tg:tier-for $sender-id) $tier)
       (if (tg:attachment? $message)
         (let $w (tg:wake-for-note $note $reason $chat-id $sender-id)
           (let $l (tg:log-update $update $mkind $message True False "attachment_dispatched" $provenance)
             (let $d (tg:attachment-dispatch $update $mkind $message $text $provenance $arming $note $reason)
               (tg:acknowledge $task))))
         (if (== $text "")
           (let $l (tg:log-update $update $mkind $message True False "no_text_or_caption") (tg:acknowledge $task))
           (let $l (tg:log-update $update $mkind $message True True "" $provenance)
             (let $formatted (tg:format-message $update $mkind $message $text $provenance)
               (let $bot (tg:truthy (tg:at (tg:at $message "from") "is_bot"))
                 (let* (($uid (tg:str (tg:at $update "update_id")))
                        ($added (tg:activity-add-noted $note (tg:count-kind $mkind $message $text) $task $chat-id
                                                      $formatted $bot $arming $uid $reason))
                        ($_ (collapse (catch (tg:inquiry-input $uid $mkind $message $chat-id $sender-id $bot $text $role)))))
                   (let $notice (if (== $note sender-wake) () (tg:maybe-rest-notice $chat-id $sender-id))
                     (tg:publish-counts)))))))))))

; A message carries a file for her: a photo, or one of Telegram's single-file
; kinds. An empty field carries none.
(= (tg:attachment? $message)
   (tg:any-field? $message ("document" "video" "audio" "voice" "animation" "video_note" "sticker" "photo")))
(= (tg:any-field? $object $keys)
   (if (== $keys ()) False
     (if (tg:truthy (tg:at $object (car-atom $keys))) True
       (tg:any-field? $object (cdr-atom $keys)))))

; A sender wake asks her to wake now; anything else may tell a resting
; operator when she will.
(= (tg:wake-for-note $note $reason $chat-id $sender-id)
   (if (== $note sender-wake) (tg:wake-request $reason) (tg:maybe-rest-notice $chat-id $sender-id)))

;; Runtime events, finished attachments and wake requests, which Python
;; producers spool as files, and retained handover inputs. Both are read here,
;; without the host (src/runtime_events_cetta.metta).
(= (tg:drain-runtime-events)
   (let* (($taken (rtev:take (rtev:spool (tg:health-path)) tg:runtime-item))
          ($handover (tg:handover-items (rtev:handover (activity-source:mode-root)))))
     $taken))
(= (tg:runtime-item $item) (tg:runtime-items ($item)))
;; A retained handover input is presented as the message it is; it is
;; acknowledged with its turn (activity-source:handover).
(= (tg:handover-items $pairs)
   (if (== $pairs ()) ()
     (let* ((($uid $update) (car-atom $pairs))
            ($added (tg:handover-item $uid $update)))
       (tg:handover-items (cdr-atom $pairs)))))
(= (tg:handover-item $uid $update)
   (let ($kind $message) (tg:message-of $update)
     (if (== $kind "unsupported") False
       (let* (($sender (tg:at $message "from"))
              ($said (tg:message-text $message))
              ($text (if (== $said "") "[attachment]" $said))
              ($tier (tg:tier-for (tg:str (tg:at $sender "id")))))
         (tg:activity-add "" (tg:str (tg:at (tg:at $message "chat") "id"))
                          (tg:format-message $update $kind $message $text)
                          (tg:truthy (tg:at $sender "is_bot")) (if (tg:tier? $tier) $tier "full") $uid False)))))
(= (tg:runtime-items $items)
   (if (== $items ()) ()
     (let ($head $tail) (tg:uncons $items)
       (let $only (tg:str (tg:at $head "wake_only"))
       (if (not (== $only "")) (let $w (tg:wake-request $only) (tg:runtime-items $tail))
       (let $chat (tg:str (tg:at $head "chat"))
         (let $text (tg:str (tg:at $head "text"))
           (let $bot (tg:truthy (tg:at $head "from_bot"))
             (let $tier (tg:str (tg:at $head "tier"))
               (let $wake (tg:str (tg:at $head "wake"))
                 (let $added (tg:activity-add "" $chat $text $bot (if (tg:tier? $tier) $tier "full")
                                              (tg:str (tg:at $head "update_id"))
                                              (if (== $wake "") False $wake))
                   (tg:runtime-items $tail))))))))))))

;; ----------------------------------------------------------------- rest

(= (tg:wake-request $reason)
   (let $a (tg:set wake-reason $reason) True))

(= (tg:resting?) (> (tg:get sleep-until 0) (tg:now)))

(= (tg:maybe-rest-notice $chat-id $sender-id)
   (if (and (tg:resting?) (and (tg:operator? $sender-id) (== (tg:get rest-notice 0) 0)))
     (let $set (tg:set rest-notice 1)
       (let $left (- (tg:get sleep-until 0) (tg:now))
         (let $text (tg:rest-notice-text $left)
           (tg:send $text $chat-id))))
     ()))

(= (tg:sleep-until-message $seconds)
   (tg:sleep-until-message $seconds True))
(= (tg:sleep-until-message $seconds $enabled)
   (tg:listen $seconds $enabled Synchronous))
(= (tg:listen $seconds $enabled $to)
   (let* (($n (max 0 $seconds))
          ($_ (progress:phase "channel-wait" 10))
          ($deadline (+ (tg:now) $n))
          ($_ (tg:set wake-reason ""))
          ($_ (tg:drop-wake-request))
          ($_ (tg:set rest-notice 0))
          ; Notices show when the rest ends, even when the wait is capped.
          ($_ (tg:set sleep-until (max $deadline (working-state:rest-until-at (working-state:read) (tg:now)))))
          ($_ (tg:publish-rest (tg:get sleep-until 0))))
     (tg:rest-loop $deadline $n $enabled $to)))
(= (tg:resume $to $result)
   (let* (($_ (tg:set sleep-until 0))
          ($_ (tg:publish-rest 0))
          ($_ (tg:set wake-reason ""))
          ($_ (progress:phase "channel-resume")))
     (if (== $to Synchronous)
       (case $result (((WatchFailed $why) (Error channel-wait $why)) ($wake $wake)))
       (reactor:reply $to $result))))

; A wake requested while she was not resting belongs to that time, as with
; the Python client: a new rest starts from a clean request.
(= (tg:drop-wake-request)
   (let $file (tg:wake-file)
     (if (or (== $file "") (not (fs:exists $file))) ()
       (fs:remove $file))))

; A wake request from the command responder, which runs in its own process.
(= (tg:wake-file) (tg:env "METTACLAW_WAKE_REQUEST_PATH" ""))
(= (tg:take-wake-request)
   (let $file (tg:wake-file)
     (if (or (== $file "") (not (fs:exists $file))) ()
       (let $reason (str:trim (fs:read-text $file))
         (let $gone (fs:remove $file)
           (tg:wake-request (if (== $reason "") "wake request" $reason)))))))

; Arm before inspecting the queues. This closes the gap between the last
; look and going to sleep. An answer only triggers a fresh look. It never
; gives permission to acknowledge a channel or to run a task.
(= (tg:rest-loop $deadline $seconds $enabled $to)
   (let* (($ms (idle:interval $deadline))
          ($armed (idle:arm $ms $enabled))
          ($result (collapse (once (catch (tg:rest-check $deadline $seconds $enabled $ms))))))
     (case $result
       (((idle:waiting)
         (let $wait (if (and $enabled (watch:again?)) 0 $ms)
           (if (== $to Synchronous)
             (tg:recheck $armed $deadline $seconds $enabled $to (idle:wait $armed $wait $enabled))
             (reactor:park (idle:interest $armed $enabled) $wait
               (|-> ($notice) (tg:recheck $armed $deadline $seconds $enabled $to $notice))))))
        (((Error $where $why)) (tg:leave $armed $to (WatchFailed ($where $why))))
        (($wake) (tg:leave $armed $to $wake))
        ($missing (tg:leave $armed $to (WatchFailed no-channel-result)))))))
(= (tg:leave $armed $to $result)
   (let $_ (idle:finish $armed) (tg:resume $to $result)))
(= (tg:recheck $armed $deadline $seconds $enabled $to $notice)
   (reactor:guard $to (|-> ($unit)
     (let $_ (idle:finish $armed)
       (case $notice
         (((WatchFailed $_) (tg:resume $to $notice))
          ($ready (let $_ (if $enabled (jobs:observe $ready) ())
                    (tg:rest-loop $deadline $seconds $enabled $to)))))))))

(= (tg:rest-check $deadline $seconds $enabled $milliseconds)
   (let $_ (if $enabled (semantic:maintain) True)
   (if (== (boot-state:recycle) True) "recycle requested"
   (if (and $enabled (mail:pending?)) "woken by mail"
   (if (if $enabled (jobs:pending?) False) "woken by job"
   (let $polled (tg:poll)
    (let $_ (progress:phase "channel-wait" (+ 5 (/ $milliseconds 1000)))
    (let $requested (tg:take-wake-request)
     (let $reason (tg:get wake-reason "")
       (if (not (== $reason "")) (format-args "woken by {}" ($reason))
         (if (>= (tg:now) $deadline) (format-args "rested {}s" ($seconds))
           ; A start may have come as this wait began: its request went with
           ; the older ones, but the latch tells.
           (if (if $enabled False (== (catch (lifecycle-native:enabled)) 1)) "woken by /start"
             idle:waiting))))))))))))

;; ----------------------------------------------------------------- send

(= (tg:reply-target $chat)
   (if (not (== $chat "")) $chat
     (let $primary (tg:primary)
       (if (not (== $primary "")) $primary (tg:get reply-chat "")))))

(= (tg:next-key $chat)
   (let $now (system:wall-time-ns)
     (let $last (tg:get last-sequence 0)
       (let $sequence (if (> $now $last) $now (+ $last 1))
         (let $set (tg:set last-sequence $sequence)
           (let $padded (tg:pad20 $sequence)
             (format-args "{}.0.{}" ($chat $padded))))))))

; Telegram-sized pieces of at most 4096 scalars, preferring line boundaries;
; the newlines at a cut are dropped, as the Python client did.
(= (tg:chunks $text)
   (let $n (str:char-length $text)
     (if (<= $n 4096) (if (== $text "") () ($text))
       (let $window (str:char-slice $text 0 4097)
         (let $cut (tg:last-newline $window)
           (let $at (if (<= $cut 0) 4096 $cut)
             (let $piece (str:char-slice $text 0 $at)
               (let $rest (tg:drop-newlines (str:char-slice $text $at $n))
                 (let $more (tg:chunks $rest) (cons-atom $piece $more))))))))))
; Index of the last newline in a text, or -1.
(= (tg:last-newline $text)
   (let $parts (str:split "\n" $text)
     (if (<= (size-atom $parts) 1) -1
       (- (- (str:char-length $text) (str:char-length (tg:last-item $parts))) 1))))
(= (tg:last-item $items)
   (let ($head $tail) (tg:uncons $items)
     (if (== $tail ()) $head (tg:last-item $tail))))
(= (tg:drop-newlines $text)
   (if (str:starts-with $text "\n") (tg:drop-newlines (str:char-slice $text 1 (str:char-length $text))) $text))

; Without a configured service there is nowhere to submit: Telegram is off.
(= (tg:submit $key $body $deadline)
   (if (== (tg:socket) "") unconfigured (tg:submit-call $key $body $deadline)))
(= (tg:submit-call $key $body $deadline)
   (case (tg:call 4 $key $body)
     (((cwp:reply 66 $n $b) stored)
      ((cwp:reply 71 $n $b) (tg:submit-later $key $body $deadline))
      ((cwp:reply 72 $n $b) (tg:submit-later $key $body $deadline))
      ((cwp:unavailable $why) (tg:submit-later $key $body $deadline))
      ((cwp:reply $code $n $b) (refused $code)))))
(= (tg:submit-later $key $body $deadline)
   (if (>= (tg:now) $deadline) queued
     (let $slept (tg:sleep 0.2) (tg:submit-call $key $body $deadline))))

(= (tg:receipts $key $count)
   (let $rejected (collapse (match &self (tg:receipt $key -1 $r) $r))
     (if (not (== $rejected ())) (car-atom $rejected)
       (tg:receipt-list $key 0 $count))))
(= (tg:receipt-list $key $pos $count)
   (if (>= $pos $count) ()
     (let $found (collapse (match &self (tg:receipt $key $pos $r) $r))
       (let $rest (tg:receipt-list $key (+ $pos 1) $count)
         (cons-atom (if (== $found ()) none (car-atom $found)) $rest)))))
(= (tg:all-received $results)
   (if (== $results ()) True
     (let ($head $tail) (tg:uncons $results)
       (if (== $head none) False (tg:all-received $tail)))))

(= (tg:await $key $count $deadline)
   (let $results (once (tg:await-cycle $key $count))
     (case $results
       (((rejected $reason) (rejected $reason))
        ($list
         (if (tg:all-received $list) $list
           (if (>= (tg:now) $deadline) $list
             (let $slept (tg:sleep 0.1) (tg:await $key $count $deadline)))))))))

(= (tg:await-cycle $key $count)
   (let $polled (tg:poll)
     (let $results (tg:receipts $key $count)
       $results)))

(= (tg:batch-body $commands) (json-stringify (JsonArray (tg:list $commands))))
(= (tg:send-commands $pieces)
   (if (== $pieces ()) ()
     (let ($head $tail) (tg:uncons $pieces)
       (let $rest (tg:send-commands $tail)
         (cons-atom (JsonArray ((JsonString "send") (JsonString $head) (JsonString "plain"))) $rest)))))

; The service owns destination authorization; no second client allowlist.
(= (tg:send $text $chat)
   (let $target (tg:reply-target $chat)
     (if (== $target "") "send failed: missing token or chat id"
       (let $body (tg:unescape-newlines $text)
         (let $pieces (tg:chunks $body)
           (if (== $pieces ()) "send failed: empty message"
             (let $key (tg:next-key $target)
               (let $deadline (+ (tg:now) (/ (tg:timeout-ms) 1000))
                 (let $mine (add-atom &self (tg:own-key $key))
                 (let $stored (tg:submit $key (tg:batch-body (tg:send-commands $pieces)) $deadline)
                   (case $stored
                     ((unconfigured "send failed: the Telegram service is not configured")
                      (queued (format-args "send queued: the Telegram service is not answering; retry later ({})" ($key)))
                      ((refused $code) (format-args "send failed: the Telegram service refused it ({})" ($code)))
                      (stored
                       (let $results (tg:await $key (size-atom $pieces) $deadline)
                         (tg:send-outcome $key $target $pieces $results 0 ())))))))))))))))

(= (tg:unescape-newlines $text) (str:join "\n" (str:split "\\n" $text)))

(= (tg:send-outcome $key $target $pieces $results $pos $ids)
   (case $results
     (((rejected "action-not-permitted") "send failed: target chat is not allowed")
      ((rejected $reason) (format-args "send failed: the Telegram service rejected it ({})" ($reason)))
      (()
       (let $first (car-atom $ids)
         (if (== (size-atom $ids) 1)
           (format-args "sent message {} to chat {}" ($first $target))
           (let $joined (str:join ", " (tg:list $ids))
             (let $n (size-atom $ids)
               (format-args "sent message {} to chat {} (in {} parts: {})" ($first $target $n $joined)))))))
      ($list
       (let ($head $tail) (tg:uncons $list)
         (let $piece (tg:nth $pieces $pos)
           (case $head
             ((none (format-args "send accepted by the Telegram service; delivery is still pending ({})" ($key)))
              ((delivered $id)
               (let $logged (tg:log-outbound $target $piece $id)
                 (let $more (tg:append-item $ids $id)
                   (tg:send-outcome $key $target $pieces $tail (+ $pos 1) $more))))
              ((failed $code) (format-args "send failed: Telegram rejected {}" ($code)))
              ((not-sent) "send failed: the message was not sent")
              ((uncertain $why)
               (format-args "send uncertain ({}): Telegram may or may not have it; this occurrence will not be retried; later messages may proceed ({})" ($why $key)))
              ((released) (format-args "send uncertain (released): a person released this chat; the message may or may not have arrived ({})" ($key)))))))))))

(= (tg:nth $items $n)
   (let ($head $tail) (tg:uncons $items)
     (if (== $n 0) $head (tg:nth $tail (- $n 1)))))
(= (tg:append-item $items $x) (tg:append $items ($x)))

; A model-authored send goes out at most once per cognitive turn.
(= (tg:send-effect $text $chat)
   (let $target (tg:reply-target $chat)
     (let $body (tg:unescape-newlines $text)
       (let $turn (tg:get effect-turn "")
         (if (== (collapse (match &self (tg:effect-sent $turn $target $body) True)) (True))
           "duplicate send suppressed"
           (let $marked (add-atom &self (tg:effect-sent $turn $target $body))
             (tg:send $body $target)))))))

;; --------------------------------------------------------------- delete

(= (tg:delete $chat $message-id)
   (let $target $chat
     (let $key (tg:next-key $target)
       (let $deadline (+ (tg:now) (/ (tg:timeout-ms) 1000))
         (let $mine (add-atom &self (tg:own-key $key))
         (let $id (tg:jnum $message-id)
           (case (tg:submit $key (tg:batch-body ((JsonArray ((JsonString "delete") $id)))) $deadline)
             ((unconfigured "delete failed: the Telegram service is not configured")
              (queued "delete queued: the Telegram service is not answering")
              ((refused $code) (format-args "delete failed: the Telegram service refused it ({})" ($code)))
              (stored
               (case (tg:await $key 1 $deadline)
                 (((rejected "action-not-permitted") "delete refused: target chat is not allowed")
                  ((rejected $reason) (format-args "delete failed: the Telegram service rejected it ({})" ($reason)))
                  ((none) "delete accepted by the Telegram service; still pending")
                  (((delivered $x))
                   (let $l (tg:log-own-delete $target $message-id "own_delete")
                     (format-args "deleted message {} from chat {}" ($message-id $target))))
                  (((failed "400"))
                   (let $l (tg:log-own-delete $target $message-id "own_delete_terminal")
                     (format-args "cannot delete message {}: it is older than 48h, or a forward (whoever forwarded it must delete it), or not the bot's own message" ($message-id))))
                  (($other) (format-args "delete failed: {}" ($other))))))))))))))

; Own sends to a chat, oldest first, less those already deleted.
(= (tg:own-sends $chat)
   (let $path (tg:ledger)
     (if (or (== $path "") (not (fs:exists $path))) ()
       (tg:live-sends (tg:own-records (fs:read-lines $path) $chat () ()) ))))
(= (tg:own-records $lines $chat $sent $deleted)
   (if (== $lines ()) ($sent $deleted)
     (let ($line $rest) (tg:uncons $lines)
       (if (== (str:find $line "\"own_") (TextNotFound "\"own_")) (tg:own-records $rest $chat $sent $deleted)
         (let $r (json-parse $line)
           (if (not (== (tg:str (tg:at $r "chat_id")) $chat)) (tg:own-records $rest $chat $sent $deleted)
             (let $note (tg:str (tg:at $r "note"))
               (let $id (tg:str (tg:at $r "message_id"))
                 (if (and (== $note "own_send") (not (== $id "")))
                   (tg:own-records $rest $chat (tg:append-item $sent $id) $deleted)
                   (if (or (== $note "own_delete") (== $note "own_delete_terminal"))
                     (tg:own-records $rest $chat $sent (cons-atom $id $deleted))
                     (tg:own-records $rest $chat $sent $deleted)))))))))))
(= (tg:live-sends $pair)
   (let ($sent $deleted) $pair (tg:without $sent $deleted)))
(= (tg:without $items $drop)
   (if (== $items ()) ()
     (let ($head $tail) (tg:uncons $items)
       (let $rest (tg:without $tail $drop)
         (if (tg:member $head $drop) $rest (cons-atom $head $rest))))))

(= (tg:delete-recorded $chat $message-id)
   (let $target (tg:reply-target $chat)
     (let $wanted (format-args "{}" ($message-id))
       (if (tg:member $wanted (tg:own-sends $target))
         (tg:delete $target $message-id)
         (format-args "delete refused: no current own-send receipt for message {} in chat {}; a person with access can remove it with /delete and its id" ($message-id $target))))))

(= (tg:delete-my-recent $chat $count)
   (let $target (tg:reply-target $chat)
     (let $ids (tg:own-sends $target)
       (if (== $ids ())
         (format-args "no recorded own-sends to chat {} — nothing to delete (only messages sent AFTER id-capture was added can be cleaned this way)" ($target))
         (let $n (if (< $count 1) 1 (if (> $count 20) 20 $count))
           (str:join " | " (tg:list (tg:delete-each $target (tg:newest $ids $n)))))))))
(= (tg:newest $ids $n)
   (let $reversed (tg:reverse $ids ()) (tg:take $reversed $n)))
(= (tg:reverse $items $acc)
   (if (== $items ()) $acc
     (let ($head $tail) (tg:uncons $items) (tg:reverse $tail (cons-atom $head $acc)))))
(= (tg:take $items $n)
   (if (or (== $items ()) (<= $n 0)) ()
     (let ($head $tail) (tg:uncons $items)
       (let $rest (tg:take $tail (- $n 1)) (cons-atom $head $rest)))))
(= (tg:delete-each $chat $ids)
   (if (== $ids ()) ()
     (let ($head $tail) (tg:uncons $ids)
       (let $one (tg:delete $chat (parse $head))
         (let $rest (tg:delete-each $chat $tail) (cons-atom $one $rest))))))

;; ------------------------------------------------------ operator commands
;; The service asks this client about one delegated command, /delete, which
;; acts through this client's sends and receipts; the answer is its reply.
;; Every other command is the responder's (channels/telegram_control.metta).

(= (tg:command $task "/delete" $args $lane)
   (let $text (tg:delete-command $args)
     (let $answered (tg:answer-task $task $text)
       (if $answered (tg:unsee $task) ()))))

(= (tg:delete-command $args)
   (let $fields (str:split-whitespace $args)
     (if (not (== (size-atom $fields) 2)) "usage: /delete <known-chat-id-or-title> <message-id>"
       (let ($who $mid) $fields
         (let $target (tg:resolve-chat $who)
           (if (== $target "") "delete refused: chat is not in the local ledger"
             (tg:delete $target (parse $mid))))))))

;; One chat named by its exact id or exact title in the ledger, or "".
(= (tg:resolve-chat $who)
   (let $wanted (str:trim $who)
     (let $path (tg:ledger)
       (if (or (== $wanted "") (or (== $path "") (not (fs:exists $path)))) ""
         (let $by-id (format-args "\"chat_id\":{}" ((tg:quote $wanted)))
           (let $by-title (format-args "\"chat_title\":{}" ((tg:quote $wanted)))
             (let $ids (tg:chats-named (fs:read-lines $path) $by-id $by-title ())
               (if (== (size-atom $ids) 1) (car-atom $ids) ""))))))))
(= (tg:chats-named $lines $by-id $by-title $found)
   (if (== $lines ()) $found
     (let ($line $rest) (tg:uncons $lines)
       (let $hit (or (claw-text:contains? $line $by-id) (claw-text:contains? $line $by-title))
         (if (not $hit) (tg:chats-named $rest $by-id $by-title $found)
           (let $chat (tg:str (tg:at (json-parse $line) "chat_id"))
             (tg:chats-named $rest $by-id $by-title
               (if (or (== $chat "") (tg:member $chat $found)) $found (cons-atom $chat $found)))))))))

;; --------------------------------------------------- conversation history
;; Her recent conversation as her context shows it: the ledger up to the
;; frontier fixed when this turn's input was prepared, without that input
;; (it is shown as new activity), one entry per message (its newest
;; revision), commands and control replies left out, newest last, within a
;; character budget.

(= (tg:conversation-events) (parse (tg:env "METTACLAW_CONVERSATION_EVENTS" "64")))

(= (tg:route-view)
   (let $primary (tg:primary)
     (if (not (== $primary ""))
       (let $known (tg:chat-title $primary)
         (let $title (if (== $known $primary) "your main Telegram chat" (str:join "" ("the Telegram chat " $known)))
           (format-args "Main Telegram chat {} (id {}). Use (send \"telegram:id\" \"...\") for an explicit chat." ($title $primary))))
       (let $current (tg:get personal-chat "")
         (if (== $current "") ""
           (format-args "Last personal Telegram chat (id {}). Use (send \"telegram:id\" \"...\") for an explicit chat." ($current)))))))

(= (tg:conversation-window $max-events)
   (tg:conversation-window-for $max-events ""))

(= (tg:conversation-window-for $max-events $chat)
   (let $route (tg:route-view)
     (let $path (tg:ledger)
       (if (or (== $path "") (not (fs:exists $path)))
         $route
         (let $size (tg:file-size $path)
           (let $frontier (tg:get context-frontier -1)
             (let $end (if (or (< $frontier 0) (> $frontier $size)) $size $frontier)
               (let $start (if (> $end 524288) (- $end 524288) 0)
                 (let $records (tg:window-records (fs:read-lines-between $path $start $end) (tg:get batch-ids ""))
                   (let $events (tg:render-events (tg:newest-revisions (tg:context-chat-records $records $chat)))
                     ; The whole source must fit its 30000-character context budget
                     ; with the route line first: the route is where a plain send
                     ; goes, and a trimmed front would drop it.
                     (let $budget (- 30000 (+ (str:char-length $route) 2))
                     (let $chosen (tg:choose-events (tg:reverse $events ()) $budget $max-events 0 0 ())
                       (str:join "\n\n" (heard:present (cons-atom $route (tg:list $chosen))))))))))))))))

(= (tg:context-chat-records $records $chat)
   (if (== $chat "") $records
     (if (== $records ()) ()
       (let ($record $rest) (tg:uncons $records)
         (let $more (tg:context-chat-records $rest $chat)
           (if (== (tg:str (tg:at $record "chat_id")) $chat)
               (cons-atom $record $more) $more))))))

(= (tg:window-records $lines $excluded)
   (if (== $lines ()) ()
     (let ($line $rest) (tg:uncons $lines)
       (let $more (tg:window-records $rest $excluded)
         (case (json-parse $line)
           (((JsonObject $pairs)
             (let $record (JsonObject $pairs)
               (let $id (tg:str (tg:at $record "update_id"))
                 (if (and (not (== $id "")) (tg:csv-member? $id $excluded)) $more (cons-atom $record $more)))))
            ($bad $more)))))))

; Keep the newest revision of each message, where it stands.
(= (tg:newest-revisions $records)
   (let $scan (tg:next-number revision-scan)
     (let $kept (tg:keep-newest (tg:reverse $records ()) $scan ())
       (let $clean (tg:forget-revisions $scan) $kept))))
(= (tg:keep-newest $newest-first $scan $kept)
   (if (== $newest-first ()) $kept
     (let ($record $rest) (tg:uncons $newest-first)
       (let $key (tg:revision-key $record)
         (if (== $key "") (tg:keep-newest $rest $scan (cons-atom $record $kept))
           (if (== (collapse (match &self (tg:revision-seen $scan $key) True)) (True))
             (tg:keep-newest $rest $scan $kept)
             (let $seen (add-atom &self (tg:revision-seen $scan $key))
               (tg:keep-newest $rest $scan (cons-atom $record $kept)))))))))
(= (tg:revision-key $record)
   (if (not (tg:member (tg:str (tg:at $record "kind")) ("message" "edited_message" "channel_post" "edited_channel_post"))) ""
     (let $chat (tg:str (tg:at $record "chat_id"))
       (let $message (tg:str (tg:at $record "message_id"))
         (if (or (== $chat "") (== $message "")) "" (format-args "{}|{}" ($chat $message)))))))
(= (tg:forget-revisions $scan)
   (tg:drop-revisions $scan (collapse (match &self (tg:revision-seen $scan $key) $key))))
(= (tg:drop-revisions $scan $keys)
   (if (== $keys ()) ()
     (let ($key $rest) (tg:uncons $keys)
       (let $gone (remove-atom &self (tg:revision-seen $scan $key)) (tg:drop-revisions $scan $rest)))))

(= (tg:control-reply? $text)
   (tg:any-prefix (str:lower $text)
     ("activity:" "runtime-health:" "active model:" "active mode:" "arming energy"
      "model set to " "mode set to " "tap to switch:" "deleted message "
      "delete refused:" "delete failed:" "cannot delete message ")))
(= (tg:any-prefix $text $prefixes)
   (if (== $prefixes ()) False
     (let ($head $tail) (tg:uncons $prefixes)
       (if (str:starts-with $text $head) True (tg:any-prefix $text $tail)))))

(= (tg:render-events $records)
   (if (== $records ()) ()
     (let ($record $rest) (tg:uncons $records)
       (let $more (tg:render-events $rest)
         (case (tg:render-event $record)
           ((() $more)
            (($event) (cons-atom $event $more))))))))

(= (tg:render-event $record)
   (let $raw (let $t (tg:str (tg:at $record "text")) (if (== $t "") (tg:str (tg:at $record "caption")) $t))
     (let $kind (tg:str (tg:at $record "kind"))
       (let $note (tg:str (tg:at $record "note"))
         (if (or (not (tg:truthy (tg:at $record "allowed"))) (== $raw "")) ()
           (if (or (str:starts-with $note "slash_command:")
                   (or (str:starts-with $note "slash_command_other_bot:")
                       (or (== $kind "callback_query") (== $kind "outbound_delete")))) ()
             (let $text (str:trim $raw)
               (if (and (== $kind "outbound") (tg:control-reply? $text)) ()
                 (let $cut (if (> (str:char-length $text) 6000) (str:concat (str:char-slice $text 0 5999) "…") $text)
                   (let $stamp (str:join " " (str:split "T" (str:char-slice (tg:str (tg:at $record "received_at")) 0 16)))
                     (let $from (tg:str (tg:at $record "from"))
                       (let $title (tg:str (tg:at $record "chat_title"))
                         (let $id (tg:str (tg:at $record "chat_id"))
                           (let $chat (heard:plain (if (not (== $title "")) $title (if (not (== $id "")) $id "a chat without a name")))
                             (let $message (heard:named "message " (tg:str (tg:at $record "message_id")))
                               (let $label (tg:str (tg:at $record "provenance"))
                                 (let $who (str:concat (if (== $from "") "somebody" (heard:plain $from))
                                                       (if (== $label "") "" (str:join "" (" (" $label ")"))))
                                   (let $head (if (== $kind "outbound")
                                                (str:join "" ("[you wrote, " (str:join ", " (heard:present ((str:concat "in " $chat) $stamp $message))) "]"))
                                                (heard:line $who (str:concat "in " $chat) $stamp ($message)))
                                     ((str:join "\n" ($head (heard:plain-lines $cut))))))))))))))))))))))

; From the newest back, as many as fit; the newest alone is cut to fit.
(= (tg:choose-events $newest-first $limit $max $used $count $chosen)
   (if (== $newest-first ()) $chosen
     (let ($event $rest) (tg:uncons $newest-first)
       (let $cost (+ (str:char-length $event) (if (== $count 0) 0 2))
         (if (and (> $count 0) (or (>= $count $max) (> (+ $used $cost) $limit))) $chosen
           (if (and (== $count 0) (> $cost $limit))
             (let $length (str:char-length $event)
               (let $tail (str:char-slice $event (- $length $limit) $length)
                 (tg:choose-events $rest $limit $max $limit 1 (cons-atom $tail $chosen))))
             (tg:choose-events $rest $limit $max (+ $used $cost) (+ $count 1) (cons-atom $event $chosen))))))))

; The last n allowed messages mentioning a chat (by title or id), both
; sides, as "[hh:mm chat sender: text…]".
(= (tg:recent-activity $n $chat $snippet)
   (let $path (tg:ledger)
     (if (or (<= $n 0) (or (== $path "") (not (fs:exists $path)))) ""
       (tg:recent-tail $path $n (str:lower (format-args "{}" ($chat))) $snippet 65536))))
; Geometric tail reads preserve bounded small recalls; worst-case reads are
; less than twice the history size. A truncated first line is never parsed.
(= (tg:recent-tail $path $n $needle $snippet $bytes)
   (case (fs:tail-text $path $bytes)
     (((fs:tail $size $truncated $text)
       (let* (($lines (str:split "\n" $text))
              ($whole (if $truncated (cdr-atom $lines) $lines))
              ($chosen (tg:recent-select (list:reverse $whole) $n $needle $snippet ())))
         (if (or (not $truncated) (>= (size-atom $chosen) $n))
           (str:join " " $chosen)
           (tg:recent-tail $path $n $needle $snippet (* $bytes 2)))))
      ($bad (Error tg:recent-activity $bad)))))
(= (tg:recent-select $newest $remaining $needle $snippet $chosen)
   (if (or (<= $remaining 0) (== $newest ())) $chosen
     (let $entry (tg:recent-entry (car-atom $newest) $needle $snippet)
       (tg:recent-select (cdr-atom $newest) (- $remaining (if (== $entry "") 0 1))
         $needle $snippet (if (== $entry "") $chosen (cons-atom $entry $chosen))))))
; Escaped titles and ids always reach the parser.
(= (tg:recent-candidate? $line $needle)
   (or (claw-text:contains? $line "\\") (claw-text:contains? (str:lower $line) $needle)))
(= (tg:recent-line $reader $remaining $needle $snippet $chosen $line)
   (let $entry (tg:recent-entry $line $needle $snippet)
     (if (== $entry "")
       (tg:recent-backward $reader $remaining $needle $snippet $chosen)
       (tg:recent-backward $reader (- $remaining 1) $needle $snippet
         (cons-atom $entry $chosen)))))

(= (tg:recent-entries $lines $needle $snippet)
   (tg:recent-entries-acc $lines $needle $snippet ()))
(= (tg:recent-entries-acc $lines $needle $snippet $chosen)
   (if (== $lines ()) (tg:reverse-into $chosen ())
     (let ($line $rest) (tg:uncons $lines)
       (let $entry (tg:recent-entry $line $needle $snippet)
         (tg:recent-entries-acc $rest $needle $snippet
           (if (== $entry "") $chosen (cons-atom $entry $chosen)))))))
(= (tg:reverse-into $items $chosen)
   (if (== $items ()) $chosen
     (let ($head $tail) (tg:uncons $items)
       (tg:reverse-into $tail (cons-atom $head $chosen)))))
(= (tg:recent-entry $line $needle $snippet)
   (if (not (tg:recent-candidate? $line $needle)) ""
     (case (json-parse $line)
       (((JsonObject $pairs)
         (let* (($record (JsonObject $pairs))
                ($text (tg:str (tg:at $record "text")))
                ($title (tg:str (tg:at $record "chat_title")))
                ($stamp (tg:str (tg:at $record "received_at")))
                ($clock (if (>= (str:char-length $stamp) 16) (str:char-slice $stamp 11 16) ""))
                ($flat (str:join " " (str:split-whitespace $text)))
                ($short (if (and (> $snippet 0) (> (str:char-length $flat) $snippet))
                          (str:concat (str:char-slice $flat 0 $snippet) "…") $flat))
                ($from (tg:str (tg:at $record "from"))))
           (if (or (not (tg:truthy (tg:at $record "allowed"))) (== $text "")) ""
             (if (not (or (claw-text:contains? (str:lower $title) $needle)
                          (== $needle (tg:str (tg:at $record "chat_id"))))) ""
               (format-args "[{} {} {}: {}]" ($clock $title $from $short))))))
        ($bad "")))))

(= (tg:newest-in-order $items $n)
   (let $count (size-atom (tg:list $items))
     (tg:drop-count $items (- $count (if (< $n 0) 0 $n)))))
(= (tg:drop-count $items $count)
   (if (or (<= $count 0) (== $items ())) $items
     (tg:drop-count (cdr-atom $items) (- $count 1))))

;; -------------------------------------------------------------- startup

;; ----------------------------------------------------------------- files
;; channels/telegram_files.metta fetches and sends; here a finished download
;; becomes her activity, as the message it came with.

; Begin the download of a message's attachment, which intake has logged as
; dispatched; one with nothing to fetch is ready at once.
(= (tg:attachment-dispatch $update $kind $message $text $provenance $tier $note $reason)
   (case (tgf:dispatch (tgf:config) (TgAttachmentV1 $update $kind $message $text $provenance $tier $note $reason) $message)
     (((TgfReadyV1 $job $announcement) (tg:attachment-ready $job $announcement))
      ($pending True))))
; A finished download: the message, its text followed by the announcement, is
; logged as attachment_ready and becomes her activity; a sender who wakes her
; wakes her again.
(= (tg:attachment-ready (TgAttachmentV1 $update $kind $message $text $provenance $tier $note $reason) $announcement)
   (let* (($said (if (== $text "") $announcement (str:concat $text (str:concat "\n" $announcement))))
          ($ready (sf:put (sf:drop $message "caption") "text" (JsonString $said)))
          ($logged (tg:log-update $update $kind $ready True True "attachment_ready" $provenance))
          ($chat (tg:str (tg:at (tg:at $message "chat") "id")))
          ($bot (tg:truthy (tg:at (tg:at $message "from") "is_bot"))))
     (tg:activity-add "" $chat (tg:format-message $update $kind $ready $said $provenance) $bot $tier
                      (tg:str (tg:at $update "update_id")) (if (== $note sender-wake) $reason False))))
(= (tg:collect-attachments) (tg:attachments-ready (tgf:collect (tgf:config))))
(= (tg:attachments-ready $items)
   (if (== $items ()) True
     (let* (((TgfReadyV1 $job $announcement) (car-atom $items))
            ($_ (tg:attachment-ready $job $announcement)))
       (tg:attachments-ready (cdr-atom $items)))))
; At start, the downloads her ledger dispatched and never finished begin
; again. How each may wake her is decided again, by the access policy.
(= (tg:recover-attachments) (tg:recover-each (tgf:pending (tg:ledger) 100)))
(= (tg:recover-each $pending)
   (if (== $pending ()) True
     (let* ((($update $provenance) (car-atom $pending))
            ($_ (tg:recover-one $update $provenance)))
       (tg:recover-each (cdr-atom $pending)))))
(= (tg:recover-one $update $provenance)
   (let ($kind $message) (tg:message-of $update)
     (if (or (== $kind "unsupported") (not (tg:attachment? $message))) False
       (let* (($chat (tg:at $message "chat"))
              ($sender-id (tg:str (tg:at (tg:at $message "from") "id")))
              ($text (tg:message-text $message))
              ($group (if (== (tg:str (tg:at $chat "type")) "private") "" (tg:str (tg:at $chat "id"))))
              ($decision (ap:decide telegram $sender-id $group (tg:addressed-to-me? $message $text))))
         (case $decision
           (((AccessDecisionV1 record $note $reason $tier $p)
             (tg:attachment-dispatch $update $kind $message $text $provenance
                                     (if (== $tier "") (tg:tier-for $sender-id) $tier) $note $reason))
            ($other (tg:attachment-dispatch $update $kind $message $text $provenance (tg:tier-for $sender-id) quiet ""))))))))

; send-file and send-image: to the reply target, the operator's chat unless
; another is named, among the configured chats. A sent file is recorded in her
; ledger as her own send.
(= (tg:allowed-chats)
   (tg:split-ids (str:join "," ((tg:env "METTACLAW_TELEGRAM_CHAT_ID" "") (tg:env "TELEGRAM_CHAT_ID" "")
                                (tg:env "METTACLAW_TELEGRAM_ALLOWED_CHAT_IDS" "")))))
(= (tg:send-file $path $caption $chat)
   (tg:sent-file (tgf:send (tgf:config) "sendDocument" "document" $path (tgf:basename $path) $caption
                           (tg:reply-target $chat) (tg:allowed-chats) (tg:primary))))
(= (tg:send-image $path $caption $chat)
   (tg:sent-file (tgf:send-image (tgf:config) $path $caption (tg:reply-target $chat) (tg:allowed-chats) (tg:primary))))
(= (tg:sent-file $outcome)
   (case $outcome
     (((TgfSentV1 $chat $record $message-id $reply) (let $_ (tg:log-outbound $chat $record $message-id) $reply))
      ($reply $reply))))

; Her client starts: the liveness facts a monitor reads, the downloads a
; restart interrupted, and a first poll.
(= (tg:start)
   (if (== (tg:socket) "") "telegram disabled: the durable service socket is not configured"
     (let* (($_ (tg:health-merge ((JsonPair "running" True) (JsonPair "started_at" (tg:now)) (JsonPair "client" "metta")
                                  (JsonPair "poll_status" "starting")) True))
            ($_ (tg:recover-attachments))
            ($b (tg:poll)))
       "telegram client started")))

;; ------------------------------------------- what other code reads of her
; The Python Telegram code (the effect scope, runtime events, sends and
; uploads) and the command responder read this client's published values from
; a file beside the health file, rewritten whole on each change. The health
; file keeps the liveness facts a monitor reads (runtime_health); this client
; and channels/telegram.py each merge their own facts into it under its lock.
(= (tg:health-path) (rtev:health-path))
(= (tg:client-state-path)
   (let $health (tg:health-path)
     (str:concat (if (str:ends-with $health ".json")
                   (str:char-slice $health 0 (- (str:char-length $health) 5)) $health)
                 ".client.json")))

(= (tg:publish $name $value) (tg:publish-all (($name $value))))
(= (tg:publish-all $pairs)
   (let $set (tg:set-published $pairs) (tg:write-published)))
(= (tg:set-published $pairs)
   (if (== $pairs ()) ()
     (let (($name $value) $rest) (tg:uncons $pairs)
       (let $_ (tg:set (published $name) $value) (tg:set-published $rest)))))
; The publishing process is named, so the Python code of another process
; reads these values without taking them for its own.
(= (tg:published-object)
   (JsonObject
     (cons-atom (JsonPair "pid" (system:pid))
       (cons-atom (JsonPair "titles" (JsonObject (collapse (match &self (tg:title $chat $title) (JsonPair (tg:str $chat) $title)))))
                  (collapse (match &self (tg:var (published $name) $value) (JsonPair $name $value)))))))
(= (tg:write-published)
   (let $path (tg:client-state-path)
     (let $done (catch (let $made (fs:make-directories (path:dirname $path) 448)
                         (sf:replace $path (json-stringify (tg:published-object)) 384 False)))
       True)))

; A rest, as the published value and as the liveness facts a monitor reads.
(= (tg:publish-rest $until)
   (let* (($now (tg:now))
          ($_ (tg:publish "sleep_until" $until)))
     (if (> $until 0)
       (tg:health-merge ((JsonPair "loop_status" "waiting") (JsonPair "waiting_since" $now)
                         (JsonPair "waiting_until" $until)) True)
       (tg:health-merge ((JsonPair "loop_status" "awake") (JsonPair "waiting_until" 0.0)
                         (JsonPair "last_wait_completed_at" $now)) True))))

; Merge facts into the health file under its lock: at most every 15 seconds
; unless forced, as the Python writer does. Each writer adds only its own
; facts to what the file holds.
(= (tg:health-merge $pairs $force)
   (let $now (tg:now)
     (if (and (not $force) (< (- $now (tg:get health-written 0)) 15)) False
       (let $_ (tg:set health-written $now)
         (catch (tg:health-merge-locked (tg:health-path) $pairs $now))))))
(= (tg:health-merge-locked $path $pairs $now)
   (let $made (fs:make-directories (path:dirname $path) 448)
     (sf:locked (str:concat $path ".lock") 384
       (sf:replace $path (json-stringify (sf:put-all (sf:object $path) (cons-atom (JsonPair "observed_at" $now) $pairs)))
                   384 True))))

; The identity of the input presented to this turn: the SHA-256 of the
; context epoch and the batch's sorted update ids, NUL-separated, so input
; presented again keeps its identity and any new occurrence changes it.
(= (tg:current-batch-identity)
   (let* (($nul (str:from-codepoints (0)))
          ($ids (sort-strings (tg:nonempty-texts (str:split "," (tg:get batch-ids ""))))))
     (str:sha256 (str:concat (format-args "{}" ((tg:get context-epoch 0)))
                             (str:concat $nul (str:join $nul $ids))))))
(= (tg:nonempty-texts $texts)
   (if (== $texts ()) ()
     (let $rest (tg:nonempty-texts (cdr-atom $texts))
       (if (== (car-atom $texts) "") $rest (cons-atom (car-atom $texts) $rest)))))
