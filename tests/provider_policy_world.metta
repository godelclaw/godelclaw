; Shared by the provider policy unit and the engine processes it starts for
; real loads: the policy probe (tests/support/provider_policy_probe.metta)
; and the labels its bags earn. A label is "managed:NS", "upstream:NS" or
; "refused". Anything else, such as an empty bag, a duplicate or an unreduced
; answer, is (PpwBadBagV1 bag) and never passes.
!(import! &self ./support/provider_policy_probe.metta)
!(import! &self (library str))
!(import! &self (library re))

(= (ppw:reasons)
   (invalid-object invalid-mode invalid-profile invalid-cooldown negative-cooldown file-observation file-read invalid-json invalid-config))
(= (ppw:member? $x $xs) (if (== $xs ()) False (if (== (car-atom $xs) $x) True (ppw:member? $x (cdr-atom $xs)))))
(= (ppw:truthy? $x) (and (not (== $x "")) (and (not (== $x ())) (not (== $x False)))))
!(bind! &ppw-digits (new-state (re:compile "[0-9]+")))
(= (ppw:count? $n)
   (if (== (get-metatype $n) Grounded) (not (== (re:full-match (get-state &ppw-digits) (repr $n)) re:no-match)) False))
(= (ppw:label $bag)
   (if (not (== (get-metatype $bag) Expression)) (PpwBadBagV1 $bag)
     (if (not (== (size-atom $bag) 1)) (PpwBadBagV1 $bag)
       (let $value (car-atom $bag)
         (if (not (and (== (get-metatype $value) Expression) (== (size-atom $value) 3))) (PpwBadBagV1 $bag)
           (ppw:label-of $value $bag))))))
(= (ppw:label-of $value $bag)
   (let* (($head (index-atom $value 0)) ($second (index-atom $value 1)) ($third (index-atom $value 2)))
     (if (== $head ProviderPolicyRefusedV2)
       (if (and (ppw:member? $second (ppw:reasons)) (ppw:truthy? $third)) "refused" (PpwBadBagV1 $bag))
       (if (and (== $head ProviderPolicyV2) (and (or (== $second ProviderManagedV2) (== $second ProviderUpstreamV2)) (ppw:count? $third)))
         (let* (($profile (if (== $second ProviderManagedV2) "managed" "upstream")) ($ns (repr $third)))
           (str:join "" ($profile ":" $ns)))
         (PpwBadBagV1 $bag)))))
; A label with the refusal's reason, or none: (PpwOutcomeV1 label reason).
(= (ppw:outcome $bag)
   (let* (($label (ppw:label $bag)) ($reason (if (== $label "refused") (index-atom (car-atom $bag) 1) none)))
     (PpwOutcomeV1 $label $reason)))
