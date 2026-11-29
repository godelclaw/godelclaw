; The SQL value formatter's integer laws, audited in Lean
; (Mettapedia.Machines.NativeScalarText), with every power of ten the model
; lists, from -348 to 347, computed by the actual MeTTa formatter and
; compared exactly. The complete binary64 and C refinement remains open.
!(import! &self ../src/sql_value_cetta.metta)
!(import! &self ./provider_contract.metta)

(= (pcv:programs) ("src/sql_value_cetta.metta" "tests/provider_contract.metta" "tests/check_sql_value_contract.metta"))
(= (pcv:declarations)
   ("required_power_bounds" "scaling_shift_bounds" "normalization_preserves_scaled_value" "conversion_half_step"
    "decimal_lookahead_rounds_half_up" "required_power_values_are_normalized" "power_high_normalized" "conversion_power_normalized"))
; One model line "NUMERIC_POWER power value", computed natively.
(= (pcv:power $line)
   (let $words (str:split-whitespace $line)
     (if (not (== (size-atom $words) 3)) (pct:fail (PcvLineV1 $line))
       (let* (($power (parse (index-atom $words 1))) ($value (parse (index-atom $words 2)))
              ($actual (sql-value:call (PowerHigh $power))))
         (if (== $actual $value) $power (pct:fail (PcvPowerV1 $power $actual $value)))))))
(= (pcv:range $from $to) (if (>= $from $to) () (let $rest (pcv:range (+ $from 1) $to) (cons-atom $from $rest))))

!(let* (($root (pct:root))
        ($lean (pct:required "--lean")) ($model (pct:required "--model"))
        ($programs (pcv:programs))
        ($pins (pct:pins $root $programs))
        ($external (pct:external $lean $model))
        ($names (pcv:declarations))
        ((PctModelV1 $out $declarations)
         (pct:audit-declarations $lean $model "Mettapedia.Machines.NativeScalarText" "ScalarContract.lean" $names ("-DwarningAsError=true")))
        ($lines (pct:lines $out "NUMERIC_POWER "))
        ($powers (map-atom $lines $line (pcv:power $line)))
        ($_ (if (== $powers (pcv:range -348 348)) True (pct:fail model-trace-incomplete)))
        ($_ (pct:unchanged $root $programs $lean $model $pins $external))
        ($count (size-atom $powers)))
   (pct:receipt (JsonObject ((JsonPair "power_values" $count) (JsonPair "audited_declarations" $declarations)
                             (JsonPair "program_sha256" (JsonObject $pins)) (JsonPair "external_sha256" (JsonObject $external))
                             (JsonPair "scope" "checked integer helper and rounding laws and the actual power trace; complete binary64 and C refinement remains open")))))
