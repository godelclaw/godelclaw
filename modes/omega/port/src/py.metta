; Python value semantics that the port's rules (rules.metta) refer to, limited
; to what Omega's helpers use.
!(import! &self (library str))
!(import! &self (library list))
!(import! &self (library json))
!(import! &self (library system))
!(import! &self (library fs))
!(import! &self (library crypto))
!(import! &self (library float))

; Python's truthiness: None, False, zero, the empty string, list and dict
; are false; everything else is true.
(= (py.truthy $x)
   (if (== $x None) False
     (if (== $x False) False
       (if (== (get-metatype $x) Expression) (if (== $x ()) False (not (== $x (Dict ()))))
         (if (== (get-type $x) Number) (not (and (<= $x 0) (>= $x 0)))
           (if (== (get-type $x) String) (not (== $x ""))
             True))))))

; A symbol, one that names a function included: PeTTa calls that one Grounded.
(= (py.symbol? $x)
   (if (== (get-metatype $x) Symbol) True
     (if (== (get-metatype $x) Grounded)
         (if (or (== (get-type $x) String) (or (== (get-type $x) Number) (== (get-type $x) Bool))) False
           (== (get-type (catch (str:symbol->string $x))) String))
         False)))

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

; function(*arguments), the function a name.
(= (py.call $function $arguments) (let $call (cons-atom $function $arguments) (reduce $call)))

; float(text): a number's text, spaces around it and single underscores between digits.
(= (py.float $text)
   (let* (($parts (str:split "_" (py.strip $text)))
          ($value (if (py.digits-meet $parts) (catch (float:parse (str:join "" $parts))) None)))
     (if (== (get-metatype $value) Grounded) $value
         (py.raise "ValueError" (str:concat "could not convert string to float: " (py.repr-text $text))))))
(= (py.digits-meet $parts)
   (if (== (cdr-atom $parts) ()) True
     (let* (($left (car-atom $parts)) ($rest (cdr-atom $parts)) ($n (str:char-length $left)))
       (if (if (== $n 0) False (py.digit? (str:char-slice $left (- $n 1) $n)))
           (if (== (car-atom $rest) "") False
             (if (py.digit? (str:char-slice (car-atom $rest) 0 1)) (py.digits-meet $rest) False))
           False))))
(= (py.digit? $character) (py.contains "0123456789" $character))

; int() of a number: truncation toward zero.
(= (py.int $x) (trunc-math $x))
; int(x) of any value: a text is decimal digits, with a sign and single underscores.
(= (py.int-of $x)
   (case (py.type-name $x)
     (("int" $x) ("float" (py.int $x)) ("bool" (if $x 1 0)) ("str" (py.int-text (py.str $x)))
      ($other (py.raise "TypeError" (str:join "" ("int() argument must be a string, a bytes-like object or a real number, not '" $other "'")))))))
(= (py.int-text $text)
   (let* (($bare (py.strip $text)) ($sign (str:char-slice $bare 0 1))
          ($parts (str:split "_" (if (py.in $sign ("+" "-")) (str:char-slice $bare 1 (str:char-length $bare)) $bare)))
          ($digits (map-atom (str:python-codepoints (str:join "" $parts)) $c (py.nd-value $c))))
     (if (if (== $digits ()) True (if (py.in -1 $digits) True (not (py.digits-meet $parts))))
         (py.raise "ValueError" (str:concat "invalid literal for int() with base 10: " (py.repr-text $text)))
         (let $size (foldl-atom $digits 0 $n $d (+ (* 10 $n) $d)) (if (== $sign "-") (- 0 $size) $size)))))

; Python's str() of a value as PeTTa's bridge hands it to Python: a string or
; a symbol is its text, None and the booleans their Python names, a number as
; Python prints it, and a list as Python's repr of the list.  Open: floats in
; exponent form, where Python prints the shortest round-trip form.
(= (py.str $x)
   (if (== (get-metatype $x) Expression) (py.repr $x)
     (if (== (get-type $x) Bool) (if $x "True" "False")
       (if (py.symbol? $x) (py.symbol-text $x)
         (if (== (get-type $x) Number) (str:number->string $x)
           (if (== (get-type $x) String) $x "<object>"))))))
(= (py.symbol-text $x) (if (== $x None) "None" (str:symbol->string $x)))

