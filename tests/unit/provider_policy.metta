; The provider policy reader, natively. Pure resolutions run in-process
; through the policy probe. Every real load runs in a fresh engine process
; with exactly its environment and files, because a load reads them. Each bag
; must hold one reduced answer: tests/provider_policy_world.metta labels it,
; and refuses duplicates and unreduced terms. The loads, with the answers of
; the offline Python reference where it was consulted, were recorded once in
; tests/fixtures/provider_policy_loads.json. The 13 model cases are
; tests/fixtures/provider_policy_cases.json, or the pinned file
; PROVIDER_POLICY_CASES names. When PROVIDER_POLICY_EVIDENCE names a
; directory, each model case and load appends its observed outcome to
; observations.jsonl there.
!(import! &self ../provider_policy_world.metta)
!(import! &self ../provider_world.metta)

;; ------------------------------------------------------------ pure resolution

(= (ppu:cases)
   (let $named (system:getenv-or-default "PROVIDER_POLICY_CASES" "")
     (if (== $named "") (pkw:json-file "tests/fixtures/provider_policy_cases.json") (json:parse-python (fs:read-text $named)))))
; One observation, appended as a JSON line when evidence is retained.
(= (ppu:observe $pairs)
   (let $directory (system:getenv-or-default "PROVIDER_POLICY_EVIDENCE" "")
     (if (== $directory "") True
       (let* (($line (json:stringify-python-with (JsonObject $pairs) ((sort-keys True))))
              ($path (path:join $directory "observations.jsonl")))
         (fs:append-text $path (str:concat $line "\n"))))))

(= (ppu:value $text) (if (== $text none) ProviderPolicyAbsentV2 (ProviderPolicyValueV2 $text)))
; The bag of resolving CONFIG (JSON text, decoded natively) under MODE with
; the two environment values (text, or none when absent).
(= (ppu:bag $config $mode $profile $delay)
   (let* (($parsed (provider-policy-probe:run (Parse $config)))
          ($decoded (if (== (size-atom $parsed) 1) (car-atom $parsed) (pkw:stop (PpuParseV1 $config) $parsed)))
          ($p (ppu:value $profile)) ($d (ppu:value $delay)))
     (provider-policy-probe:run (Resolve $mode $decoded $p $d))))
(= (ppu:resolves? $config $mode $profile $delay $expected)
   (let* (($bag (ppu:bag $config $mode $profile $delay)) ($label (ppw:label $bag)))
     (if (== $label $expected) True (pkw:stop (PpuResolveV1 $config $mode $profile $delay $expected) $bag))))
; A refusal for REASON, with DETAIL unless DETAIL is any.
(= (ppu:refuses? $config $mode $profile $delay $reason $detail)
   (let* (($bag (ppu:bag $config $mode $profile $delay)) ($label (ppw:label $bag)))
     (if (not (== $label "refused")) (pkw:stop (PpuRefuseV1 $config $reason) $bag)
       (let* (($value (car-atom $bag)) ($why (index-atom $value 1)) ($what (index-atom $value 2)))
         (if (and (== $why $reason) (or (== $detail any) (== $what $detail))) True (pkw:stop (PpuRefuseV1 $config $reason $detail) $bag))))))
(= (ppu:all? $results) (== (unique-atom $results) (True)))
; JSON object fields that may be absent.
(= (ppu:has? $object $key)
   (case $object (((JsonObject $pairs) (ppu:has-pair? $pairs $key)) ($not-object False))))
(= (ppu:has-pair? $pairs $key)
   (if (== $pairs ()) False (case (car-atom $pairs) (((JsonPair $name $value) (if (== $name $key) True (ppu:has-pair? (cdr-atom $pairs) $key)))))))
(= (ppu:get $object $key $default) (if (ppu:has? $object $key) (pkw:field $object $key) $default))

; The 13 supplied model cases.
(= (ppu:model-case $case)
   (let* (($config (ppu:get $case "config" (JsonObject ())))
          ($text (json:stringify-python-with $config ()))
          ($mode (ppu:get $case "mode" "godelclaw"))
          ($profile (ppu:get $case "env_profile" none)) ($delay (ppu:get $case "env_delay" none))
          ($expected (pkw:field $case "expected"))
          ($result (ppu:resolves? $text $mode $profile $delay $expected))
          ($name (ppu:get $case "case" ""))
          ($_ (ppu:observe ((JsonPair "kind" "model-correspondence") (JsonPair "case" $name) (JsonPair "expected" $expected)))))
     $result))
