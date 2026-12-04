; Unit tests of the Omega port's file access policy (modes/omega/port/src/policy.metta).
; omega_port_policy_oracle.metta holds what upstream's policy.py answered under
; CPython 3.12 with PyYAML and py_landlock 0.1.1, per scenario: the tree's files,
; the kernel's Landlock ABI, the path argument, each function's answer and log
; lines, and the Landlock plan; and what each file operation answered once a real
; policy was enforced.
!(import! &self ../omega_port_support.metta)
!(import! &self omega_port_policy_oracle.metta)

!(import! &self ../../modes/omega/port/src/policy.metta)
(= (opy:kernel-error $op $errno $class $text)
   (let $got (policy.landlock-error (fs:failed fs:os-error $op "" (system:errno-value $errno) 0 "a message"))
     (if (== ((py.exc-class $got) (py.exc-text $got)) ($class $text)) ok ($op $errno $got))))
(= (opy:child) "tests/unit/omega_port_policy_child.metta")
!(let* (($verdicts (collapse (match &self (OraclePolicy $id $files $abi $argument $applied $allowed $plan)
                               (ops:run (opy:child) $id $files ()))))
        ($_ (nt:require policies-match-upstream (ops:all-ok $verdicts 54)))
        ($errors (collapse (match &self (OracleKernelError $op $errno $class $text) (opy:kernel-error $op $errno $class $text))))
        ($_ (nt:require kernel-errors-match-py-landlock (ops:all-ok $errors 60)))
        ($enforced (collapse (match &self (OracleEnforced $files $operations)
                               (if (== (car-atom (fs:landlock-abi)) LandlockAbiV1) (ops:run (opy:child) "enforced" $files ()) ok))))
        ($_ (nt:require enforced-as-upstream (ops:all-ok $enforced 1))))
   (println! "UNIT_OMEGA_PORT_POLICY_OK"))
