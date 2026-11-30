; Native RetryWake compilation, exact artifacts and evaluator behavior. The
; Python compiler/generator and checked-in artifacts remain the reference.
!(import! &self ../native_test_support.metta)
!(import! &self ../../scripts/retry_wake_compiler.metta)
!(import! &self ../../verification/RetryWakeModel.metta)
!(import! &self (library list))

(= (rwt:root) (nt:required-env "TEST_REPOSITORY"))
(= (rwt:home) (nt:required-env "HOME"))
(= (rwt:engine) (path:join (nt:required-env "NATIVE_TEST_CORE") "cetta"))
(= (rwt:source) (fs:read-text (path:join (rwt:root) "verification/RetryWake.module")))
(= (rwt:replace $text $old $new) (str:join $new (str:split $old $text)))
(= (rwt:occurrences $needle $text) (- (size-atom (str:split $needle $text)) 1))
(= (rwt:single-read-source? $text)
   (and (== (rwt:occurrences "(fs:read-text-result $path 0 \"raw\")" $text) 1)
     (and (== (rwt:occurrences "(module:read-text $reader \"retry-wake\" $raw)" $text) 1)
       (and (== (rwt:occurrences "(str:sha256 $raw)" $text) 1)
         (and (== (rwt:occurrences "module:read-file" $text) 0)
             (== (rwt:occurrences "fs:sha256-file" $text) 0))))))
(= (rwt:module $name $text)
   (let $path (path:join (rwt:home) (str:concat $name ".module"))
     (let $_ (fs:write $path $text) $path)))
(= (rwt:refused? $value)
   (case $value (((RetryWakeRefusedV1 $reason) True) ($other False))))
(= (rwt:symbol $name) (str:string->symbol (rwc:short $name)))

(= (rwt:transition-ids $rows)
   (map-atom $rows $row
     (let (RetryWakeTransitionV1 $request $call $result $id) $row $id)))
(= (rwt:transition-result $request $call $rows)
   (if (== $rows ()) "missing"
     (let (RetryWakeTransitionV1 $r $c $result $id) (car-atom $rows)
       (if (and (== $r $request) (== $c $call)) $result
         (rwt:transition-result $request $call (cdr-atom $rows))))))
(= (rwt:transition-id $request $call $rows)
   (if (== $rows ()) "missing"
     (let (RetryWakeTransitionV1 $r $c $result $id) (car-atom $rows)
       (if (and (== $r $request) (== $c $call)) $id
         (rwt:transition-id $request $call (cdr-atom $rows))))))
(= (rwt:classifier-value $state $rows)
   (if (== $rows ()) missing
     (let (RetryWakeClassifierV1 $present $value) (car-atom $rows)
       (if (== $state $present) $value
         (rwt:classifier-value $state (cdr-atom $rows))))))

(= (rwt:transitions-execute? $rows)
   (if (== $rows ()) True
     (let (RetryWakeTransitionV1 $request $call $result $id) (car-atom $rows)
       (and (== (collapse (gc:reconcile (rwt:symbol $request) (rwt:symbol $call)))
                ((rwt:symbol $result)))
            (rwt:transitions-execute? (cdr-atom $rows))))))
(= (rwt:active-execute? $rows)
   (if (== $rows ()) True
     (let (RetryWakeClassifierV1 $state $value) (car-atom $rows)
       (and (== (gc:active (rwt:symbol $state)) (if $value active inactive))
            (rwt:active-execute? (cdr-atom $rows))))))
(= (rwt:terminal-execute? $rows)
   (if (== $rows ()) True
     (let (RetryWakeClassifierV1 $state $value) (car-atom $rows)
       (and (== (gc:terminal (rwt:symbol $state)) (if $value terminal pending))
            (rwt:terminal-execute? (cdr-atom $rows))))))

