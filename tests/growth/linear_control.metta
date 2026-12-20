; Building n pieces and joining them once is linear. Measure both from
; the same baseline. Starting after construction would let the join
; reuse pages already charged to setup at some input sizes.
!(import! &self ../growth_support.metta)
(= (growth-control:copies $n $acc)
   (if (== $n 0) $acc (growth-control:copies (- $n 1) (cons-atom "abcdefghijklmnop" $acc))))
!(growth:measure
    (let* (($n (growth:size)) ($pieces (growth-control:copies $n ()))
           ($bytes (eval (str:byte-length (str:join "" $pieces)))))
      (nt:require joined-byte-count (== $bytes (* $n 16)))))