(= (ppu:model-cases)
   (let* (($cases (pkw:items (ppu:cases)))
          ($results (map-atom $cases $case (ppu:model-case $case))))
     (and (== (size-atom $cases) 13) (ppu:all? $results))))

; Six precedence flags: global, environment and mode profiles; global, mode
; and environment cooldowns.
(= (ppu:tuples $n)
   (if (== $n 0) (())
     (let* (($rest (ppu:tuples (- $n 1)))
            ($off (map-atom $rest $tail (cons-atom False $tail))) ($on (map-atom $rest $tail (cons-atom True $tail))))
       (list:append $off $on))))
(= (ppu:matrix-config $flags)
   (let* (($global-p (index-atom $flags 0)) ($mode-p (index-atom $flags 2)) ($global-d (index-atom $flags 3)) ($mode-d (index-atom $flags 4))
          ($top (list:append (if $global-p ("\"profile\": \"upstream\"") ()) (if $global-d ("\"quota_cooldown_seconds\": 11") ())))
          ($inner (list:append (if $mode-p ("\"profile\": \"upstream\"") ()) (if $mode-d ("\"quota_cooldown_seconds\": 7") ())))
          ($inner-text (str:join ", " $inner))
          ($override (str:join "" ("{" $inner-text "}")))
          ($modes (str:join "" ("\"modes\": {\"godelclaw\": " $override "}")))
          ($fields (list:append $top ($modes))))
     (let $body (str:join ", " $fields) (str:join "" ("{" $body "}")))))
(= (ppu:matrix-expected $flags)
   (let* (($global-p (index-atom $flags 0)) ($env-p (index-atom $flags 1)) ($mode-p (index-atom $flags 2))
          ($global-d (index-atom $flags 3)) ($mode-d (index-atom $flags 4)) ($env-d (index-atom $flags 5))
          ($profile (if (or $mode-p (and $global-p (not $env-p))) "upstream" "managed"))
          ($seconds (if $env-d 3 (if $mode-d 7 (if $global-d 11 300))))
          ($ns (repr (* $seconds 1000000000))))
     (str:join "" ($profile ":" $ns))))
(= (ppu:matrix-case $flags)
   (let* (($config (ppu:matrix-config $flags))
          ($profile (if (index-atom $flags 1) "managed" none)) ($delay (if (index-atom $flags 5) "3" none))
          ($expected (ppu:matrix-expected $flags)))
     (ppu:resolves? $config "godelclaw" $profile $delay $expected)))
(= (ppu:default-mode $mode)
   (let $expected (if (or (== $mode "iter") (== $mode "omega")) "upstream:300000000000" "managed:300000000000")
     (ppu:resolves? "{}" $mode none none $expected)))
(= (ppu:precedence)
   (let* (($matrix (map-atom (ppu:tuples 6) $flags (ppu:matrix-case $flags)))
          ($modes (map-atom ("iter" "omega" "godelclaw" "coding" "" "ITER") $mode (ppu:default-mode $mode))))
     (and (and (== (size-atom $matrix) 64) (ppu:all? $matrix)) (ppu:all? $modes))))

; Object shapes are checked even when shadowed; unselected ones are ignored.
(= (ppu:shape-case $bad)
   (let* (($bare (ppu:refuses? $bad "godelclaw" "managed" "3" invalid-object "config"))
          ($modes-text (str:join "" ("{\"modes\": " $bad "}")))
          ($modes (ppu:refuses? $modes-text "godelclaw" "managed" "3" invalid-object "modes"))
          ($selected-text (str:join "" ("{\"modes\": {\"godelclaw\": " $bad "}}")))
          ($selected (ppu:refuses? $selected-text "godelclaw" "managed" "3" invalid-object (ProviderPolicyFieldV2 "modes" "godelclaw")))
          ($ignored-text (str:join "" ("{\"modes\": {\"other\": " $bad "}, \"unknown\": " $bad "}")))
          ($ignored (ppu:resolves? $ignored-text "godelclaw" none none "managed:300000000000")))
     (ppu:all? ($bare $modes $selected $ignored))))
