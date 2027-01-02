;; Named, replaceable additions surrounding the two-equation process core.
;; This file does not decide success or failure and owns no process root.
!(import! &self ./src/native_llm.metta)
!(import! &self ./src/model_commentary_cetta.metta)
!(import! &self ./src/turn_frame_cetta.metta)
!(import! &self ./src/strategy_broker_cetta.metta)
!(import! &self ./src/strategy_attempts_cetta.metta)
!(import! &self ./src/runtime_support_cetta.metta)
!(import! &self ./src/instance_hooks.metta)
!(import! &self ./src/interop_flags_cetta.metta)
;; The native pins context view needs its own libraries, not whichever module
;; happened to load them first. On SWI-PeTTa it is never asked (see below).
!(import! &self ./src/pins_context_cetta.metta)
!(import! &self ./src/context_sources_cetta.metta)

;; action-window:context-views comes from memory.metta's engine switch: the
;; proposal window and touched files computed natively on CeTTa, () on SWI.
;; Views that fail or yield nothing are left to the bundle's own loaders, so
;; they cost those two sources at most, never the bundle.
(= (addition-action-views)
   (let $computed (collapse (catch (action-window:context-views)))
     (if (== $computed ()) ()
       (case (car-atom $computed) (((Error $call $why) ()) ($views $views))))))

;; The pins context view, computed natively. Only exactly (("pins-body" <text>))
;; is accepted: the marker-free body, to which the context bundle's pins source
;; applies the one change marker. A failed
;; read, an unreduced call or any other shape yields no view, so the bundle's
;; pins loader answers exactly as it did before; the view is never invented
;; as empty. The action views above are unaffected either way.
(= (addition-pins-views)
   (addition-pins-views-native))
(= (addition-pins-views-native)
   (let $computed (collapse (catch (pinsctx:context-views)))
     (case $computed
       ((((("pins-body" $text))) (addition-pins-view $text))
        ($other ())))))
(= (addition-pins-view $text)
   (if (== (get-type $text) String) (("pins-body" $text)) ()))
(= (addition-context-views)
   (let* (($action (addition-action-views))
          ($pins (addition-pins-views)))
     (union-atom $action $pins)))
(= (addition-context-sources)
   (let* (($views (addition-context-views))
          ($conversation
            ; With the ledger the conversation itself is read; without it, the
            ; chat's last messages are all there is.
            (if (strategy:enabled?) (tg:route-view)
                (tg:conversation-window-for (tg:conversation-events) (tg:get reply-chat "")))))
     (context-bundle:with-views $views $conversation)))

(= (addition-effect-turn-begin $turn)
   (let* (($_ (addition-reap-work))
          ($backend (system:getenv-or-default "METTACLAW_EFFECT_BACKEND" ""))
          ($state (system:getenv-or-default "METTACLAW_EFFECT_BACKEND_STATE" "")))
     (if (and (== $backend "") (== $state ""))
       (let $_ (tg:set effect-turn (turn:text $turn)) "LIVE_EFFECT_TURN_READY")
       (if (== $backend "tmux-shadow")
         (shadow-effect:begin-turn $turn)
         (Error addition-effect-turn-begin (Forbidden inconsistent-effect-backend-configuration))))))

;; Coding sessions that ended without their report are recorded and their
;; requester told, at the next turn. Coding mode runs on CeTTa only.
(= (addition-reap-work)
   (case (collapse (catch (work:reap)))
     ((() 0) (($value) $value)
      ($invalid (Error coding-reap (Incomplete ambiguous-reap-result))))))

