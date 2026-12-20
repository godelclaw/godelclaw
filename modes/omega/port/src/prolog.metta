; What Omega's MeTTa takes from SWI-Prolog: the predicates it imports as
; functions, the ones it calls through translatePredicate, and src/skills.pl.
; PeTTa turns an imported predicate into a function of its last argument; a
; predicate called through translatePredicate, (prolog.goal ...) once staged,
; answers True, or nothing when it fails, and binds its caller's variables.  A name
; that godelclaw's own code defines too is omega.NAME here and in the staged core.
!(import! &self (library str))
!(import! &self (library list))
!(import! &self (library fs))
!(import! &self (library proc))
!(import! &self (library system))
!(import! &self (library path))
!(import! &self py.metta)
!(import! &self omega.metta)

; The imports name functions, so their arguments are not evaluated.
(: omega.import_prolog_function (-> Atom Bool))
(: omega.import_prolog_functions_from_file (-> Atom Atom Bool))
(= (omega.import_prolog_function $name) True)
(= (omega.import_prolog_functions_from_file $file $names) True)
(= (prolog.goal $answer) $answer)
(= (Predicate $term) $term)
; (library Omega ./path), a file of the Omega tree.
(= (library Omega $path) (path:join (omega.root) (prolog.text $path)))

; The text of an atom, a string or a number.
(= (prolog.text $x)
   (if (== (get-type $x) String) $x
     (if (== (get-type $x) Number) (str:number->string $x)
       (if (== (get-type $x) Bool) (if $x "true" "false") (if (== $x (py.empty-symbol)) "" (str:symbol->string $x))))))
(= (prolog.unbound? $x) (== (get-metatype $x) Variable))
(= (prolog.holds $test) (if $test True (empty)))

; ---------------------------------------------------------------- text
; PeTTa 1.0.4's swrite, which its repr is too: atoms and numbers as they are, a
; string in quotes with its quotes escaped and nothing else.  sread is CeTTa's own.
(= (omega.swrite $x)
   (if (prolog.unbound? $x) (repr $x)
     (if (== (get-metatype $x) Expression)
         (str:join "" ("(" (str:join " " (map-atom $x $item (omega.swrite $item))) ")"))
         (if (== (get-type $x) String) (str:join "" ("\"" (str:join "\\\"" (str:split "\"" $x)) "\""))
           (prolog.text $x)))))
(= (omega.string_length $x) (str:char-length (prolog.text $x)))
(= (omega.string_concat $a $b) (str:concat (prolog.text $a) (prolog.text $b)))
(= (omega.atomic_list_concat $parts) (omega.atomic_list_concat $parts ""))
(= (omega.atomic_list_concat $parts $separator)
   (let $between (prolog.text $separator)
     (case (catch (str:join $between $parts))
       (((Error $call $why) (prolog.atom (str:join $between (map-atom $parts $part (prolog.text $part)))))
        ($text (prolog.atom $text))))))
(= (prolog.atom $text) (if (== $text "") (py.empty-symbol) (str:string->symbol $text)))
; split_string(text, separators, pad): every separator character splits; pad
; characters come off both ends of each part.
(= (split_string $text $separators $pad)
   (let* (($whole (prolog.text $text)) ($separator (prolog.text $separators)) ($padding (prolog.text $pad)))
     (if (if (== $padding "") (!= $separator "") False)
         (let $cut (str:char-slice $separator 0 1) (str:split $cut (prolog.one-cut $whole $cut (str:char-slice $separator 1 (str:char-length $separator)))))
       (let* (($cuts (str:python-codepoints $separator)) ($trim (str:python-codepoints $padding))
              ($parts (prolog.split (str:python-codepoints $whole) $cuts () ())))
         (map-atom $parts $part (str:from-python-codepoints (prolog.strip $part $trim)))))))
; The text with each of the separators written as the first one.
(= (prolog.one-cut $text $cut $others)
   (if (== $others "") $text
     (let* (($other (str:char-slice $others 0 1)) ($rest (str:char-slice $others 1 (str:char-length $others)))
            ($same (if (== $other $cut) $text (str:join $cut (str:split $other $text)))))
       (prolog.one-cut $same $cut $rest))))
(= (prolog.split $cps $cuts $part $parts)
   (if (== $cps ()) (py.reverse (cons-atom (py.reverse $part) $parts))
     (if (py.in (car-atom $cps) $cuts) (prolog.split (cdr-atom $cps) $cuts () (cons-atom (py.reverse $part) $parts))
       (prolog.split (cdr-atom $cps) $cuts (cons-atom (car-atom $cps) $part) $parts))))
(= (prolog.strip $cps $trim) (py.reverse (prolog.strip-left (py.reverse (prolog.strip-left $cps $trim)) $trim)))
(= (prolog.strip-left $cps $trim)
   (if (== $cps ()) () (if (py.in (car-atom $cps) $trim) (prolog.strip-left (cdr-atom $cps) $trim) $cps)))
; sub_string(text, before, length, after, sub), where two of the lengths or the
; sub string are known.
(= (sub_string $text $before $length $after)
   (let True (sub_string $text $before $length $after $sub) $sub))
(= (sub_string $text $before $length $after $sub)
   (let* (($whole (prolog.text $text)) ($total (str:char-length $whole)))
     (if (prolog.unbound? $sub)
         (let* (($from (if (prolog.unbound? $before) (- (- $total $length) $after) $before))
                ($to (if (prolog.unbound? $after) (+ $from $length) (- $total $after))))
           (if (if (<= 0 $from) (if (<= $from $to) (<= $to $total) False) False)
               (let ($before $length $after $sub) ($from (- $to $from) (- $total $to) (str:char-slice $whole $from $to)) True)
               (empty)))
         (let* (($piece (prolog.text $sub)) ($size (str:char-length $piece)) ($end (+ $before $size)))
           (if (if (<= $end $total) (== (str:char-slice $whole $before $end) $piece) False)
               (let ($length $after) ($size (- $total $end)) True)
               (empty))))))