(= (ppu:object-shapes) (ppu:all? (map-atom ("null" "[]" "true" "7" "\"bad\"") $bad (ppu:shape-case $bad))))

; Invalid selected scalars refuse; a higher priority shadows a bad lower one.
(= (ppu:bad-profile $bad)
   (let* (($global (str:join "" ("{\"profile\": " $bad "}")))
          ($mode (str:join "" ("{\"modes\": {\"godelclaw\": {\"profile\": " $bad "}}}")))
          ($a (ppu:refuses? $global "godelclaw" none none invalid-profile "profile"))
          ($b (ppu:resolves? $global "godelclaw" "upstream" none "upstream:300000000000"))
          ($c (ppu:refuses? $mode "godelclaw" "managed" none invalid-profile (ProviderPolicyFieldV2 "modes" "godelclaw" "profile"))))
     (ppu:all? ($a $b $c))))
(= (ppu:bad-cooldown $bad)
   (let* (($global (str:join "" ("{\"quota_cooldown_seconds\": " $bad "}")))
          ($mode (str:join "" ("{\"modes\": {\"godelclaw\": {\"quota_cooldown_seconds\": " $bad "}}}")))
          ($a (ppu:refuses? $global "godelclaw" none none invalid-cooldown any))
          ($b (ppu:resolves? $global "godelclaw" none "2" "managed:2000000000"))
          ($c (ppu:refuses? $mode "godelclaw" none none invalid-cooldown any)))
     (ppu:all? ($a $b $c))))
(= (ppu:valid-delay (PpuDelayV1 $text $seconds))
   (let $ns (repr (* $seconds 1000000000)) (ppu:resolves? "{}" "godelclaw" none $text (str:concat "managed:" $ns))))
(= (ppu:valid-config-cooldown $seconds)
   (let* (($text (repr $seconds)) ($config (str:join "" ("{\"quota_cooldown_seconds\": " $text "}"))) ($ns (repr (* $seconds 1000000000))))
     (ppu:resolves? $config "godelclaw" none none (str:concat "managed:" $ns))))
(= (ppu:invalid-scalars)
   (let* (($profiles (map-atom ("null" "\"\"" "\"MANAGED\"" "\"invalid\"" "0" "false" "[]" "{}") $bad (ppu:bad-profile $bad)))
          ($cooldowns (map-atom ("null" "true" "false" "1.0" "1.5" "\"3\"" "[]" "{}") $bad (ppu:bad-cooldown $bad)))
          ($texts (map-atom ("" " " "+" "-" "1.0" "1e3" "1_000" "1 2" "0x10" "NaN" "--1" "+ 1" "3\x00") $text
                    (ppu:refuses? "{}" "godelclaw" none $text invalid-cooldown "METTACLAW_LLM_QUOTA_COOLDOWN_SECONDS")))
          ($delays (map-atom ((PpuDelayV1 "0" 0) (PpuDelayV1 "-0" 0) (PpuDelayV1 " +0007\t" 7) (PpuDelayV1 "\r\n42\x0b\x0c" 42)
                              (PpuDelayV1 "10000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000"
                                          10000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000))
                     $delay (ppu:valid-delay $delay)))
          ($seconds (map-atom (0 1 9223372036854775808 10000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000)
                      $value (ppu:valid-config-cooldown $value)))
          ($negative-env (ppu:refuses? "{}" "godelclaw" none " -1 " negative-cooldown any))
          ($negative-config (ppu:refuses? "{\"quota_cooldown_seconds\": -1}" "godelclaw" none none negative-cooldown any))
          ($shadowed (ppu:resolves? "{\"profile\": null, \"quota_cooldown_seconds\": null, \"modes\": {\"godelclaw\": {\"profile\": \"upstream\", \"quota_cooldown_seconds\": 4}}}"
                                    "godelclaw" "" "2" "upstream:2000000000")))
     (let* (($p (ppu:all? $profiles)) ($c (ppu:all? $cooldowns)) ($t (ppu:all? $texts)) ($d (ppu:all? $delays)) ($s (ppu:all? $seconds)))
       (ppu:all? ($p $c $t $d $s $negative-env $negative-config $shadowed)))))

