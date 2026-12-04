; One HTTP request and its whole answer, as the Python modules that Omega uses for HTTP
; (urllib, requests, openai) each make it: (Answer status body head), or (NoAnswer code
; text) with the transport's error code.
!(import! &self (library str))
!(import! &self (library io))
!(import! &self py.metta)
!(import! &self background.metta)

; The limit, in milliseconds, is on connecting and on each silence.
(= (http_client.exchange $method $url $headers $body $ms)
   (case (io:submit (http:request $method $url $headers $body 0 67108864 True (http:timeouts $ms $ms $ms)))
     (((io:pending $handle) (http_client.wait $handle))
      ($refused (NoAnswer 0 (repr $refused))))))
; The same for a body of any bytes.
(= (http_client.exchange-bytes $method $url $headers $body $ms)
   (case (io:submit (http:request $method $url $headers $body 0 67108864 True (http:timeouts $ms $ms $ms) (http:binary)))
     (((io:pending $handle) (http_client.wait $handle))
      ($refused (NoAnswer 0 (repr $refused))))))
; The headers are read while the completed answer still waits.
(= (http_client.wait $handle)
   (case (background.until $handle 1000)
     (((io:idle) (http_client.wait $handle))
      ($ready (let* (($head (io:http-head $handle)) ($event (io:poll $handle))) (http_client.outcome $event $head))))))
(= (http_client.outcome $event $head)
   (case $event
     (((io:event $handle (http:response $status $body)) (Answer $status $body $head))
      ((io:event $handle3 (http:bytes-response $status3 $bytes)) (Answer $status3 $bytes $head))
      ((io:event $handle2 (Error $request (http:error transport $code $message))) (NoAnswer $code $message))
      ($failure (NoAnswer 0 (repr $failure))))))
; A response header, whatever the case of its name.
(= (http_client.header (http:head $status $headers) $name $default)
   (if (== $headers ()) $default
     (let (http:header $given $value) (car-atom $headers)
       (if (== (str:python-lower $given) $name) $value
         (let $rest (cdr-atom $headers) (http_client.header (http:head $status $rest) $name $default))))))
