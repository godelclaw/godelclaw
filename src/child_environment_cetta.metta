; SPDX-License-Identifier: MIT
!(import! &self (library str))
; The service manager gives the agent's own process variables meant for it
; alone: NOTIFY_SOCKET for readiness and main-PID messages, the watchdog pair
; and socket activation. A command the agent runs inherits the agent's
; environment, so a program in it that speaks the notify protocol could tell
; the service manager that another process is the agent's main process (the
; container tool podman does so by default), and when that process exits the
; service manager stops the agent. A command runs without these variables.
(= (child-env:service-variables)
   "NOTIFY_SOCKET WATCHDOG_PID WATCHDOG_USEC LISTEN_PID LISTEN_FDS LISTEN_FDNAMES")
; The command as a shell script that first removes them.
(= (child-env:script $command)
   (str:join "" ("unset " (child-env:service-variables) "; " $command)))
