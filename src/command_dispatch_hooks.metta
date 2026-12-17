; Existing host services, kept separate from the shared MeTTa interpreter.
; State/history ports can replace these without a second dispatcher.
!(import! &self ./src/effect_receipts.metta)
!(import! &self ./src/skills_help.metta)
!(import! &self ./src/lifecycle_cetta.metta)
!(import! &self ./src/working_state_cetta.metta)
!(import! &self ./src/shadow_effect_cetta.metta)
; Each command of the broker's batch is recorded as attempted before it runs
; (src/strategy_attempts_cetta.metta).
(= (dispatch:reserve $turn $command) (strategy:reserve $turn $command))
; Commands are withheld while the operator latch does not grant cognition.
; A latch that cannot be read as running withholds them too.
(= (dispatch:stopped)
   (case (catch (lifecycle-native:enabled)) ((1 0) ($other 1))))
(: dispatch:rest-defer (-> String Atom %Undefined%))
(= (dispatch:rest-defer $claim $command)
   (once (working-state:rest-defer $claim $command)))
(= (dispatch:shadow $command)
   (shadow-effect:dispatch $command))
;; Diagnose a bare separator before an extra argument can mask the cause.
;; Otherwise keep arity ahead of argument kinds.
(= (dispatch:argument-error $command)
   (let $hint (cargs:separator-hint $command)
     (if (!= $hint "") (str:join "" ("COMMAND_ERROR: " $hint ". The command was not run."))
          (let $arity (case (api:argument-error $command)
                        (((APINotRegistered $name) (help:command-error $command))
                         ($result $result)))
            (if (== $arity "") (cargs:error $command) $arity)))))
(: dispatch:normalize (-> Atom %Undefined%))
(= (dispatch:normalize $value)
   (case $value
     (((Error (python_error $type $object) $_)
        (format-args "{}: {}" (cons-atom $type (cons-atom (erv:str (erv:cross $object)) ()))))
      ((Error mode-state (PythonException $type $message $_))
        (format-args "{}: {}" (cons-atom $type (cons-atom $message ()))))
      ($other (if (== (get-type $value) String) $value (repr (quote $value)))))))
(= (dispatch:record $turn $status $command $result)
   (catch (effect-receipts:record-command $turn $status $command $result)))
; Fixes the public-sharing epoch before the batch runs; never raises.
(= (dispatch:capture $turn)
   (catch (effect-receipts:capture-public-epoch $turn)))
