!(import! &self (library lib_prolog))
!(import! &self ../../src/iter_host_cetta.metta)
; A parked controller returns to the scheduler. Its ledger stays alive
; until the mode exits or the controller reports a startup error.
!(case (catch (ih:start))
    (((Error $where $why) (mode-host:stop-uncommitted (Error $where $why)))
     ($started $started)))
