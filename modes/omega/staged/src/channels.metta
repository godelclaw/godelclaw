;configured at runtime:
(= (commchannel) (empty))

;Connect all the channels:
(= (initChannels)
   (progn (log INFO "channels" "Initializing channels")
          (omega.configure commchannel irc)
          (commChannelStart (commchannel))))

(= (commChannelStart $commchannel)
   (py.returned (call.channels.commChannelStart $commchannel)))

(= (commChannelReceive)
   (py.returned (call.channels.commChannelReceive)))

(= (commChannelSend $message)
   (py.returned (call.channels.commChannelSend $message)))

;Receive the latest user message considering all communication channels:
(= (receive)
   (commChannelReceive))

;Send a message to all communication channels:
!(change-state! &lastsend "")
(= (send $msg)
   (if (!= $msg (get-state &lastsend))
       (progn (change-state! &lastsend $msg)
              (let $safemsg (omega.string-replace $msg  "\n" "\\n")
                   (let $temp (cut) (commChannelSend $safemsg)))) _))

;Send a harness notice to all communication channels, bypassing the limits of the `send`
(= (notify $msg)
   (let $safemsg (omega.string-replace $msg  "\n" "\\n")
        (let $temp (cut) (commChannelSend $safemsg))))
