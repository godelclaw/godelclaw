!(import! &self (library lib_prolog))
!(import! &self ./core.metta)
; A parked controller returns to the scheduler. Its ledger stays alive
; until the mode exits or the controller reports a startup error.
!(case (catch (iter:start))
    (((Error $where $why) (mode-host:stop-uncommitted (Error $where $why)))
     ($started $started)))
