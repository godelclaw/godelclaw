; Live client processes of the input ledger units: each runs
; tests/support/ledger_turn_client.metta on its numbered operations against
; SOCKET, in DIRECTORY, where its turn files are.
!(import! &self ../native_test_support.metta)
!(import! &self (library list))

(= (lcl:root) (nt:required-env "TEST_REPOSITORY"))
(= (lcl:has? $text $part) (case (str:find $text $part) (((TextNotFound $missing) False) ($found True))))
(= (lcl:stop $label $seen) (let $_ (println! (LCL_STEP_FAILED $label $seen)) (system:exit 1)))
; A started client: its steps are ((N OPERATION) ...); operation 0 starts when
; DIRECTORY/go exists, and each next one when the one before it completed,
; unless FREE is "1": then all start at go, racing the other clients.
(= (lcl:client $name $steps $directory $socket) (lcl:client-mode $name $steps $directory $socket "0"))
(= (lcl:client-mode $name $steps $directory $socket $free)
   (let* (($file (path:join $directory (str:concat $name ".steps")))
          ($_ (fs:write $file (repr $steps)))
          ($home (nt:required-env "HOME")) ($root (lcl:root))
          ($env (list:append (nt:environment $home)
                  (("LEDGER_TURN_STEPS" $file) ("LEDGER_TURN_DIRECTORY" $directory) ("METTACLAW_INPUT_LEDGER_SOCKET" $socket)
                   ("LEDGER_TURN_FREE" $free))))
          ($engine (path:join (nt:required-env "NATIVE_TEST_CORE") "cetta"))
          ($program (path:join $root "tests/support/ledger_turn_client.metta"))
          ($argv ($engine "--lang" "petta" "--profile" "extended" "--import-mode" "ancestor-walk" "--quiet" $program))
          ($options ((cwd $root) (env $env) (lifetime owner))))
     (proc:spawn $argv $options)))
; A client's answers, ((N ANSWER) ...), once it ended by itself.
(= (lcl:answers-of $name $handle)
   (case (proc:await $handle)
     (((proc:result (proc:exited 0) $how $out $err $capture)
       (if (lcl:has? $out "LTC_DONE")
         (let $lines (filter-atom (str:split "\n" $out) $line (str:starts-with $line "(LtcAnswer "))
           (map-atom $lines $line (let* (($answer (parse $line)) ($n (index-atom $answer 1)) ($value (index-atom $answer 2))) ($n $value))))
         (lcl:stop (client-output $name) ($out $err))))
      ($other (lcl:stop (client $name) $other)))))
