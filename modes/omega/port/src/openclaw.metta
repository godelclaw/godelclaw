; Port of upstream Omega's plugins/openclaw/openclaw.py (88c84bee21): tasks handed to
; an external OpenClaw Gateway.  Upstream gives each one a thread that posts the
; request and waits; here a delegation is a request under way, and take_completed
; moves the delegations on and collects the finished ones.
!(import! &self (library str))
!(import! &self (library list))
!(import! &self (library json))
!(import! &self (library system))
!(import! &self (library io))
!(import! &self py.metta)
!(import! &self logging.metta)
!(import! &self config.metta)

(= (openclaw.log $level $message) (let $_ (logging.emit "openclaw" $level $message) None))
(= (openclaw.RESPONSES_PATH) "/v1/responses")
(= (openclaw.MODEL_ROUTE) "openclaw")
(= (openclaw.SESSION_TIMEOUT-ms) 600000)
(= (openclaw.STARTUP_RETRY_ATTEMPTS) 3)
(= (openclaw.STARTUP_RETRY_MAX_WAIT) 5.0)
(= (openclaw.MAX_IN_FLIGHT) 5)
(= (openclaw.MAX_REPLY_CHARS) 8000)
(= (openclaw.TASK_ECHO_CHARS) 80)

; json.dumps(value, ensure_ascii=False), for a Dict.
(= (openclaw.dumps $pairs) (py.json-dumps (Dict $pairs)))
(= (openclaw.error $type $message) (openclaw.dumps (("status" "error") ("type" $type) ("message" $message))))

; ---------------------------------------------------------------- delegating
; The delegations under way, (Delegation id task url agent attempt phase), with the
; number of the last one; PHASE is (Requested handle) or (Resting handle), a wait
; before the next attempt.
!(bind! &openclaw (new-state (OpenClaw 0 ())))

(= (openclaw.send $message $openclaw_url $openclaw_agent)
   (let* ((($task) ((py.strip (py.str $message)))) ((OpenClaw $seq $running) (get-state &openclaw)))
     (if (== $task "")
         (let $_ (openclaw.log 30 "Refusing to delegate an empty message") (openclaw.error "invalid_input" "message is empty"))
         (if (>= (size-atom $running) (openclaw.MAX_IN_FLIGHT))
             (let* (($count (py.str (size-atom $running)))
                    ($_ (openclaw.log 20 (str:join "" ("Refusing to delegate, " $count " tasks in flight")))))
               (openclaw.error "busy" (str:join "" ($count " delegations are still running, max in flight: "
                                                     (py.str (openclaw.MAX_IN_FLIGHT))))))
             (let* (($number (+ $seq 1))
                    ($id (str:concat "oc-" (py.str $number)))
                    ($agent (py.str $openclaw_agent))
                    ($_ (openclaw.log 20 (str:join "" ("Delegated " $id " to OpenClaw agent '" $agent "'"))))
                    ($_ (openclaw.log 20 (str:join "" ("Delegating a task to OpenClaw agent '" $agent "'"))))
                    ($delegation (openclaw.attempt $id $task (py.str $openclaw_url) $agent 0))
                    ($_ (change-state! &openclaw (OpenClaw $number (list:append $running ($delegation))))))
               (openclaw.dumps (("status" "accepted") ("id" $id) ("task" (openclaw.cut $task (openclaw.TASK_ECHO_CHARS))))))))))
(= (openclaw.cut $text $limit)
   (str:char-slice $text 0 (if (< (str:char-length $text) $limit) (str:char-length $text) $limit)))

