; Unit tests of the Omega port's Telegram channel (modes/omega/port/src/telegram.metta).
; omega_port_telegram_oracle.metta holds what upstream's telegram.py answered, logged,
; asked the Bot API or the gateway, and kept, under CPython 3.12, for sequences of updates,
; replies and polls.
!(import! &self ../omega_port_http.metta)
!(import! &self ../../modes/omega/port/src/telegram.metta)
!(import! &self omega_port_telegram_oracle.metta)

(= (optg:server) (str:concat "http://" (oph:host)))
; The requests since $number, each (method path body); a form's type is urllib's.
(= (optg:asked $number $last)
   (if (> $number $last) ()
     (let* (($head (oph:of $number "headers")) ($words (str:split " " (car-atom (str:split "\r\n" $head)))) ($body (oph:of $number "body"))
            ($rest (optg:asked (+ $number 1) $last)))
       (cons-atom ((index-atom $words 0) (index-atom $words 1) $body) $rest))))
(= (optg:run $name $values $gateway)
   (case $name
     ((start (let ($chat $allowed $seconds) $values
               (if $gateway (telegram.start_telegram $chat $allowed $seconds) (telegram.prepare $chat $allowed $seconds))))
      (process (telegram._process_update (car-atom $values)))
      (poll (telegram.poll-once))
      (send (telegram.send_message (car-atom $values)))
      (send-to (let ($text $chat2 $reply) $values (telegram.send_message $text $chat2 $reply)))
      (last (telegram.getLastMessage))
      (flush (telegram._flush_outbox))
      (connected (telegram.set! _connected (car-atom $values)))
      (identity (telegram._initialize_bot_identity)))))
; A set has no order.
(= (optg:sorted $set) (list:sort-by telegram.before $set))
(= (optg:state)
   ((telegram.get _default_chat_id) (telegram.get _bot_username) (telegram.get _poll_timeout) (telegram.get _offset) (telegram.get _connected)
    (optg:sorted (telegram.get _admin_allowed_chats)) (telegram.get _owner_id) (optg:sorted (telegram.get _authorized_groups)) (telegram.get _auto_bound_chat)
    (delivery_queue.len (telegram.get _outbox)) (delivery_queue.len (telegram.get _deferred_default_outbox)) (size-atom (telegram.get _inbox))))
(= (optg:steps $steps $number $gateway)
   (if (== $steps ()) ok
     (let* ((($name $arguments $want $lines $posted $state) (car-atom $steps))
            ($values (map-atom $arguments $argument (ops:value $argument "")))
            ($before (oph:requests)) ($_ (ops:start-capture))
            ($got (ops:answer (optg:run $name $values $gateway)))
            ; with a token, the requests that follow the start go to the server
            ($_ (if (if (== $name start) (not $gateway) False) (telegram.set! _api_base (str:concat (optg:server) "/botT")) None))
            ($all (ops:lines))
            ($seen (filter-atom $all $line (py.contains $line " telegram ")))
            ($asked (optg:asked (+ $before 1) (oph:requests)))
            ($after (optg:state))
            ($expected ((ops:expected $want "") (map-atom (ops:texts $lines "") $text (str:join (optg:server) (str:split "{server}" $text)))
                        (map-atom $posted $one (ops:value $one "")) (ops:value $state ""))))
       (if (== ($got $seen $asked $after) $expected)
           (let* (($rest (cdr-atom $steps)) ($next (+ $number 1))) (optg:steps $rest $next $gateway))
           (step $number $name $values (got $got $seen $asked $after) (wanted $expected))))))
(= (optg:scenario $number $gateway $answers $steps)
   (let* (($folder (path:join (nt:required-env "OMEGA_DIR") "memory/.channel"))
          ($_ (proc:run ("rm" "-rf" $folder) "." inherit 10000 0))
          ($_ (change-state! &auth (Auth None None False))) ($_ (telegram.module))
          ($_ (config.init_config (if $gateway ((str:concat "GATEWAY_URL=" (optg:server))) ())))
          ($_ (oph:script $answers))
          ($verdict (optg:steps $steps 1 $gateway)))
     (if (== $verdict ok) ok (scenario $number $verdict))))

!(logging.basic-config 20 "%(levelname)s %(name)s %(message)s" "%Y-%m-%d %H:%M:%S")
; Authentication is on or off for the whole process: OMEGA_AUTH_SECRET says which half runs.
!(let* (($_ (ops:start-capture)) ($_ (nt:require server-ready (oph:start)))
        ($secret (!= (system:getenv-or-default "OMEGA_AUTH_SECRET" "") ""))
        ($wanted (size-atom (collapse (match &self (OracleTelegram $n $g $secret $a $s) $n))))
        ($scenarios (collapse (match &self (OracleTelegram $number $gateway $secret $answers $steps) (optg:scenario $number $gateway $answers $steps))))
        ($_ (nt:require telegram-matches-upstream (ops:all-ok $scenarios $wanted))))
   (println! "UNIT_OMEGA_PORT_TELEGRAM_OK"))
