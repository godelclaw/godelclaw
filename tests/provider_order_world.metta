; Shared by the provider order unit and its contract checker: maxima read
; through the order kernel and captured-maximum witnesses through the order
; probe (tests/support/provider_order_probe.metta), over the indexed stores of
; tests/provider_index_world.metta.
!(import! &self ./support/provider_order_probe.metta)
!(import! &self ./provider_index_world.metta)

(= (por:request $ordinal $state)
   (let $id (str:concat "id-" (repr $ordinal))
     (ProviderRequestV1 $id $ordinal 1.0 20 $state JsonNull "provider" "mode" JsonNull "owner" "")))
(= (por:maximum-at $w $kind $revision)
   (let* (($path (pix:path $w)) ($epoch (pix:epoch $w))) (provider-order:call (Maximum $path $epoch $revision $kind))))
(= (por:maximum $w $kind) (let $revision (pix:revision) (por:maximum-at $w $kind $revision)))
; A witness applies MUTATIONS after capturing the maximum; the store is then
; reopened for its revision.
(= (por:witness $w $mutations)
   (let* (($path (pix:path $w))
          ($answer (provider-order-probe:call (Witness $path ProviderRequestV1 $mutations)))
          ($_ (if (pkw:headed? $answer ProviderMaximumWitnessV1) True (pkw:stop witness $answer)))
          ($_ (pix:reopen $w)))
     $answer))

; The captured-maximum scope, natively and by direct reasoning over the rows:
; (PorScopeV1 below above native-trace reference-trace). A change below the
; maximum keeps its suffix; a new higher key changes it.
(= (por:status $answer) (if (pkw:headed? $answer MaximumAcceptedV1) "accepted" (repr (index-atom $answer 1))))
(= (por:scope $w)
   (let* (($one (por:request 1 "pending")) ($nine (por:request 9 "pending"))
          ($_ (pix:apply $w ((put $one) (put $nine))))
          ($rows ((1 "pending") (9 "pending")))
          ($captured (filter-atom $rows $row (>= (car-atom $row) 9)))
          ($completed (por:request 1 "completed"))
          ($below (por:witness $w ((put $completed))))
          ($rows-below ((1 "completed") (9 "pending")))
          ($after-below (filter-atom $rows-below $row (>= (car-atom $row) 9)))
          ($ten (por:request 10 "pending"))
          ($above (por:witness $w ((put $ten))))
          ($rows-above ((1 "completed") (9 "pending") (10 "pending")))
          ($after-above (filter-atom $rows-above $row (>= (car-atom $row) 9)))
          ($nine-only (filter-atom $rows-above $row (== (car-atom $row) 9)))
          ($maximum (index-atom (index-atom $below 1) 1))
          ($n1 (repr $maximum)) ($n2 (por:status (index-atom $below 2)))
          ($n3 (por:status (index-atom $above 2))) ($n4 (por:status (index-atom $above 3)))
          ($native (str:join " " ("MAXIMUM_SCOPE_TRACE" $n1 $n2 $n3 $n4)))
          ($r1 (repr (car-atom (pkw:last $captured))))
          ($r2 (if (== $captured $after-below) "accepted" "conflict"))
          ($r3 (if (== $captured $after-above) "accepted" "conflict"))
          ($r4 (if (== $nine-only $captured) "accepted" "conflict"))
          ($reference (str:join " " ("MAXIMUM_SCOPE_TRACE" $r1 $r2 $r3 $r4))))
     (PorScopeV1 $below $above $native $reference)))
