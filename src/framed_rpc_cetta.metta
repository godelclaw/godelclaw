; Generic 4-byte big-endian binary framed JSON RPC client over CeTTa's owned
; TCP and io:wait-ready primitives. All scheduling, readiness waiting, request
; correlation, and request handling stay in MeTTa.

!(import! &self (library binary))
!(import! &self (library io))
!(import! &self (library json))
!(import! &self (library list))
!(import! &self (library math))
!(import! &self (library str))
!(import! &self (library system))

; ---------------------------------------------------------------------------
; JSON object field lookup (distinguishes missing from explicit JsonNull)
; ---------------------------------------------------------------------------

(= (frpc:json-field $obj $key)
   (case $obj
     (((JsonObject $pairs) (frpc:json-pairs-find $pairs $key))
      ($_ None))))

(= (frpc:json-pairs-find $pairs $key)
   (if (== $pairs ())
     None
     (let ($head $rest) (decons-atom $pairs)
       (case $head
         (((JsonPair $k $v)
           (if (== $k $key) (Some $v) (frpc:json-pairs-find $rest $key)))
          ($_ (frpc:json-pairs-find $rest $key)))))))

; ---------------------------------------------------------------------------
; Wire JSON codec (matches exact length-prefixed JSON RPC envelope)
; ---------------------------------------------------------------------------

(= (frpc:encode-request $id $method $param-json)
   (binary:utf8
     (json:stringify
       (JsonObject ((JsonPair "type" "request")
                    (JsonPair "id" $id)
                    (JsonPair "method" $method)
                    (JsonPair "param" (json:stringify $param-json)))))))

(= (frpc:encode-response $id $result-json)
   (binary:utf8
     (json:stringify
       (JsonObject ((JsonPair "type" "response")
                    (JsonPair "id" $id)
                    (JsonPair "result" (json:stringify $result-json)))))))

(= (frpc:decode-frame $bytes)
   (case (binary:from-utf8 $bytes)
     (((Binary:Fault $why) (FrpcFrameErrorV1 invalid-utf8 $why))
      ($text
       (case (json:parse $text)
         (((JsonFailureV1 $a $b $c $d) (FrpcFrameErrorV1 invalid-json ($a $b $c $d)))
          ($obj (frpc:decode-envelope $obj))))))))

(= (frpc:decode-envelope $obj)
   (case ((frpc:json-field $obj "type") (frpc:json-field $obj "id"))
     ((((Some "request") (Some $id))
       (case ((frpc:json-field $obj "method") (frpc:json-field $obj "param"))
         ((((Some $method) (Some $param-text))
           (if (and (== (get-type $id) Number)
                    (and (== (get-type $method) String) (== (get-type $param-text) String)))
             (case (json:parse $param-text)
               (((JsonFailureV1 $a $b $c $d) (FrpcFrameErrorV1 invalid-param-json ($a $b $c $d)))
                ($param (FrpcRequestV1 $id $method $param))))
             (FrpcFrameErrorV1 invalid-request $obj)))
          ($_ (FrpcFrameErrorV1 invalid-request $obj)))))
      (((Some "response") (Some $id))
       (case (frpc:json-field $obj "result")
         (((Some $result-text)
           (if (and (== (get-type $id) Number) (== (get-type $result-text) String))
             (case (json:parse $result-text)
               (((JsonFailureV1 $a $b $c $d) (FrpcFrameErrorV1 invalid-result-json ($a $b $c $d)))
                ($result (FrpcResponseV1 $id $result))))
             (FrpcFrameErrorV1 invalid-response $obj)))
          ($_ (FrpcFrameErrorV1 invalid-response $obj)))))
      ($_ (FrpcFrameErrorV1 invalid-envelope $obj)))))

; ---------------------------------------------------------------------------
; Bounded deadline & readiness helpers
; ---------------------------------------------------------------------------

(= (frpc:deadline-ms $milliseconds)
   (+ (system:monotonic-ns) (* $milliseconds 1000000)))

(= (frpc:remaining-ms $deadline-ns)
   (max 0 (math:ceil (/ (- $deadline-ns (system:monotonic-ns)) 1000000))))

