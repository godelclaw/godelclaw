; Patrick's MeTTa Loop sees a single string from receive. It takes the
; first maxCalls names and checks the counter after incrementing it.
!(include "Batches.metta")

(= (arrival $text $fresh $phase)
   (let* (($event (if (== $text "") Quiet User))
          ((Port (AskFor $d First) (Await $p $c $_))
             (advance (Port Poll (Ready $fresh $phase)) (Input $event)))
          ((Notes $rows) (layout (BeginPrompt $d))))
     (Prepared $d $p $c $rows)))

(= (retain $maxCalls $names)
   (if (or (<= $maxCalls 0) (== $names ())) ()
     (let ($x $xs) (decons-atom $names)
       (cons-atom $x (retain (- $maxCalls 1) $xs)))))
(= (at-count $maxCalls $limit $names $count)
   (batch (retain $maxCalls $names) (if (>= $count $limit) On Off)))
