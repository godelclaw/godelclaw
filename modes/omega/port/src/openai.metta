; What Omega uses of the openai client (2.x): a JSON request to an API of OpenAI's
; shape, sent once, its answer as data, and the exceptions the client raises.
!(import! &self (library str))
!(import! &self (library system))
!(import! &self py.metta)
!(import! &self http_client.metta)

; OpenAI(api_key, base_url, timeout, max_retries=0) is (OpenAI variable base_url timeout):
; the environment variable that holds the key, or None for the proxy's "proxy".
(= (openai.key $variable) (if (== $variable None) "proxy" (system:getenv-or-default $variable "")))

; create(**arguments) of the API at PATH: the members of extra_body join the request.
(= (openai.create (OpenAI $variable $base_url $timeout) $path $arguments)
   (let* (($extra (py.dict-get $arguments "extra_body" (Dict ())))
          ($body (py.dict-update (py.dict-without $arguments "extra_body") $extra))
          ($url (str:concat (if (str:ends-with $base_url "/") $base_url (str:concat $base_url "/")) $path))
          ($headers ((http:header "Content-Type" "application/json") (http:header "Accept" "application/json")
                     (http:header "Authorization" (str:concat "Bearer " (openai.key $variable)))))
          ($answer (http_client.exchange "POST" $url $headers (py.json-dumps $body) (* 1000 $timeout))))
     (case $answer
       (((Answer $status $text $head) (openai.response $status $text $head))
        ((NoAnswer 28 $message) (openai.no-answer "APITimeoutError" "Request timed out."))
        ($failure (openai.no-answer "APIConnectionError" "Connection error."))))))
(= (openai.no-answer $class $message) (Error (PyExc $class $message) (PyAttributes)))
(= (openai.response $status $body $head)
   (if (if (>= $status 200) (< $status 300) False) (openai.decoded $body (http_client.header $head "content-type" "*"))
     (openai.status-error $status $body (http_client.header $head "retry-after" None))))
; A body that is not JSON stays text, unless its type says it is JSON.
(= (openai.decoded $body $type)
   (let $value (py.json-loads $body)
     (if (if (py.raised? $value) (not (str:ends-with (car-atom (str:split ";" $type)) "json")) False) $body $value)))

; The exception a status stands for, with its status_code and Retry-After.
(= (openai.status-error $status $body $retry)
   (let* (($text (py.strip $body))
          ($value (py.json-loads $text))
          ($code (str:concat "Error code: " (py.str $status)))
          ($message (if (py.raised? $value) (if (== $text "") $code $text) (str:join " - " ($code (py.str $value))))))
     (Error (PyExc (openai.status-class $status) $message) (PyAttributes (status_code $status) (retry-after $retry)))))
(= (openai.status-class $status)
   (let $known (filter-atom ((400 "BadRequestError") (401 "AuthenticationError") (403 "PermissionDeniedError") (404 "NotFoundError")
                             (409 "ConflictError") (422 "UnprocessableEntityError") (429 "RateLimitError")) $entry (== (car-atom $entry) $status))
     (if (== $known ()) (if (>= $status 500) "InternalServerError" "APIStatusError") (car-atom (cdr-atom (car-atom $known))))))

; object.name of a decoded answer: a member that is missing is None, and only an object
; has members.  getattr(object, name, None) is openai.field.
(= (openai.field $object $name) (if (== (py.type-name $object) "dict") (py.dict-get $object $name None) None))
(= (openai.attr $object $name)
   (if (== (py.type-name $object) "dict") (py.dict-get $object $name None)
     (py.raise "AttributeError" (str:join "" ("'" (py.type-name $object) "' object has no attribute '" $name "'")))))
