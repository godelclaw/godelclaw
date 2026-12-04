; Unit tests of the mock model and channel of upstream Omega's own integration tests
; (modes/omega/port/src/mockprovider.metta, mockchannel.metta and mockrpc.metta).
; omega_port_mock_oracle.metta holds what upstream's Autotests/mock/llm.py answered under
; CPython 3.12.  Then this process plays the test at the other end of the connection.
!(import! &self ../omega_port_support.metta)
!(import! &self (library io))
!(import! &self (library binary))
!(import! &self ../../modes/omega/port/src/mockprovider.metta)
!(import! &self ../../modes/omega/port/src/mockchannel.metta)
!(import! &self omega_port_mock_oracle.metta)

(= (opk:found $number $answers $body $want)
   (let* (($_ (py.global! "mockprovider" answers (Dict ())))
          ($_ (map-atom $answers $pair (let ($request $response) $pair
                (mockprovider.on_request "set_answer" (Dict (("request" (ops:text $request)) ("response" (ops:value $response ""))))))))
          ($answer (mockprovider.LlmMockAgent.chat (PyObject "LlmMockAgent" ()) (ops:text $body)))
          ($calls (if (py.truthy $answer) (mockprovider.calls $answer 0) ()))
          ($got (map-atom $calls $call (let (LLMToolCall $name $id $kind $arguments $rest) $call ($name $id $arguments)))))
     (if (== $got (map-atom $want $one (ops:value $one ""))) ok (lookup $number $body $got))))

(= (opk:done $request $ms) (let (io:pending $id) (io:submit $request) (case (io:wait $id $ms) (((io:event $i $answer) $answer) ($none (let $_ (io:cancel $id) $none))))))
; Both ends of a connection.  This one frames its messages by hand: an accepted connection
; has no framing.
(= (opk:ends)
   (let* (((tcp:listening $listener $port) (opk:done (tcp:listen "127.0.0.1" 0 4) 5000))
          ((io:pending $accepting) (io:submit (tcp:accept $listener)))
          ((tcp:connected $client) (opk:done (tcp:connect (str:join "" ("tcp://127.0.0.1:" (py.str $port))) 5000 1048576 frames-be32 ((proxy none))) 5000))
          ((io:event $_ (tcp:accepted $server $host $peer)) (io:wait $accepting 5000)))
     (Ends $client $server)))
(= (opk:send $server $message)
   (let* (($text (py.json-dumps $message)) ($size (str:byte-length $text)) ($high (py.floordiv $size 256)) ($low (- $size (* 256 $high)))
          ($head (str:from-bytes (0 0 $high $low))) ($frame (str:concat $head $text)))
     (opk:done (tcp:send $server (binary:raw-bytes $frame)) 5000)))
(= (opk:received $server)
   (let* ((($a $b $high $low) (tuple:from (str:byte-values (opk:read $server 4 "")))) ($size (+ (* 256 $high) $low))) (py.json-loads (opk:read $server $size ""))))
(= (opk:read $server $size $text)
   (if (>= (str:byte-length $text) $size) $text
     (let (tcp:received $c $bytes) (opk:done (tcp:receive $server (- $size (str:byte-length $text))) 5000)
       (opk:read $server $size (str:concat $text (binary:from-raw-bytes $bytes))))))

; While the agent awaits its answer, the test says something of its own first.
(= (opk:conversation)
   (let* (((Ends $client $server) (opk:ends)) ($_ (mockrpc.set! connection $client)) ($_ (mockrpc.set! handler mockchannel.on_request))
          ($_ (opk:send $server (Dict (("type" "request") ("id" 7) ("method" "message") ("param" "{\"text\": \"hello é\"}")))))
          ($_ (opk:send $server (Dict (("type" "response") ("id" 0) ("result" "true")))))
          ($sent (mockchannel.send_message "a reply")) ($asked (opk:received $server)) ($answered (opk:received $server))
          ($first (mockchannel.getLastMessage)) ($second (mockchannel.getLastMessage))
          ($_ (opk:done (tcp:close $client) 1000)) ($_ (opk:done (tcp:close $server) 1000)))
     ($sent $asked $answered $first $second)))

!(let* (((OracleMockCount $count) (car-atom (collapse (match &self (OracleMockCount $n) (OracleMockCount $n)))))
        ($cases (collapse (match &self (OracleMock $number $answers $body $want) (opk:found $number $answers $body $want))))
        ($_ (nt:require answers-by-message (ops:all-ok $cases $count)))
        ($said (opk:conversation))
        ($_ (nt:require a-request-inside-a-request
              (== $said (True (Dict (("type" "request") ("id" 0) ("method" "message") ("param" "{\"text\": \"a reply\"}")))
                         (Dict (("type" "response") ("id" 7) ("result" "true"))) "hello é" "")))))
   (println! "UNIT_OMEGA_PORT_MOCK_OK"))
