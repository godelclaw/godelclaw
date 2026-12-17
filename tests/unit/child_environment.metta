; A command the agent runs does not inherit the variables the service manager
; meant for the agent's own process. The runner sets NOTIFY_SOCKET and
; WATCHDOG_PID for this unit, as a service manager does for the agent.
!(import! &self ../native_test_support.metta)
!(import! &self ../../src/shell_io_cetta.metta)
!(let* (($_ (nt:require the-parent-has-the-service-variables
              (and (!= (system:getenv-or-default "NOTIFY_SOCKET" "") "")
                   (!= (system:getenv-or-default "WATCHDOG_PID" "") ""))))
        ($counted (shell "env | grep -c -E '^(NOTIFY_SOCKET|WATCHDOG_PID|WATCHDOG_USEC|LISTEN_PID|LISTEN_FDS|LISTEN_FDNAMES)=' || true" 30))
        ($_ (nt:require a-shell-command-sees-none-of-them (== (str:trim $counted) "0")))
        ($home (shell "printf %s \"$HOME\"" 30))
        ($_ (nt:require other-variables-are-kept (== $home (nt:required-env "HOME"))))
        ($status (shell "exit 3" 30))
        ($_ (nt:require exit-status-is-the-command-s (str:starts-with $status "SHELL_ERROR exit 3"))))
   (println! UNIT_CHILD_ENVIRONMENT_OK))
