; Writes the rules of src/Room.module as the transforms the ledger runs.
;
; (rr:rules-text MODULE-PATH) answers the text of src/room_rules.metta, or
; (RoomRulesRefusedV1 WHY). CeTTa compiles the module to a program of the
; Transform calculus; each of its rules becomes one equation
;
;   (= (room:rule NAME SPACE) (transform SPACE (, CONDITION ...) (, ATOM ...) SPACE))
;
; A count of the module is a whole number there: (Zero) is 0, and a rule that
; makes (More n) adds one to n.
!(import! &self (library tcalc_gslt_articles))
!(import! &self (library fs))
!(import! &self (library str))
!(import! &self (library list))

(= (rr:refused $why) (RoomRulesRefusedV1 $why))

; TEXT with every OLD in it replaced by NEW.
(= (rr:with $text $old $new) (str:join $new (str:split $old $text)))
(= (rr:each $word $atoms) (map-atom $atoms $atom ($word $atom)))
(= (rr:conditions $parts)
   (if (== $parts ()) ()
     (let* ((($head $tail) (decons-atom $parts)) ($word (car-atom $head)))
       (append (rr:each $word (cdr-atom $head)) (rr:conditions $tail)))))

; One rule as text. The numbers of its variables are those repr gives the whole.
(= (rr:equation $rule)
   (let* (($name (index-atom $rule 1))
          ($parts (cdr-atom (cdr-atom $rule)))
          ($n (- (size-atom $parts) 1))
          ($conditions (rr:conditions (list:take $n $parts)))
          ($pattern (cons-atom , (append $conditions (COUNTS))))
          ($template (cons-atom , (cdr-atom (index-atom $parts $n)))))
     (let $equation (quote (= (room:rule $name $space) (transform $space $pattern $template $space)))
       (rr:counted (repr $equation) 0 ""))))
; (More $Vk) in the text becomes $Nk, which a condition sets to $Vk + 1.
(= (rr:counted $text $k $sums)
   (if (== $k 20)
       (rr:with (rr:with $text " COUNTS" $sums) "(Zero)" "0")
       (let* (($digits (repr $k))
              ($more (str:join "" ("(More $V" $digits ")")))
              ($next (str:join "" ("$N" $digits)))
              ($found (not (== (rr:with $text $more "") $text))))
         (rr:counted (if $found (rr:with $text $more $next) $text) (+ $k 1)
           (if $found (str:join "" ($sums " (let " $next " (+ $V" $digits " 1))")) $sums)))))

(= (rr:lines $text)
   (filter-atom (str:split "\n" $text) $line (str:starts-with $line "(transform ")))
(= (rr:rules-text $path)
   (case (gslt:compile-transform $path "Room" LNil)
     (((Compiled $rules $open $program)
       (let* (($lines (rr:lines $program))
              ($equations (map-atom $lines $line (rr:equation (sread $line))))
              ($names (map-atom $lines $line (index-atom (sread $line) 1))))
         (if (or (not (== (size-atom $lines) $rules)) (not (== $open 0)))
             (rr:refused (incomplete $rules $open))
             (if (not (== (rr:with (str:join "\n" $equations) "(More " "") (str:join "\n" $equations)))
                 (rr:refused (count-not-understood))
                 (str:join "" ("; Generated from src/Room.module by scripts/generate_room_rules.metta. Do not edit.\n"
                               "(= (room:module-digest) \"" (str:sha256 (fs:read-text $path)) "\")\n"
                               "(= (room:rule-names) " (repr $names) ")\n"
                               (str:join "\n" $equations) "\n"))))))
      ($other (rr:refused $other)))))
