; Only a successful nop may turn a user task into a fresh burst.
!(import! &self ../native_test_support.metta)
!(import! &self ../../modes/iter/core.metta)

!(match &self (= (iter:dynamic $tools $name $args) $body)
   (remove-atom &self (= (iter:dynamic $tools $name $args) $body)))
(= (iter:dynamic $tools $name $args)
   (case (ih:get $args "kind")
     (("fault" (Error tool (Fault "tests still failing")))
      ("uncertain" (Error tool (Incomplete "worker interrupted")))
      ("text" "Tool execution failed: just text")
      ($normal (ih:invoke $tools $name $args)))))
(= (inop:call ($name $json))
   (JsonObject ((JsonPair "id" $name)
     (JsonPair "function" (JsonObject ((JsonPair "name" $name) (JsonPair "arguments" $json)))))))
(= (inop:batch $specs $known)
   (let* (($tools (ih:object))
          ($refs (map-atom $known $name (NativeComponentV1 $name "" () (ComponentBuiltinV1 "nop") "fixture")))
          ($_ (ih:put $tools "snapshot" (ComponentSetV1 $refs 0 "")))
          ($calls (ih:box (JsonArray (map-atom $specs $spec (inop:call $spec)))))
          ($history (ih:list))
          ($done (iter:dispatch-all $history $tools $calls 0 False)))
     ($done (ih:size $history))))
!(nt:require missing-nop-keeps-the-task (== (inop:batch (("nop" "{}")) ()) (False 1)))
!(nt:require invalid-nop-keeps-the-task
   (== (inop:batch (("nop" "[]") ("nop" "{")) ("nop")) (False 2)))
!(nt:require failed-and-uncertain-nops-keep-the-task
   (== (inop:batch (("nop" "{\"kind\":\"fault\"}") ("nop" "{\"kind\":\"uncertain\"}")) ("nop")) (False 2)))
!(nt:require success-belongs-to-its-own-call
   (== (inop:batch (("other" "{}") ("nop" "{")) ("other" "nop")) (False 2)))
!(nt:require later-error-does-not-erase-success
   (== (inop:batch (("nop" "{}") ("nop" "{")) ("nop")) (True 2)))
!(nt:require a-normal-return-is-independent-of-its-text
   (== (inop:batch (("nop" "{") ("nop" "{\"kind\":\"text\"}")) ("nop")) (True 2)))
!(nt:all-ran 6)
!(println! UNIT_ITER_NOP_OK)