(= (frpc:sleep-ms $milliseconds)
   (if (<= $milliseconds 0)
     true
     (case (io:try-submit (timer:after $milliseconds))
       (((io:pending $tid)
         (let $_ (io:try-wait $tid (+ $milliseconds 500)) true))
        ($_ false)))))

(= (frpc:await-ready-and-take $id $deadline-ns)
   (let $remaining (frpc:remaining-ms $deadline-ns)
     (if (== $remaining 0)
       (let $_ (io:cancel $id) (FrpcFailedV1 timeout $id))
       (let $slice (min 250 $remaining)
         (case (io:wait-ready $id $slice)
           (((io:idle) (frpc:await-ready-and-take $id $deadline-ns))
            ((io:ready $_)
             (case (io:try-wait $id 0)
               (((io:event $_ $outcome) (FrpcOutcomeV1 $outcome))
                ($bad (FrpcFailedV1 wait-error $bad)))))
            ($bad (let $_ (io:cancel $id) (FrpcFailedV1 wait-ready-error $bad)))))))))

(= (frpc:perform $operation $deadline-ns)
   (case (io:try-submit $operation)
     (((io:pending $id) (frpc:await-ready-and-take $id $deadline-ns))
      ($bad (FrpcFailedV1 submit-error $bad)))))

; ---------------------------------------------------------------------------
; Connection state & accessors
; ---------------------------------------------------------------------------

(= (frpc:conn (FramedRpcV1 $conn $_ $_ $_ $_)) $conn)
(= (frpc:recv-id (FramedRpcV1 $_ $recv-opt $_ $_ $_)) $recv-opt)
(= (frpc:closed? (FramedRpcV1 $_ $_ $_ $_ $closed)) (not (== $closed None)))
(= (frpc:responses (FramedRpcV1 $_ $_ $_ $responses $_)) $responses)

(= (frpc:arm-receive $conn)
   (case (io:try-submit (tcp:receive $conn))
     (((io:pending $rid) (Some $rid))
      ($_ None))))

(= (frpc:connect $url $connect-timeout-ms $max-bytes $deadline-ns)
   (case (frpc:perform (tcp:connect $url $connect-timeout-ms $max-bytes frames-be32) $deadline-ns)
     (((FrpcOutcomeV1 (tcp:connected $conn))
       (case (frpc:arm-receive $conn)
         (((Some $rid) (FrpcOkV1 (FramedRpcV1 $conn (Some $rid) 0 () None)))
          (None (let $_ (frpc:close-conn $conn (+ (system:monotonic-ns) 1000000000))
                  (FrpcFailedV1 arm-receive-failed $conn))))))
      ((FrpcOutcomeV1 (tcp:failed $_ $code $msg))
       (FrpcFailedV1 connect-failed ($code $msg)))
      ((FrpcOutcomeV1 $other)
       (FrpcFailedV1 connect-unexpected $other))
      ($failure $failure))))

(= (frpc:connect-retry $url $connect-timeout-ms $max-bytes $retry-ms $deadline-ns)
   (case (frpc:connect $url $connect-timeout-ms $max-bytes $deadline-ns)
     (((FrpcOkV1 $state) (FrpcOkV1 $state))
      ((FrpcFailedV1 connect-failed (7 $msg))
       (let $rem (frpc:remaining-ms $deadline-ns)
         (if (<= $rem 0)
           (FrpcFailedV1 connect-failed (7 $msg))
           (let $_ (frpc:sleep-ms (min $retry-ms $rem))
             (frpc:connect-retry $url $connect-timeout-ms $max-bytes $retry-ms $deadline-ns)))))
      ($failure $failure))))

(= (frpc:send-bytes $conn $bytes $deadline-ns)
   (case (frpc:perform (tcp:send $conn $bytes) $deadline-ns)
     (((FrpcOutcomeV1 (tcp:sent $same)) (FrpcSentV1 $same))
      ((FrpcOutcomeV1 (tcp:closed $_ $reason)) (FrpcFailedV1 closed $reason))
      ((FrpcOutcomeV1 (tcp:failed $_ $code $msg)) (FrpcFailedV1 transport ($code $msg)))
      ((FrpcOutcomeV1 $other) (FrpcFailedV1 send-unexpected $other))
      ($failure $failure))))

