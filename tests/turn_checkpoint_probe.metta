!(import! &self (library lib_import))
!(import! &self (library fs))
!(import! &self ./channels/telegram.metta)
!(import! &self ./src/working_state)
!(import! &self ./src/input_scope_cetta.metta)
!(import! &self ./src/turn_frame_cetta.metta)

; No network or model traffic: the prepared frontier and durable checkpoint
; authorize acknowledgement, while a later arrival stays pending.
!(tg:activity-add "" "42" "first input" False "full" "101" False)
!(tg:activity-batch)
; Before any checkpoint the managed ledger has settled nothing: no upstream ack.
!(assert (== (tg:ack-activity-batch) 0))
!(assert (not (fs:exists (tg:ledger))))
!(assert (== (tg:pending-count) 1))
; The turn that presented the batch records its delivery identities, as
; turn:begin does from the input scope, and stages them for its checkpoint.
!(turn:put "inputs" ("101"))
!(assert (== (working:turn-commit-stage 1 1 1) 1))
!(tg:activity-add "" "42" "later input" False "full" "102" False)
!(assert (== (working:save 9 1 "successor feedback" 0 0 0 0) 1))
; The checkpoint settled the input it consumed, and only that one.
!(assert (== (input-scope:settled "101") True))
!(assert (== (input-scope:settled "102") False))
; Reconstructing the client before upstream ack must exclude settled input
; from the next cognitive presentation and retain the later arrival.
!(tg:activity-batch)
!(assert (== (tg:pending-count) 1))
!(assert (== (tg:prepared-count) 1))
!(println! TURN_CHECKPOINT_OK)
