; Python value semantics that the port's rules (rules.metta) refer to, limited
; to what Omega's helpers use.
!(import! &self (library str))
!(import! &self (library system))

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
     (if (== (get-type $x) Bool) (if $x "True" "False")
       (if (== (get-metatype $x) Symbol) (py.symbol-text $x)
         (if (== (get-type $x) Number) (str:number->string $x)
           (if (== (get-type $x) String) $x "<object>"))))))
(= (py.symbol-text $x) (if (== $x None) "None" (str:symbol->string $x)))

; Python's repr(): strings quoted as Python quotes them, lists bracketed.
; Open: non-printable characters other than tab, newline and carriage return.
(= (py.repr $x)
   (if (== (get-metatype $x) Expression)
     (str:join "" ("[" (str:join ", " (collapse (let $e (superpose $x) (py.repr $e)))) "]"))
     (if (== (get-type $x) Bool) (if $x "True" "False")
       (if (== (get-metatype $x) Symbol)
         (if (== $x None) "None" (py.repr-text (str:symbol->string $x)))
         (if (== (get-type $x) String) (py.repr-text $x)
           (if (== (get-type $x) Number) (str:number->string $x) "<object>"))))))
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

; Floor division of non-negative integers.
(= (py.floordiv $a $b) (/ (- $a (% $a $b)) $b))

; The name type(x).__name__ gives for a value PeTTa's bridge hands to Python.
(= (py.type-name $x)
   (if (== (get-metatype $x) Expression) "list"
     (if (== (get-type $x) Bool) "bool"
     (if (== (get-metatype $x) Symbol)
       (if (== $x None) "NoneType" "str")
       (if (== (get-type $x) String) "str"
         (if (== (get-type $x) Number)
           (let $t (str:number->string $x)
             (if (py.contains $t ".") "float" (if (py.contains $t "e") "float"
               (if (py.contains $t "inf") "float" (if (py.contains $t "nan") "float" "int")))))
           "object"))))))
(= (py.contains $text $needle) (!= (str:find $text $needle) (TextNotFound $needle)))
; A value that reaches Python as a str: a string, or a symbol other than None,
; True and False.
(= (py.str-like $x) (== (py.type-name $x) "str"))

; ---------------------------------------------------------------- characters
; The value of a Unicode decimal digit (category Nd), as re's \d and int()
; read it, or -1.  Unicode encodes decimal digits in contiguous runs of ten,
; 0 to 9 (a stability guarantee), so a digit's value is its distance from the
; start of its stretch of Nd code points, modulo ten.
(= (py.nd-value $c)
   (if (< $c 48) -1
     (if (<= $c 57) (- $c 48)
       (if (< $c 128) -1
         (if (== (str:unicode-category $c) "Nd") (% (- $c (py.nd-stretch-start $c)) 10) -1)))))
(= (py.nd-stretch-start $c)
   (if (== (str:unicode-category (- $c 1)) "Nd") (py.nd-stretch-start (- $c 1)) $c))

; str.isspace() of one code point; -1 (past the end) and surrogates are not
; whitespace.
(= (py.isspace-cp $c)
   (if (< $c 0) False
     (if (< $c 55296) (py.isspace-scalar $c)
       (if (<= $c 57343) False (py.isspace-scalar $c)))))
(= (py.isspace-scalar $c)
   (let $one (str:from-codepoints ($c)) (== (str:strip-python $one) "")))

; ---------------------------------------------------------------- text files
; CRLF and CR read as LF, as a text file opened with newline=None reads.
(= (py.universal-newlines $text)
   (let $crlf (str:join "\n" (str:split "\r\n" $text))
     (str:join "\n" (str:split "\r" $crlf))))

; ---------------------------------------------------------------- paths
; posixpath.join of two paths.
(= (py.posix-join $a $b)
   (if (str:starts-with $b "/") $b
     (if (== $a "") $b
       (if (str:ends-with $a "/") (str:concat $a $b) (str:concat (str:concat $a "/") $b)))))

; posixpath.normpath: "." and empty components dropped, ".." taking back the
; previous component where there is one, exactly two leading slashes kept.
(= (py.normpath $path)
   (if (== $path "") "."
     (let* (($initial (py.initial-slashes $path))
            ($kept (py.normpath-components (str:split "/" $path) () (!= $initial "")))
            ($joined (str:concat $initial (str:join "/" $kept))))
       (if (== $joined "") "." $joined))))
