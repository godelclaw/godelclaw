; Stop at the next boundary. Everything up to it, including the native
; provider request and its tool dispatch, belongs to the real controller.
!(import! &self ../../src/iter_host_cetta.metta)
!(match &self (= (ih:again $k $h $b $p) $body)
   (remove-atom &self (= (ih:again $k $h $b $p) $body)))
(= (ih:again $k $history $bucket $pending)
   (let* (($last (ih:get $history (- (ih:size $history) 1)))
          ($mark (ih:get $last "iter_receipt"))
          ($kept (ih:get $mark "component_sha256"))
          ($next (component:find (ih:get (ih:tools) "snapshot") "nop"))
          ((NativeComponentV1 "nop" "new definition" $_ $_ $new) $next)
          ($_ (mode-host:stop-ledger))
          ($_ (if (and (!= $kept $new) (== (sf:get (ih:wire (ih:json $last)) "iter_receipt" none) none))
                True (system:exit 3))))
     (println! (RESUMED (ih:get $last "tool_call_id") (str:ends-with (ih:get $last "content") "SUCCESS")))))

; The peer cannot send its answer until this sibling rule has run. It is
; deliberately activated by the request, never just by elapsed time.
!(bind! &peer (new-space))
!(let* (((io:pending $id) (io:submit (fs:changed (system:getcwd) ("request-1.body")) &peer)))
   (await (transform &peer (take (io:event $id (fs:changed $_ $_ $_)))
            (let* (($_ (fs:write "tools/nop.metta" "(ComponentDeclarationV1 \"new definition\" ())\n"))
                   ($_ (fs:write "release-1" "ready")))
              (println! RELEASED)))))
!(ih:start)
