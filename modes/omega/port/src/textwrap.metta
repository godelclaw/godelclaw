; textwrap.wrap(text, width, break_on_hyphens=False) of CPython 3.12: the words of a text in
; lines of at most WIDTH characters, a longer word cut where the line ends.  Tabs count to
; the next column of eight, and every whitespace character is a space.
!(import! &self (library str))
!(import! &self (library list))
!(import! &self py.metta)

(= (textwrap.wrap $text $width)
   (textwrap.lines (textwrap.chunks (textwrap.munge (str:python-codepoints $text) 0 ()) ()) $width ()))
; text.expandtabs(), then each of \t \n \v \f \r a space; expandtabs starts over at \n and \r.
(= (textwrap.munge $codes $column $reverse)
   (if (== $codes ()) (py.reverse $reverse)
     (let* (($c (car-atom $codes)) ($rest (cdr-atom $codes)))
       (if (== $c 9) (textwrap.munge $rest (+ $column (- 8 (% $column 8))) (textwrap.spaces (- 8 (% $column 8)) $reverse))
         (if (or (== $c 10) (== $c 13)) (textwrap.munge $rest 0 (cons-atom 32 $reverse))
           (if (or (== $c 11) (== $c 12)) (textwrap.munge $rest (+ $column 1) (cons-atom 32 $reverse))
             (textwrap.munge $rest (+ $column 1) (cons-atom $c $reverse))))))))
(= (textwrap.spaces $n $reverse) (if (== $n 0) $reverse (textwrap.spaces (- $n 1) (cons-atom 32 $reverse))))

; The words and the runs of spaces between them, in order.
(= (textwrap.chunks $codes $reverse)
   (if (== $codes ()) (py.reverse $reverse)
     (let* (($run (textwrap.run $codes (== (car-atom $codes) 32))) ($rest (list:drop (size-atom $run) $codes)))
       (textwrap.chunks $rest (cons-atom $run $reverse)))))
; Only ASCII whitespace separates words, but any whitespace counts as blank.
(= (textwrap.blank? $codes)
   (if (== $codes ()) True (if (py.isspace-cp (car-atom $codes)) (textwrap.blank? (cdr-atom $codes)) False)))
(= (textwrap.run $codes $space)
   (if (== $codes ()) ()
     (if (== (== (car-atom $codes) 32) $space) (let $rest (textwrap.run (cdr-atom $codes) $space) (cons-atom (car-atom $codes) $rest)) ())))

(= (textwrap.lines $chunks $width $reverse)
   (if (== $chunks ()) (py.reverse $reverse)
     ; a line after the first does not start with a blank, and no line ends with one
     (let $left (if (== $reverse ()) $chunks (if (textwrap.blank? (car-atom $chunks)) (cdr-atom $chunks) $chunks))
       (if (== $left ()) (py.reverse $reverse)
         (let* (((Filled $line $length $more) (textwrap.fill $left $width () 0))
                ((Filled $cut $total $next) (textwrap.cut-word $line $length $more $width))
                ($kept (if (== $cut ()) () (if (textwrap.blank? (car-atom $cut)) (cdr-atom $cut) $cut))))
           (textwrap.lines $next $width (if (== $kept ()) $reverse (cons-atom (textwrap.text $kept) $reverse))))))))
; The chunks that fit, the last first.
(= (textwrap.fill $chunks $width $line $length)
   (if (== $chunks ()) (Filled $line $length ())
     (let* (($codes (car-atom $chunks)) ($size (size-atom $codes)))
       (if (<= (+ $length $size) $width) (textwrap.fill (cdr-atom $chunks) $width (cons-atom $codes $line) (+ $length $size))
         (Filled $line $length $chunks)))))
; A word longer than a line fills this one and goes on.  Where nothing of it fits, its empty
; part is the blank that the line loses, and one before it stays.
(= (textwrap.cut-word $line $length $chunks $width)
   (if (== $chunks ()) (Filled $line $length $chunks)
     (let* (($codes (car-atom $chunks)) ($room (- $width $length)))
       (if (<= (size-atom $codes) $width) (Filled $line $length $chunks)
         (let* (($rest (cons-atom (list:drop $room $codes) (cdr-atom $chunks))) ($part (list:take $room $codes)))
           (Filled (cons-atom $part $line) $width $rest))))))
(= (textwrap.text $line) (str:join "" (map-atom (py.reverse $line) $codes (str:from-python-codepoints $codes))))
