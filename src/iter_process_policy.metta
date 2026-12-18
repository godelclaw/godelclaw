;; Transformations are .metta programs.  The host captures their source and
;; gives each one a fresh evaluator child; success replaces the visible request
;; and every other outcome stutters locally.
!(import! &self (library lib_import))
!(import! &self ./src/iter_process_io)
!(import! &self ./src/request_context)

(= (iter-process-visible $system-message $activity-message $advertised)
   (coding-view
     (request:initial-messages $system-message $activity-message)
     (coding-capability-list
       (coding-capability command-batch $advertised)
       coding-capabilities-empty)))

(= (iter-process-prepare-request
      $system-message $activity-message $advertised $run-iter)
   (let $visible
        (iter-process-visible
          $system-message $activity-message $advertised)
        (if (== $run-iter 1)
            (iter-native-run default $visible)
            (iter-native-result $visible iter-observations-empty))))

;; What the agent hears of its transformations: the ones that failed, and so
;; changed nothing.
(= (iter-native-render-observations $observations)
   (str:join "\n" (iter-process-failures $observations)))
(= (iter-process-failures $observations)
   (case $observations
     (((iter-observation-list (iter-observation $name $outcome $detail) $rest)
        (let $others (iter-process-failures $rest)
          (if (== $outcome success) $others
            (cons-atom (str:join "" ("Your transformation " (request:text $name) " failed"
                                     (if (== $detail "") "" (str:join "" (" (" (request:text $detail) ")"))) " and changed nothing."))
                       $others))))
      ($none ()))))

(= (iter-process-request-observations
      (iter-native-result $visible $observations))
   (iter-native-render-observations $observations))

;; The list of commands stands as it was written, unless a transformation made
;; something else of it: then that is what the agent sees.
(= (iter-process-render-request (iter-native-result (coding-view $messages $advertised) $observations))
   (iter-process-roles $messages (iter-process-commands $advertised) $observations))
(= (iter-process-commands $advertised)
   (case $advertised
     (((coding-capability-list (coding-capability command-batch $lines) coding-capabilities-empty)
        (if (== (get-type $lines) String) $lines (repr $advertised)))
      ($changed (repr $changed)))))
(= (iter-process-roles $messages $text $observations)
   (RoleContext $messages $text (iter-native-render-observations $observations) () "" ""))
