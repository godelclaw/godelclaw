; A clean native source selection cannot certify active legacy runtime roles.
!(import! &self ../native_test_support.metta)
!(import! &self ../../src/state_file_cetta.metta)
!(import! &self (library list))
!(import! &self (library re))
(= (as:run $root)
   (proc:run ((system:executable) "--no-results" "--lang" "petta" "--profile" "extended"
                  "--import-mode" "ancestor-walk" (path:join $root "scripts/audit_native_runtime.metta"))
                  $root inherit 120000 1048576))
; The audit of a core at PREFIX: its manifest and its executables.
(= (as:run-core $root $prefix)
   (let $env (cons-atom ("NATIVE_CORE_PREFIX" $prefix) (nt:environment (nt:required-env "HOME")))
     (proc:run ((system:executable) "--no-results" "--lang" "petta" "--profile" "extended"
                    "--import-mode" "ancestor-walk" (path:join $root "scripts/audit_native_runtime.metta"))
                    $root $env 120000 1048576)))
; The fixture's selection: the checkout's files and $extra.
(= (as:select $fixture $selection $files $extra)
   (sf:replace (path:join $fixture "config/runtime-files.json")
     (json:stringify-python (sf:put $selection "files" (JsonArray (list:append $files $extra)))) 384 True))