!(import! &self ./src/input_scope_cetta.metta)
(= (addition-strategy-begin $turn $source $message)
   (let* (($_ (turn:put "reply-chat"
            (if (get-state &mail-console-input) "terminal"
              (if (jobs:active?) (watch:reply-chat)
                (if (and (== (commchannel) telegram) (lastMessageIsHuman))
                  (case (tg:get batch-person "") (("" (tg:get reply-chat "")) ("multiple" "") ($chat $chat))) "")))))
          ($_ (turn:put "begin-failure" ""))
          ($receipt
       (if (input-scope:known?)
         (let $ids (input-scope:json) (turn:begin $turn $source $message $ids))
         (turn:begin $turn $source $message))))
     (if (turn:failed? $receipt)
       ; the turn's health names why it could not begin
       (let* (($_ (turn:put "phase" "failed")) ($_ (turn:put "begin-failure" (turn:begin-failure-code $receipt)))) $receipt)
       (let* (($_ (hierarchy:begin $turn $source (turn:view)))
              ($_ (ws:begin (hierarchy:task) $source
                    (if (== $source "operator-event")
                      (tg:get reply-chat "") "")))) $receipt))))

(= (addition-protected-request $request)
   (addition-protected-request $request 32768))

(= (addition-protected-request $request $tokens)
   (let* (($formatted (if (tools:openai? (get-state &tools-model)) $request (request:format $request))) ($context (hierarchy:context))
          ($in-view (stands:matter "The memory you chose to keep in view" $context)))
     (state:prepare-context (request:append $formatted $in-view) $tokens)))

(= (addition-prepare-request
      $selected $legacy $system $activity $advertised)
   (coding-prepare-request
     $selected $legacy $system $activity $advertised))

(= (turn:after-model-call $response) $response)
(= (addition-model-call $model $tokens $reasoning $request $wake)
   (let $call (addition-model-call-start $model $tokens $reasoning $request $wake)
     (case $call
       (((NativePendingV1 $_ $_ $_) (turn:after-model-call (llm:finish-now $call)))
        ($ready $ready)))))
(= (addition-model-call-start $model $tokens $reasoning $request $wake)
   (let $begun (health:begin-turn)
     (case $request
       (((ContextPreparationFailed $reason) (health:paced (turn:preparation-failed $reason)))
        ($ready
          (if (== (turn:capture $ready $wake) 1)
              (let $sent (llm:open-command $model $tokens $reasoning $ready)
                (case $sent
                  (((NativePendingV1 $_ $_ $_) $sent)
                   ($terminal (turn:after-model-call $terminal)))))
              (let* (($recorded (health:fail (turn:begin-failure-reason) 0)) ($failed (health:turn-failed))) "()")))))))

(= (addition-request-observation $request)
   (case $request
     (((ContextPreparationFailed $reason) (println! (CONTEXT_PREPARATION_FAILED: $reason)))
      ($ready (println! (CHARS_SENT: (string_length $ready) sha256 (str:sha256 $ready)))))))

(= (addition-read-answer $raw) (tools:read $raw))
(= (addition-read-response $response)
   (model-response-read $response))
(= (addition-command-sequence $parsed)
   (model-response-commands $parsed))

; An admitted batch is open, under the broker's ticket, while its commands
; run (src/strategy_attempts_cetta.metta).
(= (addition-effect-broker $turn $limit $commands)
   (let* (($broker-turn (strategy:broker-turn $turn))
          ($begun (addition-effect-turn-begin $broker-turn)))
     (if (turn:failed? $begun) $begun
       (let* (($effective (strategy:batch-limit $limit (quote $commands)))
              ($decision (turn:broker-begin $broker-turn (quote $commands) $effective)))
         (if (turn:failed? $decision) $decision
           (let ($admitted $ticket) $decision
             (if (== $admitted 1)
               (let* (($opened (strategy:open-batch $broker-turn $ticket))
                      ($records (run-command-batch-once $broker-turn $effective (quote $commands)))
                      ($reported (turn:broker-end $broker-turn (quote $records)))
                      ($closed (strategy:close-batch)))
                 (if (turn:failed? $reported) $reported $records))
               ((COMMAND_BATCH_WITHHELD: (turn:broker-feedback))))))))))

(= (addition-command-errors $turn)
   (command-batch-errors (strategy:broker-turn $turn)))
