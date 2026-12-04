; What Omega's MeTTa uses of PeTTa's lib_llm: py-str, the str() of each item of
; a list, joined.  It comes back from Python, so it is a symbol.
!(import! &self (library str))
!(import! &self py.metta)
(= (py-str $items) (str:string->symbol (str:join "" (map-atom $items $item (py.str $item)))))
