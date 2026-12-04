; A scripted channel and LLM provider for a staged Omega, loaded as its plug-ins
; mockchannel and mockprovider.  The user says what TURN_USER holds, once; the
; model answers with the responses of TURN_SCRIPT (script.json), {dir} standing
; for TURN_DIR, and then the process ends.  What either receives is printed.
!(import! &self (library system))
!(import! &self (library str))
!(import! &self (library fs))
!(import! &self (library json))
!(import! &self pyclass.metta)
!(import! &self plugin.metta)
!(import! &self providers.metta)
!(import! &self channels.metta)

(= (mock.say $what $text) (let $_ (system:write stdout (str:join "" ("TURN " $what " " $text "\n"))) None))
(= (mock.script)
   (let* (($text (fs:read-text (system:getenv-or-default "TURN_SCRIPT" "")))
          ((JsonArray $responses) (json:parse (str:join (system:getenv-or-default "TURN_DIR" "") (str:split "{dir}" $text)))))
     (map-atom $responses $response (let (JsonArray $calls) $response (map-atom $calls $call (mock.call $call))))))
(= (mock.call (JsonObject (($a "id" $id) ($b "name" $name) ($c "arguments" (JsonObject $arguments)))))
   (LLMToolCall $name $id None (Dict (map-atom $arguments $pair (let ($p $key $value) $pair ($key $value)))) None))
!(bind! &mock-answers (new-state (mock.script)))
!(bind! &mock-user (new-state Unsaid))

!(py.class! "MockChannel" "CommChannel")
!(py.method! "MockChannel" "receive" mock.receive)
!(py.method! "MockChannel" "send" mock.send)
(= (mock.receive $self)
   (if (== (get-state &mock-user) Unsaid)
       (let $_ (change-state! &mock-user Said) (system:getenv-or-default "TURN_USER" "user: hello"))
       ""))
(= (mock.send $self $message) (mock.say "SENT" (py.repr $message)))
(= (mock.load-channel) (channels.registerCommChannel "test" (PyObject "MockChannel" ())))

!(py.class! "MockProvider" "LLMProvider")
!(py.method! "MockProvider" "chat" mock.chat)
(= (mock.chat $self $request)
   (let* (($_ (mock.say "REQUEST" (py.repr $request))) ($answers (get-state &mock-answers)))
     (if (== $answers ()) (system:exit 0)
       (let $_ (change-state! &mock-answers (cdr-atom $answers)) (LLMResponse (car-atom $answers) None False "")))))
(= (mock.load-provider) (providers.registerLLMProvider "Test" (PyObject "MockProvider" ())))

!(plugin.module! "mockchannel" "channels/mockchannel.py" mock.load-channel)
!(plugin.module! "mockprovider" "providers/mockprovider.py" mock.load-provider)
