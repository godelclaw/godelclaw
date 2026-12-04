; Port of upstream Omega's src/channels.py (88c84bee21): the registry of
; communication channels, the selected one, and the control messages taken out
; of what it receives.
!(import! &self (library str))
!(import! &self py.metta)
!(import! &self pyclass.metta)
!(import! &self logging.metta)
!(import! &self config.metta)
!(import! &self memory_export.metta)

(= (channels.log $level $message) (let $_ (logging.emit "channels" $level $message) None))

; CommChannel: start and stop do nothing, receive and send must be overridden.
!(py.method! "CommChannel" "start" channels.CommChannel.pass)
!(py.method! "CommChannel" "stop" channels.CommChannel.pass)
!(py.method! "CommChannel" "receive" py.abstract)
!(py.method! "CommChannel" "send" py.abstract)
(= (channels.CommChannel.pass $self) None)

; _commChannelRegistry, _commchannel and _commchannel_id.
!(bind! &channels (new-state (Channels (Dict ()) None "")))
(= (channels.current) (let (Channels $registry $channel $id) (get-state &channels) $channel))
(= (channels.registerCommChannel $id $channel)
   (let* (($_ (channels.log 20 (str:concat "registerCommChannel: registering communication channel " (py.str $id))))
          ((Channels $registry $current $current-id) (get-state &channels))
          ($_ (change-state! &channels (Channels (py.dict-put $registry $id $channel) $current $current-id))))
     None))
(= (channels.commChannelStart $commchannel)
   (let* (((Channels $registry $current $current-id) (get-state &channels))
          ($channel (py.dict-get $registry $commchannel None)))
     (if (== $channel None)
         (let* (($error (str:join "" ("commChannelStart: Communication channel plugin " (py.str $commchannel)
                                      " is not registered")))
                ($_ (change-state! &channels (Channels $registry None $current-id)))
                ($_ (channels.log 40 $error)))
           (py.raise "RuntimeError" $error))
         (let* (($_ (change-state! &channels (Channels $registry $channel (str:python-lower (py.str $commchannel)))))
                ($started (py.invoke $channel "start" ())))
           (if (py.raised? $started) $started None)))))

(= (channels.commChannelReceive)
   (let $received (py.invoke (channels.current) "receive" ())
     (if (py.raised? $received) $received
       (channels.keep-messages (str:split " | " $received) ()))))
(= (channels.keep-messages $messages $kept)
   (if (== $messages ()) (str:join " | " (py.reverse $kept))
     (let $handled (channels.handle_control_message (car-atom $messages))
       (if (py.raised? $handled) $handled
         (channels.keep-messages (cdr-atom $messages) (if $handled $kept (cons-atom (car-atom $messages) $kept)))))))
(= (channels.commChannelSend $message)
   (let $sent (py.invoke (channels.current) "send" ($message)) (if (py.raised? $sent) $sent None)))

; A message "NAME: /memory-export ..." is a command; the channel gets its reply.
(= (channels.handle_control_message $message)
   (let* (($parts (str:split ": " $message)) ($command (channels.last $parts)))
     (if (memory_export.is_export_command $command)
         (let* (($found (catch (channels._authenticated_export_principal)))
                ($principal (if (py.raised? $found)
                                (let $_ (channels.exception "Failed to resolve memory-export principal: " $found) None)
                                $found))
                ($reply (memory_export.handle_export_command $command $principal))
                ($sent (if (== $reply None) None (catch (py.invoke (channels.current) "send" ($reply)))))
                ($_ (if (py.raised? $sent)
                        (channels.exception "Failed to deliver control-message response: " $sent)
                        None)))
           True)
         False)))
(= (channels.last $parts) (if (== (cdr-atom $parts) ()) (car-atom $parts) (channels.last (cdr-atom $parts))))
(= (channels.exception $what $raised)
   (case $raised
     (((Error (PyExc $class $text) $_) (logging.exception "channels" (str:concat $what $text) $raised))
      ($other (channels.log 40 (str:concat $what (repr $other)))))))

; Who may export: the websocket's token, hashed, or the channel's bound user.
(= (channels._authenticated_export_principal)
   (let (Channels $registry $channel $id) (get-state &channels)
     (if (== $id "websocket")
         (let $token (py.strip (py.str (config.config_get_by_key "WS_TOKEN" "")))
           (if (== $token "") None (str:concat "websocket:" (py.sha256-hex $token))))
         (let $enabled (auth.is_auth_enabled)
           (if (py.raised? $enabled) $enabled
             (if $enabled (auth.get_channel_authenticated_user_id (str:python-upper $id)) None))))))