(= (py.initial-slashes $path)
   (if (str:starts-with $path "//")
       (if (str:starts-with $path "///") "/" "//")
       (if (str:starts-with $path "/") "/" "")))
(= (py.normpath-components $components $reversed $absolute)
   (if (== $components ()) (py.reverse $reversed)
     (let* (($c (car-atom $components)) ($rest (cdr-atom $components)))
       (if (== $c "") (py.normpath-components $rest $reversed $absolute)
         (if (== $c ".") (py.normpath-components $rest $reversed $absolute)
           (if (py.normpath-keeps $c $reversed $absolute)
               (py.normpath-components $rest (cons-atom $c $reversed) $absolute)
               (py.normpath-components $rest (if (== $reversed ()) () (cdr-atom $reversed)) $absolute)))))))
(= (py.normpath-keeps $c $reversed $absolute)
   (if (!= $c "..") True
     (if (== $reversed ()) (not $absolute)
       (== (car-atom $reversed) ".."))))

; posixpath.abspath.
(= (py.abspath $path)
   (py.normpath (if (str:starts-with $path "/") $path (py.posix-join (system:cwd) $path))))

; posixpath.dirname: what precedes the last slash, without trailing slashes
; unless it is nothing but slashes.
(= (py.dirname $path)
   (if (== $path "") ""
     (let $parts (str:split "/" $path)
       (if (== (cdr-atom $parts) ()) ""
         (let $head (str:concat (str:join "/" (py.drop-last $parts)) "/")
           (if (== (str:strip-python $head "/") "") $head (py.rstrip-slashes $head)))))))
(= (py.rstrip-slashes $text)
   (let $cps (str:python-codepoints $text)
     (str:from-python-codepoints (py.reverse (py.drop-while-slash (py.reverse $cps))))))
(= (py.drop-while-slash $cps)
   (if (== $cps ()) () (if (== (car-atom $cps) 47) (py.drop-while-slash (cdr-atom $cps)) $cps)))

; str(pathlib.PurePosixPath(text)): empty and "." components dropped (".."
; kept), the root and exactly two leading slashes kept, "." when empty.
(= (py.pathlib-str $text)
   (let* (($root (py.initial-slashes $text))
          ($parts (py.pathlib-parts (str:split "/" $text)))
          ($joined (str:concat $root (str:join "/" $parts))))
     (if (== $joined "") "." $joined)))
(= (py.pathlib-parts $components)
   (if (== $components ()) ()
     (let* (($c (car-atom $components)) ($rest (py.pathlib-parts (cdr-atom $components))))
       (if (== $c "") $rest (if (== $c ".") $rest (cons-atom $c $rest))))))
; str(PurePosixPath(root) / name) for a root already in that form.
(= (py.pathlib-join $root $name)
   (if (== $root ".") $name (if (str:ends-with $root "/") (str:concat $root $name) (str:concat (str:concat $root "/") $name))))

; ---------------------------------------------------------------- lists
(= (py.reverse $xs) (py.reverse-onto $xs ()))
(= (py.reverse-onto $xs $acc)
   (if (== $xs ()) $acc (py.reverse-onto (cdr-atom $xs) (cons-atom (car-atom $xs) $acc))))
(= (py.drop-last $xs) (py.reverse (cdr-atom (py.reverse $xs))))

; ---------------------------------------------------------------- errors
; The OSError that open() raises for a failed fs:read-text-result.
(= (py.open-error $result $filename)
   (let $tag (car-atom $result)
     (if (== $tag "missing")
         (py.raise "FileNotFoundError" (str:concat "[Errno 2] No such file or directory: " (py.repr-text $filename)))
         (if (== $tag "directory")
             (py.raise "IsADirectoryError" (str:concat "[Errno 21] Is a directory: " (py.repr-text $filename)))
             (if (== $tag "denied")
                 (py.raise "PermissionError" (str:concat "[Errno 13] Permission denied: " (py.repr-text $filename)))
                 (py.raise "OSError" (str:concat "cannot open " (py.repr-text $filename))))))))
