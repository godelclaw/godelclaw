; The upstream profile in the process's own settings (the units run it without
; the observed strategy): context preparation passes the prompt as given.
; Prints (PREPARED <prompt>).
!(import! &self ../../src/state_io.metta)
!(println! (PREPARED (state:prepare-context "upstream context" 32768)))
!(println! UPSTREAM_PREPARE_DONE)
