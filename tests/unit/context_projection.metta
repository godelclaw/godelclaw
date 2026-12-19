; The context bundle's projection and layout answer as the Python projector
; they replaced (tests/fixtures/context_projection_reference.json.gz): each
; source admitted as known, absent, unavailable or stale-known, with Python's
; whitespace (29 scalars, and near misses that are not space), clipped by
; characters at its head or tail, its revision the digest of the raw text, an
; epoch change forgetting what was known, one failing source costing only
; itself, and the layout least-changeable first between cache boundaries.
; One source runs through all 781 sequences of up to four outcomes (the
; admission rule of the ContextProjection Lean model); 18 caller cases run
; all fourteen sources through 182 turns. Sources are fixture loaders, so
; this is the projector and layout alone.
!(import! &self ../native_test_support.metta)
!(import! &self ../../src/context_sources_cetta.metta)
!(import! &self ../recorded_context_form.metta)
!(import! &self (library json))
!(import! &self (library math))

(= (cp:get $object $key)
   (case $object
     (((JsonObject $pairs)
       (case (filter-atom $pairs $pair (let (JsonPair $name $_) $pair (== $name $key)))
         ((((JsonPair $_ $value)) $value) ($_ CpAbsent))))
      ($_ CpAbsent))))
(= (cp:items $array) (case $array (((JsonArray $items) $items) ($_ ()))))
(= (cp:digest $text) ((str:byte-slice (str:sha256 $text) 0 16) (str:char-length $text)))
(= (cp:answer $array) (let ($hex $length) (cp:items $array) ($hex $length)))

; A repeated alphabet, by doubling, cut to a length in characters.
(= (cp:repeat $alphabet $count)
   (if (== $count 0) ""
     (let* (($half (cp:repeat $alphabet (math:floor (/ $count 2))))
            ($twice (str:concat $half $half)))
       (if (== (% $count 2) 0) $twice (str:concat $twice $alphabet)))))
(= (cp:materialize $length $alphabet)
   (str:char-slice (cp:repeat $alphabet (+ (math:floor (/ $length (str:char-length $alphabet))) 1)) 0 $length))

; A fixture loader: the step's value for each source, as the native loaders
; answer (a source a step does not name is missing, as None was).
(= (ctx:load (CpFixtureV1 $values) $id)
   (let $value (cp:get $values $id)
     (case $value
       ((CpAbsent ("missing")) (JsonNull ("missing"))
        ($given
          (if (== (cp:get $given "raises") True) ("unavailable")
            (let $text (cp:get $given "text")
              (if (!= $text CpAbsent) ("value" $text)
                ("value" (cp:materialize (cp:get $given "length") (cp:get $given "repeat")))))))))))
(= (cp:reset) (let* (($_ (change-state! &ctx-known ())) ($_ (change-state! &ctx-epoch ""))) True))

(= (cp:step-answers $steps $specs)
   (map-atom $steps $step
     (let* (($epoch (cp:get $step "epoch")) ($_ (ctx:begin-epoch $epoch)))
       (cp:digest (recorded:layout (ctx:project (CpFixtureV1 (cp:get $step "values")) $specs $epoch))))))
(= (cp:case-mismatch $case $specs)
   (let* (($reset (cp:reset))
          ($actual (cp:step-answers (cp:items (cp:get $case "steps")) $specs))
          ($recorded (map-atom (cp:items (cp:get $case "answers")) $row (cp:answer $row))))
     (if (== $actual $recorded) () ((cp:get $case "name")))))

(= (cp:outcome $n)
   (case $n ((0 ("value" "A")) (1 ("value" "B")) (2 ("value" " \t　")) (3 ("missing")) (4 ("unavailable")))))
(= (cp:single-mismatch $entry)
   (let* (($reset (cp:reset))
          ($rendered (map-atom (cp:items (cp:get $entry "sequence")) $n
                       (recorded:line (ctx:observe "replay" 20 False (cp:outcome $n))))))
     (if (== (cp:digest (str:join "\n" $rendered)) (cp:answer (cp:get $entry "answer"))) ()
       ((cp:items (cp:get $entry "sequence"))))))

!(let* (($repo (nt:required-env "TEST_REPOSITORY"))
        ($reference (case (proc:run ("gzip" "-dc" (path:join $repo "tests/fixtures/context_projection_reference.json.gz")) $repo
                            (("PATH" (system:getenv-or-default "PATH" "/usr/bin:/bin"))) 60000 16777216)
                      (((proc:exited 0 $decoded $_) (json:parse $decoded)) ($failed (Failed $failed)))))
        ($specs (map-atom (cp:items (cp:get $reference "specs")) $spec (cp:items $spec)))
        ; The goals are told whole since; they had a limit when this was recorded.
        ($_ (nt:require the-sources-and-their-limits-are-as-recorded
              (== (map-atom (filter-atom $specs $spec (not (== (car-atom $spec) "project-capabilities"))) $spec
                    (if (== $spec ("work-state" 8000 False)) ("work-state" Whole False) $spec)) (ctx:specs))))
        ($singles (cp:items (cp:get $reference "single")))
        ($single-wrong (collapse (let $entry (superpose $singles) (let ($first) (cp:single-mismatch $entry) $first))))
        ($_ (map-atom $single-wrong $sequence (println! (SINGLE-MISMATCH $sequence))))
        ($_ (nt:require one-source-admits-every-sequence-as-the-lean-model-and-python-did
              (and (== $single-wrong ()) (== (size-atom $singles) 781))))
        ($cases (cp:items (cp:get $reference "cases")))
        ($case-wrong (collapse (let $case (superpose $cases) (let ($name) (cp:case-mismatch $case $specs) $name))))
        ($_ (map-atom $case-wrong $name (println! (CASE-MISMATCH $name)))))
   (nt:require every-caller-turn-projects-and-lays-out-as-python-did
     (and (== $case-wrong ()) (== (size-atom $cases) 18))))

