; The boundary between Omega's MeTTa and its Python, as PeTTa v1.0.4's py-call
; keeps it.  Into Python, symbols and strings are text, True and False the texts
; 'true' and 'false', and a value Python returned before is itself again.  Out of
; Python, text is a symbol, and a truth value is MeTTa's own unless it is inside a
; list.  An empty text is PeTTa's empty symbol (py.empty-symbol).  None, and a
; truth value inside a list, are opaque to MeTTa, which writes them (@ none), (@
; true) and (@ false): here symbols of those texts.  An exception is raised into
; MeTTa's catch.
!(import! &self (library str))
!(import! &self py.metta)

; An argument, as Python receives it.
(= (py.given $x)
   (if (== (get-metatype $x) Expression)
       (if (== $x ()) () (if (py.record? $x) $x (map-atom $x $item (py.given $item))))
       (if (== (get-type $x) Bool) (if $x "true" "false")
         (if (py.symbol? $x) (py.given-text (str:symbol->string $x)) $x))))
(= (py.given-text $text)
   (if (== $text "(@ none)") None (if (== $text "(@ true)") True (if (== $text "(@ false)") False
     (if (== $text "(@ empty)") "" $text)))))

; What a call returned, as MeTTa receives it.
(= (py.returned $x)
   (if (py.raised? $x) (let (Error $exception $_) $x (raise $exception))
     (if (== (get-type $x) Bool) $x (py.returned-item $x))))
(= (py.returned-item $x)
   (if (== (get-metatype $x) Expression)
       (if (== $x ()) () (if (py.record? $x) $x (map-atom $x $item (py.returned-item $item))))
       (if (== (get-type $x) Bool) (str:string->symbol (if $x "(@ true)" "(@ false)"))
         (if (== (get-type $x) String) (if (== $x "") (py.empty-symbol) (str:string->symbol $x))
           (if (== $x None) (str:string->symbol "(@ none)") $x)))))
