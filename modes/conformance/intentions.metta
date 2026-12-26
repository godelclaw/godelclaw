; Compare the compiled GSLT with the closed cases printed by Intentions.lean.
!(import! &self ../intent/intent.metta)
!(import! &self ../../src/cli_values_cetta.metta)
!(import! &self ../../tests/native_test_support.metta)
!(let* ((($path) (cli:strings (system:args)))
        ($rules (intent:compile "modes/intent/Plan.module" "Intent"))
        ($cases (str:split "\n" (str:trim (fs:read-text $path)))))
   (map-atom $cases $line
     (let ($in $out) (sread $line)
       (nt:require $in (== (intent:step $rules $in) $out)))))
!(nt:all-ran 253)
!(println! INTENTIONS_AGREE)