(= (first_char $text) (sub_string $text 0 1 $after))

; ---------------------------------------------------------------- atoms and strings
(= (atom_string $atom $string)
   (if (prolog.unbound? $atom) (let $atom (prolog.atom (prolog.text $string)) True)
     (let $text (prolog.text $atom)
       (if (prolog.unbound? $string) (let $string $text True) (prolog.holds (== $text (prolog.text $string)))))))
(= (atom_codes $atom $codes) (let $atom (prolog.atom (str:from-python-codepoints $codes)) True))
; Numbers as Prolog writes them: digits on both sides of a point.
(= (atom_number $atom) (let True (atom_number $atom $number) $number))
(= (atom_number $atom $number)
   (let $text (prolog.text $atom)
     (if (prolog.number-text? (str:python-codepoints $text)) (let $number (str:string->number $text) True) (empty))))
(= (prolog.number-text? $cps)
   (let* (($body (if (== $cps ()) () (if (py.in (car-atom $cps) (43 45)) (cdr-atom $cps) $cps)))
          ($whole (prolog.skip-digits $body)))
     (if (== $whole $body) False
       (let $fraction (if (== $whole ()) () (if (== (car-atom $whole) 46) (prolog.skip-digits (cdr-atom $whole)) $whole))
         (if (== $whole ()) True
           (if (if (== (car-atom $whole) 46) (== $fraction (cdr-atom $whole)) False) False
             (if (== $fraction ()) True (if (py.in (car-atom $fraction) (69 101)) (prolog.exponent? (cdr-atom $fraction)) False))))))))
(= (prolog.exponent? $cps)
   (let $digits (if (== $cps ()) () (if (py.in (car-atom $cps) (43 45)) (cdr-atom $cps) $cps))
     (if (== $digits ()) False (== (prolog.skip-digits $digits) ()))))
(= (prolog.skip-digits $cps)
   (if (== $cps ()) ()
     (if (if (>= (car-atom $cps) 48) (<= (car-atom $cps) 57) False) (prolog.skip-digits (cdr-atom $cps)) $cps)))

; ---------------------------------------------------------------- time and the system
(= (omega.get_time) (system:wall-time))
; Omega's own function sleep calls this one.
(= (prolog.sleep $seconds) (let (proc:exited $code $out $err) (proc:run ("sleep" (prolog.text $seconds)) "." inherit 86400000 0) True))
(= (format_time (string $text) $format $time) (let $text (system:format-time $format $time local) True))
(= (gc) True)
; argv(index, argument): the program's file, then its arguments; numbers as such.
(= (prolog.argv $index) (prolog.nth0 (cons-atom (argv 0) (map-atom (system:args) $word (prolog.argument $word))) 0 $index))
(= (prolog.argument $word)
   (let $numbers (collapse (atom_number $word)) (if (== $numbers ()) (prolog.atom (prolog.text $word)) (car-atom $numbers))))
(= (prolog.nth0 $items $n $index)
   (if (== $items ()) (empty)
     (superpose ((let $index $n (car-atom $items)) (prolog.nth0 (cdr-atom $items) (+ $n 1) $index)))))
; shell(command): its output and errors together, or timeout_error after 5 s.
(= (prolog.shell $command)
   (let (proc:exited $code $out $err)
        (proc:run ("timeout" "-k" "1s" "5s" "sh" "-c" (str:concat "exec 2>&1; " (prolog.text $command))) "." inherit 10000 0)
     (if (or (== $code 124) (== $code 137)) timeout_error $out)))

; ---------------------------------------------------------------- files
(= (exists_file $path) (prolog.holds (== (fs:is-file (prolog.text $path)) True)))
(= (exists_directory $path)
   (prolog.holds (py.os-path-isdir (prolog.text $path))))
; absolute_file_name/2 for a path: from the working directory, "." and ".." resolved
; by name, as an atom; upstream's tests ask it for the project root.
(= (absolute_file_name $spec $absolute)
   (let* (($text (prolog.text $spec))
          ($path (prolog.atom (py.normpath (if (path:is-absolute $text) $text (path:join (system:cwd) $text))))))
     (if (prolog.unbound? $absolute) (let $absolute $path True) (prolog.holds (== $path $absolute)))))
(= (make_directory $path)
   (let $made (py.os-mkdir (prolog.text $path) 511) (if (py.raised? $made) (let (Error $error $_) $made (raise $error)) True)))
(= (read_file_to_string $path $text $options) (let $text (fs:read-text (prolog.text $path)) True))
(= (read_link $path $link $target)
   (case (fs:read-link (prolog.text $path))
     (((fs:link-target $found) (let ($link $target) ($found $found) True))
      ($refused (empty)))))
(= (directory_files $directory $files)
   (let $files (cons-atom "." (cons-atom ".." (fs:entries (prolog.text $directory)))) True))
; The last COUNT bytes of a file, as text.
(= (read_file_tail $path $count)
   (let (fs:tail $total $truncated $text) (fs:tail-text (prolog.text $path) $count) $text))
(= (open $path append $stream) (let $stream (fs:open-write (prolog.text $path) ("append" "create") 438) True))
(= (write $stream $x) (let $_ (fs:write-all $stream (if (== (get-type $x) String) $x (omega.swrite $x))) True))
(= (nl $stream) (let $_ (fs:write-all $stream "\n") True))
(= (close $stream) (let $_ (fs:close $stream) True))
