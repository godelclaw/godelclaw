; requests.get and requests.post as Omega uses them: (Response status text url), or what they raised.
!(import! &self (library str))
!(import! &self py.metta)
!(import! &self http_client.metta)

(= (requests.get $url $headers) (requests.answered (http_client.exchange "GET" $url $headers "" 0) $url))
; json=BODY, with a limit in seconds.
(= (requests.post $url $headers $body $seconds)
   (let $all (cons-atom (http:header "Content-Type" "application/json") $headers)
     (requests.answered (http_client.exchange "POST" $url $all (py.json-dumps-ascii $body) (* 1000 $seconds)) $url)))
(= (requests.answered $answer $url)
   (case $answer
     (((Answer $status $text $head) (Response $status $text $url))
      ((NoAnswer 28 $message) (py.raise "ReadTimeout" "Read timed out."))
      ((NoAnswer $code $message2) (py.raise "ConnectionError" $message2)))))
(= (requests.json (Response $status $text $url)) (py.json-loads $text))
(= (requests.raise_for_status (Response $status $text $url))
   (if (< $status 400) None
     (py.raise "HTTPError" (str:join "" ((py.str $status) (if (< $status 500) " Client Error: " " Server Error: ") (py.http-reason $status) " for url: " $url)))))