;; ------------------------------------------------------------ real loads

!(bind! &ppu-work (new-state none))
(= (ppu:work)
   (let $known (get-state &ppu-work)
     (if (not (== $known none)) $known
       (let* (($directory (path:join (pkw:home) "policy")) ($_ (fs:make-directories $directory 448))
              ($home (path:join $directory "home")) ($_ (fs:make-directories $home 448))
              ($_ (change-state! &ppu-work $directory)))
         $directory))))
!(bind! &ppu-placeholder (new-state (re:compile "\\{work\\}")))
(= (ppu:placed $text) (re:replace-literal (get-state &ppu-placeholder) $text (ppu:work)))
(= (ppu:file $name $content) (let* (($path (path:join (ppu:work) $name)) ($_ (fs:write $path $content))) $path))
(= (ppu:name $prefix $index $suffix) (let $n (repr $index) (str:join "" ($prefix $n $suffix))))
(= (ppu:denied)
   (let* (($path (path:join (ppu:work) "denied.json")) ($env (nt:environment (ppu:work))))
     (if (fs:exists $path) $path
       (let* (($_ (fs:write $path "{}")) ($_ (proc:run ("chmod" "000" $path) "/" $env 10000 4096))) $path))))
(= (ppu:fifo)
   (let* (($path (path:join (ppu:work) "fifo")) ($env (nt:environment (ppu:work))))
     (if (fs:exists $path) $path (let $_ (proc:run ("mkfifo" "-m" "600" $path) "/" $env 10000 4096) $path))))
; A recorded environment value made real for load INDEX.
(= (ppu:real $spec $index)
   (case $spec
     (((JsonObject ((JsonPair $kind $value)))
       (case $kind
         (("text" $value)
          ("policy" (let $name (ppu:name "policy-" $index ".json") (ppu:file $name $value)))
          ("policy-inert" (let* (($content (ppu:placed $value)) ($name (ppu:name "policy-" $index ".json"))) (ppu:file $name $content)))
          ("inert" (ppu:placed $value))
          ("work" (path:join (ppu:work) $value))
          ("metta-bytes" (let* (($bytes (parse $value)) ($name (ppu:name "bytes-" $index ""))) (ppu:file $name $bytes)))
          ("special" (case $value
                       (("missing" (path:join (ppu:work) "nonexistent")) ("directory" (ppu:work)) ("fifo" (ppu:fifo))
                        ("denied" (ppu:denied)) ("denied-child" (path:join (ppu:denied) "child"))
                        ($unknown-special (pkw:stop special $unknown-special)))))
          ($unknown-kind (pkw:stop spec $unknown-kind)))))
      ($odd (pkw:stop spec $odd)))))
(= (ppu:entry $entry $index)
   (let* (($pair (pkw:items $entry)) ($name (index-atom $pair 0)) ($real (ppu:real (index-atom $pair 1) $index))) ($name $real)))
(= (ppu:base-env)
   (let* (($home (path:join (ppu:work) "home"))
          ($config (path:join $home "config")) ($state (path:join $home "state")) ($cache (path:join $home "cache")) ($tmp (ppu:work)))
     (("XDG_CONFIG_HOME" $config) ("XDG_STATE_HOME" $state) ("XDG_CACHE_HOME" $cache) ("TMPDIR" $tmp))))
