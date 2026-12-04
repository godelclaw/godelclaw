; Unit tests of the Omega port's config (modes/omega/port/src/config.metta).
; omega_port_config_oracle.metta holds what upstream's config.py answered (or
; raised) and logged under CPython 3.12 with PyYAML, per scenario: the tree's
; files, the command line, the OMEGA_* environment, the lines init_config
; logged, and each lookup with its default.
!(import! &self ../omega_port_support.metta)
!(import! &self omega_port_config_oracle.metta)

!(let* (($verdicts (collapse (match &self (OracleConfig $id $files $words $env $init $lookups)
                               (ops:run "tests/unit/omega_port_config_child.metta" $id $files $env))))
        ($expected (size-atom (collapse (match &self (OracleConfig $i2 $f2 $w2 $e2 $n2 $l2) $i2))))
        ($_ (nt:require config-matches-upstream (ops:all-ok $verdicts $expected)))
        ($literals (ops:run "tests/unit/omega_port_config_child.metta" "literals" () ()))
        ($_ (nt:require command-line-literals-match-upstream (ops:all-ok ($literals) 1))))
   (println! "UNIT_OMEGA_PORT_CONFIG_OK"))
