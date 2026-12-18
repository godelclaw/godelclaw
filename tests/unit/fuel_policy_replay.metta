!(import! &self ../native_test_support.metta)
!(import! &self ../../src/fuel_cetta.metta)
!(import! &self ../fixtures/fuel_reference.metta)
!(import! &self (library list))

(= (fpr:answers)
   (let* (($grants (fuel-ref:grants))
          ($heads ((fuel:current) (fuel:view) (fuel:list-view)))
          ($rows (map-atom (fuel-ref:loops) $held
                   (cons-atom (fuel:spend $held) (map-atom $grants $grant (fuel:refuel $held $grant)))))
          ($middle (foldl-atom $rows () $all $row (list:append $all $row)))
          ($tails (map-atom $grants $offered (fuel:ceiling $offered))))
     (list:append $heads (list:append $middle $tails))))

(= (fpr:read) (if (fs:exists (fuel:path)) (fs:read-text (fuel:path)) FuelMissing))
(= (fpr:place $state)
   (if (== $state FuelMissing)
     (if (fs:exists (fuel:path)) (fs:remove (fuel:path)) True)
     (fs:write (fuel:path) $state)))

(= (fpr:matches? $state $size $digest)
   (let* (($_ (fpr:place $state))
          ($answers (collapse (fpr:answers))))
     (case $answers
       ((($values)
         (and (== (size-atom $values) $size)
           (and (== (fpr:read) $state)
             (== (str:sha256 (json:stringify-python-with (JsonArray $values) ((ensure-ascii True))))
                 $digest))))
        ($other False)))))

(= (fpr:write-matches? $name $message $state)
   (let $reply (fuel:set $name)
     (and (== $reply $message) (== (fpr:read) $state))))

(= (fpr:renew $held $times)
   (if (== $times 0) $held
     (let $next (fuel:refuel $held 50) (fpr:renew $next (- $times 1)))))

!(let* (($directory (path:dirname (fuel:path)))
        ($_ (fs:make-directories $directory 448))
        ($rows (fuel-ref:states))
        ($failures (filter-atom $rows $row
          (let ($label $state $size $digest) $row (not (fpr:matches? $state $size $digest)))))
        ($_ (if (== $failures ()) True (println! (FUEL_REFERENCE_DIFFERS $failures))))
        ($_ (nt:require ordered-fuel-answers-match-python
              (and (== (size-atom $rows) 12) (== $failures ()))))
        ($_ (fpr:place FuelMissing))
        ($changes (map-atom (fuel-ref:choices) $choice
                   (let ($name $reply $bytes) $choice (fpr:write-matches? $name $reply $bytes))))
        ($_ (nt:require mode-changes-match-python-messages-and-bytes
              (== $changes (True True True True True True))))
        ($backup (path:join (nt:required-env "HOME") "before-refusal"))
        ($_ (fs:rename $directory $backup))
        ($_ (fs:write $directory "occupied"))
        ($_ (nt:require unwritable-choice-returns-one-ordinary-failure
              (== (collapse (fuel:set "carry")) ("fuel-set failed: could not persist"))))
        ($_ (fs:remove $directory))
        ($_ (fs:rename $backup $directory))
        ($_ (fuel:set "accumulate"))
        ($_ (nt:require accumulate-is-unbounded (and (== (fpr:renew 0 10) 500) (== (fuel:ceiling 50) 0))))
        ($_ (fuel:set "carry"))
        ($_ (nt:require the-agent-reads-how-many-steps-are-left
              (== (map-atom (30 " 7 ") $held (fuel:context-view $held)) ("You have 30 steps before you rest." "You have 7 steps before you rest."))))
        ($_ (nt:require capped-carry-hits-its-bound (and (== (fpr:renew 0 4) 200) (== (fpr:renew 0 20) 200))))
        ($_ (fuel:set "decay"))
        ($_ (nt:require decay-approaches-the-same-bound-gradually
              (and (< (fpr:renew 0 4) 200) (and (== (fpr:renew 0 60) 197) (== (fuel:refuel 200 50) 200)))))
        ($_ (fuel:set "unlimited"))
        ($spent (foldl-atom (list:range 0 10000) 50 $held $i (fuel:spend $held)))
        ($_ (nt:require unlimited-turns-do-not-spend (and (== $spent 50) (== (fuel:context-view $spent) ""))))
        ($_ (nt:all-ran 8)))
   (println! UNIT_FUEL_POLICY_REPLAY_OK))
