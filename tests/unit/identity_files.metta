!(import! &self ../native_test_support.metta)
!(import! &self ../../src/identity_files_cetta.metta)
!(import! &self ../../src/goal_bookkeeping_cetta.metta)
!(import! &self ../../src/command_arity.metta)
!(import! &self ../../src/file_io.metta)
!(import! &self (library list))
!(import! &self (library re))

; The agent's instruction files: soul.md, agents.md and metadata.md, with the
; agent's authority over each. The runner sets METTACLAW_PROMPT_PATH,
; METTACLAW_AGENTS_PATH and METTACLAW_METADATA_PATH under this unit's home,
; and METTACLAW_COGNITIVE_HEALTH_PATH for the change records.
(= (it:home) (nt:required-env "HOME"))
(= (it:at $name) (path:join (it:home) $name))
(= (it:section $name $sections)
   (if (== $sections ()) ""
     (let (IdentitySection $n $body) (car-atom $sections)
       (if (== $n $name) $body (it:section $name (cdr-atom $sections))))))
(= (it:default-section $name) (it:section $name (identity:sections (identity:text (identity:path "metadata")))))

; Assert the format that reaches a model, including every field read by
; the mood tracker and the actual declaration passed to the goal parser.
(= (it:goal-intent-form $text)
   (case (re:find-all (re:compile "\\(goal-intent \"[^\"]*\"\\)") $text)
     (((re:matches (LCons $match $_)) (re:group-text $match $text 0))
      ($none ""))))
!(let* (($_ (nt:require metadata-falls-back-to-the-release (== (identity:path "metadata") "identity/default-metadata.md")))
        ($affect (it:default-section "Affect trace"))
        ($intent (it:default-section "Goal intent"))
        ($appraisal (it:default-section "Appraisal"))
        ($_ (nt:require metadata-includes-just-the-applicable-sections
              (and (== (identity:metadata-text True) (str:join "\n\n" ($appraisal $affect $intent)))
                   (== (identity:metadata-text False) (str:join "\n\n" ($appraisal $affect))))))
        ($_ (nt:require units-and-omissions-are-explicit
              (and (nt:contains $affect "[-1,1]") (nt:contains $intent "Unlisted roots remain unrated"))))
        ($_ (nt:require focus-scope-example-shown
              (and (nt:contains $intent "With a goal-focus") (nt:contains $intent "(goal-intent \"@ name~.8 other~.6\")"))))
        ; The examples parse with the runtime's own parsers: the affect trace
        ; as the mood tracker reads a send, the goal intent as the dispatcher
        ; splits a command of the arity it declares.
        ($traces (gk:traces (it:default-section "Affect trace")))
        ($_ (nt:require affect-example-parses
              (case $traces ((((JsonObject $fields)) (and (== (size-atom $fields) 9)
                       (== (map-atom $fields $pair (let (JsonPair $name $_) $pair $name))
                           ("Cn" "C" "Ct" "I" "J" "A" "S" "Co" "Sp")))) ($other False)))))
        ($form (it:goal-intent-form (it:default-section "Goal intent")))
        ($_ (nt:require goal-intent-example-splits
              (== (arity:split-top $form) ("goal-intent" "\"name~.8 other~.6\""))))
        ($_ (nt:require example-preserves-independent-degrees
              (let (goal-intent $spec) (sread $form)
                (nt:contains (gk:sparse-intent (it:at "goals.metta") (JsonObject ()) $spec ("name" "other"))
                             "name~0.8 other~0.6"))))
        ($_ (nt:require goal-intent-arity-is-one
              (== (collapse (match &self (ArityBaseV1 "goal-intent" $lo $hi) ($lo $hi))) ((1 1)))))
        ; Sections: text before the first heading is for people, lines stay as
        ; written, an empty section shows nothing, Goal intent only with roots.
        ($sections (identity:sections "notes\n## A\nx\n<!-- review\n## Hidden\n-->\ny\n\n## Goal intent\nz\n## Empty\n"))
        ($_ (nt:require sections-parse
              (== $sections ((IdentitySection "A" "x\ny") (IdentitySection "Goal intent" "z") (IdentitySection "Empty" "")))))
        ($_ (nt:require appraisal-shows-feedback-and-sparse-levels-on-separate-lines
              (and (nt:contains $appraisal "Δ⟨") (and (nt:contains $appraisal "⟩\nΨ⟨")
                   (nt:contains $appraisal " | Co:.")))))
        ($_ (nt:require goal-intent-only-with-roots
              (and (== (identity:render $sections False) "x\ny") (== (identity:render $sections True) "x\ny\n\nz"))))
        ; The trace is shown on a line of its own, as it is to be written.
        ($_ (nt:require affect-example-stands-on-its-own-line
              (nt:contains (identity:metadata-text False) "\n⋄⟨Cn:.2 C:.9 Ct:.6 I:.8 J:.4 A:.3 S:.7 Co:-.42 Sp:.5⟩\n"))))
   (println! UNIT_IDENTITY_METADATA_OK))

