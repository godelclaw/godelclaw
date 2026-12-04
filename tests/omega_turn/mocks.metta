; A scripted channel and LLM provider for a staged Omega, loaded as its plug-ins
; turnchannel and turnprovider.  The scenario TURN_SCENARIO of TURN_SCRIPT
; (scenarios.json) gives what the user says at each look (events), what the model answers
; (replies: the calls, or a failure), {dir} standing for TURN_DIR, and after how many
; looks, or the last reply, the process ends.  What either receives is printed.
!(import! &self (library system))
!(import! &self (library str))
!(import! &self (library fs))
!(import! &self ../../modes/omega/port/src/py.metta)
!(import! &self ../../modes/omega/port/src/pyclass.metta)
!(import! &self ../../modes/omega/port/src/plugin.metta)
!(import! &self ../../modes/omega/port/src/providers.metta)
!(import! &self ../../modes/omega/port/src/channels.metta)

(= (mock.say $what $text) (let $_ (system:write stdout (str:join "" ("TURN " $what " " $text "\n"))) None))
(= (mock.scenario $part $default)
   (let* (($text (fs:read-text (system:getenv-or-default "TURN_SCRIPT" "")))
          ($all (py.json-loads (str:join (system:getenv-or-default "TURN_DIR" "") (str:split "{dir}" $text)))))
     (py.dict-get (py.dict-get $all (system:getenv-or-default "TURN_SCENARIO" "") (Dict ())) $part $default)))
(= (mock.call $call)
   (LLMToolCall (py.dict-get $call "name" None) (py.dict-get $call "id" None) None (py.dict-get $call "arguments" None) None))
!(bind! &mock-events (new-state (mock.scenario "events" ())))
!(bind! &mock-answers (new-state (mock.scenario "replies" ())))
!(bind! &mock-left (new-state (mock.scenario "iterations" -1)))

!(py.class! "TurnChannel" "CommChannel")
!(py.method! "TurnChannel" "receive" mock.receive)
!(py.method! "TurnChannel" "send" mock.send)
(= (mock.receive $self)
   (let $left (get-state &mock-left)
     (if (== $left 0) (system:exit 0)
       (let* (($_ (change-state! &mock-left (- $left 1))) ($events (get-state &mock-events)))
         (if (== $events ()) ""
           (let $_ (change-state! &mock-events (cdr-atom $events)) (car-atom $events)))))))
(= (mock.send $self $message) (mock.say "SENT" (py.repr $message)))
(= (mock.load-channel) (channels.registerCommChannel "test" (PyObject "TurnChannel" ())))

!(py.class! "TurnProvider" "LLMProvider")
!(py.method! "TurnProvider" "chat" mock.chat)
(= (mock.chat $self $request)
   (let* (($_ (mock.say "REQUEST" (py.repr $request))) ($answers (get-state &mock-answers)))
     (if (== $answers ()) (system:exit 0)
       (let* (($answer (car-atom $answers)) ($_ (change-state! &mock-answers (cdr-atom $answers))))
         (if (== (py.type-name $answer) "dict") (py.raise "RuntimeError" (py.dict-get $answer "raise" ""))
           (LLMResponse (map-atom $answer $call (mock.call $call)) None False ""))))))
(= (mock.load-provider) (providers.registerLLMProvider "Test" (PyObject "TurnProvider" ())))

!(plugin.module! "turnchannel" "channels/turnchannel.py" mock.load-channel)
!(plugin.module! "turnprovider" "providers/turnprovider.py" mock.load-provider)
