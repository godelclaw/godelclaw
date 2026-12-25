; A channel of the Omega port in a process of its own (modes/omega/port/src/background.metta):
; it polls a scripted Telegram server while the main program takes what it received, sends a
; reply and stops it.
!(import! &self ../omega_port_http.metta)
!(import! &self ../../modes/omega/port/src/telegram.metta)

(= (opb:staged)
   (let* (($port (path:join (omega.root) "port")) ($_ (fs:make-directories $port 493)))
     (fs:write (path:join $port "channel.metta") (str:join "" ("!(import! &self " (system:cwd) "/modes/omega/port/src/channel)\n")))))
(= (opb:pause) (let* (((io:pending $t) (io:submit (timer:after 50))) ($_ (io:wait $t 1000))) ok))
; Whether the server gets no request for a while; one that was under way may still come.
(= (opb:still? $tries)
   (let* (($before (oph:requests)) ($_ (opb:pause)) ($_ (opb:pause)) ($_ (opb:pause)))
     (if (== $before (oph:requests)) True
       (if (<= $tries 0) False (opb:still? (- $tries 1))))))
; The first text received, and how many calls found none before it.
(= (opb:first $channel $tries)
   (let $text (background.receive $channel)
     (if (or (!= $text "") (>= $tries 200)) $text (let $_ (opb:pause) (opb:first $channel (+ $tries 1))))))
(= (opb:posts $number $last)
   (if (> $number $last) ()
     (let* (($line (car-atom (str:split "\r\n" (oph:of $number "headers")))) ($rest (opb:posts (+ $number 1) $last)))
       (if (str:starts-with $line "POST") (cons-atom (oph:of $number "body") $rest) $rest))))

!(logging.basic-config 20 "%(levelname)s %(name)s %(message)s" "%Y-%m-%d %H:%M:%S")
!(let* (($_ (nt:require server-ready (oph:start)))
        ($_ (opb:staged))
        ; authentication off, the bot's name, one message, then nothing new for a while each time
        ($_ (oph:script ((200 "{\"enabled\": false}") (200 "{\"ok\": true, \"result\": {\"username\": \"b\"}}")
                         (200 "{\"ok\": true, \"result\": [{\"update_id\": 5, \"message\": {\"message_id\": 11, \"text\": \"hello é\", \"chat\": {\"id\": 101, \"type\": \"private\"}, \"from\": {\"id\": 101, \"username\": \"o\"}}}]}"))))
        ($_ (fs:write (oph:file "response.body") "{\"ok\": true, \"result\": []}"))
        ($_ (config.init_config ((str:join "" ("GATEWAY_URL=http://" (oph:host))) "logConfigPath=")))
        ($channel (background.channel "TelegramChannel"))
        ($_ (nt:require channel-starts (== (background.start $channel) None)))
        ($_ (fs:write (oph:file "delay-ms") "50"))
        ($text (opb:first $channel 0))
        ($_ (nt:require received-while-polling (== $text "[101] [11] @o: hello é")))
        ($_ (nt:require nothing-more-to-receive (== (background.receive $channel) "")))
        ($before (oph:requests))
        ($_ (nt:require reply-accepted (== (background.send $channel "[101] [11] hi\\nthere") None)))
        ($posts (opb:posts (+ $before 1) (oph:requests)))
        ($_ (nt:require reply-sent-before-the-call-returns
              (== $posts ("chat_id=101&text=hi%0Athere&reply_parameters=%7B%22message_id%22%3A11%2C%22allow_sending_without_reply%22%3Atrue%7D"))))
        ($_ (nt:require channel-stops (== (background.stop $channel) None)))
        ($_ (nt:require polling-stopped (opb:still? 40))))
   (println! "UNIT_OMEGA_PORT_BACKGROUND_OK"))
