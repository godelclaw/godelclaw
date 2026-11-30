; Run the same isolated package and recovery cases as the native unit gate.
!(import! &self ../tests/native_test_support.metta)

!(let* (($root (path:dirname (system:entry-directory)))
        ($engine (nt:required-env "NATIVE_TEST_CORE"))
        ($artifacts (nt:required-env "NATIVE_TEST_ARTIFACTS"))
        ($fixture (path:join $artifacts "console-policy"))
        ($_ (fs:make-directories $fixture 448))
        ($env (cons-atom ("NATIVE_TEST_CORE" $engine)
                (cons-atom ("NATIVE_TEST_ARTIFACTS" $fixture)
                 (cons-atom ("NATIVE_UNIT" "tests/unit/console_release_native.metta") (nt:environment $fixture)))))
        ($run (proc:run ((path:join $engine "cetta") "--no-results" "--lang" "petta" "--profile" "extended"
                        "--import-mode" "ancestor-walk" "scripts/test_units_cetta.metta")
                $root $env 120000 1048576))
        ($output (nt:exit-ok $run))
        ($_ (system:write stdout $output))
        ($_ (nt:require console-release-unit-passed (nt:contains $output "(NATIVE_UNITS_PASSED 1)"))))
   (println! CONSOLE_RELEASE_POLICY_PASSED))
