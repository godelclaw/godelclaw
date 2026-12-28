; Ask the module for a derivation. Replay the same evidence at the
; claimed endpoint and require rejection at the alternative endpoint.
!(import! &self guest)
(= (proves (Guest $id $grammar $ask) $sort $from $rel $to $wrong)
   (case ($ask (quote (Proof Find $sort $from $rel $to 60000)))
     (((Proved $key $w)
       (let* (($valid ($ask (quote (Proof (Replay $w) $sort $from $rel $to 60000))))
              ($other ($ask (quote (Proof (Replay $w) $sort $from $rel $wrong 60000)))))
         (and (== $id $key)
              (and (== $valid (Checked $id)) (== $other (Rejected witness))))))
      ($_ False))))

; A user turn, a retry, one retained call, the pace limit and a quiet poll.
(= (start $reply $named)
   (Ready On Auto (Input User (Reply $reply (Reply Calls
     (Retained $named (LimitReached On (Input Quiet End))))))))
(= (next-prompt $direction $phase)
   (quote (Seen (Prompt $direction $phase Advance (Ask (fn r (Response r)))) End)))

(= (trace-reader $text)
   (guest:open (Bundle (document:text &trace) (("../iter/Iter.module" $text))) "Replay"))
!(let* (($loop (trace-reader (document:text &source)))
        ($stay (next-prompt Continue Focus))
        ($pick (next-prompt Select Auto)))
   (Turns (Ordinary (proves $loop "State" (start Length Off) ~>* $stay $pick))
          (Nop (proves $loop "State" (start Length On) ~>* $pick $stay))))
