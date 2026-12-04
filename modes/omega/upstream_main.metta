; Upstream Omega as an agent's mode: modes/omega/staged is generated (see port/stage.metta).
!(import! &self ./staged/lib_omega.metta)
!(let $ready (mode-host:boot)
   (if (== $ready True) True (mode-host:stop-uncommitted $ready)))
; The loop ends only by an error, which is written and fails the process.
!(let* (($done (collapse (catch (omega)))) ($_ (mode-host:stop-ledger))
        ($_ (system:write stderr (str:join "" ("omega ended: " (diagnostic:text $done 2000) "\n")))))
   (system:exit 1))