; Records: an expression headed by a record's name is a Python object, which
; Omega's MeTTa only passes back, and its function writes its repr().
!(bind! &py-records (new-space))
(= (py.record! $head $repr) (add-atom &py-records (PyRecord $head $repr)))
(= (py.record-repr $x)
   (let $head (car-atom $x)
     (if (py.symbol? $head)
         (let $found (collapse (match &py-records (PyRecord $head $repr) $repr)) (if (== $found ()) None (car-atom $found)))
         None)))
(= (py.record? $x) (!= (py.record-repr $x) None))
!(py.record! Dict py.repr-of-dict)
(= (py.repr-of-dict (Dict $pairs)) (py.repr-dict $pairs))

; PeTTa's empty symbol, '', which CeTTa does not have: a symbol that the port
; reads and writes as no text at all.
(= (py.empty-symbol) (str:string->symbol "(@ empty)"))

; Python's repr(): strings quoted as Python quotes them, lists bracketed.
; Open: non-printable characters other than tab, newline and carriage return.
(= (py.repr $x)
   (if (== (get-metatype $x) Expression)
     (if (== $x ()) "[]"
       (let $function (py.record-repr $x)
         (if (== $function None) (str:join "" ("[" (str:join ", " (map-atom $x $e (py.repr $e))) "]"))
           (reduce ($function $x)))))
     (if (== (get-type $x) Bool) (if $x "True" "False")
       (if (py.symbol? $x)
         (if (== $x None) "None" (py.repr-text (str:symbol->string $x)))
         (if (== (get-type $x) String) (py.repr-text $x)
           (if (== (get-type $x) Number) (str:number->string $x) "<object>"))))))
; repr() of a str.
(= (py.repr-text $s) (str:python-repr $s))
; n as width lowercase hexadecimal digits.
(= (py.hex $n $width)
   (if (<= $width 0) ""
     (str:concat (py.hex (py.floordiv $n 16) (- $width 1))
                 (index-atom ("0" "1" "2" "3" "4" "5" "6" "7" "8" "9" "a" "b" "c" "d" "e" "f") (% $n 16)))))

; Floor division of non-negative integers.
(= (py.floordiv $a $b) (/ (- $a (% $a $b)) $b))