(= (frpc:send-request (FramedRpcV1 $conn $recv-opt $next-id $responses $closed) $method $param-json $deadline-ns)
   (if (not (== $closed None))
     (FrpcFailedV1 closed $closed)
     (let $bytes (frpc:encode-request $next-id $method $param-json)
       (case (frpc:send-bytes $conn $bytes $deadline-ns)
         (((FrpcSentV1 $_)
           (FrpcSentReqV1 $next-id (FramedRpcV1 $conn $recv-opt (+ $next-id 1) $responses $closed)))
          ($failure $failure))))))

(= (frpc:send-response (FramedRpcV1 $conn $_ $_ $_ $closed) $id $result-json $deadline-ns)
   (if (not (== $closed None))
     (FrpcFailedV1 closed $closed)
     (frpc:send-bytes $conn (frpc:encode-response $id $result-json) $deadline-ns)))

(= (frpc:close-conn $conn $deadline-ns)
   (case (frpc:perform (tcp:close $conn) $deadline-ns)
     (((FrpcOutcomeV1 (tcp:closed $_ $reason)) (FrpcClosedV1 $reason))
      ($other $other))))

(= (frpc:close (FramedRpcV1 $conn $recv-opt $_ $_ $_) $deadline-ns)
   (let $_ (case $recv-opt (((Some $rid) (io:cancel $rid)) (None true)))
     (frpc:close-conn $conn $deadline-ns)))

; ---------------------------------------------------------------------------
; Response queue extraction
; ---------------------------------------------------------------------------

(= (frpc:take-response $responses $target-id $acc)
   (if (== $responses ())
     None
     (let ($head $rest) (decons-atom $responses)
       (case $head
         (((FrpcResp $id $val)
           (if (== $id $target-id)
             (Some ($val (frpc:rev-append $acc $rest)))
             (frpc:take-response $rest $target-id (cons-atom $head $acc))))
          ($_ (frpc:take-response $rest $target-id (cons-atom $head $acc))))))))

(= (frpc:rev-append $rev $tail)
   (if (== $rev ())
     $tail
     (let ($head $rest) (decons-atom $rev)
       (frpc:rev-append $rest (cons-atom $head $tail)))))

(= (frpc:push-response (FramedRpcV1 $conn $recv-opt $next-id $responses $closed) $id $result)
   (FramedRpcV1 $conn $recv-opt $next-id (cons-atom (FrpcResp $id $result) $responses) $closed))

; ---------------------------------------------------------------------------
; Readiness-driven frame polling & MeTTa request/response scheduling
; ---------------------------------------------------------------------------

(= (frpc:poll-frame (FramedRpcV1 $conn $recv-opt $next-id $responses $closed) $timeout-ms)
   (case $closed
     (((Some $reason)
       (FrpcClosedV1 $reason (FramedRpcV1 $conn None $next-id $responses (Some $reason))))
      (None
       (case $recv-opt
         ((None
           (FrpcFailedV1 no-pending-receive $conn (FramedRpcV1 $conn None $next-id $responses $closed)))
          ((Some $rid)
           (case (io:wait-ready $rid $timeout-ms)
             (((io:idle)
               (FrpcIdleV1 (FramedRpcV1 $conn (Some $rid) $next-id $responses None)))
              ((io:ready $_)
               (case (io:try-wait $rid 0)
                 (((io:event $_ (tcp:received $_ $bytes))
                   (let* (($next-recv (frpc:arm-receive $conn))
                          ($next-state (FramedRpcV1 $conn $next-recv $next-id $responses None)))
                     (case (frpc:decode-frame $bytes)
                       (((FrpcFrameErrorV1 $kind $detail)
                         (FrpcFailedV1 $kind $detail $next-state))
                        ($msg (FrpcFrameV1 $msg $next-state))))))
                  ((io:event $_ (tcp:closed $_ $reason))
                   (FrpcClosedV1 $reason (FramedRpcV1 $conn None $next-id $responses (Some $reason))))
                  ((io:event $_ (tcp:failed $_ $code $msg))
                   (FrpcFailedV1 transport ($code $msg)
                     (FramedRpcV1 $conn None $next-id $responses (Some $msg))))
                  ($bad
                   (FrpcFailedV1 wait-error $bad (FramedRpcV1 $conn None $next-id $responses None))))))
              ($bad
               (FrpcFailedV1 wait-ready-error $bad (FramedRpcV1 $conn (Some $rid) $next-id $responses None))))))))))))

