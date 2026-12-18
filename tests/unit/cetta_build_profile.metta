!(import! &self ../native_test_support.metta)
!(import! &self ../../scripts/cetta_build_profile.metta)

(= (bpt:refused? $result)
   (case $result (((CettaProfileRefused $_) True) ($other False))))

!(let* (($core (cbp:flags "native-agent" "auto" False JsonNull JsonNull JsonNull))
        ((CettaBuildFlags $flags) $core)
        ($_ (nt:require native-agent-flags-match-the-reference
              (== $flags ("BUILD=core" "ENABLE_HTTP=1" "ENABLE_DURABLE=1" "ENABLE_SQLITE=1"
                 "SQLITE_PROVIDER=system" "ENABLE_MANAGED_SYMBOLS=1" "ENABLE_LIB_PROLOG=0"
                 "ENABLE_JSON_GSLT=1" "ENABLE_SIWC=1" "CETTA_TEST_ISOLATED=1"))))
        ($_ (nt:require native-leaves-chatgpt-sign-in-out
              (== (cbp:flags "native" "auto" False JsonNull JsonNull JsonNull)
                  (CettaBuildFlags (map-atom $flags $flag (if (== $flag "ENABLE_SIWC=1") "ENABLE_SIWC=0" $flag))))))
        ($_ (nt:require native-adds-chatgpt-sign-in-on-request
              (== (cbp:flags "native" "auto" True JsonNull JsonNull JsonNull) $core)))
        ($_ (nt:require native-agent-requires-prolog-disabled
              (bpt:refused? (cbp:flags "native-agent" "1" True "unused" JsonNull JsonNull))))
        ($_ (nt:require python-profile-needs-its-sdk
              (bpt:refused? (cbp:flags "python" "auto" False JsonNull JsonNull JsonNull))))
        ((CettaBuildFlags $sdk) (cbp:flags "python" "1" False "python-config" "-Iinclude" "-Llib -lsqlite3"))
        ($_ (nt:require python-profile-keeps-optional-build-overrides
              (== $sdk ("BUILD=python" "ENABLE_HTTP=1" "ENABLE_DURABLE=1" "ENABLE_SQLITE=1"
                 "SQLITE_PROVIDER=system" "ENABLE_MANAGED_SYMBOLS=1" "ENABLE_LIB_PROLOG=1" "ENABLE_JSON_GSLT=1"
                 "ENABLE_SIWC=0" "CETTA_TEST_ISOLATED=1" "PYTHON_CONFIG=python-config"
                 "SQLITE_CFLAGS=-Iinclude" "SQLITE_LIBS=-Llib -lsqlite3"))))
        ($legacy (JsonObject ((JsonPair "features" (JsonArray $sdk)) (JsonPair "python_prefix" "fixture-prefix")
                             (JsonPair "python_version" "3.12"))))
        ($_ (nt:require legacy-python-build-is-discovered-without-the-new-label
              (== (cbp:manifest-python $legacy) (CettaManifestPython True))))
        ($_ (nt:require embedded-interpreter-version-must-be-the-major-minor-format
              (bpt:refused? (cbp:manifest-python (sf:put $legacy "python_version" "3.12x")))))
        ($native (JsonObject ((JsonPair "features" (JsonArray $flags)) (JsonPair "python_enabled" False)
                             (JsonPair "runtime_profile" "native-agent"))))
        ($_ (nt:require native-manifest-admits-its-exact-features (== (cbp:native $native) CettaNativeProfileOk)))
        ($_ (nt:require native-label-cannot-mask-python-build
              (bpt:refused? (cbp:native (sf:put $native "features" (JsonArray ("BUILD=python")))))))
        ($_ (nt:require native-manifest-cannot-claim-an-interpreter-location
              (bpt:refused? (cbp:native (sf:put $native "python_prefix" "fixture-prefix")))))
        ($_ (nt:require native-label-cannot-omit-siwc
              (bpt:refused? (cbp:native (sf:put $native "features"
                               (JsonArray (filter-atom $flags $flag (!= $flag "ENABLE_SIWC=1"))))))))
        ($_ (nt:require native-manifest-refuses-contradictory-make-flags
              (bpt:refused? (cbp:native (sf:put $native "features" (JsonArray (cons-atom "ENABLE_HTTP=0" $flags)))))))
        ; What build_cetta.sh builds to run the builder is what the builder would
        ; build, so a first installation compiles the engine once.
        ($script (fs:read-text (path:join (nt:required-env "TEST_REPOSITORY") "scripts/build_cetta.sh")))
        ($first (car-atom (str:split "\"" (index-atom (str:split "    flags=\"" $script) 1))))
        ((CettaBuildFlags $needed) (cbp:flags "native" "0" False JsonNull JsonNull JsonNull))
        ($_ (nt:require the-first-pass-builds-the-native-profile (== $first (str:join " " $needed))))
        ($_ (nt:all-ran 14)))
   (println! UNIT_CETTA_BUILD_PROFILE_OK))
