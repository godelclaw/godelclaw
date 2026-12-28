; Step a theory with channel, model and journal observations supplied.
; Compile the source directly. This example imports only CeTTa libraries.
!(import! &self (library tcalc_gslt_transform))
!(import! &self (library system))
!(import! &self (library str))
!(import! &self (library path))

(= (example:fail $why)
   (let $_ (println! (IterExampleFailed $why)) (system:exit 1)))
(= (example:show $term)
   (let $parts (map-atom (cdr-atom $term) $arg
                 (if (== (size-atom $arg) 1) (car-atom $arg)
                   (str:join "" ("(" (example:show $arg) ")"))))
     (str:join " " (cons-atom (car-atom $term) $parts))))
(= (example:step $program $term)
   (case (tcalc:step $program "step=one" ($term))
     ((($_ (successor $answer) (stepped (successors 1) (finished true)))
       (let $_ (system:write stdout (str:join "" ((example:show $term) " -> " (example:show $answer) "\n")))
         $answer))
      ($bad (example:fail ($term $bad))))))
; A user task is in progress. A status notice arrives just before the
; twentieth autonomous step. After the rest the channel is quiet.
(= (example:turn $program $nop)
   (let* ((("Prepare" $_ $phase $_) (example:step $program ("Poll" ("Notice") ("Off") ("Focus"))))
          ($_ (example:step $program ("Fold" ("On"))))
          ($_ (example:step $program ("Response" ("Calls"))))
          (("Boundary" $_ $fresh $_) (example:step $program ("Finish" $nop ("On"))))
          ($_ (example:step $program ("Poll" ("Quiet") $fresh $phase))))
     True))
; The same successful nop as above, this time with an independent check.
; The check has failed and the timer expires before another input arrives.
(= (example:loop $program)
   (let* (($_ (example:step $program ("Enter" ("Off"))))
          (("Prepare" $_ $phase $_) (example:step $program ("Poll" ("User") ("On") ("Auto"))))
          ($_ (example:step $program ("Reply" ("Length") ("Off"))))
          ($_ (example:step $program ("Reply" ("Calls") ("Off"))))
          (("Boundary" $pace $fresh $_) (example:step $program ("Batch" ("On") ("Off") ("On"))))
          (("Check" ("Pause" $chat)) (example:step $program ("Saved" $pace $fresh ("Task" ("On")))))
          ($_ (example:step $program ("Wake" ("Off") ("On") $chat)))
          ($_ (example:step $program ("Poll" ("Quiet") $fresh $phase))))
     True))

; One configured backup. After its reply, the owner restarts with a
; reservation and one later call. There is no authority to retry either.
(= (example:protocol $program)
   (let* ((("Primary" $route) (example:step $program ("Open" ("Changed") ("Spare"))))
          (("Backup" $next) (example:step $program ("Receive" $route ("Declined"))))
          ($_ (example:step $program ("Receive" $next ("Answer"))))
          ($_ (example:step $program ("Propose" ("On") ("Object"))))
          (("Record" $_ $tail) (example:step $program ("Resume" ("Reserved") ("More"))))
          (("Record" $_ $end) (example:step $program ("Resume" $tail ("More"))))
          ($_ (example:step $program ("Resume" $end ("End")))))
     True))

(= (example:run $file $theory $demo)
   (let $source (path:join (system:entry-directory) $file)
     (case (gslt:compile-transform $source $theory LNil)
       (((Compiled $rules $_ $program)
         (let $_ (system:write stdout (str:join "" ("(" $theory " " (repr $rules) " rules)\n")))
           ($demo $program)))
        ($bad (example:fail $bad))))))

(= (example:main $args)
   (case $args
     ((() (example:run "Iter.module" "Upstream" (|-> ($p) (example:turn $p ("Off")))))
      ((nop) (example:run "Iter.module" "Upstream" (|-> ($p) (example:turn $p ("On")))))
      ((loop) (example:run "Iter.module" "Loop" example:loop))
      ((protocol) (example:run "Protocol.module" "Protocol" example:protocol))
      ($bad (example:fail "Pass nop, loop, protocol or no argument.")))))
!(case (collapse (catch (example:main (system:args))))
   (((True) True) ($bad (example:fail $bad))))
