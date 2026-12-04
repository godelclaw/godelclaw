; urllib.request.urlopen as Omega uses it: the text of a 2xx answer, or the exception.
!(import! &self (library str))
!(import! &self py.metta)
!(import! &self pyclass.metta)
!(import! &self http_client.metta)
!(import! &self (library uri))

(= (urllib.urlopen $method $url $headers $body $seconds)
   (case (http_client.exchange $method $url $headers $body (py.int (* 1000 $seconds)))
     (((Answer $status $text $head)
       (if (if (>= $status 200) (< $status 300) False) $text (urllib.HTTPError $status $text)))
      ((NoAnswer $code $message) (urllib.no-answer $code $message)))))
; urllib.parse.urlencode(params).
(= (urllib.urlencode (Dict $pairs)) (uri:form (map-atom $pairs $pair (let ($name $value) $pair ((py.str $name) (py.str $value))))))
; An HTTPError keeps its code and the body it can be asked for.
(= (urllib.HTTPError $status $text)
   (let $message (str:join "" ("HTTP Error " (py.str $status) ": " (py.http-reason $status)))
     (Error (PyExc "HTTPError" $message) (PyAttributes (code $status) (body $text)))))
; The transport's codes 6, 7, 28 and 52: no such host, no connection, no time left, and a
; connection closed without an answer.
(= (urllib.no-answer $code $message)
   (case $code
     ((28 (py.raise "TimeoutError" "timed out"))
      (52 (py.raise "RemoteDisconnected" "Remote end closed connection without response"))
      (7 (py.raise "URLError" "<urlopen error [Errno 111] Connection refused>"))
      (6 (py.raise "URLError" "<urlopen error [Errno -2] Name or service not known>"))
      ($other (py.raise "URLError" (str:join "" ("<urlopen error " $message ">")))))))
