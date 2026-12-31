; Read a PeTTa file as data. The -- separator keeps CeTTa from also
; treating the input file as a second program.
; Start in the CeTTa source tree so that this names the language definition.
!(import! &self (library gslt_programs))
!(import! &self (library fs))
!(import! &self (library system))

(= (inspect:stays LNil) True)
(= (inspect:stays (LCons $entry $rest))
   (let $_ (println! (Host $entry)) (inspect:stays $rest)))
(= (inspect:read $path $mode)
   (let* (($text (fs:read-text (if (== (get-type $path) String) $path (repr (quote $path)))))
          ($language (gslt:definition-of "langdef/basis/PeTTa.module" "PeTTa" LNil))
          ($result (gslt:unfolded-in &self $language $text)))
     (case $result
       (((PeTTa $count $_ $_ $stay)
         (if (== $mode emit)
           (system:write stdout (gslt:metta-text $result))
           (let $_ (inspect:stays $stay) (println! (ReadEquations $count)))))
        ($bad (let $_ (println! (Refused $bad)) (system:exit 1)))))))
!(case (system:args)
   (((-- $file) (inspect:read $file report))
    ((-- $file emit) (inspect:read $file emit))
    ($other (let $_ (println! "usage: iter_space.metta -- FILE [emit]") (system:exit 2)))))
