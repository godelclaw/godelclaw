; Small, effect-free text helpers shared by native agent adapters.
!(import! &self (library str))
!(import! &self (library math))
!(import! &self (library re))

; Editor comments in prompt files. Drop a comment-only line including its
; newline. Inline comments remove only their own bytes. Only balanced
; delimiters count, so a stray opener cannot erase a later paragraph.
(= (claw-text:prompt $text)
   (case (str:find $text "<!--")
     (((TextNotFound $_) $text)
      ($found
        (re:replace-literal
           (re:compile "(?ms)^[ \\t]*<!--(?:(?!-->|<!--).)*-->[ \\t]*(?:\\r?\\n|\\z)|<!--(?:(?!-->|<!--).)*-->")
           $text "")))))

(= (claw-text:contains? $text $needle)
   (case (str:find $text $needle) (((TextNotFound $_) False) ($at True))))
(= (claw-text:replace $text $old $new)
   (str:join $new (str:split $old $text)))
(= (claw-text:decode-safe $value)
   ; Build the format arguments as data, even when the value is callable.
   (let $text (format-args "{}" (cons-atom $value ()))
     (claw-text:replace
       (claw-text:replace (claw-text:replace $text "_newline_" "\n") "_quote_" "\"")
       "_apostrophe_" "'")))
(= (claw-text:newlines $text)
   (claw-text:replace (claw-text:replace $text "\r\n" "\n") "\r" "\n"))
(= (claw-text:nonempty-lines $lines)
   (if (== $lines ()) ()
     (let* (($head (car-atom $lines))
            ($tail (claw-text:nonempty-lines (cdr-atom $lines))))
       (if (== (str:trim $head) "") $tail (cons-atom $head $tail)))))

(= (claw-text:duration $seconds)
   (let $n (max 0 (math:trunc $seconds))
     (if (< $n 60) (str:concat (repr $n) "s")
       (if (< $n 3600)
         (str:join "" ((repr (math:floor (/ $n 60))) "m" (claw-text:pad2 (% $n 60)) "s"))
         (str:join "" ((repr (math:floor (/ $n 3600))) "h" (claw-text:pad2 (math:floor (/ (% $n 3600) 60))) "m"))))))
(= (claw-text:pad2 $n) (str:concat (if (< $n 10) "0" "") (repr $n)))

(= (claw-text:leap? $year) (or (and (== (% $year 4) 0) (!= (% $year 100) 0)) (== (% $year 400) 0)))
(= (claw-text:month-days $year $month)
   (if (== $month 2) (if (claw-text:leap? $year) 29 28)
     (if (is-alpha-member $month (4 6 9 11)) 30 31)))
; A calendar date written YYYY-MM-DD.
(= (claw-text:review-date? $text)
   (let $parts (str:split "-" $text)
     (if (!= (size-atom $parts) 3) False
       (let ($y $m $d) $parts
         (if (not (and (and (== (str:byte-length $y) 4) (== (str:byte-length $m) 2))
                       (and (== (str:byte-length $d) 2)
                            (and (str:is-all-in digit $y) (and (str:is-all-in digit $m) (str:is-all-in digit $d))))))
           False
           (let* (($year (str:string->number $y)) ($month (str:string->number $m)) ($day (str:string->number $d)))
             (and (and (>= $month 1) (<= $month 12))
                  (and (>= $day 1) (<= $day (claw-text:month-days $year $month))))))))))
