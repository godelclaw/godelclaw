; Unit tests of the Omega port's plugin registry (modes/omega/port/src/plugin.metta).
; omega_port_plugin_oracle.metta holds what upstream's plugin.py answered (or
; raised) and logged under CPython 3.12 with PyYAML, per scenario: the tree's
; files, the command line, the file parsePluginConfig read or List for
; listPlugins.  {yaml-error} stands for a YAML error's repr, which holds object
; addresses in Python and libyaml's own words here.
!(import! &self ../omega_port_support.metta)
!(import! &self omega_port_plugin_oracle.metta)

!(let* (($verdicts (collapse (match &self (OraclePlugin $id $files $words $target $answer $logs)
                               (ops:run "tests/unit/omega_port_plugin_child.metta" $id $files ()))))
        ($expected (size-atom (collapse (match &self (OraclePlugin $i2 $f2 $w2 $t2 $a2 $l2) $i2))))
        ($_ (nt:require plugin-lists-match-upstream (ops:all-ok $verdicts $expected)))
        ($loader (ops:run "tests/unit/omega_port_plugin_child.metta" "loader" () ()))
        ($_ (nt:require plugin-loader-runs-a-module-once (ops:all-ok ($loader) 1))))
   (println! "UNIT_OMEGA_PORT_PLUGIN_OK"))
