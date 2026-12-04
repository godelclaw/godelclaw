; Port of upstream Omega's providers/mockprovider.py (88c84bee21), the model of its own
; integration tests, whose answers a test sets (Autotests/mock/llm.py).  The agent of that
; protocol runs in a process of its own from the first question on.
!(import! &self (library str))
!(import! &self (library re))
!(import! &self (library system))
!(import! &self py.metta)
!(import! &self pyclass.metta)
!(import! &self background.metta)
!(import! &self mockrpc.metta)
!(import! &self providers.metta)
!(import! &self plugin.metta)

; ---------------------------------------------------------------- in Omega
!(py.class! "MockProvider" "LLMProvider")
!(py.method! "MockProvider" "start" mockprovider.MockProvider.start)
!(py.method! "MockProvider" "stop" mockprovider.MockProvider.stop)
!(py.method! "MockProvider" "chat" mockprovider.MockProvider.chat)
(= (mockprovider.MockProvider.start $self) None)
(= (mockprovider.MockProvider.stop $self) None)
(= (mockprovider.is_available) (!= (system:getenv-or-default "TEST_SERVER_IP" "") ""))
(= (mockprovider._llm_mock)
   (if (== (background.process "LlmMockAgent") None)
       (let $opened (background.open "LlmMockAgent") (if (py.raised? $opened) $opened (background.invoke "LlmMockAgent" "start" ())))
       None))
(= (mockprovider.MockProvider.chat $self $request)
   (let* (($ready (mockprovider._llm_mock)) ($user (filter-atom (providers.request-messages $request) $message (mockprovider.user? $message))))
     (if (py.raised? $ready) $ready
       (if (== $user ()) (providers.LLMResponse)
         (let* (((LLMMessage $role $body) (car-atom (py.reverse $user))) ($answer (background.invoke "LlmMockAgent" "chat" ($body))))
           (if (py.raised? $answer) $answer
             (if (py.truthy $answer) (LLMResponse (mockprovider.calls $answer 0) None False "") (providers.LLMResponse))))))))
(= (mockprovider.user? $message) (case $message (((LLMMessage "user" $content) True) ($other False))))
; A call is [name, arguments] or [name, arguments, id].
(= (mockprovider.calls $calls $index)
   (if (== $calls ()) ()
     (let* (($call (car-atom $calls)) ($name (index-atom $call 0)) ($arguments (index-atom $call 1))
            ($id (if (== (size-atom $call) 2) (str:concat "mockid#" (py.str $index)) (index-atom $call 2)))
            ($rest (mockprovider.calls (cdr-atom $calls) (+ $index 1))))
       (cons-atom (LLMToolCall $name $id None $arguments None) $rest))))

; ---------------------------------------------------------------- in the agent's process
!(py.class! "LlmMockAgent" "object")
!(py.method! "LlmMockAgent" "start" mockprovider.LlmMockAgent.start)
!(py.method! "LlmMockAgent" "chat" mockprovider.LlmMockAgent.chat)
!(py.global! "mockprovider" answers (Dict ()))
(= (mockprovider.LlmMockAgent.start $self) (mockrpc.start! 9765 mockprovider.on_request))
(= (mockprovider.on_request $method $param)
   (let $answers (py.global "mockprovider" answers)
     (case $method
       (("set_answer"
          (let* (($request (py.item $param "request")) ($_ (py.global! "mockprovider" answers (py.dict-put $answers $request (py.item $param "response"))))) True))
        ("clear_answer" (let $_ (py.global! "mockprovider" answers (py.dict-without $answers (py.item $param "request"))) True))
        ($ping True)))))
; The loop writes a time before each message, and the parser's escapes into it; several
; messages may come as one, each after its speaker.
!(bind! &mockprovider-step (new-state (re:compile "^Step \\d{4}-\\d{2}-\\d{2} \\d{2}:\\d{2}:\\d{2}: ")))
(= (mockprovider.LlmMockAgent.chat $self $body)
   (let* (($text (re:replace-literal (get-state &mockprovider-step) $body "")) ($whole (mockprovider.known $text (mockprovider.normalize $text)))
          ($answer (if (py.truthy $whole) $whole (mockprovider.among (str:split " | " $text) None)))
          ($_ (mockrpc.print (if (py.truthy $answer) ("[LlmMockAgent] Mock answers: " (py.repr $answer)) ("[LlmMockAgent] Mock doesn't have answer for: " $body)))))
     $answer))
(= (mockprovider.known $one $other)
   (let* (($answers (py.global "mockprovider" answers)) ($first (py.dict-get $answers $one None))) (if (py.truthy $first) $first (py.dict-get $answers $other None))))
(= (mockprovider.among $fragments $answer)
   (if (== $fragments ()) $answer
     (let* (($parts (str:split ": " (car-atom $fragments))) ($prompt (str:join ": " (cdr-atom $parts)))
            ($found (if (== (cdr-atom $parts) ()) None (mockprovider.known (mockprovider.normalize $prompt) $prompt))))
       (mockprovider.among (cdr-atom $fragments) (if (py.truthy $found) $found $answer)))))
(= (mockprovider.normalize $text)
   (str:join "\n" (str:split "_newline_" (str:join "\"" (str:split "_quote_" (str:join "'" (str:split "_apostrophe_" $text)))))))
(= (mockprovider.loadOmegaPlugin) (providers.registerLLMProvider "Test" (PyObject "MockProvider" ())))
!(plugin.module! "mockprovider" "providers/mockprovider.py" mockprovider.loadOmegaPlugin)
