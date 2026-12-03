; The part of Python's datetime that the ported helpers use, as CPython 3.12
; computes it: datetime.strptime with the format "%Y-%m-%d %H:%M:%S", naive
; datetimes as (DateTime year month day hour minute second), and the
; difference of two of them in seconds.
!(import! &self (library str))
!(import! &self py.metta)

; strptime(text, "%Y-%m-%d %H:%M:%S"): (DateTime y m d H M S), or
; (DateTimeRefused message) with the message of the ValueError Python raises.
; _strptime matches the text against the format's regular expression
;   (?P<Y>\d\d\d\d)-(?P<m>1[0-2]|0[1-9]|[1-9])-(?P<d>3[01]|[12]\d|0[1-9]|[1-9]| [1-9])
;   \s+(?P<H>2[0-3]|[0-1]\d|\d):(?P<M>[0-5]\d|\d):(?P<S>6[0-1]|[0-5]\d|\d)
; where \d is any Unicode decimal digit and \s any whitespace str.isspace()
; accepts; the bracketed classes and literal digits are ASCII.  Each field
; but the last is followed by a character no other alternative can start
; with, so at most one alternative of a field can lead to a match and the
; fields below try them in that order without backtracking.  Then: text left
; after the match, year 0, a day past the month's end, and a second of 60 or
; 61 each raise, in that order.
(= (datetime.parse-ymdhms $text)
   (let $cps (str:python-codepoints $text)
     (datetime.check (datetime.match-year $cps) $text)))

(= (datetime.at $cps) (if (== $cps ()) -1 (car-atom $cps)))
(= (datetime.next $cps) (if (== $cps ()) () (cdr-atom $cps)))
(= (datetime.in $c $lo $hi) (if (< $c $lo) False (<= $c $hi)))
(= (datetime.digit? $c) (>= (py.nd-value $c) 0))
(= (datetime.ascii-digit $c) (- $c 48))

(= (datetime.match-year $cps)
   (let* (($v0 (py.nd-value (datetime.at $cps))) ($c1 (datetime.next $cps))
          ($v1 (py.nd-value (datetime.at $c1))) ($c2 (datetime.next $c1))
          ($v2 (py.nd-value (datetime.at $c2))) ($c3 (datetime.next $c2))
          ($v3 (py.nd-value (datetime.at $c3))) ($c4 (datetime.next $c3)))
     (if (< $v0 0) NoMatch (if (< $v1 0) NoMatch (if (< $v2 0) NoMatch (if (< $v3 0) NoMatch
       (if (== (datetime.at $c4) 45)
           (datetime.match-month (+ (* 1000 $v0) (+ (* 100 $v1) (+ (* 10 $v2) $v3))) (datetime.next $c4))
           NoMatch)))))))

; 1[0-2] | 0[1-9] | [1-9], then "-".
(= (datetime.match-month $y $cps)
   (let* (($a (datetime.at $cps)) ($r1 (datetime.next $cps)) ($b (datetime.at $r1))
          ($r2 (datetime.next $r1)) ($c (datetime.at $r2)))
     (if (== $a 49)
         (if (datetime.in $b 48 50)
             (if (== $c 45) (datetime.match-day $y (+ 10 (datetime.ascii-digit $b)) (datetime.next $r2)) NoMatch)
             (if (== $b 45) (datetime.match-day $y 1 $r2) NoMatch))
         (if (== $a 48)
             (if (datetime.in $b 49 57)
                 (if (== $c 45) (datetime.match-day $y (datetime.ascii-digit $b) (datetime.next $r2)) NoMatch)
                 NoMatch)
             (if (datetime.in $a 50 57)
                 (if (== $b 45) (datetime.match-day $y (datetime.ascii-digit $a) $r2) NoMatch)
                 NoMatch)))))

; 3[01] | [12]\d | 0[1-9] | [1-9] | " "[1-9], then \s+.
(= (datetime.match-day $y $m $cps)
   (let* (($a (datetime.at $cps)) ($r1 (datetime.next $cps)) ($b (datetime.at $r1))
          ($r2 (datetime.next $r1)) ($c (datetime.at $r2)))
     (if (py.isspace-cp $b)
         (if (datetime.in $a 49 57) (datetime.match-space $y $m (datetime.ascii-digit $a) $r1) NoMatch)
         (if (py.isspace-cp $c)
             (if (== $a 51)
                 (if (datetime.in $b 48 49) (datetime.match-space $y $m (+ 30 (datetime.ascii-digit $b)) $r2) NoMatch)
                 (if (datetime.in $a 49 50)
                     (if (datetime.digit? $b)
                         (datetime.match-space $y $m (+ (* 10 (datetime.ascii-digit $a)) (py.nd-value $b)) $r2)
                         NoMatch)
                     (if (== $a 48)
                         (if (datetime.in $b 49 57) (datetime.match-space $y $m (datetime.ascii-digit $b) $r2) NoMatch)
                         (if (== $a 32)
                             (if (datetime.in $b 49 57) (datetime.match-space $y $m (datetime.ascii-digit $b) $r2) NoMatch)
                             NoMatch))))
             NoMatch))))

