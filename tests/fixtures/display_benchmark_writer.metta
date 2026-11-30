!(import! &self ../../src/display_cetta.metta)
!(import! &self (library host_io))

(= (dbw:record $index)
   (display:emit ((JsonPair "kind" (JsonString "text.delta")) (JsonPair "item" (JsonString "r"))
      (JsonPair "channel" (JsonString "reasoning-summary"))
      (JsonPair "text" (JsonString (str:join "" ("Evidence " (repr $index) "\n")))))))
(= (dbw:write $index)
   (if (== $index 60) 0
     (if (== (dbw:record $index) 1)
       (progn (host:wait () 21) (dbw:write (+ $index 1))) 2)))
!(system:exit (dbw:write 0))
