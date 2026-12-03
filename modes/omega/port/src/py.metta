; Python value semantics that the port's rules (rules.metta) refer to, limited
; to what Omega's helpers use.
!(import! &self (library str))

; Python's truthiness: None, False, zero, the empty string and the empty list
; are false; everything else is true.
(= (py.truthy $x)
   (if (== $x None) False
     (if (== $x False) False
       (if (== (get-metatype $x) Expression) (not (== $x ()))
         (if (== (get-type $x) Number) (not (and (<= $x 0) (>= $x 0)))
           (if (== (get-type $x) String) (not (== $x ""))
             True))))))

; One bound of a step-1 slice: None takes the default, a negative index counts
; from the end, and the result is clamped to [0, n].
(= (py.slice-index $i $n $default)
   (if (== $i None) $default
     (if (< $i 0) (let $j (+ $n $i) (if (< $j 0) 0 $j))
       (if (> $i $n) $n $i))))

; The bounds of xs[start:stop] for a sequence of length n; empty when stop is
; before start.
(= (py.slice-bounds $n $start $stop)
   (let* (($a (py.slice-index $start $n 0))
          ($b (py.slice-index $stop $n $n)))
     (if (< $b $a) (Bounds $a $a) (Bounds $a $b))))

; Raising a Python exception.  Open: until the engine has the native raise,
; this returns the error value; with it, (raise ...) abandons the computation
; as Python's raise does and every call site keeps this form.
(= (py.raise $class $message) (Error (PyExc $class $message) raise))

; int() of a number: truncation toward zero.
(= (py.int $x) (trunc-math $x))

; Python's str() of a value as PeTTa's bridge hands it to Python: a string or
; a symbol is its text, None and the booleans their Python names, a number as
; Python prints it, and a list as Python's repr of the list.  Open: floats in
; exponent form, where Python prints the shortest round-trip form.
(= (py.str $x)
   (if (== (get-metatype $x) Expression) (py.repr $x)
     (if (== (get-metatype $x) Symbol) (py.symbol-text $x)
       (if (== (get-type $x) Number) (str:number->string $x)
         (if (== (get-type $x) String) $x (py.repr $x))))))
(= (py.symbol-text $x)
   (if (== $x None) "None" (if (== $x True) "True" (if (== $x False) "False" (str:symbol->string $x)))))

; Python's repr(): strings quoted as Python quotes them, lists bracketed.
; Open: non-printable characters other than tab, newline and carriage return.
(= (py.repr $x)
   (if (== (get-metatype $x) Expression)
     (str:join "" ("[" (str:join ", " (collapse (let $e (superpose $x) (py.repr $e)))) "]"))
     (if (== (get-metatype $x) Symbol)
       (if (or (== $x None) (or (== $x True) (== $x False))) (py.symbol-text $x) (py.repr-text (str:symbol->string $x)))
       (if (== (get-type $x) String) (py.repr-text $x) (py.str $x)))))
(= (py.repr-text $s)
   (let $double (and (!= (str:find $s "'") (TextNotFound "'")) (== (str:find $s "\"") (TextNotFound "\"")))
     (let $q (if $double "\"" "'")
       (str:join "" ($q (py.escape $s $q) $q)))))
(= (py.escape $s $q)
   (let* (($a (str:join "\\\\" (str:split "\\" $s)))
          ($b (str:join (str:concat "\\" $q) (str:split $q $a)))
          ($c (str:join "\\n" (str:split "\n" $b)))
          ($d (str:join "\\r" (str:split "\r" $c))))
     (str:join "\\t" (str:split "\t" $d))))
