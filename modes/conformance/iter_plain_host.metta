; Install the reference in this comparison process only, after importing
; the same host as native_main. The release never imports this file.
!(import! &self ../../src/iter_host_cetta.metta)
!(import! &self ./iter_plain.metta)
!(match &self (= (iteration:step $i $g $f $h) $body)
   (add-atom &self (= (shared:step $i $g $f $h) $body)))
!(match &self (= (iteration:step $i $g $f $h) $body)
   (remove-atom &self (= (iteration:step $i $g $f $h) $body)))

; Keep admission and settlement with the host. The reference owns the
; continuation between them, including the previous calls' burst flag.
(= (iteration:step $i $g $funds $past)
   (case $i
     ((("Propose" $nop $shape $prior)
       (case (shared:step $i $g $funds $past)
         (((Transition ("Invoke" $_) $left $sent)
           (Transition ("Invoke" (PlainCall $prior $nop)) $left $sent))
          ($other $other))))
      (("ReturnedTo" ("Invoke" (PlainCall $prior $nop)) $v)
       (case (shared:step ("Report" ("Tool") $v) $g $funds $past)
         (((Transition ("Closed" ("Tool") $v) $left $log)
           (Transition ("Burst" (plain:tally $prior $nop $v)) $left $log))
          ($other $other))))
      (("Batch" $call $nop $full $checked)
       (let ("Boundary" $pace $fresh $reset) (plain:read ("AfterTools" $call $nop $full))
         (Transition ("Boundary" $pace (if (== $checked ("On")) ("Off") $fresh) $reset) $funds $past)))
      (("Enter" ("Off")) (Transition (plain:read ("StartCycle")) $funds $past))
      (("Fold" $valid) (Transition (plain:read $i) $funds ("Edited" $valid $past)))
      ($other (case (plain:read $i)
                ((Host (shared:step $i $g $funds $past))
                 ($answer (Transition $answer $funds $past))))))))

; A failed installation must not compare the compiled controller to itself.
!(case (collapse (iteration:read ("Request")))
   (((("Ask" plain:response)) True) ($bad (system:exit 1))))
