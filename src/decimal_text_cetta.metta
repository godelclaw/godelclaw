; Native decimal text conversion with the same grammar as int(str).
!(import! &self (library str))

(: decimal-text:parse-integer (-> %Undefined% %Undefined%))
(= (decimal-text:parse-integer $text)
   (decimal-text:integer-lead (decimal-text:integer-tokens (str:python-codepoints $text))))

; int(str): Python whitespace around an optional sign and decimal digits,
; single underscores only between digits, at most 4300 digits. A digit may be
; any Unicode Nd character; Nd runs are 0 to 9 in order, so a digit's value is
; its offset in its run, modulo 10. Other non-ASCII characters are invalid.
(: decimal-text:integer-tokens (-> %Undefined% %Undefined%))
(= (decimal-text:integer-tokens $codes)
   (if (== $codes ()) ()
     (cons-atom (decimal-text:integer-token (car-atom $codes)) (decimal-text:integer-tokens (cdr-atom $codes)))))
(: decimal-text:integer-token (-> %Undefined% %Undefined%))
(= (decimal-text:integer-token $code)
   (if (and (>= $code 48) (<= $code 57)) (IntDigit (- $code 48))
    (if (== $code 43) IntPlus
     (if (== $code 45) IntMinus
      (if (== $code 95) IntUnderscore
       (if (decimal-text:python-space $code) IntSpace
        (if (and (> $code 127) (decimal-text:category? $code "Nd"))
          (IntDigit (% (decimal-text:nd-offset $code 0) 10))
          IntBad)))))))
; int(str) copies ASCII through and then skips only C whitespace there; beyond
; ASCII it reads str.isspace(): Zs, U+0085, U+2028 and U+2029.
(: decimal-text:python-space (-> %Undefined% %Undefined%))
(= (decimal-text:python-space $code)
   (if (or (and (>= $code 9) (<= $code 13)) (== $code 32)) True
    (if (or (== $code 133) (or (== $code 8232) (== $code 8233))) True
      (and (> $code 127) (decimal-text:category? $code "Zs")))))
(: decimal-text:category? (-> %Undefined% %Undefined% Bool))
(= (decimal-text:category? $code $expected)
   (let $category (str:unicode-category $code) (== $category $expected)))
(: decimal-text:nd-offset (-> %Undefined% %Undefined% %Undefined%))
(= (decimal-text:nd-offset $code $offset)
   (if (decimal-text:category? (- $code 1) "Nd") (decimal-text:nd-offset (- $code 1) (+ $offset 1)) $offset))
(: decimal-text:integer-lead (-> %Undefined% %Undefined%))
(= (decimal-text:integer-lead $tokens)
   (if (== $tokens ()) InvalidInteger
     (case (car-atom $tokens)
       ((IntSpace (decimal-text:integer-lead (cdr-atom $tokens)))
        (IntPlus (decimal-text:integer-digits (cdr-atom $tokens) 1 () False))
        (IntMinus (decimal-text:integer-digits (cdr-atom $tokens) -1 () False))
        ($other (decimal-text:integer-digits $tokens 1 () False))))))
; $digits holds the digits read so far, latest first; $under follows an underscore.
(: decimal-text:integer-digits (-> %Undefined% %Undefined% %Undefined% %Undefined% %Undefined%))
(= (decimal-text:integer-digits $tokens $sign $digits $under)
   (if (== $tokens ()) (decimal-text:integer-finish $sign $digits $under)
     (case (car-atom $tokens)
       (((IntDigit $digit) (decimal-text:integer-digits (cdr-atom $tokens) $sign (cons-atom $digit $digits) False))
        (IntUnderscore (if (or $under (== $digits ())) InvalidInteger
                         (decimal-text:integer-digits (cdr-atom $tokens) $sign $digits True)))
        (IntSpace (if $under InvalidInteger (decimal-text:integer-trail (cdr-atom $tokens) $sign $digits)))
        ($other InvalidInteger)))))
(: decimal-text:integer-trail (-> %Undefined% %Undefined% %Undefined% %Undefined%))
(= (decimal-text:integer-trail $tokens $sign $digits)
   (if (== $tokens ()) (decimal-text:integer-finish $sign $digits False)
     (case (car-atom $tokens)
       ((IntSpace (decimal-text:integer-trail (cdr-atom $tokens) $sign $digits))
        ($other InvalidInteger)))))
(: decimal-text:integer-finish (-> %Undefined% %Undefined% %Undefined% %Undefined%))
(= (decimal-text:integer-finish $sign $digits $under)
   (if (or $under (== $digits ())) InvalidInteger
     (let $count (size-atom $digits)
       (if (> $count 4300) (IntDigitLimit $count) (* $sign (decimal-text:digits-value $digits))))))
(: decimal-text:digits-value (-> %Undefined% %Undefined%))
(= (decimal-text:digits-value $digits)
   (if (== $digits ()) 0
     (+ (car-atom $digits) (* 10 (decimal-text:digits-value (cdr-atom $digits))))))