; The name type(x).__name__ gives for a value PeTTa's bridge hands to Python.
(= (py.type-name $x)
   (if (== (get-metatype $x) Expression)
       (if (if (== $x ()) False (== (car-atom $x) Dict)) "dict" "list")
     (if (== (get-type $x) Bool) "bool"
     (if (py.symbol? $x)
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

; ---------------------------------------------------------------- dicts
; A dict as data, (Dict ((key value) ...)) in insertion order: `key in d`,
; d.get(key, default), and d[key] = value, which keeps an existing key's place.
(= (py.dict-has? (Dict $pairs) $key) (py.pairs-has? $pairs $key))
(= (py.pairs-has? $pairs $key)
   (if (== $pairs ()) False
     (if (== (car-atom (car-atom $pairs)) $key) True (py.pairs-has? (cdr-atom $pairs) $key))))
(= (py.dict-get (Dict $pairs) $key $default) (py.pairs-get $pairs $key $default))
(= (py.pairs-get $pairs $key $default)
   (if (== $pairs ()) $default
     (let ($k $v) (car-atom $pairs) (if (== $k $key) $v (py.pairs-get (cdr-atom $pairs) $key $default)))))
(= (py.dict-put (Dict $pairs) $key $value) (Dict (py.pairs-put $pairs $key $value)))
(= (py.pairs-put $pairs $key $value)
   (if (== $pairs ()) (($key $value))
     (let ($k $v) (car-atom $pairs)
       (if (== $k $key) (cons-atom ($key $value) (cdr-atom $pairs))
         (cons-atom ($k $v) (py.pairs-put (cdr-atom $pairs) $key $value))))))

; x[key], the key a text.
(= (py.item $x $key)
   (if (== (py.type-name $x) "dict")
       (if (py.dict-has? $x $key) (py.dict-get $x $key None) (py.raise "KeyError" (py.repr $key)))
       (py.raise "TypeError"
         (case (py.type-name $x)
           (("list" "list indices must be integers or slices, not str") ("str" "string indices must be integers, not 'str'")
            ($type (str:join "" ("'" $type "' object is not subscriptable"))))))))
; {**d, **other}.
(= (py.dict-update (Dict $pairs) (Dict $others)) (Dict (py.pairs-update $pairs $others)))
(= (py.pairs-update $pairs $others)
   (if (== $others ()) $pairs
     (let ($key $value) (car-atom $others) (py.pairs-update (py.pairs-put $pairs $key $value) (cdr-atom $others)))))
(= (py.dict-without (Dict $pairs) $key) (Dict (filter-atom $pairs $pair (!= (car-atom $pair) $key))))

; Methods of a value that may be of another type, whose AttributeError Python
; raises: x.get(key, default), x.append(item) as the list it leaves, x.upper().
(= (py.no-attribute $x $name)
   (py.raise "AttributeError" (str:join "" ("'" (py.type-name $x) "' object has no attribute '" $name "'"))))
(= (py.get $x $key $default)
   (if (== (py.type-name $x) "dict") (py.dict-get $x $key $default) (py.no-attribute $x "get")))
(= (py.append $x $item)
   (if (== (py.type-name $x) "list") (list:append $x ($item)) (py.no-attribute $x "append")))
(= (py.upper $x)
   (if (== (py.type-name $x) "str") (str:python-upper (py.str $x)) (py.no-attribute $x "upper")))
; [f(x) for x in xs], or the first exception f raised.
(= (py.map $f $xs)
   (if (== $xs ()) ()
     (let* (($x (car-atom $xs)) ($y ($f $x)))
       (if (py.raised? $y) $y
         (let $ys (py.map $f (cdr-atom $xs)) (if (py.raised? $ys) $ys (cons-atom $y $ys)))))))
; The items a for loop visits: a list's, a dict's keys, a str's characters.
(= (py.iter $x)
   (let $type (py.type-name $x)
     (if (== $type "list") $x
       (if (== $type "dict") (let (Dict $pairs) $x (map-atom $pairs $pair (car-atom $pair)))
         (if (== $type "str") (map-atom (str:python-codepoints (py.str $x)) $c (str:from-codepoints ($c)))
           (py.raise "TypeError" (str:join "" ("'" $type "' object is not iterable"))))))))

; text.split() and text.split(None, count): white space is what str.isspace knows,
; the categories Zs and the bidirectional classes WS, B and S.
(= (py.split $text) (py.split $text -1))
(= (py.split $text $count) (tuple:from (str:split-props 3848294891520 $count $text)))

; text.strip(), and hashlib.sha256(text.encode("utf-8")).hexdigest().
(= (py.strip $text) (str:strip-python $text PythonWhitespace))
(= (py.sha256-hex $text)
   (let* (($sha (crypto:sha256-new)) ($_ (crypto:sha256-update $sha $text))) (crypto:sha256-hexdigest $sha)))

; ---------------------------------------------------------------- str.format
; text.format(**fields), FIELDS a list of (name value) with text values: {name},
; and {{ and }} for braces.  A field that also asks for an attribute, an item,
; a conversion or a format is refused by name.
(= (py.format-named $text $fields) (py.format-cps (str:python-codepoints $text) $fields ()))
(= (py.format-cps $cps $fields $done)
   (if (== $cps ()) (str:join "" (py.reverse $done))
     (let* (($c (car-atom $cps)) ($rest (cdr-atom $cps)) ($next (if (== $rest ()) -1 (car-atom $rest))))
       (if (== $c 123)
           (if (== $next 123) (py.format-cps (cdr-atom $rest) $fields (cons-atom "{" $done))
             (if (== $next -1) (py.raise "ValueError" "Single '{' encountered in format string")
               (py.format-field $rest () $fields $done)))
           (if (== $c 125)
               (if (== $next 125) (py.format-cps (cdr-atom $rest) $fields (cons-atom "}" $done))
                 (py.raise "ValueError" "Single '}' encountered in format string"))
               (py.format-cps $rest $fields (cons-atom (str:from-python-codepoints ($c)) $done)))))))
(= (py.format-field $cps $name $fields $done)
   (if (== $cps ()) (py.raise "ValueError" "expected '}' before end of string")
     (if (== (car-atom $cps) 125)
         (let $value (py.format-value (str:from-python-codepoints (py.reverse $name)) $fields)
           (if (py.raised? $value) $value (py.format-cps (cdr-atom $cps) $fields (cons-atom $value $done))))
         (py.format-field (cdr-atom $cps) (cons-atom (car-atom $cps) $name) $fields $done))))
(= (py.format-value $field $fields)
   (let $name (car-atom (str:split "." (car-atom (str:split "[" (car-atom (str:split "!" (car-atom (str:split ":" $field))))))))
     (let $known (collapse (let ($n $v) (superpose $fields) (if (== $n $name) $v (empty))))
       (if (== $known ())
           (if (or (== $name "") (py.ascii-digits? $name))
               (py.raise "IndexError" (str:join "" ("Replacement index " (if (== $name "") "0" (str:number->string (str:string->number $name))) " out of range for positional args tuple")))
               (py.raise "KeyError" (py.repr-text $name)))
           (if (== $name $field) (car-atom $known)
             (py.raise "NotImplementedError" (str:join "" ("format field '" $field "' is not ported"))))))))
(= (py.ascii-digits? $text)
   (let $cps (str:python-codepoints $text)
     (== $cps (filter-atom $cps $c (if (>= $c 48) (<= $c 57) False)))))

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
; x in xs.
(= (py.in $x $xs) (if (== $xs ()) False (if (== (car-atom $xs) $x) True (py.in $x (cdr-atom $xs)))))
(= (py.reverse $xs) (py.reverse-onto $xs ()))
(= (py.reverse-onto $xs $acc)
   (if (== $xs ()) $acc (py.reverse-onto (cdr-atom $xs) (cons-atom (car-atom $xs) $acc))))
(= (py.drop-last $xs) (py.reverse (cdr-atom (py.reverse $xs))))

; ---------------------------------------------------------------- errors
; open(path, encoding="utf-8").read(): the text, or the exception it raises.
(= (py.read-text $path)
   (let $read (fs:read-text-result $path 0 "raw")
     (if (== (car-atom $read) "ok")
         (let $text (car-atom (cdr-atom $read))
           (let $malformed (str:utf8-error $text)
             (if (== $malformed StrUtf8WellFormedV1) (py.universal-newlines $text) (py.decode-error $malformed))))
         (py.open-error $read $path))))
; The same with errors="replace".
(= (py.read-text-replacing $path)
   (let $read (fs:read-text-result $path 0 "replace")
     (if (== (car-atom $read) "ok") (py.universal-newlines (car-atom (cdr-atom $read))) (py.open-error $read $path))))
; The lines that reading a file gives, each with its newline.
(= (py.lines $text) (py.lines-of (str:split "\n" $text)))
(= (py.lines-of $parts)
   (if (== (cdr-atom $parts) ()) (if (== (car-atom $parts) "") () $parts)
     (let $rest (py.lines-of (cdr-atom $parts)) (cons-atom (str:concat (car-atom $parts) "\n") $rest))))
; with open(path, "a") as f: f.write(text) is () or the error it raised.
(= (py.append-text $path $text)
   (let $writer (fs:open-write $path ("create" "append") 438)
     (if (py.fs-failed? $writer) (py.oserror $writer $path)
       (let* (($written (fs:write-all $writer $text)) ($closed (fs:close $writer)))
         (if (py.fs-failed? $written) (py.oserror-unnamed $written)
           (if (py.fs-failed? $closed) (py.oserror-unnamed $closed) ()))))))
; with open(path, "w") as f: f.write(text) is None or the error it raised.
(= (py.write-file $path $text)
   (let $writer (fs:open-write $path ("create" "truncate") 438)
     (if (py.fs-failed? $writer) (py.oserror $writer $path)
       (let* (($written (fs:write-all $writer $text)) ($closed (fs:close $writer)))
         (if (py.fs-failed? $written) (py.oserror-unnamed $written) None)))))
(= (py.decode-error (StrUtf8ErrorV1 $start $end $byte $reason))
   (py.raise "UnicodeDecodeError"
     (str:join "" ("'utf-8' codec can't decode byte"
                   (if (== $end (+ $start 1)) (str:join "" (" 0x" (py.hex $byte 2) " in position " (py.str $start)))
                       (str:join "" ("s in position " (py.str $start) "-" (py.str (- $end 1)))))
                   ": " (str:join " " (str:split "-" (py.str $reason)))))))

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

; The exception a failed call raised, and its parts.
(= (py.raised? $x)
   (if (== (get-metatype $x) Expression) (if (== $x ()) False (== (car-atom $x) Error)) False))
(= (py.exc-class (Error (PyExc $class $message) $raise)) $class)
; str() of the exception: its message.
(= (py.exc-text (Error (PyExc $class $message) $raise)) $message)

; The last line of the exception's traceback: its class, after its module unless it is a
; built-in one, and its text.
(= (py.exc-modules)
   (("urllib.error" ("URLError" "HTTPError")) ("http.client" ("RemoteDisconnected")) ("json.decoder" ("JSONDecodeError")) ("yaml.error" ("YAMLError"))
    ("websockets.exceptions" ("ConnectionClosedOK" "ConnectionClosedError"))
    ("openai" ("APITimeoutError" "APIConnectionError" "APIStatusError" "BadRequestError" "AuthenticationError" "PermissionDeniedError"
               "NotFoundError" "ConflictError" "UnprocessableEntityError" "RateLimitError" "InternalServerError"))))
(= (py.exc-line $raised)
   (let* (($class (py.exc-class $raised)) ($text (py.exc-text $raised))
          ($modules (py.exc-modules))
          ($module (collapse (let ($name $classes) (superpose $modules) (if (py.in $class $classes) $name (empty)))))
          ($named (if (== $module ()) $class (str:join "." ((car-atom $module) $class)))))
     (if (== $text "") $named (str:join ": " ($named $text)))))

; getattr(exception, name, default): an exception with attributes is
; (Error (PyExc class message) (PyAttributes (name value) ...)).
(= (py.exc-attribute (Error $exception $attributes) $name $default)
   (if (== (get-metatype $attributes) Expression) (py.pairs-get (cdr-atom $attributes) $name $default) $default))

; repr() of the exception: an OSError shows its errno and text, another its
; message.
(= (py.exc-repr $raised)
   (let* (($text (py.exc-text $raised))
          ($arguments (if (str:starts-with $text "[Errno ") (py.errno-arguments $text) (py.repr-text $text))))
     (str:join "" ((py.exc-class $raised) "(" $arguments ")"))))
; "[Errno N] strerror: 'path'" as "N, 'strerror'".
(= (py.errno-arguments $text)
   (let* (($parts (str:split "] " $text)) ($described (str:join "] " (cdr-atom $parts))))
     (str:join "" ((car-atom (cdr-atom (str:split "[Errno " (car-atom $parts)))) ", "
                   (py.repr-text (car-atom (str:split ": \"" (car-atom (str:split ": '" $described)))))))))
; type(x) as text.
(= (py.type-repr $x) (str:join "" ("<class '" (py.type-name $x) "'>")))

; The OSError subclass Python raises for an errno (PEP 3151), as CPython 3.12
; maps errno names; numbers are the platform's.
(= (py.errno-classes)
   (("EAGAIN" "BlockingIOError") ("EALREADY" "BlockingIOError") ("EINPROGRESS" "BlockingIOError")
    ("EWOULDBLOCK" "BlockingIOError") ("EPIPE" "BrokenPipeError") ("ESHUTDOWN" "BrokenPipeError")
    ("ECHILD" "ChildProcessError") ("ECONNABORTED" "ConnectionAbortedError")
    ("ECONNREFUSED" "ConnectionRefusedError") ("ECONNRESET" "ConnectionResetError")
    ("EEXIST" "FileExistsError") ("ENOENT" "FileNotFoundError") ("EISDIR" "IsADirectoryError")
    ("ENOTDIR" "NotADirectoryError") ("EINTR" "InterruptedError") ("EACCES" "PermissionError")
    ("EPERM" "PermissionError") ("ENOTCAPABLE" "PermissionError") ("ESRCH" "ProcessLookupError")
    ("ETIMEDOUT" "TimeoutError")))
(= (py.errno-class $errno) (py.errno-class-in (py.errno-classes) $errno))
(= (py.errno-class-in $table $errno)
   (if (== $table ()) "OSError"
     (let ($name $class) (car-atom $table)
       (if (== (system:errno-value $name) $errno) $class (py.errno-class-in (cdr-atom $table) $errno)))))

; OSError(errno, strerror, filename) from a failed fs call; str() of it is
; "[Errno N] strerror: 'filename'", and without a filename "[Errno N] strerror".
(= (py.fs-failed? $r)
   (if (== (get-metatype $r) Expression) (if (== $r ()) False (== (car-atom $r) fs:failed)) False))
(= (py.oserror (fs:failed $kind $op $path $errno $progress $message) $filename)
   (py.raise (py.errno-class $errno)
     (str:join "" ("[Errno " (str:number->string $errno) "] " $message ": " (py.repr-text $filename)))))
(= (py.oserror-unnamed (fs:failed $kind $op $path $errno $progress $message))
   (py.raise (py.errno-class $errno) (str:join "" ("[Errno " (str:number->string $errno) "] " $message))))

; ---------------------------------------------------------------- os and os.path
; A str path holding NUL is refused before any system call: open() says
; "embedded null byte" (PyUnicode_FSConverter), an os function "NAME:
; embedded null character in path" (its path converter).
(= (py.nul-path? $path) (py.has-zero (str:python-codepoints $path)))
(= (py.has-zero $cps)
   (if (== $cps ()) False (if (== (car-atom $cps) 0) True (py.has-zero (cdr-atom $cps)))))
(= (py.embedded-null) (py.raise "ValueError" "embedded null byte"))
(= (py.os-embedded-null $function)
   (py.raise "ValueError" (str:concat $function ": embedded null character in path")))

; The kind of what a path names, following a final symbolic link or not, or
; absent when it cannot be stat'ed.
(= (py.stat-kind $path $follow)
   (if (py.nul-path? $path) absent
     (let $stat (fs:stat-at cwd $path $follow)
       (if (py.fs-failed? $stat) absent (let (fs:stat-observed $k $m $s $i $n $u $g) $stat $k)))))
; os.path.exists, lexists and isdir: False wherever stat fails or the path is
; refused, as genericpath catches OSError and ValueError.
(= (py.os-path-exists $path) (!= (py.stat-kind $path follow) absent))
(= (py.os-path-lexists $path) (!= (py.stat-kind $path no-follow) absent))
(= (py.os-path-isdir $path) (== (py.stat-kind $path follow) directory))

; posixpath.basename and posixpath.split.
(= (py.basename $path)
   (if (== $path "") "" (car-atom (py.reverse (str:split "/" $path)))))
(= (py.posix-split $path) ((py.dirname $path) (py.basename $path)))

; os.mkdir(name, mode) and os.remove(name): () or the raised error.
(= (py.os-mkdir $name $mode)
   (if (py.nul-path? $name) (py.os-embedded-null "mkdir")
     (let $made (fs:make-directory $name $mode)
       (if (py.fs-failed? $made) (py.oserror $made $name) ()))))
(= (py.os-remove $name)
   (if (py.nul-path? $name) (py.os-embedded-null "remove")
     (let $removed (fs:remove $name)
       (if (py.fs-failed? $removed) (py.oserror $removed $name) ()))))

; os.makedirs(name, mode, exist_ok): missing parents first (mode 0o777), a
; parent's FileExistsError ignored, then mkdir of name, whose failure stands
; unless exist_ok and name is a directory.  () or the raised error, which
; names the directory whose mkdir failed.
(= (py.os-makedirs $name $mode $exist-ok)
   (let* (($split (py.posix-split $name))
          ($whole (let ($h $t) $split (if (== $t "") (py.posix-split $h) $split))))
     (let ($head $tail) $whole
       (let $parents (if (and (!= $head "") (!= $tail ""))
                         (if (py.os-path-exists $head) skipped
                           (let $parent (py.os-makedirs $head 511 $exist-ok)
                             (if (py.raised? $parent)
                                 (if (== (py.exc-class $parent) "FileExistsError") made $parent)
                                 made)))
                         skipped)
         (if (py.raised? $parents) $parents
           (if (and (== $parents made) (== $tail ".")) ()
             (let $made (py.os-mkdir $name $mode)
               (if (py.raised? $made)
                   (if (== (py.exc-class $made) "ValueError") $made
                     (if (and $exist-ok (py.os-path-isdir $name)) () $made))
                   ()))))))))

; os.replace(src, dst, ...) and the other two-path calls: "[Errno N] strerror:
; 'src' -> 'dst'".  Calls given a descriptor where a path may go (os.getxattr
; and its kin) name the descriptor's number.
(= (py.oserror2 (fs:failed $kind $op $path $errno $progress $message) $source $target)
   (py.raise (py.errno-class $errno)
     (str:join "" ("[Errno " (str:number->string $errno) "] " $message ": "
                   (py.repr-text $source) " -> " (py.repr-text $target)))))
(= (py.oserror-fd (fs:failed $kind $op $path $errno $progress $message) $owner)
   (let (fs:fd-observed $fd) (fs:fd-number $owner)
     (py.raise (py.errno-class $errno)
       (str:join "" ("[Errno " (str:number->string $errno) "] " $message ": " (str:number->string $fd))))))
; OSError(errno.NAME, message) raised by Python code itself.
(= (py.oserror-named $name $message)
   (py.raise (py.errno-class (system:errno-value $name))
     (str:join "" ("[Errno " (str:number->string (system:errno-value $name)) "] " $message))))
(= (py.failed-errno (fs:failed $kind $op $path $errno $progress $message)) $errno)

; os.path.realpath(path, strict=): Python 3.12's posixpath.realpath.  A path
; holding NUL is refused by the first lstat; a symbolic-link cycle fails when
; strict and otherwise stays unresolved in the answer.
(= (py.os-path-realpath $path $strict)
   (if (py.nul-path? $path) (py.os-embedded-null "lstat")
     (let $resolved (fs:resolve-path $path (if $strict strict keep-cycles))
       (if (py.fs-failed? $resolved)
           (let (fs:failed $kind $op $failed-path $errno $progress $message) $resolved
             (py.oserror $resolved $failed-path))
           (let (fs:resolved $real) $resolved $real)))))

; str(pathlib.Path(text).resolve()): os.path.realpath, then a stat that finds a
; symbolic-link loop.
(= (py.pathlib-resolve $text)
   (let $real (py.os-path-realpath (py.pathlib-str $text) False)
     (if (py.raised? $real) $real
       (let $stat (fs:stat-at cwd $real follow)
         (if (if (py.fs-failed? $stat) (== (py.failed-errno $stat) (system:errno-value "ELOOP")) False)
             (py.raise "RuntimeError" (str:concat "Symlink loop from " (py.repr-text $real)))
             $real)))))

; posixpath.commonpath of two absolute paths.
(= (py.posix-commonpath $a $b)
   (str:concat "/" (str:join "/" (py.common-prefix (py.path-names $a) (py.path-names $b)))))
(= (py.path-names $path)
   (filter-atom (str:split "/" $path) $c (and (!= $c "") (!= $c "."))))
(= (py.common-prefix $xs $ys)
   (if (== $xs ()) ()
     (if (== $ys ()) ()
       (if (== (car-atom $xs) (car-atom $ys))
           (cons-atom (car-atom $xs) (py.common-prefix (cdr-atom $xs) (cdr-atom $ys)))
           ()))))

; PurePosixPath: the anchor ("/", "//" or "") and the tail of names, "." and
; empty names dropped, ".." kept.
(= (py.pathlib-anchor $text) (py.initial-slashes $text))
(= (py.pathlib-tail $text) (py.pathlib-parts (str:split "/" $text)))
; is_relative_to(other): other is self or one of its parents.
(= (py.pathlib-is-relative-to $self $other)
   (if (== (py.pathlib-anchor $self) (py.pathlib-anchor $other))
       (py.prefix? (py.pathlib-tail $other) (py.pathlib-tail $self))
       False))
(= (py.prefix? $xs $ys)
   (if (== $xs ()) True
     (if (== $ys ()) False
       (if (== (car-atom $xs) (car-atom $ys)) (py.prefix? (cdr-atom $xs) (cdr-atom $ys)) False))))
; relative_to(other).parts, or the ValueError Python 3.12 raises.
(= (py.pathlib-relative-parts $self $other)
   (if (py.pathlib-is-relative-to $self $other)
       (list:drop (size-atom (py.pathlib-tail $other)) (py.pathlib-tail $self))
       (py.raise "ValueError"
         (str:join "" ((py.repr-text (py.pathlib-str $self)) " is not in the subpath of " (py.repr-text (py.pathlib-str $other)))))))
; str(PurePosixPath(root, *names)).
(= (py.pathlib-join-names $root $names)
   (if (== $names ()) $root (py.pathlib-join-names (py.pathlib-join $root (car-atom $names)) (cdr-atom $names))))
; os.path.join(base, *names).
(= (py.posix-join-names $base $names)
   (if (== $names ()) $base (py.posix-join-names (py.posix-join $base (car-atom $names)) (cdr-atom $names))))

; os.mkdir(name, mode, dir_fd=owner) and os.open(name, O_RDONLY | O_DIRECTORY
; | O_NOFOLLOW, dir_fd=owner): () or the owner, else the raised error naming
; name.  Owner cwd stands for no dir_fd.
(= (py.os-mkdir-at $owner $name $mode)
   (if (py.nul-path? $name) (py.os-embedded-null "mkdir")
     (let $made (fs:make-directory-at $owner $name $mode)
       (if (py.fs-failed? $made) (py.oserror $made $name) ()))))
(= (py.os-open-directory $owner $name)
   (if (py.nul-path? $name) (py.os-embedded-null "open")
     (let $opened (fs:open-directory-at $owner $name ("no-follow"))
       (if (py.fs-failed? $opened) (py.oserror $opened $name) $opened))))

; ---------------------------------------------------------------- json
; json.dumps(value, ensure_ascii=False), and json.dumps(value) as it is by default.
; A (Dict ((key value) ...)) is an object, a list an array and None null.
(= (py.json-dumps $x) (py.json-written (json:stringify-python-with (py.json-data $x) ((ensure-ascii False)))))
(= (py.json-dumps-ascii $x) (py.json-written (json:stringify-python (py.json-data $x))))
(= (py.json-written $text)
   (case $text
     (((JsonPythonErrorV1 $class $message $prefix) (py.raise (py.str $class) $message))
      ($written $written))))
(= (py.json-data $x)
   (if (== (get-metatype $x) Expression)
       (if (== (py.type-name $x) "dict")
           (let (Dict $pairs) $x
             (JsonObject (map-atom $pairs $pair (let ($key $value) $pair (JsonPair (py.json-key $key) (py.json-data $value))))))
           (JsonArray (map-atom $x $element (py.json-data $element))))
       (if (== $x None) JsonNull (if (== (py.type-name $x) "str") (py.str $x) $x))))
(= (py.json-key $key)
   (if (== (get-type $key) Bool) (if $key "true" "false") (if (== $key None) "null" (py.str $key))))

; name in os.environ: no variable's value holds the character the default does.
(= (py.in-environ $name)
   (let $absent (str:from-codepoints (0)) (!= (system:getenv-or-default $name $absent) $absent)))

; http.client.responses.get(status, "").
(= (py.http-reason $status)
   (let $known (filter-atom (py.http-reasons) $entry (== (car-atom $entry) $status))
     (if (== $known ()) "" (car-atom (cdr-atom (car-atom $known))))))
(= (py.http-reasons)
   ((100 "Continue") (101 "Switching Protocols") (102 "Processing") (103 "Early Hints") (200 "OK") (201 "Created")
    (202 "Accepted") (203 "Non-Authoritative Information") (204 "No Content") (205 "Reset Content")
    (206 "Partial Content") (207 "Multi-Status") (208 "Already Reported") (226 "IM Used") (300 "Multiple Choices")
    (301 "Moved Permanently") (302 "Found") (303 "See Other") (304 "Not Modified") (305 "Use Proxy")
    (307 "Temporary Redirect") (308 "Permanent Redirect") (400 "Bad Request") (401 "Unauthorized")
    (402 "Payment Required") (403 "Forbidden") (404 "Not Found") (405 "Method Not Allowed") (406 "Not Acceptable")
    (407 "Proxy Authentication Required") (408 "Request Timeout") (409 "Conflict") (410 "Gone")
    (411 "Length Required") (412 "Precondition Failed") (413 "Request Entity Too Large") (414 "Request-URI Too Long")
    (415 "Unsupported Media Type") (416 "Requested Range Not Satisfiable") (417 "Expectation Failed")
    (418 "I'm a Teapot") (421 "Misdirected Request") (422 "Unprocessable Entity") (423 "Locked")
    (424 "Failed Dependency") (425 "Too Early") (426 "Upgrade Required") (428 "Precondition Required")
    (429 "Too Many Requests") (431 "Request Header Fields Too Large") (451 "Unavailable For Legal Reasons")
    (500 "Internal Server Error") (501 "Not Implemented") (502 "Bad Gateway") (503 "Service Unavailable")
    (504 "Gateway Timeout") (505 "HTTP Version Not Supported") (506 "Variant Also Negotiates")
    (507 "Insufficient Storage") (508 "Loop Detected") (510 "Not Extended") (511 "Network Authentication Required")))
; json.loads(text): the value, or the exception raised.
(= (py.json-loads $text)
   (if (py.str-like $text) (py.json-value (json:parse-python (py.str $text)))
     (py.raise "TypeError" (str:concat "the JSON object must be str, bytes or bytearray, not " (py.type-name $text)))))
(= (py.json-value $value)
   (if (== $value JsonNull) None
     (if (!= (get-metatype $value) Expression) $value
       (case (car-atom $value)
         ((JsonArray (map-atom (car-atom (cdr-atom $value)) $item (py.json-value $item)))
          (JsonObject (Dict (map-atom (car-atom (cdr-atom $value)) $pair
                              (let (JsonPair $key $member) $pair ($key (py.json-value $member))))))
          (JsonPythonErrorV1 (py.raise (py.str (car-atom (cdr-atom $value))) (car-atom (cdr-atom (cdr-atom $value)))))
          ($other $value))))))
; repr() of a dict (Dict ((key value) ...)): {key: value, ...} in insertion order.
(= (py.repr-dict $pairs)
   (str:join "" ("{" (str:join ", " (map-atom $pairs $pair
                                      (let ($key $value) $pair (str:join "" ((py.repr $key) ": " (py.repr $value))))))
                 "}")))
