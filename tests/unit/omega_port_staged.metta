; modes/omega/staged, the core an agent runs, is what stage.metta makes of the vendored
; upstream now.  Omega staged to run by itself, with its plug-ins, has no call into Python
; left, and each of its calls names a function of the port.
!(import! &self ../native_test_support.metta)
!(import! &self (library str))
!(import! &self (library proc))
!(import! &self (library system))
(= (ops2:run $argv) (proc:run $argv "." inherit 120000 1048576))
(= (ops2:stage $arguments)
   (ops2:run (union-atom ((system:executable) "--lang" "petta" "--profile" "extended" "--import-mode" "ancestor-walk" "--quiet"
                          "modes/omega/port/stage.metta" "modes/omega/port/upstream") $arguments)))
!(let* (($out (str:concat "modes/omega/.staged-" (str:byte-slice (system:uuid4-hex) 0 10)))
        ($staged (ops2:stage ($out "godelclaw")))
        ($compared (ops2:run ("diff" "-r" $out "modes/omega/staged")))
        ($_ (ops2:run ("rm" "-rf" $out)))
        ($_ (nt:require staged-core-is-current
              (case $compared (((proc:exited 0 $same $none) True) ($other (let $_ (println! ($staged $other)) False)))))))
   ok)
; Loading Omega's utility declarations must leave the port's text
; operations active. A fresh message is a run-time symbol, as in the loop.
!(let $run (ops2:run ((system:executable) "--lang" "petta" "--profile" "extended"
                      "--import-mode" "ancestor-walk" "--no-results"
                      "-e" "!(import! &self ./modes/omega/port/src/prolog.metta)"
                      "-e" "!(import! &self ./modes/omega/staged/src/utils.metta)"
                      "-e" "!(let $msg (str:string->symbol \"user: hello\") (println! (== (omega.string-safe $msg) $msg)))"))
   (nt:require staged-text-keeps-a-message
     (case $run (((proc:exited 0 "true\n" $_) True) ($other False)))))
; The names of the calls that grep finds.
(= (ops2:names $arguments)
   (let (proc:exited 0 $found $none) (ops2:run (union-atom ("grep" "-rhoE" "\\(call\\.[A-Za-z0-9_.]+") $arguments)) (str:split "\n" (str:trim $found))))
!(let* (($alone (str:concat "modes/omega/.alone-" (str:byte-slice (system:uuid4-hex) 0 10)))
        ($staged (ops2:stage ($alone)))
        ($left (ops2:run ("grep" "-rnE" "--include=*.metta" "^[^;]*(\\(call\\.([[:space:]]|$)|py-call)" $alone)))
        ($defined (ops2:names ((str:concat $alone "/port/calls.metta"))))
        ($used (ops2:names ("--include=*.metta" "--exclude-dir=port" $alone)))
        ($undefined (subtraction-atom (unique-atom $used) $defined))
        ($_ (ops2:run ("rm" "-rf" $alone)))
        ($_ (nt:require every-called-function-is-there (if (== $undefined ()) True (let $_ (println! $undefined) False))))
        ($_ (nt:require every-call-names-its-function
              (case ($staged $left) ((((proc:exited 0 $said $none) (proc:exited 1 "" "")) True) ($other (let $_ (println! $other) False)))))))
   (println! "UNIT_OMEGA_PORT_STAGED_OK"))
