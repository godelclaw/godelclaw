; Settlement as the Telegram client and the input scope read it, in the
; process's own settings (tests/unit/turn_checkpoint.metta runs it without the
; observed strategy): (SETTLEMENT <batch committed> <already committed> <settled>)
; for the input "101".
!(import! &self ../../src/activity_source_cetta.metta)
!(import! &self ../../src/input_scope_cetta.metta)
!(println! (SETTLEMENT (activity-source:committed "101") (activity-source:already-committed "101") (input-scope:settled "101")))
!(println! SETTLEMENT_GUEST_DONE)
