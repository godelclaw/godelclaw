; A view suffices exactly when equal observations force equal answers.
; Neither the predictor nor the actor needs to receive the verifier's table.
(= (view $fields $row) (map-atom $fields $field (see $field $row)))
(= (conflict $fields $r $s)
   (and (== (view $fields $r) (view $fields $s)) (not (== (answer $r) (answer $s)))))
(= (enough $fields $rows)
   (== () (filter-atom $rows $r
     (not (== () (filter-atom $rows $s (conflict $fields $r $s)))))))

(= (covers $fields $row $rows)
   (== () (filter-atom $rows $r (conflict $fields $row $r))))
(= (without $fields $one)
   (filter-atom $fields $x (not (== $x $one))))
(= (minimal $fields $row $rows)
   (and (covers $fields $row $rows)
        (== () (filter-atom $fields $x (covers (without $fields $x) $row $rows)))))
