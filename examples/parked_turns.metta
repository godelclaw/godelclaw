; Sixty-four requests have the same delay and payload. The receipts
; must retain all sixty-four identities. Pass 'blocking' to compare an
; in-place sleep with leaving a continuation in the scheduler.
!(import! &self ../src/reactor.metta)
!(import! &self ../src/cli_values_cetta.metta)
!(bind! &inbox (new-space))
!(bind! &receipts (new-space))

; A persistent consumer takes one occurrence per firing.
!(whenever (transform &inbox (take (notice $id same)) (done $id) &receipts))
(= (example:work $id $blocking)
   (if $blocking
     (let $_ (io:sleep 200) (add-atom &inbox (notice $id same)))
     (reactor:after 200 (|-> ($notice) (add-atom &inbox (notice $id same))))))
(= (example:start $n $blocking)
   (if (== $n 0) True
     (let $_ (par (example:work $n $blocking)) (example:start (- $n 1) $blocking))))

; Returning from example:start means that all requests are scheduled.
; The one-shot rule below observes completion of the whole group.
!(bind! &started (new-state (system:monotonic-ns)))
!(await (transform &receipts
    (let True (== (size-atom (collapse (get-atoms &receipts))) 64))
    (let* (($elapsed (/ (- (system:monotonic-ns) (get-state &started)) 1000000))
           ($ids (collapse (match &receipts (done $id) $id)))
           ($unique (size-atom (unique-atom $ids)))
           ($left (size-atom (collapse (get-atoms &inbox)))))
      (println! (finished (distinct $unique) (pending $left) (milliseconds $elapsed))))))
!(example:start 64 (== (cli:strings (system:args)) ("blocking")))