; Authority: the soul and metadata are read-only for the agent and agents.md is
; its own to evolve, unless configured otherwise. The prompt carries the soul,
; agents.md when it says anything, and each file's authority.
!(let* (($soul (it:at "soul.md")) ($agents (it:at "agents.md"))
        ($_ (fs:write $soul "the soul"))
        ($_ (nt:require default-authorities
              (== (map-atom (identity:roles) $role (identity:authority $role)) ("read-only" "invited" "read-only"))))
        ($bare (identity:prompt "S\n"))
        ($_ (nt:require prompt-without-agents (str:starts-with $bare "S\n\n# Your own files\n\n- ")))
        ($_ (fs:write $agents "<!-- reason\nfor another editor -->\n"))
        ($_ (nt:require comment-only-practice-is-absent
              (== (identity:prompt "S<!-- inline -->\n") $bare)))
        ($_ (nt:require comment-spans-and-unfinished-tail
              (== (claw-text:prompt "α\r\n <!-- note -->\r\nβ<!-- x -->γ<!-- open\nmore\n<!-- later -->\nend")
                  "α\r\nβγ<!-- open\nmore\nend")))
        ($_ (nt:require similar-headings-are-ordinary
              (== (identity:practice "## @models\ncommon" "m") "## @models\ncommon")))
        ($scoped "shared\n## @model a/b\nA\n<!-- ## @model a -->\n## @model a\nB\n## Common\nC")
        ($_ (fs:write $agents $scoped))
        ($_ (nt:require exact-model-includes-only-own-section
              (and (str:starts-with (identity:prompt "S" "a/b") "S\n\nshared\nA\n## Common\nC\n\n# Your own files\n\n")
                   (str:starts-with (identity:prompt "S" "a") "S\n\nshared\nB\n## Common\nC\n\n# Your own files\n\n"))))
        ($_ (nt:require model-absent-and-original-file-intact
              (and (== (identity:practice $scoped "") "shared\n## Common\nC")
                   (== (fs:read-text $agents) $scoped))))
        ($_ (nt:require prompt-names-each-authority
              (and (nt:contains $bare "(soul): you can read it; tell whoever set you up what you would change.")
                   (and (nt:contains $bare "(agents): yours to evolve; each change is recorded.")
                        (nt:contains $bare "identity/default-metadata.md (metadata): you can read it")))))
        ($_ (fs:write $agents "A conventions\n"))
        ($_ (nt:require prompt-with-agents (str:starts-with (identity:prompt "S") "S\n\nA conventions\n\n# Your own files\n\n")))
        ; The file tools refuse a read-only file, by any spelling of its path,
        ; and leave it as it was; other files are written as before.
        ($_ (nt:require soul-write-refused (str:starts-with (identity:refusal $soul) "not written: ")))
        ($_ (nt:require soul-refused-by-another-spelling (!= (identity:refusal (it:at "sub/../soul.md")) "")))
        ($_ (nt:require home-spelling-preserves-file-authority
              (and (str:starts-with (write-file "~/soul.md" "new") "not written: ")
                   (and (str:starts-with (append-file "~/soul.md" "more") "not written: ")
                        (and (str:starts-with (edit-file "~/soul.md" "the" "new") "not written: ")
                             (== (read-file "~/soul.md") "the soul"))))))
        ($_ (nt:require metadata-override-refused (!= (identity:refusal (it:at "metadata.md")) "")))
        ($_ (nt:require release-metadata-refused (!= (identity:refusal "identity/default-metadata.md") "")))
        ($_ (nt:require agents-write-allowed (== (identity:refusal $agents) "")))
        ($_ (nt:require other-files-allowed (== (identity:refusal (it:at "notes.txt")) "")))
        ($said (write-file $soul "rewritten"))
        ($_ (nt:require write-file-refuses-the-soul
              (and (str:starts-with $said "not written: ") (== (fs:read-text $soul) "the soul"))))
        ($_ (append-file $agents "learned"))
        ($_ (nt:require append-file-writes-agents (nt:contains (fs:read-text $agents) "learned"))))
   (println! UNIT_IDENTITY_AUTHORITY_OK))

; Changes: the first look sets the baseline; a later change by any route is
; recorded with the lines it removed and added, and the earlier text is kept.
(= (it:records $dir)
   (let $path (path:join $dir "changes.jsonl")
     (if (identity:file? $path) (filter-atom (str:split "\n" (fs:read-text $path)) $line (!= $line "")) ())))
