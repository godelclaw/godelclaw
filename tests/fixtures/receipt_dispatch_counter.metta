; The noninterference guest for tests/unit/receipt_dispatch.metta: a counting
; command, withheld while cognition is stopped, then admitted once it runs.
; It takes a public tool's name, shell, so its notes are published; nothing
; here imports the real shell. {lifecycle} is the operator latch file.
!(import! &self (library lib_import))
!(import! &self (library fs))
!(import! &self (library str))
!(import! &self (library json))
!(import! &self (library system))
!(import! &self (library path))
!(import! &self (library math))
!(import! &self {root}/src/api_registry.metta)
!(import! &self {root}/src/command_dispatch.metta)
(CommandSpec 1 "replay" "shell" 1 1 "(shell fixture)" "generated harmless counter" "")
!(bind! &rd-effects (new-state 0))
(= (shell $argument)
   (let $_ (change-state! &rd-effects (+ (get-state &rd-effects) 1)) "failure evidence"))
!(fs:write "{lifecycle}" "{\"schema\": 1, \"state\": \"stopped\"}")
!(run-command-batch-once 1 5 (quote ((shell "private-withheld-fixture"))))
!(println! (Effects (get-state &rd-effects)))
!(fs:write "{lifecycle}" "{\"schema\": 1, \"state\": \"running\"}")
!(run-command-batch-once 2 5 (quote ((shell "private-admitted-fixture"))))
!(println! (Effects (get-state &rd-effects)))