(= (datetime.match-space $y $m $d $cps)
   (if (py.isspace-cp (datetime.at $cps))
       (datetime.match-hour $y $m $d (datetime.skip-space (datetime.next $cps)))
       NoMatch))
(= (datetime.skip-space $cps)
   (if (py.isspace-cp (datetime.at $cps)) (datetime.skip-space (datetime.next $cps)) $cps))

; 2[0-3] | [0-1]\d | \d, then ":".
(= (datetime.match-hour $y $m $d $cps)
   (let* (($a (datetime.at $cps)) ($r1 (datetime.next $cps)) ($b (datetime.at $r1))
          ($r2 (datetime.next $r1)) ($c (datetime.at $r2)))
     (if (== $b 58)
         (if (datetime.digit? $a) (datetime.match-minute $y $m $d (py.nd-value $a) $r2) NoMatch)
         (if (== $c 58)
             (if (== $a 50)
                 (if (datetime.in $b 48 51) (datetime.match-minute $y $m $d (+ 20 (datetime.ascii-digit $b)) (datetime.next $r2)) NoMatch)
                 (if (datetime.in $a 48 49)
                     (if (datetime.digit? $b)
                         (datetime.match-minute $y $m $d (+ (* 10 (datetime.ascii-digit $a)) (py.nd-value $b)) (datetime.next $r2))
                         NoMatch)
                     NoMatch))
             NoMatch))))

; [0-5]\d | \d, then ":".
(= (datetime.match-minute $y $m $d $h $cps)
   (let* (($a (datetime.at $cps)) ($r1 (datetime.next $cps)) ($b (datetime.at $r1))
          ($r2 (datetime.next $r1)) ($c (datetime.at $r2)))
     (if (== $b 58)
         (if (datetime.digit? $a) (datetime.match-second $y $m $d $h (py.nd-value $a) $r2) NoMatch)
         (if (== $c 58)
             (if (datetime.in $a 48 53)
                 (if (datetime.digit? $b)
                     (datetime.match-second $y $m $d $h (+ (* 10 (datetime.ascii-digit $a)) (py.nd-value $b)) (datetime.next $r2))
                     NoMatch)
                 NoMatch)
             NoMatch))))

; 6[0-1] | [0-5]\d | \d, the first alternative that matches; nothing follows
; in the expression, so a single digit leaves the rest unconverted.
(= (datetime.match-second $y $m $d $h $mi $cps)
   (let* (($a (datetime.at $cps)) ($r1 (datetime.next $cps)) ($b (datetime.at $r1)))
     (if (== $a 54)
         (if (datetime.in $b 48 49)
             (Matched $y $m $d $h $mi (+ 60 (datetime.ascii-digit $b)) (datetime.next $r1))
             (Matched $y $m $d $h $mi 6 $r1))
         (if (datetime.in $a 48 53)
             (if (datetime.digit? $b)
                 (Matched $y $m $d $h $mi (+ (* 10 (datetime.ascii-digit $a)) (py.nd-value $b)) (datetime.next $r1))
                 (Matched $y $m $d $h $mi (datetime.ascii-digit $a) $r1))
             (if (datetime.digit? $a) (Matched $y $m $d $h $mi (py.nd-value $a) $r1) NoMatch)))))

(= (datetime.check NoMatch $text)
   (DateTimeRefused (str:concat (str:concat "time data " (py.repr-text $text))
                                " does not match format '%Y-%m-%d %H:%M:%S'")))
(= (datetime.check (Matched $y $m $d $h $mi $s $rest) $text)
   (if (!= $rest ())
       (DateTimeRefused (str:concat "unconverted data remains: " (str:from-python-codepoints $rest)))
       (if (== $y 0) (DateTimeRefused "year 0 is out of range")
         (if (> $d (datetime.days-in-month $y $m)) (DateTimeRefused "day is out of range for month")
           (if (> $s 59) (DateTimeRefused "second must be in 0..59")
             (DateTime $y $m $d $h $mi $s))))))

(= (datetime.leap? $y)
   (if (!= (% $y 4) 0) False (if (!= (% $y 100) 0) True (== (% $y 400) 0))))
(= (datetime.days-in-month $y $m)
   (if (== $m 2) (if (datetime.leap? $y) 29 28)
     (if (== $m 4) 30 (if (== $m 6) 30 (if (== $m 9) 30 (if (== $m 11) 30 31))))))
(= (datetime.days-before-month $y $m)
   (+ (index-atom (0 0 31 59 90 120 151 181 212 243 273 304 334) $m)
      (if (> $m 2) (if (datetime.leap? $y) 1 0) 0)))

; Proleptic Gregorian day number, as date.toordinal() counts it.
(= (datetime.ordinal $y $m $d)
   (let $p (- $y 1)
     (+ (* 365 $p)
        (+ (py.floordiv $p 4)
           (+ (- 0 (py.floordiv $p 100))
              (+ (py.floordiv $p 400) (+ (datetime.days-before-month $y $m) $d)))))))

; Seconds since the start of day 1; differences are what timedelta's
; total_seconds() gives, exactly.
(= (datetime.seconds (DateTime $y $m $d $h $mi $s))
   (+ (* 86400 (datetime.ordinal $y $m $d)) (+ (* 3600 $h) (+ (* 60 $mi) $s))))
