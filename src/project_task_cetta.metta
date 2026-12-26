; Settings for one terminal task. Both loops keep their own model, tools
; and conversation. A task may spend less effort on its next decision.
!(import! &self ./effort_ceiling_cetta.metta)
!(import! &self (library fs))
!(import! &self (library path))
!(import! &self (library system))
!(import! &self (library proc))
!(import! &self ./reactor.metta)

(= (project:effort $level)
   (let $run (system:getenv-or-default "GODELCLAW_RUN_DIR" "")
     (if (== $run "") $level (project:next-effort $run $level))))

(= (project:next-effort $run $level)
   (let $path (path:join $run "next-effort")
     (case (fs:read-text-result $path 64 "replace")
       ((("ok" $text)
         (let* (($_ (fs:remove $path))
                ($hint (str:trim $text))
                ($ceiling (if (== (get-metatype $level) Symbol) (repr $level) $level)))
           (if (and (>= (effort:rank $hint) 0) (< (effort:rank $hint) (effort:rank $ceiling)))
             $hint $level)))
        ($none $level)))))

; The initial check belongs to the launcher. Each later check has a
; committed batch behind it. The next decision waits for this exact result.
(= (project:checked?)
   (and (system:env-nonempty? "GODELCLAW_RUN_DIR") (system:env-nonempty? "GODELCLAW_UNTIL")))
(= (project:after-check $again $end)
   (if (not (project:checked?)) ($again Unchecked)
     (let* (($cwd (system:getenv-or-default "METTACLAW_PROJECT_ROOT" (system:getcwd)))
            ($cmd (system:getenv-or-default "GODELCLAW_UNTIL" ""))
            ($selected (system:getenv-or-default "GODELCLAW_CHECK_LOG" ""))
            ($log (if (== $selected "")
                    (path:join (system:getenv-or-default "GODELCLAW_RUN_DIR" $cwd) "check.log")
                    $selected))
            ($request (proc:request ("bash" "-c" $cmd) $cwd inherit 0 $log $log)))
       (reactor:submit $request (|-> ($reply)
         (case $reply
           (((io:event $_ (proc:finished $_ exited 0 $_ $_)) ($end Verified))
            ((io:event $_ (proc:finished $_ exited $code $_ $_)) ($again $code))
            ($bad ($end (Failed $bad))))))))))