; Post the request: the delegation under way, or finished at once when the request
; cannot be made.
(= (openclaw.attempt $id $task $url $agent $attempt)
   (let $target (openclaw._request_target $url)
     (if (py.raised? $target) (Delegation $id $task $url $agent $attempt (Finished (openclaw.failed $target)))
       (let* ((($endpoint $headers) $target)
              ($body (json:stringify-python (JsonObject ((JsonPair "model" (openclaw.MODEL_ROUTE)) (JsonPair "input" $task)))))
              ($all (list:append ((http:header "Content-Type" "application/json") (http:header "x-openclaw-agent-id" $agent)) $headers))
              ($_ (openclaw.log 10 (str:join "" ("POST " $endpoint " for agent '" $agent "'"))))
              ($timeout (openclaw.SESSION_TIMEOUT-ms))
              ($submitted (io:submit (http:request "POST" $endpoint $all $body $timeout 67108864 True
                                        (http:timeouts $timeout $timeout $timeout retry-after)))))
         (case $submitted
           (((io:pending $handle) (Delegation $id $task $url $agent $attempt (Requested $handle)))
            ($refused (Delegation $id $task $url $agent $attempt (Finished (openclaw.failed (openclaw.unreachable $refused)))))))))))
(= (openclaw.unreachable $failure) (openclaw.OpenClawError (str:concat "Cannot reach OpenClaw Gateway: " (repr $failure))))
(= (openclaw.OpenClawError $message) (py.raise "OpenClawError" $message))

; What _run answers for an exception.
(= (openclaw.failed $raised)
   (let $text (py.exc-text $raised)
     (if (is-alpha-member (py.exc-class $raised) ("OpenClawError" "OpenClawStartupError"))
         (let $_ (openclaw.log 40 (str:concat "Delegation failed: " $text)) (openclaw.error "gateway" $text))
         (let $_ (openclaw.log 40 (str:concat "Unexpected error while delegating to OpenClaw: " $text))
           (openclaw.error "gateway" (openclaw.cut $text 256))))))

; ---------------------------------------------------------------- collecting
; The records of the delegations that finished since the last call, one to a line.
(= (openclaw.take_completed)
   (let* (((OpenClaw $seq $running) (get-state &openclaw))
          ($moved (openclaw.advance-all $running))
          ($done (filter-atom $moved $delegation (openclaw.finished? $delegation)))
          ($rest (filter-atom $moved $delegation2 (not (openclaw.finished? $delegation2))))
          ($_ (change-state! &openclaw (OpenClaw $seq $rest))))
     (str:join "\n" (map-atom $done $delegation3 (openclaw.record-of $delegation3)))))
(= (openclaw.finished? (Delegation $id $task $url $agent $attempt $phase)) (== (car-atom $phase) Finished))
(= (openclaw.record-of (Delegation $id $task $url $agent $attempt (Finished $result))) (openclaw._record $id $task $result))
(= (openclaw.advance-all $running)
   (if (== $running ()) ()
     (let $first (openclaw.advance (car-atom $running)) (cons-atom $first (openclaw.advance-all (cdr-atom $running))))))

; A delegation moved on: an answer handled, or the next attempt after a wait.
(= (openclaw.advance (Delegation $id $task $url $agent $attempt $phase))
   (case $phase
     (((Finished $result) (Delegation $id $task $url $agent $attempt (Finished $result)))
      ((Resting $timer)
       (case (io:poll $timer)
         (((io:idle) (Delegation $id $task $url $agent $attempt (Resting $timer)))
          ($rested (openclaw.attempt $id $task $url $agent $attempt)))))
      ((Requested $handle)
       (case (io:poll $handle)
         (((io:idle) (Delegation $id $task $url $agent $attempt (Requested $handle)))
          ((io:event $received $result) (openclaw.answered $id $task $url $agent $attempt $result))
          ($failure (openclaw.settled $id $task $url $agent $attempt (openclaw.unreachable $failure)))))))))
(= (openclaw.answered $id $task $url $agent $attempt $result)
   (let $reply (case $result
                 (((http:response-with-metadata $status $body (http:retry-after $seconds)) (openclaw.reply $status $body $seconds))
                  ((http:response $status $body) (openclaw.reply $status $body -1))
                  ($failure (openclaw.unreachable $failure))))
     (openclaw.settled $id $task $url $agent $attempt $reply)))