(= (frpc:dispatch-once $state $handler $hstate $timeout-ms $deadline-ns)
   (case (frpc:poll-frame $state $timeout-ms)
     (((FrpcIdleV1 $s2) (FrpcIdleV1 $s2 $hstate))
      ((FrpcClosedV1 $reason $s2) (FrpcClosedV1 $reason $s2 $hstate))
      ((FrpcFailedV1 $kind $detail $s2) (FrpcFailedV1 $kind $detail $s2 $hstate))
      ((FrpcFrameV1 (FrpcResponseV1 $id $result) $s2)
       (FrpcGotResponseV1 $id $result (frpc:push-response $s2 $id $result) $hstate))
      ((FrpcFrameV1 (FrpcRequestV1 $id $method $param) $s2)
       (case ($handler $hstate $method $param)
         (((FrpcHandledV1 $hstate2 $reply-json)
           (case (frpc:send-response $s2 $id $reply-json $deadline-ns)
             (((FrpcSentV1 $_)
               (FrpcDispatchedV1 (FrpcRequestV1 $id $method $param) $reply-json $s2 $hstate2))
              ((FrpcFailedV1 $kind $detail)
               (FrpcFailedV1 $kind $detail $s2 $hstate2)))))
          ((FrpcUnhandledV1 $hstate2)
           (FrpcUnhandledReqV1 (FrpcRequestV1 $id $method $param) $s2 $hstate2))))))))

(= (frpc:call $state $handler $hstate $method $param-json $timeout-ms)
   (let $deadline-ns (frpc:deadline-ms $timeout-ms)
     (case (frpc:send-request $state $method $param-json $deadline-ns)
       (((FrpcSentReqV1 $req-id $s1)
         (frpc:await-response $s1 $handler $hstate $req-id $deadline-ns))
        ((FrpcFailedV1 $kind $detail)
         (FrpcCallFailedV1 $kind $detail $state $hstate))))))

(= (frpc:await-response (FramedRpcV1 $conn $recv-opt $next-id $responses $closed) $handler $hstate $req-id $deadline-ns)
   (case (frpc:take-response $responses $req-id ())
     (((Some ($result $rest-responses))
       (FrpcCallOkV1 $req-id $result (FramedRpcV1 $conn $recv-opt $next-id $rest-responses $closed) $hstate))
      (None
       (let $rem (frpc:remaining-ms $deadline-ns)
         (if (<= $rem 0)
           (FrpcCallFailedV1 timeout $req-id (FramedRpcV1 $conn $recv-opt $next-id $responses $closed) $hstate)
           (case (frpc:dispatch-once (FramedRpcV1 $conn $recv-opt $next-id $responses $closed)
                   $handler $hstate (min 250 $rem) $deadline-ns)
             (((FrpcIdleV1 $s2 $h2) (frpc:await-response $s2 $handler $h2 $req-id $deadline-ns))
              ((FrpcDispatchedV1 $_ $_ $s2 $h2) (frpc:await-response $s2 $handler $h2 $req-id $deadline-ns))
              ((FrpcUnhandledReqV1 $_ $s2 $h2) (frpc:await-response $s2 $handler $h2 $req-id $deadline-ns))
              ((FrpcGotResponseV1 $_ $_ $s2 $h2) (frpc:await-response $s2 $handler $h2 $req-id $deadline-ns))
              ((FrpcClosedV1 $reason $s2 $h2) (FrpcCallFailedV1 closed $reason $s2 $h2))
              ((FrpcFailedV1 $kind $detail $s2 $h2) (FrpcCallFailedV1 $kind $detail $s2 $h2))))))))))
