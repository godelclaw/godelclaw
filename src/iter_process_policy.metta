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

(= (iter-native-render-observations $observations)
   (if (== $observations iter-observations-empty)
       ""
       (string_concat "ITER_PROCESS_OBSERVATIONS "
                      (swrite $observations))))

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
   (RoleContext $messages $text
       (if (== $observations iter-observations-empty) ""
         (str:concat "Your transformations reported:\n" (repr $observations))) () "" ""))