(= (openclaw.reply $status $body $seconds)
   (if (< $status 400)
       (let $payload (py.json-loads $body) (if (py.raised? $payload) $payload (openclaw._extract_reply $payload)))
       (openclaw._http_error $status $body (py.http-reason $status) $seconds)))

; A Gateway that is still starting is asked again, up to three times in all.
(= (openclaw.settled $id $task $url $agent $attempt $reply)
   (if (py.raised? $reply)
       (if (and (== (py.exc-class $reply) "OpenClawStartupError") (< (+ $attempt 1) (openclaw.STARTUP_RETRY_ATTEMPTS)))
           (let* (($asked (openclaw.retry-after $reply))
                  ($wait (if (< $asked (openclaw.STARTUP_RETRY_MAX_WAIT)) $asked (openclaw.STARTUP_RETRY_MAX_WAIT)))
                  ($_ (openclaw.log 30 (str:join "" ("OpenClaw Gateway is still starting, retrying in " (py.str $wait) "s ("
                                                      (py.str (+ $attempt 1)) "/" (py.str (openclaw.STARTUP_RETRY_ATTEMPTS)) "): "
                                                      (py.exc-text $reply))))))
             (case (io:submit (timer:after (py.int (* 1000 $wait))))
               (((io:pending $timer) (Delegation $id $task $url $agent (+ $attempt 1) (Resting $timer)))
                ($refused (openclaw.attempt $id $task $url $agent (+ $attempt 1))))))
           (Delegation $id $task $url $agent $attempt (Finished (openclaw.failed $reply))))
       (let $_ (openclaw.log 20 "Delegation completed") (Delegation $id $task $url $agent $attempt (Finished $reply)))))

; ---------------------------------------------------------------- the pieces
; One finished delegation as one history line.
(= (openclaw._record $task_id $message $result)
   (let* (($loaded (py.json-loads $result))
          ($payload (if (py.raised? $loaded)
                        (let $_ (openclaw.log 40 (str:concat "Unreadable delegation result: " (py.exc-text $loaded)))
                          (Dict (("status" "error") ("message" $result))))
                        $loaded))
          ($response (py.dict-get $payload "responseId" None))
          ($reply (py.dict-get $payload "reply" None))
          ($body (if (py.truthy $reply) $reply (py.dict-get $payload "message" None))))
     (str:join " "
       (list:append ((str:concat "OPENCLAW_RESULT id=" $task_id) (str:concat "status=" (py.str (py.dict-get $payload "status" "error"))))
         (list:append (if (py.truthy $response) ((str:concat "responseId=" (py.str $response))) ())
           ((str:concat "task=" (openclaw._flatten $message (openclaw.TASK_ECHO_CHARS)))
            (str:concat "reply=" (openclaw._flatten (if (py.truthy $body) $body "") (openclaw.MAX_REPLY_CHARS)))))))))
; One quote-free line of at most LIMIT characters.
(= (openclaw._flatten $text $limit)
   (openclaw.cut (str:join " " (py.split (str:join "'" (str:split "\"" (py.str $text))))) $limit))

; The proxy's URL when GATEWAY_URL is set, which adds the token itself; else the
; Gateway's own, with the token of the environment.
(= (openclaw._request_target $openclaw_url)
   (let $gateway (config.config_get_by_key "GATEWAY_URL")
     (if (py.truthy $gateway)
         (let $_ (openclaw.log 10 (str:join "" ("Using the Nginx proxy at " (py.str $gateway) " for OpenClaw")))
           ((str:join "" ((str:trim-chars "/" right (py.str $gateway)) "/openclaw" (openclaw.RESPONSES_PATH))) ()))
         (let $token (py.strip (system:getenv-or-default "OMEGA_OPENCLAW_TOKEN" ""))
           (if (== $token "")
               (openclaw.OpenClawError "No GATEWAY_URL to proxy through and OMEGA_OPENCLAW_TOKEN is empty, so the request cannot be authenticated")
               (let $_ (openclaw.log 10 "No GATEWAY_URL, calling the OpenClaw Gateway directly")
                 ((openclaw._endpoint $openclaw_url) ((http:header "Authorization" (str:concat "Bearer " $token))))))))))
