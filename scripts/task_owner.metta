; A tool can create a process group of its own. Give the terminal task
; one native owner so its checks, tools and their children end together.
!(import! &self (library proc))
!(import! &self (library system))
!(import! &self ../src/cli_values_cetta.metta)
!(case (proc:run (cli:strings (system:args)) ((lifetime owner) (stdout inherit) (stderr inherit)))
   (((proc:result (proc:exited $code) proc:normal $_ $_ $_) (system:exit $code))
    ((proc:result (proc:signaled $signal) $_ $_ $_ $_) (system:exit (+ 128 $signal)))
    ($failure (progn (println! (TASK_PROCESS_FAILED $failure)) (system:exit 1)))))
