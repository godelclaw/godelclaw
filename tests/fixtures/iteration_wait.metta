; Stop at the next boundary. Everything up to it, including the native
; provider request and its tool dispatch, belongs to the real controller.
!(import! &self ../../modes/iter/core.metta)
!(match &self (= (iter:again $h $b $p) $body)
   (remove-atom &self (= (iter:again $h $b $p) $body)))
(= (iter:again $history $bucket $pending)
   (let* (($last (ih:get $history (- (ih:size $history) 1)))
          ($_ (mode-host:stop-ledger)))
     (println! (RESUMED (ih:get $last "tool_call_id") (str:ends-with (ih:get $last "content") "SUCCESS")))))

; The peer cannot send its answer until this sibling rule has run. It is
; deliberately activated by the request, never just by elapsed time.
!(bind! &peer (new-space))
!(let* (((io:pending $id) (io:submit (fs:changed (system:getcwd) ("request-1.body")) &peer)))
   (await (transform &peer (take (io:event $id (fs:changed $_ $_ $_)))
            (let $_ (fs:write "release-1" "ready") (println! RELEASED)))))
!(iter:start)
