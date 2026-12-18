; Context capacity and calibration use the existing persisted policy files.
!(import! &self ./state_ledger.metta)
!(import! &self ./turn_frame_cetta.metta)
!(import! &self ./model_selection_cetta.metta)
!(import! &self ./model_menu_cetta.metta)
!(import! &self ./llm_policy_cetta.metta)
!(import! &self (library math))
(= (budget:model) (model:current ""))
(= (budget:reported $rows $selected) (budget:listed $rows $selected "context"))
(= (budget:reported-output $rows $selected) (budget:listed $rows $selected "output"))
(= (budget:listed $rows $selected $key)
   (if (== $rows ()) JsonNull
     (case (car-atom $rows)
       (((JsonObject $pairs)
         (if (== (sf:get (JsonObject $pairs) "id" JsonNull) $selected)
           (sf:get (JsonObject $pairs) $key JsonNull)
           (budget:listed (cdr-atom $rows) $selected $key)))
        ($other (budget:listed (cdr-atom $rows) $selected $key))))))
; Match the retained policy's truth test before int(value). A missing limit
; differs from a known limit that leaves zero input tokens. Convert once at
; this boundary; invalid nonempty data remains an explicit failure.
(= (budget:integer $value)
   (case (lp:python-int $value)
     (((PythonException $class $detail) (Error turn:context-capacity (PythonException $class $detail)))
      ($integer (if (== (get-type $integer) Number) $integer
                  (Error turn:context-capacity unsupported-window-integer))))))
(= (budget:window $value)
   (if (model:truthy? $value) (budget:integer $value) BudgetUnknownV1))
; The room for a conversation: the model's own window without the answer it may
; give, and no more than the CONFIGURED limit. The limit is a wish for the
; conversation, so the answer does not come off it; where no window is REPORTED
; it stands for the window itself.
(= (budget:capacity $configured $reported $output)
   (let* (($a (budget:window $configured)) ($b (budget:window $reported)))
     (if (turn:failed? $a) $a
       (if (turn:failed? $b) $b
         (if (and (== $a BudgetUnknownV1) (== $b BudgetUnknownV1)) ""
           (let $reserve (budget:integer $output)
             (if (turn:failed? $reserve) $reserve
               (let $room (max 0 (- (if (== $b BudgetUnknownV1) $a $b) $reserve))
                 (if (or (== $a BudgetUnknownV1) (== $b BudgetUnknownV1)) $room (min $a $room))))))))))
(= (turn:context-capacity $output)
   (let* (($model (budget:model))
          ($observations (model:observations))
          ($catalog (model:catalog-kind $model))
          ($listed (budget:reported (model:rows $observations $catalog) $model))
          ($window (sf:get (model:record $observations "model-window") "value" JsonNull))
          ($reported (if (!= $listed JsonNull) $listed
                       (if (== (sf:get $window "id" JsonNull) $model) (sf:get $window "context" JsonNull) JsonNull)))
          ($_ (if (== $listed JsonNull)
                 (model:refresh (if (== $catalog "models") ("model-window") ("models"))) True))
          ($configured (system:getenv-or-default "METTACLAW_CONTEXT_WINDOW_TOKENS" "")))
     (budget:capacity $configured $reported $output)))
; The output tokens a turn may use: the selected model's own maximum, as its
; provider reported it with the model's window or in its catalog, else DEFAULT. At high effort a
; model's thinking alone can pass a smaller default and leave no reply.
(= (turn:output-capacity $default)
   (let* (($model (budget:model)) ($observations (model:observations))
          ($window (sf:get (model:record $observations "model-window") "value" JsonNull))
          ($output (if (== (sf:get $window "id" JsonNull) $model) (sf:get $window "output" JsonNull)
                     (budget:reported-output (model:rows $observations (model:catalog-kind $model)) $model))))
     ; Nested, not (and ...): both arguments of and are evaluated.
     (if (== (get-type $output) Number) (if (> $output 0) $output $default) $default)))
(= (turn:context-input $key) (turn:context-input $key 32768))
(= (turn:context-input $key $tokens)
   (case $key
     (("focus" (turn:focus)) ("trigger" (turn:trigger))
      ("capacity" (turn:context-capacity $tokens)) ("model" (budget:model))
      ($other (Error turn:context-input $other)))))
