; Command-line values are data. Numeric text is checked before parsing; no
; argument is interpreted as a program.
!(import! &self ./state_file_cetta.metta)
!(import! &self (library re))
!(bind! &cli-re-number (new-state (re:compile "\\A[+-]?(?:[0-9]+(?:\\.[0-9]*)?|\\.[0-9]+)(?:[eE][+-]?[0-9]+)?\\z")))
(= (cli:text $value) (if (== (get-type $value) String) $value (repr (quote $value))))
(= (cli:strings $args) (map-atom $args $arg (cli:text $arg)))
(= (cli:number $text $fallback)
   (if (and (== (get-type $text) String)
         (re:is-match (get-state &cli-re-number) $text))
     (parse $text) $fallback))
; A command line's options. A switch stands alone; a value option takes the
; next word, or the text after "=" in its own word. Any other word is refused,
; so a misspelled or unsupported option fails instead of being ignored. A next
; word that is itself an option means the value is missing; a value that
; starts with "--" is given after "=".
(= (cli:options $args $switches $values)
   (cli:options-into $args $switches $values (JsonObject ())))
(= (cli:options-into $args $switches $values $object)
   (if (== $args ()) $object
     (let* (($word (car-atom $args)) ($rest (cdr-atom $args))
            ($parts (str:split "=" $word)) ($name (car-atom $parts)) ($inline (> (size-atom $parts) 1)))
       (if (cli:member? $name $switches)
         (if $inline (CliFailureV1 (str:concat $name " takes no value"))
           (cli:options-into $rest $switches $values (sf:put $object $name True)))
         (if (not (cli:member? $name $values))
           (CliFailureV1 (if (str:starts-with $word "-") (str:concat "unknown option " $name) "unexpected argument"))
           (if $inline
             (cli:options-into $rest $switches $values (sf:put $object $name (str:join "=" (cdr-atom $parts))))
             (if (== $rest ()) (CliFailureV1 (str:concat $name " needs a value"))
               (if (str:starts-with (car-atom $rest) "--") (CliFailureV1 (str:concat $name " needs a value"))
                 (cli:options-into (cdr-atom $rest) $switches $values
                   (sf:put $object $name (car-atom $rest)))))))))))
; A refused command line: the reason on standard error, then the status.
(= (cli:refuse $why $status) (let $_ (system:write stderr (str:concat $why "\n")) $status))
; Pairs words without knowing the command's options; new commands declare
; theirs with cli:options.
(= (cli:pair-args $args $switches $object)
   (if (== $args ()) $object
     (let $flag (car-atom $args)
       (if (cli:member? $flag $switches)
         (cli:pair-args (cdr-atom $args) $switches (sf:put $object $flag True))
         (if (== (cdr-atom $args) ()) (CliFailureV1 "option needs a value")
           (cli:pair-args (cdr-atom (cdr-atom $args)) $switches (sf:put $object $flag (car-atom (cdr-atom $args)))))))))
(= (cli:member? $value $items)
   (if (== $items ()) False (if (== $value (car-atom $items)) True (cli:member? $value (cdr-atom $items)))))
