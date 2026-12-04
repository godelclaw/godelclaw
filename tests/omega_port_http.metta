; The scripted HTTP server of the Omega port's units: one process of the native fixture
; for a whole unit, whose answers go by the number of the request.
!(import! &self omega_port_support.metta)
!(import! &self (library io))

(= (oph:file $name) (path:join (path:join (nt:required-env "HOME") "http") $name))
(= (oph:read $name) (str:trim (fs:read-text (oph:file $name))))
(= (oph:requests) (str:string->number (oph:read "count")))
(= (oph:host) (str:concat "127.0.0.1:" (oph:read "port")))
(= (oph:of $number $part) (fs:read-text (oph:file (str:join "" ("request-" (py.str $number) "." $part)))))
(= (oph:start)
   (let* (($_ (fs:make-directories (oph:file "") 448))
          ($_ (fs:write (oph:file "delay-ms") "0")) ($_ (fs:write (oph:file "status") "200")) ($_ (fs:write (oph:file "response.body") "{}"))
          ($_ (proc:spawn ((nt:required-env "NATIVE_TEST_HTTP_FIXTURE") (oph:file "")) ((max-bytes 65536) (lifetime owner)))))
     (oph:wait-file (oph:file "port") 200)))
(= (oph:wait-file $path $left)
   (if (fs:exists $path) True
     (if (<= $left 0) False (let* (((io:pending $t) (io:submit (timer:after 20))) ($_ (io:wait $t 1000))) (oph:wait-file $path (- $left 1))))))
; The answers, each (status text), for the requests that come next.
(= (oph:script $answers) (oph:script-from $answers (+ (oph:requests) 1)))
(= (oph:script-from $answers $number)
   (if (== $answers ()) ok
     (let* ((($status $text) (car-atom $answers))
            ($_ (fs:write (oph:file (str:concat "status-" (py.str $number))) (py.str $status)))
            ($_ (fs:write (oph:file (str:join "" ("response-" (py.str $number) ".body"))) (ops:text $text)))
            ($rest (cdr-atom $answers)) ($next (+ $number 1)))
       (oph:script-from $rest $next))))
