; One concurrent writer for tests/unit/receipt_writers.metta: {n} rounds of
; one receipt and one public note. {k} names the writer, {work} the worklog.
!(import! &self (library lib_import))
!(import! &self (library fs))
!(import! &self (library str))
!(import! &self (library json))
!(import! &self (library system))
!(import! &self (library path))
!(import! &self (library math))
!(import! &self {root}/src/effect_receipts_cetta.metta)
!(import! &self {root}/src/public_worklog_cetta.metta)
(= (w:round $i)
   (if (> $i {n}) True
     (let* (($command (json:parse-python (str:concat "[\"shell\", \"w{k}-" (str:concat (repr $i) "\"]"))))
            ($occurrence (str:concat "occ-{k}-" (repr $i)))
            ($receipt (er:commit {k} "returned" $command "result" $occurrence 1704067200.125))
            ($note (pw:transact "{work}" "add" (str:concat "note {k} " (repr $i)) JsonNull)))
       (w:round (+ $i 1)))))
!(println! (Rounds (w:round 1)))
