; Context preparation in the process's own settings (tests/unit/runtime_context_facts.metta
; runs it without the observed strategy, as the upstream profile runs): (PREPARED <prompt>).
!(import! &self ../../src/state_io.metta)
!(println! (PREPARED (state:prepare-context "upstream context" 32768)))
!(println! UPSTREAM_PREPARE_DONE)
