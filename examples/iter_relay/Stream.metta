!(import! &self oslf)
!(import! &self theory)
!(import! &self str)
!(import-as! &self oslf-evidence proof)

; Check each edge of the closed finite page against the installed
; tally and the actual continuation. Never infer absence of a branch
; from a sample of saved outcomes.
(= (mark Off) "Clear")
(= (mark On) "Seen")
(= (terminal (Boundary Fast Off Off)) "More")
(= (terminal (Boundary Rest Off On)) "Limited")
(= (terminal (Boundary Rest On On)) "Fresh")
(= (edge $name $s $t) (quote (rewrite $name (at "State" ($s) ~> ($t)))))
(= (matches-page $source $review)
   (case $review
     (((Review (Clock Off (Tally $aa $ab $ba $bb) $clear $seen $_a $_b)
               (Clock On $tally $limit $fresh $_c $_d))
       (let* (($records (theory:records (oslf:program $source "Prefixes" ())))
              ($actual (filter-atom $records $r (== (car-atom $r) rewrite)))
              ($expected ((edge "ReadClear" "Clear" (mark $aa))
                          (edge "NopClear" "Clear" (mark $ab))
                          (edge "CloseClear" "Clear" (terminal $clear))
                          (edge "LimitClear" "Clear" (terminal $limit))
                          (edge "ReadSeen" "Seen" (mark $ba))
                          (edge "NopSeen" "Seen" (mark $bb))
                          (edge "CloseSeen" "Seen" (terminal $seen))
                          (edge "LimitSeen" "Seen" (terminal $fresh)))))
         (and (== $tally (Tally $aa $ab $ba $bb)) (== $actual $expected))))
      ($_ False))))

(= (check-stream $source $law $point $verdict)
   (let* (($receipt (oslf:evidence $source "Prefixes" $law $point 8 ()))
          ($again (oslf:replay $source "Prefixes" $law $point $receipt ()))
          ($independent (proof:replay (Page $source "Prefixes" Closed)
                          (Expect $law $point 8 $verdict) $receipt)))
     (if (== $independent (Checked $verdict)) $again Unresolved)))

(= (safety) "(nu X (and (not (or (is More) (is Limited))) (box X)))")
(= (possible) "(mu X (or (is Fresh) (dia X)))")
(= (forced)
   "(mu X (or (or (is More) (or (is Limited) (is Fresh))) (and (dia top) (box X))))")

(= (stream-study $source $review)
   (Stream (Edges (matches-page $source $review))
           (SeenStaysFresh (check-stream $source (safety) "Seen" "established"))
           (ClearStaysFresh (check-stream $source (safety) "Clear" "refuted"))
           (CanFinishFresh (check-stream $source (possible) "Clear" "established"))
           (MustEnd (check-stream $source (forced) "Clear" "refuted"))))

(= (drop-mark-page $source)
   (let ($before $after) (str:split "ReadSeen: Seen ~> Seen" $source)
     (str:join "ReadSeen: Seen ~> Clear" ($before $after))))

; At a later ordinary name the edited tally forgets a previous nop.
; Check the edited page with the edited rules and challenge it with
; the old invariant certificate before requesting a fresh verdict.
(= (stream-edit $source $review)
   (let* (($edited (drop-mark-page $source))
          ($old (oslf:evidence $source "Prefixes" (safety) "Seen" 8 ()))
          ($again (proof:replay (Page $edited "Prefixes" Closed)
                    (Expect (safety) "Seen" 8 "established") $old)))
     (Edit (OldEdges (matches-page $source $review))
           (NewEdges (matches-page $edited $review))
           (OldProof $again)
           (SeenStaysFresh (check-stream $edited (safety) "Seen" "refuted")))))
