; Unit tests of the Omega port's channel registry with the memory-export command
; (modes/omega/port/src/channels.metta, memory_export.metta) and of the notice for an
; answer cut at the output limit (lib_llm_ext.metta).  omega_port_channels_oracle.metta
; holds what upstream answered under CPython 3.12: for each operation its answer or
; exception, what the channel was sent, and the log lines.
!(import! &self ../omega_port_support.metta)
!(import! &self ../../modes/omega/port/src/channels.metta)
!(import! &self ../../modes/omega/port/src/lib_llm_ext.metta)
!(import! &self omega_port_channels_oracle.metta)

; The exporter, whose archive has a test of its own (omega_port_memory.metta).
!(match &self (= (memory_portability.export $folder $component $store) $body) (remove-atom &self (= (memory_portability.export $folder $component $store) $body)))
(= (memory_portability.export $folder $component $store)
   (if (== $component "ltm") (py.raise "OSError" "disk full")
     (Dict (("filename" "omega-memory.tar.gz") ("components" ($component)) ("record_count" 3) ("size" 809) ("sha256" "ab12")))))

; ---------------------------------------------------------------- the channel
!(bind! &script (new-state (Script None None)))
!(bind! &sent (new-state ()))
!(py.class! "ScriptedChannel" "CommChannel")
!(py.method! "ScriptedChannel" "start" opc:start)
!(py.method! "ScriptedChannel" "receive" opc:receive)
!(py.method! "ScriptedChannel" "send" opc:send)
(= (opc:raises $what) (py.raise "RuntimeError" "down"))
(= (opc:start $self) (let (Script $start $receive) (get-state &script) (if (== $start Raise) (opc:raises start) None)))
(= (opc:receive $self) (let (Script $start $receive) (get-state &script) (if (== $receive Raise) (opc:raises receive) $receive)))
(= (opc:send $self $message)
   (let (Script $start $receive) (get-state &script)
     (if (== $start SendRaise) (opc:raises send) (let $_ (change-state! &sent (list:append (get-state &sent) ($message))) None))))

; The channel authentication the scenario describes: (auth ANSWER) (principal USER).
!(bind! &who (new-state ()))
(= (opc:who $key) (let $found (filter-atom (get-state &who) $entry (== (car-atom $entry) $key))
                    (if (== $found ()) None (car-atom (cdr-atom (car-atom $found))))))
(= (auth.is_auth_enabled) (let $answer (opc:who auth) (if (== $answer Raise) (opc:raises auth) (if (== $answer True) True False))))
(= (auth.get_channel_authenticated_user_id $channel)
   (let $user (opc:who principal) (if (py.truthy $user) (str:join "" ($channel ":" $user)) None)))

; ---------------------------------------------------------------- the scenarios
(= (opc:channel-lines $lines)
   (filter-atom $lines $line (or (py.contains $line " channels ") (py.contains $line " src.memory_export "))))
(= (opc:run $operation $argument)
   (case $operation
     ((Register (channels.registerCommChannel $argument (PyObject "ScriptedChannel" ())))
      (Start (channels.commChannelStart $argument))
      (StartRaises (channels.commChannelStart $argument))
      (Receive (channels.commChannelReceive))
      (SendsRaise (channels.commChannelReceive))
      (Send (channels.commChannelSend (if (== $argument Raise) "text" $argument))))))
(= (opc:script $operation $argument)
   (case $operation
     ((StartRaises (Script Raise None))
      (Receive (Script None $argument))
      (SendsRaise (Script SendRaise $argument))
      (Send (if (== $argument Raise) (Script SendRaise None) (Script None None)))
      ($other (Script None None)))))
(= (opc:step (($operation $argument) $want $messages $lines))
   (let* (($_ (change-state! &sent ()))
          ($_ (change-state! &script (opc:script $operation (if (== $argument Raise) Raise (ops:text $argument)))))
          ($_ (ops:start-capture))
          ($raised-or-value (opc:run $operation (if (== $argument Raise) Raise (ops:text $argument))))
          ($answer (ops:answer $raised-or-value))
          ($seen (opc:channel-lines (ops:lines))))
     (if (== ($answer (get-state &sent) $seen) ((ops:expected $want "") (ops:texts $messages "") (ops:texts $lines ""))) ok
       (step $operation $argument $answer (get-state &sent) $seen))))
(= (opc:scenario $settings $who $steps)
   (let* (($_ (change-state! &channels (Channels (Dict ()) None "")))
          ($_ (change-state! &who $who))
          ($_ (config.init_config $settings)))
     (opc:steps $steps)))
(= (opc:steps $steps) (if (== $steps ()) () (let $first (opc:step (car-atom $steps)) (cons-atom $first (opc:steps (cdr-atom $steps))))))

(= (opc:concat $lists) (if (== $lists ()) () (list:append (car-atom $lists) (opc:concat (cdr-atom $lists)))))

; ---------------------------------------------------------------- the limit notice
(= (opc:request $text) (LLMRequest ((LLMMessage "user" $text)) 6000 "medium" ()))
(= (opc:notices $cases)
   (if (== $cases ()) ()
     (let* (((OracleNotice $text $kind $notice) (car-atom $cases))
            ($calls (case $kind
                      ((send ((LLMToolCall "send" "1" None (Dict (("content" "x"))) None)))
                       (failed-send ((LLMToolCall "send" "1" "an error" (Dict (("content" "x"))) None)))
                       (numbered-send ((LLMToolCall "send" "1" None (Dict (("content" 5))) None)))
                       (other ((LLMToolCall "nop" "1" None (Dict ()) None)))
                       ($none ()))))
            ($request (opc:request (ops:text $text)))
            ($response (LLMResponse $calls (if (== $kind error) "an error" None) (== $kind limit) ""))
            ($answer (lib_llm_ext._reply_or_limit_notice $request $response))
            ($got (!= (lib_llm_ext.llmLimitNotice $answer) "")))
       (cons-atom (if (== $got $notice) ok (notice $text $kind $got)) (opc:notices (cdr-atom $cases))))))

!(logging.basic-config 20 "%(levelname)s %(name)s %(message)s" "%Y-%m-%d %H:%M:%S")
!(let* (($cases (collapse (match &self (OracleChannel $n $settings $who $steps) ($settings $who $steps))))
        ($verdicts (opc:concat (map-atom $cases $case (let ($settings $who $steps) $case (opc:scenario $settings $who $steps)))))
        ($steps (foldl-atom (map-atom $cases $case2 (size-atom (car-atom (cdr-atom (cdr-atom $case2))))) 0 $sum $count (+ $sum $count)))
        ($_ (nt:require channels-match-upstream (ops:all-ok $verdicts $steps)))
        ($notices (opc:notices (collapse (match &self (OracleNotice $t $k $o) (OracleNotice $t $k $o)))))
        ($_ (nt:require limit-notice-matches-upstream (ops:all-ok $notices 120))))
   (println! "UNIT_OMEGA_PORT_CHANNELS_OK"))
