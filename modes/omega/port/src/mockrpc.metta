; The agent's side of upstream Omega's Autotests/mock/rpc.py (88c84bee21), over which a test
; gives the mock model its answers and talks on the test channel: requests and responses as
; JSON, each after its length in four bytes.  It runs in a process of its own.
!(import! &self (library io))
!(import! &self (library binary))
!(import! &self (library system))
!(import! &self py.metta)
!(import! &self background.metta)

(= (mockrpc.get $name) (py.global "mockrpc" $name))
(= (mockrpc.set! $name $value) (py.global! "mockrpc" $name $value))
!(py.globals! "mockrpc" ((connection None) (receiving None) (next_id 0) (responses (Dict ())) (address None) (handler None)))
(= (mockrpc.print $parts) (let $_ (system:write stdout (str:concat (str:join "" $parts) "\n")) None))

; The module's thread connects to the test and answers it, again whenever it goes away.
(= (mockrpc.start! $port $handler)
   (let* (($_ (mockrpc.set! address (str:join "" ("tcp://" (system:getenv-or-default "TEST_SERVER_IP" "127.0.0.1") ":" (py.str $port))))) ($_ (mockrpc.set! handler $handler)))
     (background.thread! mockrpc.run)))
(= (mockrpc.run)
   (let (io:pending $id) (io:submit (tcp:connect (mockrpc.get address) 1000 1048576 frames-be32 ((proxy none))))
     (let $_ (background.until $id 2000)
       (case (io:poll $id)
         (((io:event $i (tcp:connected $connection)) (let* (($_ (mockrpc.set! connection $connection)) ($_ (mockrpc.session))) (mockrpc.run)))
          ($refused (let $_ (background.sleep 0.1) (mockrpc.run))))))))
(= (mockrpc.session)
   (if (mockrpc.pump 3600000) (mockrpc.session)
     (let* (((io:pending $id) (io:submit (tcp:close (mockrpc.get connection)))) ($_ (mockrpc.set! connection None)) ($_ (io:wait $id 1000))) None)))
; One message, if one comes in time; False when the connection has ended.  A call that waits
; for its response reads messages too, so the one waited for here may be gone.
(= (mockrpc.pump $ms)
   (let* (($waiting (mockrpc.get receiving))
          ($id (if (== $waiting None) (let (io:pending $new) (io:submit (tcp:receive (mockrpc.get connection))) $new) $waiting))
          ($_ (mockrpc.set! receiving $id)))
     (if (== (background.until $id $ms) (io:idle)) True
       (case (io:poll $id)
         (((io:event $i (tcp:received $c $bytes)) (let* (($_ (mockrpc.set! receiving None)) ($_ (mockrpc.incoming (py.json-loads (binary:from-utf8 $bytes))))) True))
          ((io:unknown $u) True)
          ((io:idle) True)
          ($closed (let $_ (mockrpc.set! receiving None) False)))))))
(= (mockrpc.incoming $message)
   (let $id (py.item $message "id")
     (if (== (py.item $message "type") "response")
         (mockrpc.set! responses (py.dict-put (mockrpc.get responses) $id (py.json-loads (py.item $message "result"))))
         (let* (($handler (mockrpc.get handler)) ($method (py.item $message "method")) ($param (py.json-loads (py.item $message "param")))
                ($call (cons-atom $handler ($method $param))) ($result (reduce $call)))
           (mockrpc.send (Dict (("type" "response") ("id" $id) ("result" (py.json-dumps $result)))))))))
(= (mockrpc.send $message)
   (if (== (mockrpc.get connection) None) False
     (let (io:pending $id) (io:submit (tcp:send (mockrpc.get connection) (binary:utf8 (py.json-dumps $message))))
       (let $_ (background.until $id 10000) (case (io:poll $id) (((io:event $i (tcp:sent $c)) True) ($failed False)))))))
; request(method, param).get(timeout): the result, or None.
(= (mockrpc.request $method $param $seconds)
   (let* (($id (mockrpc.get next_id)) ($_ (mockrpc.set! next_id (+ $id 1)))
          ($sent (mockrpc.send (Dict (("type" "request") ("id" $id) ("method" $method) ("param" (py.json-dumps $param)))))))
     (if $sent (mockrpc.result $id (+ (system:monotonic-ns) (* 1000000000 $seconds))) None)))
(= (mockrpc.result $id $deadline)
   (if (py.dict-has? (mockrpc.get responses) $id) (py.dict-get (mockrpc.get responses) $id None)
     (if (>= (system:monotonic-ns) $deadline) None (if (mockrpc.pump 100) (mockrpc.result $id $deadline) None))))