(= (openclaw._endpoint $openclaw_url)
   (let* (($base (str:trim-chars "/" right (py.strip $openclaw_url)))
          ($http (if (str:starts-with $base "wss://") (str:concat "https://" (str:char-slice $base 6 (str:char-length $base)))
                   (if (str:starts-with $base "ws://") (str:concat "http://" (str:char-slice $base 5 (str:char-length $base))) $base))))
     (str:concat $http (openclaw.RESPONSES_PATH))))

; The exception a failed response stands for; a booting Gateway asks to be tried
; again.  SECONDS is the Retry-After header, -1 without one.
(= (openclaw._http_error $status $body $reason $seconds)
   (let* (($payload (py.json-loads $body))
          ($error (if (py.raised? $payload) $payload (py.get $payload "error" (Dict ())))))
     (if (if (py.raised? $error) (not (openclaw.value-error? $error)) False) $error
       (let* (($_ (if (py.raised? $error)
                      (openclaw.log 30 (str:concat "Gateway error body is not JSON, falling back to the HTTP reason: " (py.exc-text $error)))
                      None))
              ($given (if (py.raised? $error) None (py.get $error "message" None)))
              ($kind (if (py.raised? $error) "" (py.get $error "type" ""))))
         (if (py.raised? $given) $given
           (let* (($said (if (py.truthy $given) (py.str $given) $reason))
                  ($message (if (py.truthy $kind) (str:join "" ($said " (" (py.str $kind) ")")) $said)))
             (if (== $status 503)
                 (Error (PyExc "OpenClawStartupError" $message) (PyAttributes (retry-after (if (== $seconds -1) 1.0 (* 1.0 $seconds)))))
                 (openclaw.OpenClawError (str:join "" ("HTTP " (py.str $status) ": " $message))))))))))
(= (openclaw.value-error? $raised) (is-alpha-member (py.exc-class $raised) ("ValueError" "JSONDecodeError")))
(= (openclaw.retry-after (Error (PyExc $class $message) (PyAttributes (retry-after $seconds)))) $seconds)
; The text of the response's messages, as a JSON answer.
(= (openclaw._extract_reply $payload)
   (let $output (py.get $payload "output" ())
     (if (py.raised? $output) $output
       (let* (($texts (openclaw.fragments (filter-atom $output $item (openclaw.typed? $item "message"))))
              ($kept (filter-atom $texts $text (!= (py.strip $text) "")))
              ($reply (py.strip (str:join "\n" $kept))))
         (if (== $reply "")
             (openclaw.OpenClawError (str:concat "OpenClaw returned no textual reply; keys=" (py.repr (list:sort-by openclaw.before (py.iter $payload)))))
             (openclaw.dumps (("status" "ok") ("responseId" (py.dict-get $payload "id" None)) ("reply" $reply))))))))
(= (openclaw.before $a $b) (<= (str:compare $a $b) 0))
(= (openclaw.typed? $item $type)
   (if (== (py.type-name $item) "dict") (== (py.dict-get $item "type" None) $type) False))
(= (openclaw.fragments $items)
   (if (== $items ()) ()
     (let $content (py.dict-get (car-atom $items) "content" ())
       (list:append (map-atom (filter-atom $content $part (openclaw.typed? $part "output_text")) $part2 (py.dict-get $part2 "text" ""))
                    (openclaw.fragments (cdr-atom $items))))))
