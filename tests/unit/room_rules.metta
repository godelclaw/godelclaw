; The rule by which sessions at work side by side get on (src/Room.module):
; the ledger runs exactly these rules, and they hold in every order.
!(import! &self ../native_test_support.metta)
!(import! &self ../../scripts/room_rules_compiler.metta)
!(import! &self (library tcalc))
!(import! &self (library fs))
!(import! &self (library str))
!(import! &self (library path))

(= (rt:root) (nt:required-env "TEST_REPOSITORY"))
(= (rt:module) (path:join (rt:root) "src/Room.module"))
!(let* (($made (rr:rules-text (rt:module))) ($kept (fs:read-text (path:join (rt:root) "src/room_rules.metta"))))
   (nt:require the-ledger-runs-the-rules-of-the-module (== $made $kept)))

; Every end a start can come to, over all orders of the rules, as (DONE COUNT
; FREE): the deeds done, the entries topic 0 has, whether the room is free.
(= (rt:table) (let (Compiled $n $open $text) (gslt:compile-transform (rt:module) "Room" LNil) $text))
(= (rt:ends $table $rows)
   (let* (($program (str:join "\n" ($table $rows "(observe outcomes)"))) ($found (tcalc:outcomes $program ""))
          ($texts (map-atom $found $one (repr $one))))
     (map-atom (filter-atom $texts $text (str:starts-with $text "(outcome ")) $end
       ((rt:times "(Did " $end) (rt:times "(Said (Topic (Zero)) " $end) (rt:times "(Free)" $end)))))
(= (rt:times $piece $text) (- (size-atom (str:split $piece $text)) 1))
(= (rt:deed $deed $rests $writes)
   (str:join "" ("(Want (Deed " $deed ") " $rests " " $writes ")")))
(= (rt:on $topic) (str:join "" ("(On (Topic " $topic ") (Zero) (Bare))")))
(= (rt:write $topic $note) (str:join "" ("(Write (Topic " $topic ") (Note " $note ") (Mute))")))
(= (rt:topics) "(Free) (Now (Topic (Zero)) (Zero)) (Now (Topic (More (Zero))) (Zero))")
(= (rt:one) "(More (Zero))")
; Three that rest on one topic and write it.
(= (rt:three)
   (str:join "\n" ((rt:topics) (rt:deed "(Zero)" (rt:on "(Zero)") (rt:write "(Zero)" "(Zero)"))
                   (rt:deed (rt:one) (rt:on "(Zero)") (rt:write "(Zero)" (rt:one)))
                   (rt:deed "(More (More (Zero)))" (rt:on "(Zero)") (rt:write "(Zero)" "(More (More (Zero)))")))))
; Each writes what the other rests on.
(= (rt:crossed)
   (str:join "\n" ((rt:topics) (rt:deed "(Zero)" (rt:on "(Zero)") (rt:write (rt:one) "(Zero)"))
                   (rt:deed (rt:one) (rt:on (rt:one)) (rt:write "(Zero)" "(Zero)")))))
; One rests on what another says meanwhile, resting on nothing.
(= (rt:said)
   (str:join "\n" ((rt:topics) (rt:deed "(Zero)" (rt:on "(Zero)") (rt:write (rt:one) "(Zero)"))
                   (rt:deed (rt:one) "(Bare)" (rt:write "(Zero)" "(Zero)")))))

!(let* (($table (rt:table)) ($three (rt:ends $table (rt:three))) ($crossed (rt:ends $table (rt:crossed))) ($said (rt:ends $table (rt:said))))
   (nt:require of-those-that-rest-on-one-view-exactly-one-is-done-whoever-comes-first
     (and (and (== (size-atom $three) 3) (== (unique-atom $three) ((1 1 1))))
          (and (and (== (size-atom $crossed) 2) (== (filter-atom $crossed $end (not (== (index-atom $end 0) 1))) ()))
               (== (sort-atom $said) ((1 1 1) (2 1 1)))))))

; The same question finds the fault in a table that does not look: a deed
; whose view is old stands all the same.
!(let* (($blind (str:join "(read (Now $x $n)) (take (Look $d (On $x $m $b) $w))" (str:split "(read (Now $x $n)) (take (Look $d (On $x $n $b) $w))" (rt:table))))
        ($three (rt:ends $blind (rt:three))))
   (nt:require a-table-that-ignores-the-view-is-told-apart
     (and (not (== $blind (rt:table))) (not (== (filter-atom $three $end (> (index-atom $end 0) 1)) ())))))
!(let $_ (nt:all-ran 3) (println! UNIT_ROOM_RULES_OK))
