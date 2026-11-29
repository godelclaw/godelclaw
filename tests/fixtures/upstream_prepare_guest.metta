; The upstream profile in the process's own settings (the units run it without
; the observed strategy): context preparation passes the prompt as given, and a
; command-batch envelope stays the model's own text. Prints (PREPARED <prompt>)
; and (NORMALIZED <response>).
!(import! &self ../../src/state_io.metta)
!(import! &self ../../src/command_batches_cetta.metta)
!(println! (PREPARED (state:prepare-context "upstream context" 32768)))
!(println! (NORMALIZED (command-batches:normalize "((command-batch (pin \"note\")))")))
!(println! UPSTREAM_PREPARE_DONE)