; One recorded load in a fresh engine process: its outcome, its reason when
; recorded, the reference's agreement, and any sentinel left absent.
(= (ppu:load-case $case $index)
   (let* (($mode (pkw:field $case "mode")) ($expected (pkw:field $case "expected"))
          ($entries (pkw:items (pkw:field $case "env")))
          ($extra (map-atom $entries $entry (ppu:entry $entry $index)))
          ($env (list:append (ppu:base-env) $extra))
          ($mode-text (repr $mode))
          ($expression (str:join "" ("(ppw:outcome (provider-policy-probe:run (Load " $mode-text ")))")))
          ($work (ppu:work)) ($world (PkwWorldV1 $work none none))
          ($label-name (ppu:name "load-" $index ""))
          ($child (pkw:child $world $label-name "tests/provider_policy_world.metta" ($expression) $env))
          ($outcome (case $child (((PkwChildV1 0 ($line)) (parse $line)) ($failed (pkw:stop (PpuLoadV1 $index) $failed)))))
          ($label (index-atom $outcome 1)) ($reason (index-atom $outcome 2))
          ($reason-ok (if (ppu:has? $case "reason") (== (repr $reason) (pkw:field $case "reason")) True))
          ($reference-ok (if (ppu:has? $case "reference")
                           (if (ppu:has? $case "intentional_difference") (not (== (pkw:field $case "reference") $expected))
                             (== (pkw:field $case "reference") $expected))
                           True))
          ($absent-ok (if (ppu:has? $case "absent") (not (fs:exists (path:join (ppu:work) (pkw:field $case "absent")))) True))
          ($observed (repr $outcome))
          ($_ (ppu:observe ((JsonPair "kind" "load") (JsonPair "index" $index) (JsonPair "mode" $mode) (JsonPair "outcome" $observed)))))
     (if (and (and (== $label $expected) $reason-ok) (and $reference-ok $absent-ok)) True (pkw:stop (PpuLoadV1 $index $case) $outcome))))
!(bind! &ppu-loads (new-state none))
(= (ppu:loads)
   (let $known (get-state &ppu-loads)
     (if (not (== $known none)) $known
       (let* (($loads (pkw:items (pkw:field (pkw:json-file "tests/fixtures/provider_policy_loads.json") "loads")))
              ($_ (change-state! &ppu-loads $loads)))
         $loads))))
; Every recorded load of the retired test TEST, numbered from START.
(= (ppu:test-loads $test)
   (let* (($numbered (ppu:numbered (ppu:loads) 0)) ($chosen (filter-atom $numbered $item (ppu:of-test? $item $test))))
     (map-atom $chosen $item (case $item (((PpuNumberedV1 $index $case) (ppu:load-case $case $index)))))))
(= (ppu:numbered $items $index)
   (if (== $items ()) () (let $rest (ppu:numbered (cdr-atom $items) (+ $index 1)) (cons-atom (PpuNumberedV1 $index (car-atom $items)) $rest))))
(= (ppu:of-test? (PpuNumberedV1 $index $case) $test) (== (pkw:field $case "test") $test))
(= (ppu:loads-of $test $count) (let $results (ppu:test-loads $test) (and (== (size-atom $results) $count) (ppu:all? $results))))

(= (ppu:actual-loads) (ppu:loads-of "05" 51))
(= (ppu:file-boundaries) (ppu:loads-of "06" 6))

; Text that looks like code stays text, in the configuration and the
; environment; the pure resolver ignores a hostile environment.
(= (ppu:inert-text)
   (let* (($sentinel (path:join (ppu:work) "not-executed"))
          ($text (str:join "" ("(fs:write \"" $sentinel "\" \"bad\")")))
          ($json (json:stringify-python-with $text ()))
          ($unknown-config (str:join "" ("{\"unknown\": " $json ", \"modes\": {\"unselected\": " $json "}}")))
          ($ignored (ppu:resolves? $unknown-config "godelclaw" none none "managed:300000000000"))
          ($profile-config (str:join "" ("{\"profile\": " $json "}")))
          ($profile (ppu:refuses? $profile-config "godelclaw" none none invalid-profile any))
          ($delay (ppu:refuses? "{}" "godelclaw" none $text invalid-cooldown any))
          ($missing (path:join (ppu:work) "does-not-exist"))
          ($hostile (("METTACLAW_LLM_POLICY_PATH" $missing) ("METTACLAW_LLM_POLICY" "invalid") ("METTACLAW_LLM_QUOTA_COOLDOWN_SECONDS" "-1")))
          ($expression "(ppw:outcome (provider-policy-probe:run (Resolve \"godelclaw\" (JsonObject ()) ProviderPolicyAbsentV2 ProviderPolicyAbsentV2)))")
          ($work (ppu:work)) ($world (PkwWorldV1 $work none none))
          ($child (pkw:child $world "hostile-environment" "tests/provider_policy_world.metta" ($expression) $hostile))
          ($pure (== $child (PkwChildV1 0 ("(PpwOutcomeV1 \"managed:300000000000\" none)"))))
          ($loads (ppu:loads-of "07" 2)))
     (and (and (ppu:all? ($ignored $profile $delay)) $pure) (and $loads (not (fs:exists $sentinel))))))