; What the agent reads: a name and its text, and a plain word for a source with
; nothing to say and for one that could not be read.
!(nt:require a-source-reads-as-its-name-and-text
   (and (== (ctx:render-one (CtxObservation "pins" "known" "a pin" "sha256:x" "e")) "Your pins:\na pin")
        (and (== (ctx:render-one (CtxObservation "pins" "absent" "" "sha256:x" "e")) "Your pins:\n(none now)")
             (and (== (ctx:render-one (CtxObservation "pins" "unavailable" "" "" "e")) "Your pins:\n(could not be read)")
                  (== (ctx:render-one (CtxObservation "pins" "stale-known" "a pin" "sha256:x" "e"))
                      "Your pins:\n(could not be read now; this was last known)\na pin")))))
; When all of it fails, no source is said to have nothing.
!(nt:require what-failed-as-a-whole-is-unread-not-empty
   (let $unread (stands:paragraphs (ctx:unread))
     (and (== (size-atom $unread) (size-atom (ctx:specs))) (== () (filter-atom $unread $one (not (str:ends-with $one ":\n(could not be read)")))))))

; A source kept as data is said in words.
!(nt:require what-is-kept-as-data-is-said-in-words
   (and (and (== (ctx:words "pins" "PINNED newest 2 of 5; (pins) reads the full retained list\n[12-01 10:00] one | [12-02 10:00] two")
                 "(the newest 2 of 5; (pins) shows them all)\n- [12-01 10:00] one\n- [12-02 10:00] two")
             (== (ctx:words "pins" "PINNED newest 1 of 1; (pins) reads the full retained list\n[12-01 10:00] one") "- [12-01 10:00] one"))
        (and (and (== (ctx:words "development-state" "{\"iter_transformations\":{\"active\":[{\"name\":\"a.metta\",\"sha256\":\"x\"}],\"disabled\":[{\"name\":\"_b.metta\",\"sha256\":\"y\"}]}}")
                      "In use: a.metta\nSwitched off: _b.metta")
                  (== (ctx:words "development-state" "{\"iter_transformations\":{\"error\":\"PermissionError: no\",\"state\":\"error\"}}") "They could not be read: PermissionError: no"))
             (== (ctx:words "active-query-declaration" "[\"x\",\"why λ\"]") "- x\n- why λ"))))

!(nt:require a-failed-bundle-is-unavailable-never-another-route
   (and (== (ctx:safe ()) (ctx:unread))
        (and (== (ctx:safe ("a" "b")) (ctx:unread))
             (== (ctx:safe ((Error x y))) (ctx:unread)))))

;; The epoch a projection is bound to: unmanaged without the observed strategy;
;; with it, the digest of the task, the workspace and the instructions' bytes,
;; as Python made it (the workspace / resolves alike everywhere); and an
;; unreadable instruction file never reuses an epoch.
!(bind! &cp-env (new-state ()))
(= (cp:lookup $rows $name)
   (if (== $rows ()) CpUnset
     (let (($key $value) $rest) (decons-atom $rows) (if (== $key $name) $value (cp:lookup $rest $name)))))
!(match &self (= (system:getenv-or-default $name $default) $body)
   (remove-atom &self (= (system:getenv-or-default $name $default) $body)))
(= (system:getenv-or-default $name $default)
   (let $set (cp:lookup (get-state &cp-env) $name)
     (if (== $set CpUnset) (__cetta_lib_system_getenv_or_default $name $default) $set)))
!(let* (($home (nt:required-env "HOME"))
        ($prompt (path:join $home "soul.md"))
        ($off (let $_ (change-state! &cp-env (("METTACLAW_OBSERVED_STRATEGY" "0"))) (ctx:native-epoch)))
        ($on (change-state! &cp-env (("METTACLAW_OBSERVED_STRATEGY" "1") ("METTACLAW_PROJECT_ROOT" "/") ("METTACLAW_PROMPT_PATH" $prompt))))
        ($empty (let $_ (fs:write $prompt "") (ctx:native-epoch)))
        ($fixture (let $_ (fs:write $prompt "Context fixture instructions\n") (ctx:native-epoch)))
        ($annotated (let $_ (fs:write $prompt "<!-- editorial note -->\nContext fixture instructions\n") (ctx:native-epoch)))
        ($_ (nt:require editorial-change-keeps-context-epoch (== $fixture $annotated)))
        ($unicode (let $_ (fs:write $prompt "λ 🙂\n") (ctx:native-epoch)))
        ($gone (fs:remove $prompt))
        ($first (ctx:native-epoch))
        ($second (ctx:native-epoch))
        ($restored (change-state! &cp-env ())))
   (nt:require the-epoch-binds-task-workspace-and-instruction-bytes-as-python-did
     (and (and (== $off "unmanaged")
               (and (== $empty "sha256:debf36871753a336cce45b3d540bee0fbd11e453b823071d85f9dd373f0955f6")
                    (== $fixture "sha256:08ae70bfe4106bfe32cfc98b314a59395d75654d9c960668cf2eec9e3dd3ed71")))
          (and (== $unicode "sha256:5c4eb0b820b3aa4603d0f03cdbe1151c2feadee28ae1a03db4ea5e2315ed129d")
               (and (!= $first $second) (and (!= $first $empty) (!= $first $fixture)))))))

!(println! UNIT_CONTEXT_PROJECTION_OK)
