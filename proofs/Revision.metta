; Two turns end at the same prompt. Which derivation survives a rule edit?
!(include "Paths.metta")

(= (review (Guest $old $_ $before) (Guest $new $_1 $after) $reply)
   (let* (($from (start $reply Off))
          ($to (next-prompt Continue Focus))
          ($claim (quote (Proof Find "State" $from ~>* $to 60000)))
          ((Proved $old $w) ($before $claim))
          ($replay (quote (Proof (Replay $w) "State" $from ~>* $to 60000)))
          ((Checked $old) ($before $replay))
          ($prior ($after $replay))
          ((Proved $new $v) ($after $claim))
          ($fresh ($after (quote (Proof (Replay $v) "State" $from ~>* $to 60000)))))
     (Review $reply (Prior (car-atom $prior)) (Fresh (car-atom $fresh)))))

; Ask for an ordinary retry even when the response was truncated.
; Only the text given to the second proof reader changes.
!(let* (($source (document:text &source))
        (($left $right) (str:split "(Handle Shorter)" $source))
        ($old (trace-reader $source))
        ($new (trace-reader (str:join "(Handle Retry)" ($left $right)))))
   (map-atom (Length Empty) $reply (review $old $new $reply)))
