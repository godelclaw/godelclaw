; Ask about exactly the rules currently stepping this worker.
(= (replay (Guest $id $_ $ask) $input $output $article)
   ($ask (quote (Query (Replay $article) (next $input $output) 60000))))

; Inspect all derivations without authorizing any operation.
(= (alternatives $input)
   (map-atom (candidates next $input) $row
     (case $row
       (((Step $answer $proof)
         (if (== (replay &machine $input $answer $proof) (Checked (index-atom &machine 1)))
             (Replayed $answer) (Invalid $answer)))
        ($other (Inconclusive $other))))))

(= (inspect $input $claim)
   (case (candidates next $input)
     ((((Step $actual $article))
       (let* (($id (index-atom &machine 1))
                 ($verified (replay &machine $input $actual $article))
                 ($claimed (replay &machine $input $claim $article)))
            (if (== $verified (Checked $id))
                (case $claimed
                  (((Checked $key) (if (== $key $id) (Proved $input $claim) (Inconclusive WrongGuest)))
                   ((Rejected $why) (RefutedReplay $input $claim $actual))
                   ($other (Inconclusive $other))))
                (Inconclusive $verified))))
      ($other (Inconclusive $other)))))