; A disposable repository for the actual native entrypoint. Artifacts start
; as sentinels when $artifacts is False, so generation proves that it writes.
(= (rwt:repository $name $revision $artifacts)
   (let* (($repo (path:join (rwt:home) $name))
          ($_ (fs:make-directories (path:join $repo "scripts") 448))
          ($_ (fs:make-directories (path:join $repo "verification") 448))
          ($_ (fs:write (path:join $repo "CETTA_REF") (str:concat $revision "\n")))
          ($_ (map-atom ("scripts/retry_wake_compiler.metta" "scripts/generate_retry_wake.metta"
                         "verification/RetryWake.module") $relative
                (fs:write (path:join $repo $relative)
                          (fs:read-text (path:join (rwt:root) $relative)))))
          ($_ (if $artifacts True
                (progn
                  (fs:write (path:join $repo "verification/RetryWakeModel.metta") "model sentinel\n")
                  (fs:write (path:join $repo "verification/RetryWake.model.json") "json sentinel\n")
                  True)))
          ($_ (if $artifacts
                (map-atom ("verification/RetryWakeModel.metta" "verification/RetryWake.model.json") $relative
                  (fs:write (path:join $repo $relative)
                            (fs:read-text (path:join (rwt:root) $relative)))) True)))
     $repo))
(= (rwt:generate-with $engine $repo $args)
   (proc:run
     (list:append ($engine "--lang" "petta" "--profile" "extended"
                   "--import-mode" "ancestor-walk" "--quiet"
                   (path:join $repo "scripts/generate_retry_wake.metta")) $args)
     $repo (nt:environment (rwt:home)) 30000 1048576))
(= (rwt:generate $repo $args) (rwt:generate-with (rwt:engine) $repo $args))
(= (rwt:exit? $status $run)
   (case $run (((proc:exited $actual $stdout $stderr) (== $actual $status)) ($other False))))
(= (rwt:stdout $run)
   (case $run (((proc:exited $status $stdout $stderr) $stdout) ($other ""))))
(= (rwt:stderr $run)
   (case $run (((proc:exited $status $stdout $stderr) $stderr) ($other ""))))

