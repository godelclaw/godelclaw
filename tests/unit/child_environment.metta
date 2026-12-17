; The engine keeps the service manager's notification socket to itself: a
; command the agent runs does not inherit NOTIFY_SOCKET, so no program it
; starts can speak for the service. The runner sets NOTIFY_SOCKET for this
; unit, as a service manager does for the agent, at a path where nothing
; listens.
!(import! &self ../native_test_support.metta)
!(import! &self ../../src/shell_io_cetta.metta)
!(let* (($_ (nt:require the-engine-was-given-a-socket
              (case (system:notify "STATUS=unit") (((system:os-error $code $why) True) ($other False)))))
        ($_ (nt:require the-engine-took-it-from-its-environment
              (== (system:getenv-or-default "NOTIFY_SOCKET" "unset") "unset")))
        ($_ (nt:require a-shell-command-does-not-see-it
              (== (shell "printf %s \"${NOTIFY_SOCKET-unset}\"" 30) "unset")))
        ($_ (nt:require other-variables-are-kept
              (== (shell "printf %s \"$HOME\"" 30) (nt:required-env "HOME")))))
   (println! UNIT_CHILD_ENVIRONMENT_OK))