!(let* (($root (nt:required-env "TEST_REPOSITORY"))
         ($output (nt:exit-ok (as:run $root)))
         ($report (json:parse-python $output))
         ($inventory (sf:native-object (path:join $root "config/native-migration.json")))
         ($remaining (sf:get (sf:get $inventory "current_batch" JsonNull) "remaining_python_services" JsonNull))
         ($_ (nt:require source-selection-still-checked (== (sf:get $report "native_selection_closed" False) True)))
         ($_ (nt:require declared-runtime-roles-remain-visible (== (sf:get $report "remaining_services" JsonNull) $remaining)))
         ($_ (nt:require source-audit-does-not-claim-installed-inspection (== (sf:get $report "installed_runtime_audited" True) False)))
         ($_ (nt:require restored-python-roles-prevent-whole-runtime-closure
              (== (sf:get $report "statically_closed_runtime" True)
                  (case $remaining (((JsonArray $items) (== $items ())) ($missing False))))))
         ; The core under test is a python-disabled agent whose executables are
         ; the bytes its manifest records; an altered or missing one is refused.
         ($core (nt:required-env "NATIVE_TEST_CORE"))
         ($verified (as:run-core $root $core))
         ($_ (nt:require the-core-under-test-is-native-and-its-executables-match-its-manifest
               (case $verified (((proc:exited 0 $out $_) (== (sf:get (json:parse-python $out) "python_disabled_artifact" False) True)) ($bad False)))))
         ($altered (path:join (nt:required-env "HOME") "altered-core")) ($_ (fs:make-directories $altered 448))
         ($_ (fs:write (path:join $altered "build-manifest.json") (fs:read-text (path:join $core "build-manifest.json"))))
         ($_ (nt:exit-ok (proc:run ("ln" "-s" (path:join $core "cetta") (path:join $core "cetta-value-worker") (path:join $core "cetta-space-service") $altered)
                        $root inherit 15000 65536)))
         ($impostor (path:join $altered "cetta-telegram-service"))
         ($_ (fs:write $impostor "#!/bin/sh\nexit 0\n"))
         ($_ (nt:exit-ok (proc:run ("chmod" "755" $impostor) $root inherit 15000 65536)))
         ($_ (nt:require an-altered-core-executable-is-refused
               (case (as:run-core $root $altered)
                 (((proc:exited $code $out $_) (and (!= $code 0) (nt:contains $out "core-executable-differs-from-manifest \"cetta-telegram-service\""))) ($bad False)))))
         ($_ (fs:remove $impostor))
         ($_ (nt:require a-missing-core-executable-is-refused
               (case (as:run-core $root $altered)
                 (((proc:exited $code $out $_) (and (!= $code 0) (nt:contains $out "core-executable-missing \"cetta-telegram-service\""))) ($bad False)))))
         ; A manifest of another schema is not read as this one.
         ($future (path:join (nt:required-env "HOME") "future-core")) ($_ (fs:make-directories $future 448))
         ($_ (fs:write (path:join $future "build-manifest.json")
               (json:stringify-python (sf:put (sf:native-object (path:join $core "build-manifest.json")) "schema" 2))))
         ($_ (nt:exit-ok (proc:run ("ln" "-s" (path:join $core "cetta") (path:join $core "cetta-value-worker") (path:join $core "cetta-space-service")
                                         (path:join $core "cetta-telegram-service") $future) $root inherit 15000 65536)))
         ($_ (nt:require a-core-manifest-of-another-schema-is-refused
               (case (as:run-core $root $future)
                 (((proc:exited $code $out $_) (and (!= $code 0) (nt:contains $out "unsupported-core-manifest"))) ($bad False)))))
         ($fixture (path:join (nt:required-env "HOME") "selection")) ($_ (fs:make-directories $fixture 448))
         ($selection (sf:native-object (path:join $root "config/runtime-files.json")))
         ((JsonArray $files) (sf:get $selection "files" JsonNull))
         ($_ (nt:exit-ok (proc:run (list:append ("cp" "--parents" "--") (list:append $files (cons-atom $fixture ())))
                        $root inherit 15000 1048576)))
         ; Comments and quoted text are neither foreign calls nor imports.
         ($quoted "src/audit_quoted_cetta.metta")
         ($_ (fs:write (path:join $fixture $quoted)
               "; !(import! &self fake.py) (py-call (fake.run))\n!(println! \"(py-call (example.run)) ; example.py\")\n"))
         ($_ (as:select $fixture $selection $files ($quoted)))
         ($_ (nt:require quoted-and-commented-calls-are-not-boundaries
               (case (as:run $fixture) (((proc:exited 0 $out $_) (nt:contains $out "native_selection_closed")) ($bad False)))))
         ($_ (fs:append-text (path:join $fixture $quoted) "!(py-call (real.run \"text ; with a comment character\"))\n"))
         ($_ (nt:require a-real-call-is-found-past-quoted-text
               (case (as:run $fixture)
                 (((proc:exited $code $out $_)
                   (and (!= $code 0) (and (nt:contains $out "foreign-call") (nt:contains $out $quoted)))) ($bad False)))))
         ; A selected Python file ships, so it is refused wherever it is selected.
         ($_ (fs:write (path:join $fixture "service.py") "print('hidden')\n"))
         ($_ (as:select $fixture $selection $files ("service.py")))
         ($_ (nt:require a-python-file-cannot-hide-behind-clean-metta
               (case (as:run $fixture)
                 (((proc:exited $code $out $_)
                   (and (!= $code 0) (and (nt:contains $out "python-selected") (nt:contains $out "service.py")))) ($bad False)))))
         ($canary "src/audit_unassigned_cetta.metta")
         ($_ (fs:write (path:join $fixture $canary) "!(py-call arbitrary-host-procedure)\n"))
         ($_ (fs:append-text (path:join $fixture "src/observatory_cetta.metta") "\n!(import! &self ./audit_unassigned_cetta.metta)\n"))
         ($_ (sf:replace (path:join $fixture "config/runtime-files.json")
                (json:stringify-python (sf:put $selection "files" (JsonArray (list:append $files (cons-atom $canary ()))))) 384 True))
         ($rejected (as:run $fixture))
         ($_ (nt:require foreign-call-in-selected-unassigned-import-is-rejected
               (case $rejected (((proc:exited $code $out $_)
                  (and (!= $code 0) (and (nt:contains $out "foreign-call") (nt:contains $out $canary)))) ($bad False)))))
         ($entry (path:join $fixture "scripts/audit_native_runtime.metta")) ($good (fs:read-text $entry))
         ($mutant (re:replace-literal (re:compile "map-atom [$]inspected [$]file") $good "map-atom $runtime $file"))
         ($_ (nt:require coverage-mutant-was-actually-constructed
              (and (== (get-type $mutant) String) (not (nt:contains $mutant "map-atom $inspected $file")))))
         ($_ (fs:write $entry $mutant))
         ($missed (as:run $fixture))
         ($_ (nt:require old-role-only-coverage-misses-the-foreign-module
              (case $missed (((proc:exited 0 $out $_) (nt:contains $out "native_selection_closed")) ($bad False))))))
   (println! UNIT_AUDIT_SCOPE_OK))