!(let* (($dir (identity:state-dir)) ($agents (it:at "agents.md")) ($soul (it:at "soul.md"))
        ($_ (nt:require state-dir-under-health (str:ends-with $dir "/identity")))
        ($_ (identity:observe))
        ($_ (nt:require first-look-is-a-baseline (== (it:records $dir) ())))
        ($_ (fs:write $agents "A conventions\nlearned\nmore"))
        ($_ (identity:observe))
        ($_ (identity:observe))
        ($records (it:records $dir))
        ($_ (nt:require one-record-per-change (== (size-atom $records) 1)))
        ($record (json-parse (car-atom $records)))
        ($_ (nt:require record-names-file-and-lines
              (and (== (json-object-get $record "file") (JsonString "agents"))
                   (== (json-object-get $record "added") (JsonArray ((JsonString "more")))))))
        ((JsonString $earlier) (json-object-get $record "earlier"))
        ($_ (nt:require earlier-text-kept (nt:contains (fs:read-text $earlier) "learned")))
        ($_ (fs:write $soul "the"))
        ($_ (identity:observe))
        ($second (json-parse (car-atom (cdr-atom (it:records $dir)))))
        ($_ (nt:require removed-lines-recorded
              (and (== (json-object-get $second "file") (JsonString "soul"))
                   (== (json-object-get $second "removed") (JsonArray ((JsonString "the soul"))))))))
   (println! UNIT_IDENTITY_CHANGES_OK))

; Settings, as a fresh process reads them: an authority set in configuration,
; an unknown value falling back, and a metadata.md of one's own.
(= (it:run $env $calls)
   (let* (($home (it:home)) ($program (path:join $home "settings.metta"))
          ($_ (fs:write $program (str:join "" (cons-atom
                (str:join "" ("!(import! &self " (path:join (system:getcwd) "src/identity_files_cetta.metta") ")\n"))
                (map-atom $calls $call (str:join "" ("!(println! (OUT " $call "))\n"))))))))
     (case (proc:run ((system:executable) "--lang" "petta" "--import-mode" "ancestor-walk" $program) (system:getcwd)
                     (list:append (nt:environment $home) $env) 60000 1048576)
       (((proc:exited 0 $out $err) (filter-atom (str:split "\n" $out) $line (str:starts-with $line "(OUT ")))
        ($bad (($bad)))))))
!(let* (($own (it:at "own-metadata.md"))
        ($_ (fs:write $own "notes\n## Affect trace\nmine\n"))
        (($agents $soul $path $text)
          (it:run (("METTACLAW_AGENTS_AUTHORITY" "allowed") ("METTACLAW_SOUL_AUTHORITY" "bogus")
                   ("METTACLAW_METADATA_PATH" $own))
                  ("(identity:authority \"agents\")" "(identity:authority \"soul\")"
                   "(identity:path \"metadata\")" "(identity:metadata-text False)")))
        ($memory (it:at "memory.md"))
        ($people (it:at "people.md"))
        ($_ (fs:write $memory "<!-- editor -->\nλ🙂"))
        ($_ (fs:write $people "postpone"))
        ($_ (nt:require optional-notes-disabled (== (identity:notes) "")))
        ($_ (nt:require whole-note-or-size-only
              (and (== (identity:note $memory 6) (JsonString "λ🙂"))
                   (== (identity:note $memory 5) (JsonObject ((JsonPair "omitted_bytes" (JsonNumber "6"))))))))
        (($snapshot $permission $prefix)
          (it:run (("METTACLAW_MEMORY_NOTES_PATH" $memory) ("METTACLAW_PEOPLE_PATH" $people)
                   ("METTACLAW_PEOPLE_AUTHORITY" "read-only") ("METTACLAW_NOTE_BYTES" "6"))
                  ("(str:sha256 (identity:notes))"
                   "(identity:refusal (identity:path \"people\"))"
                   "(claw-text:contains? (identity:prompt \"S\") \"λ🙂\")")))
        ($expected (str:sha256 (str:join "" ("Your memory notes (they may be out of date):\nλ🙂\n\n"
             "Your notes on people (they may be out of date):\nnot shown here, being 8 bytes long; (read-file " (repr $people) ") shows them."))))
        ($_ (nt:require notes-have-distinct-sources (nt:contains $snapshot $expected)))
        ($_ (nt:require people-authority-observed (nt:contains $permission "which you can read but not change")))
        ($_ (nt:require notes-absent-from-instructions (== (str:lower $prefix) "(out false)")))
        ($_ (nt:require settings-are-read
              (and (and (nt:contains $agents "\"allowed\"") (nt:contains $soul "\"read-only\""))
                   (and (nt:contains $path "own-metadata.md") (nt:contains $text "\"mine\""))))))
   (println! UNIT_IDENTITY_SETTINGS_OK))