!(let* (($source (rwt:source))
        ($compiler-source (fs:read-text (path:join (rwt:root) "scripts/retry_wake_compiler.metta")))
        ($module (path:join (rwt:root) "verification/RetryWake.module"))
        ($model (rwc:read-module $module))
        ((RetryWakeModelV1 $digest $requests $calls $transitions $active $terminal) $model)
        ($_ (nt:require compiler-parses-and-hashes-one-raw-snapshot
              (rwt:single-read-source? $compiler-source)))
        ($second-read-fallback
          (rwt:replace
            (rwt:replace $compiler-source
              "(module:read-text $reader \"retry-wake\" $raw)"
              "(module:read-file $reader \"retry-wake\" $path)")
            "(str:sha256 $raw)" "(fs:sha256-file $path)"))
        ($_ (nt:require second-read-fallback-negative-control-is-rejected
              (and (!= $second-read-fallback $compiler-source)
                (and (== (rwt:occurrences "module:read-file" $second-read-fallback) 1)
                  (and (== (rwt:occurrences "fs:sha256-file" $second-read-fallback) 1)
                       (not (rwt:single-read-source? $second-read-fallback)))))))
        ($_ (nt:require model-has-exact-vocabularies-and-counts
              (and (== $requests (rwc:requests))
                (and (== $calls (rwc:calls))
                  (and (== (size-atom $transitions) 24)
                  (and (== (size-atom $active) 6) (== (size-atom $terminal) 4)))))))
        ($_ (nt:require originating-rule-ids-are-retained
              (== (rwt:transition-ids $transitions)
                ("PendingAbsent" "PendingClaimed" "PendingSubmitted" "PendingCompleted" "PendingFailed" "PendingUncertain"
                 "CompletedAbsent" "CompletedClaimed" "CompletedSubmitted" "CompletedCompleted" "CompletedFailed" "CompletedUncertain"
                 "FailedAbsent" "FailedClaimed" "FailedSubmitted" "FailedCompleted" "FailedFailed" "FailedUncertain"
                 "UnknownAbsent" "UnknownClaimed" "UnknownSubmitted" "UnknownCompleted" "UnknownFailed" "UnknownUncertain"))))
        ($_ (nt:require all-generated-transitions-execute (rwt:transitions-execute? $transitions)))
        ($_ (nt:require all-generated-classifiers-execute
              (and (rwt:active-execute? $active) (rwt:terminal-execute? $terminal))))
        ($_ (nt:require failed-submitted-is-uncertain-not-submitted
              (and (== (gc:decide failed submitted) (GcModelDecisionV2 failed submitted uncertain))
                   (!= (gc:reconcile failed submitted) submitted))))
        ($_ (nt:require metta-artifact-matches-python-reference-byte-for-byte
              (nt:equal (rwc:model-metta $model)
                        (fs:read-text (path:join (rwt:root) "verification/RetryWakeModel.metta")))))
        ($_ (nt:require json-artifact-matches-python-reference-byte-for-byte
              (nt:equal (rwc:model-json $model)
                        (fs:read-text (path:join (rwt:root) "verification/RetryWake.model.json")))))
        ($_ (nt:require native-artifact-scope-is-exactly-two-files
              (== (map-atom (rwc:artifacts $model) $artifact (car-atom $artifact))
                  ("verification/RetryWakeModel.metta" "verification/RetryWake.model.json"))))
        ($_ (nt:require unknown-call-is-inapplicable
              (== (gc:decide failed unmodelled) (GcModelInapplicableV2 failed unmodelled))))
        ($_ (nt:require unknown-request-is-inapplicable
              (== (gc:decide unmodelled absent) (GcModelInapplicableV2 unmodelled absent))))
        ($_ (nt:require unknown-call-has-no-catch-all-transition
              (== (collapse (gc:reconcile failed unmodelled)) ())))

        ($duplicate-transition
          (rwt:module "duplicate-transition"
            (rwt:replace $source "    Rewrites {"
              (str:join "" ("    Rewrites {\n"
                "      Duplicate:\n"
                "        (Reconcile (RequestFailed) (CallSubmitted)) ~> (CallSubmitted);")))))
        ($_ (nt:require duplicate-transition-is-refused
              (rwt:refused? (rwc:read-module $duplicate-transition))))
        ($missing-transition
          (rwt:module "missing-transition"
            (rwt:replace $source
              "      FailedSubmitted:\n        (Reconcile (RequestFailed) (CallSubmitted)) ~> (CallUncertain);\n" "")))
        ($_ (nt:require missing-transition-is-refused
              (rwt:refused? (rwc:read-module $missing-transition))))
        ($duplicate-classifier
          (rwt:module "duplicate-classifier"
            (rwt:replace $source "      ActiveAbsent:\n"
              (str:join "" ("      DuplicateActive:\n"
                            "        (IsActive (CallAbsent)) ~> (FlagTrue);\n"
                            "      ActiveAbsent:\n")))))
        ($_ (nt:require duplicate-classifier-is-refused
              (rwt:refused? (rwc:read-module $duplicate-classifier))))
        ($missing-classifier
          (rwt:module "missing-classifier"
            (rwt:replace $source
              "      TerminalUnknown:\n        (IsTerminal (RequestUnknown)) ~> (FlagTrue);\n" "")))
        ($_ (nt:require missing-classifier-is-refused
              (rwt:refused? (rwc:read-module $missing-classifier))))
        ($reordered-constructors
          (rwt:module "reordered-constructors"
            (rwt:replace $source
              (str:join "" ("      RequestPending . RequestState ::= \"request-pending\";\n"
                            "      RequestCompleted . RequestState ::= \"request-completed\";"))
              (str:join "" ("      RequestCompleted . RequestState ::= \"request-completed\";\n"
                            "      RequestPending . RequestState ::= \"request-pending\";")))))
        ($_ (nt:require constructor-reordering-is-refused
              (rwt:refused? (rwc:read-module $reordered-constructors))))
        ($wrong-signature
          (rwt:module "wrong-signature"
            (rwt:replace $source "      IsActive . Flag ::= \"is-active\" \"(\" CallState \")\";"
                                 "      IsActive . Flag ::= \"is-active\" \"(\" RequestState \")\";")))
        ($_ (nt:require wrong-operation-signature-is-refused
              (rwt:refused? (rwc:read-module $wrong-signature))))
        ($malformed (rwt:module "malformed" "this is not a module\n"))
        ($_ (nt:require malformed-module-is-refused
              (rwt:refused? (rwc:read-module $malformed))))
        ($_ (nt:require missing-module-is-refused
              (rwt:refused? (rwc:read-module (path:join (rwt:home) "absent.module")))))
        ($_ (nt:require origin-comparison-rejects-a-different-rule
              (and (rwc:origins-match? (LCons (Tag ignored right) LNil) (LCons right LNil))
                   (not (rwc:origins-match? (LCons (Tag ignored wrong) LNil) (LCons right LNil))))))
        ($_ (nt:require premise-bearing-rule-is-refused
              (rwt:refused?
                (rwc:add-rule (RetryWakeRulesV1 () () ())
                  (RewriteRule "Premised" LNil (LCons premise LNil)
                    (PApp "Reconcile" (LCons (PApp "RequestPending" LNil)
                                      (LCons (PApp "CallAbsent" LNil) LNil)))
                    (PApp "CallAbsent" LNil))))))

        ($renamed-origin
          (rwc:read-module
            (rwt:module "renamed-origin" (rwt:replace $source "FailedSubmitted:" "FailedSubmittedRenamed:"))))
        ((RetryWakeModelV1 $renamed-digest $renamed-requests $renamed-calls
                           $renamed-transitions $renamed-active $renamed-terminal) $renamed-origin)
        ($_ (nt:require changed-origin-id-is-read-not-replaced
              (and (== (rwt:transition-id "RequestFailed" "CallSubmitted" $renamed-transitions)
                       "FailedSubmittedRenamed")
                   (!= (rwt:transition-id "RequestFailed" "CallSubmitted" $renamed-transitions)
                       "FailedSubmitted"))))
        ($changed-transition
          (rwc:read-module
            (rwt:module "changed-transition"
              (rwt:replace $source
                "(Reconcile (RequestFailed) (CallSubmitted)) ~> (CallUncertain);"
                "(Reconcile (RequestFailed) (CallSubmitted)) ~> (CallSubmitted);"))))
        ((RetryWakeModelV1 $changed-digest $changed-requests $changed-calls
                           $changed-transitions $changed-active $changed-terminal) $changed-transition)
        ($_ (nt:require changed-transition-is-read-and-changes-artifact
              (and (== (rwt:transition-result "RequestFailed" "CallSubmitted" $changed-transitions) "CallSubmitted")
                   (not (== (rwc:model-metta $changed-transition) (rwc:model-metta $model))))))
        ($changed-classifier
          (rwc:read-module
            (rwt:module "changed-classifier"
              (rwt:replace $source "(IsActive (CallClaimed)) ~> (FlagTrue);"
                                   "(IsActive (CallClaimed)) ~> (FlagFalse);"))))
        ((RetryWakeModelV1 $classifier-digest $classifier-requests $classifier-calls
                           $classifier-transitions $classifier-active $classifier-terminal) $changed-classifier)
        ($_ (nt:require changed-classifier-is-read-and-changes-artifact
              (and (== (rwt:classifier-value "CallClaimed" $classifier-active) False)
                   (not (== (rwc:model-json $changed-classifier) (rwc:model-json $model))))))
        ($whitespace-path (rwt:module "whitespace" (str:concat $source "\n")))
        ($whitespace (rwc:read-module $whitespace-path))
        ((RetryWakeModelV1 $whitespace-digest $whitespace-requests $whitespace-calls
                           $whitespace-transitions $whitespace-active $whitespace-terminal) $whitespace)
        ($_ (nt:require digest-covers-exact-source-bytes
              (and (== $whitespace-digest (str:sha256 (str:concat $source "\n")))
                (and (!= $whitespace-digest $digest)
                  (and (not (== (rwc:model-metta $whitespace) (rwc:model-metta $model)))
                       (not (== (rwc:model-json $whitespace) (rwc:model-json $model))))))))

        ($revision (str:trim (fs:read-text (path:join (rwt:root) "CETTA_REF"))))
        ($repo (rwt:repository "checked" $revision True))
        ($checked (rwt:generate $repo ("--check")))
        ($_ (nt:require native-entrypoint-checks-exact-artifacts
              (and (rwt:exit? 0 $checked)
                (and (nt:contains (rwt:stdout $checked) "\"transitions\": 24")
                     (nt:contains (rwt:stdout $checked) "\"checked\": true")))))
        ($stale-text (str:concat (fs:read-text (path:join $repo "verification/RetryWakeModel.metta")) "; stale\n"))
        ($_ (fs:write (path:join $repo "verification/RetryWakeModel.metta") $stale-text))
        ($stale (rwt:generate $repo ("--check")))
        ($_ (nt:require stale-check-fails-without-writing
              (and (rwt:exit? 1 $stale)
                (and (nt:contains (rwt:stderr $stale) "verification/RetryWakeModel.metta is stale")
                     (== (fs:read-text (path:join $repo "verification/RetryWakeModel.metta")) $stale-text)))))
        ($bad-args (rwt:generate $repo ("--chek")))
        ($_ (nt:require entrypoint-refuses-unknown-arguments
              (and (rwt:exit? 2 $bad-args) (nt:contains (rwt:stderr $bad-args) "usage:"))))
        ($wrong-pin (rwt:repository "wrong-pin" "0000000000000000000000000000000000000000" True))
        ($wrong-pin-run (rwt:generate $wrong-pin ("--check")))
        ($_ (nt:require entrypoint-refuses-an-engine-not-selected-by-cetta-ref
              (and (rwt:exit? 2 $wrong-pin-run)
                   (nt:contains (rwt:stderr $wrong-pin-run) "not the bundle CETTA_REF selects"))))
        ($altered-core (path:join (rwt:home) "altered-digest-core"))
        ($_ (fs:make-directories $altered-core 448))
        ($altered-engine (path:join $altered-core "cetta"))
        ($_ (nt:exit-ok (proc:run ("cp" (rwt:engine) $altered-engine) (rwt:root)
                                  (nt:environment (rwt:home)) 30000 65536)))
        ($_ (nt:exit-ok (proc:run ("ln" "-s" (path:join (path:dirname (rwt:engine)) "lib")
                                               (path:join $altered-core "lib"))
                                  (rwt:root) (nt:environment (rwt:home)) 30000 65536)))
        ((fs:hashed-v1 $engine-digest $engine-info) (fs:sha256-file (rwt:engine)))
        ($_ (fs:write (path:join $altered-core "build-manifest.json")
              (rwt:replace (fs:read-text (path:join (path:dirname (rwt:engine)) "build-manifest.json"))
                           $engine-digest "0000000000000000000000000000000000000000000000000000000000000000")))
        ($wrong-digest-repo (rwt:repository "wrong-digest" $revision True))
        ($wrong-digest-run (rwt:generate-with $altered-engine $wrong-digest-repo ("--check")))
        ($_ (nt:require entrypoint-refuses-an-engine-that-does-not-match-its-manifest
              (and (rwt:exit? 2 $wrong-digest-run)
                   (nt:contains (rwt:stderr $wrong-digest-run) "does not match its manifest"))))
        ($written-repo (rwt:repository "written" $revision False))
        ($written (rwt:generate $written-repo ()))
        ($_ (nt:require native-entrypoint-writes-both-reference-artifacts
              (and (rwt:exit? 0 $written)
                (and (nt:contains (rwt:stdout $written) "\"checked\": false")
                  (and (and (== (fs:read-text (path:join $written-repo "verification/RetryWakeModel.metta"))
                                (fs:read-text (path:join (rwt:root) "verification/RetryWakeModel.metta")))
                            (== (fs:read-text (path:join $written-repo "verification/RetryWake.model.json"))
                                (fs:read-text (path:join (rwt:root) "verification/RetryWake.model.json"))))
                       (not (fs:exists (path:join $written-repo "src/retry_wake_model.py"))))))))
        ($failed-repo (rwt:repository "write-failure" $revision False))
        ($_ (fs:remove (path:join $failed-repo "verification/RetryWakeModel.metta")))
        ($_ (fs:make-directories (path:join $failed-repo "verification/RetryWakeModel.metta") 448))
        ($failed-write (rwt:generate $failed-repo ()))
        ($_ (nt:require entrypoint-reports-write-failure-without-writing-later-artifact
              (and (rwt:exit? 2 $failed-write)
                (and (nt:contains (rwt:stderr $failed-write) "could not write verification/RetryWakeModel.metta")
                     (== (fs:read-text (path:join $failed-repo "verification/RetryWake.model.json"))
                         "json sentinel\n"))))))
   (println! UNIT_RETRY_WAKE_COMPILER_OK))