; The controls fail as they must: a duplicate, an unreduced term and a
; wrong label are not accepted.
(= (ppu:negative-controls)
   (let* (($duplicate (provider-policy-probe:run DuplicateControl))
          ($unreduced (provider-policy-probe:run UnreducedControl))
          ($bag (ppu:bag "{}" "godelclaw" none none)))
     (and (and (== (size-atom $duplicate) 2) (pkw:headed? (ppw:label $duplicate) PpwBadBagV1))
          (and (pkw:headed? (ppw:label $unreduced) PpwBadBagV1) (not (== (ppw:label $bag) "upstream:300000000000"))))))

; Absence is a symbol of the native interface, never a reserved string; JSON
; keeps the last of duplicate keys.
(= (ppu:environment-child $value)
   (let* (($work (ppu:work)) ($world (PkwWorldV1 $work none none))
          ($name (ppu:name "environment-" (str:byte-length $value) ""))
          ($child (pkw:child $world $name "tests/provider_policy_world.metta" ("(provider-policy-probe:run (Environment \"POLICY_TEST_UNSET\"))")
                             (("POLICY_TEST_UNSET" $value)))))
     $child))
(= (ppu:absence)
   (let* (($unset (provider-policy-probe:run (Environment "POLICY_TEST_UNSET")))
          ($empty (ppu:environment-child ""))
          ($reserved (ppu:environment-child "ProviderPolicyAbsentV2"))
          ($loads (ppu:loads-of "09" 2)))
     (and (and (== $unset (ProviderPolicyAbsentV2)) (== $empty (PkwChildV1 0 ("(\"\")"))))
          (and (== $reserved (PkwChildV1 0 ("(\"ProviderPolicyAbsentV2\")"))) $loads))))

(= (ppu:load-matrix) (ppu:loads-of "10" 64))

; A mode that is not text is refused, by resolution and by load.
(= (ppu:mode-refused $mode)
   (let* (($resolved (provider-policy-probe:run (Resolve $mode (JsonObject ()) ProviderPolicyAbsentV2 ProviderPolicyAbsentV2)))
          ($loaded (provider-policy-probe:run (Load $mode)))
          ($refusal ((ProviderPolicyRefusedV2 invalid-mode "mode"))))
     (and (== $resolved $refusal) (== $loaded $refusal))))
(= (ppu:nonstring-modes)
   (let $modes (parse "(iter omega 1 True (Mode \"iter\"))") (ppu:all? (map-atom $modes $mode (ppu:mode-refused $mode)))))

!(nt:require all-thirteen-supplied-model-cases (ppu:model-cases))
!(nt:require the-full-precedence-matrix-and-default-modes (ppu:precedence))
!(nt:require object-shapes-are-checked-even-when-shadowed-and-unselected-ones-ignored (ppu:object-shapes))
!(nt:require invalid-selected-scalars-refuse-and-higher-priorities-shadow-them (ppu:invalid-scalars))
!(nt:require actual-loads-environments-files-and-the-reference-agree (ppu:actual-loads))
!(nt:require file-boundaries-refuse-and-never-block-on-a-non-file (ppu:file-boundaries))
!(nt:require the-pure-resolver-keeps-text-inert-and-ignores-the-environment (ppu:inert-text))
!(nt:require negative-controls-catch-duplicates-unreduced-terms-and-wrong-labels (ppu:negative-controls))
!(nt:require native-absence-is-not-a-reserved-string-and-json-keeps-the-last-key (ppu:absence))
!(nt:require the-load-precedence-matrix-matches-the-offline-reference (ppu:load-matrix))
!(nt:require nonstring-modes-are-explicitly-refused (ppu:nonstring-modes))

!(let $_ (nt:all-ran 11) (println! UNIT_PROVIDER_POLICY_OK))
