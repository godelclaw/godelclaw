; In a fresh engine, measure the selector and its own snapshot persistence.
(= (ar:repeat $profile $vector $n)
   (if (== $n 0) True
     (let $rows (am:select $profile $vector 10 "hybrid")
       (if (== (size-atom $rows) 10) (ar:repeat $profile $vector (- $n 1)) False))))

(= (ar:measure $repetitions)
   (let* (($_ (attention-policy "exposure" 0))
          ($_ (attention-policy "bootstrap-neighbours" 0))
          ((MStore $space $profile $dimension) (sm:open))
          (True (sm:refresh $space $profile $dimension))
          ($vector (tensor:from f64 (3) (1.0 0.0 0.0)))
          (True (ar:repeat $profile $vector 3))
          ($start (system:monotonic-ns))
          (True (ar:repeat $profile $vector $repetitions))
          ($elapsed (- (system:monotonic-ns) $start)))
     (/ $elapsed (* 1000000.0 $repetitions))))
