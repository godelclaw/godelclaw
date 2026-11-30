!(import! &self ../native_test_support.metta)
!(import! &self ../../src/skills_help.metta)
!(import! &self ../../src/undelivered_prose.metta)
!(import! &self ../fixtures/help_arity_reference.metta)

(= (har:arity-table)
   (str:join "\n" (map-atom (arity:rows) $row
     (let (ArityRowV1 $name $lo $hi) $row
       (str:join "\t" ($name (str:number->string $lo) (str:number->string $hi)))))))
(= (har:equation-table)
   (str:join "\n" (map-atom (arity:equation-arities) $row
     (let (ArityEquationV1 $name $counts) $row
       (str:concat $name (str:concat "\t" (str:join "," (map-atom $counts $n (str:number->string $n)))))))))
(= (har:list-repr $text)
   (let $tokens (arity:split-top $text)
     (if (== $tokens arity:not-expression) "None"
       (str:join "" ("[" (str:join ", " (map-atom $tokens $token (help:repr-string $token))) "]")))))

(= (har:query help $text) (help:lookup $text))
(= (har:query verdict $text) (help:verdict $text $text))
(= (har:query split $text) (har:list-repr $text))
(= (har:query argument $command) (help:command-error $command))
(= (har:query bare $text) (prose:bare-command? $text))
(= (har:digest $values)
   (str:sha256 (json:stringify-python-with (JsonArray $values) ((ensure-ascii True)))))
(= (har:one $kind $input)
   (case (collapse (har:query $kind $input))
     ((($answer) $answer) ($wrong HarAmbiguous))))
(= (har:cases $kind $length)
   (case (collapse (match &self (HarReference $kind $inputs $digest) ($inputs $digest)))
     (((($inputs $expected))
       (and (== (size-atom $inputs) $length)
            (== (har:digest (map-atom $inputs $input (har:one $kind $input))) $expected)))
      ($bad False))))

(= (har:page-check)
   (let* (($root (nt:required-env "TEST_REPOSITORY"))
          ($script (path:join $root "scripts/generate_skills_help_pages.metta"))
          ($answer (proc:run ((system:executable) "--no-results" "--lang" "petta" "--profile" "extended"
                         "--import-mode" "ancestor-walk" $script "--check")
                   $root (nt:environment (nt:required-env "HOME")) 10000 65536)))
     (case $answer (((proc:exited 0 "" "") True) ($bad False)))))

(= (har:bare-without-help)
   (let* (($root (nt:required-env "TEST_REPOSITORY")) ($home (nt:required-env "HOME"))
          ($program (path:join $home "bare.metta"))
          ($module (path:join $root "src/undelivered_prose.metta"))
          ($_ (fs:write $program (str:join "" (
                "!(import! &self " $module ")\n"
                "!(println! (BARE (prose:bare-command? \"read-url\") (prose:bare-command? \"unrecognised-fixture\")))\n"))))
          ($answer (proc:run ((system:executable) "--no-results" "--lang" "petta" "--profile" "extended"
                         "--import-mode" "ancestor-walk" $program) $root (nt:environment $home) 10000 65536)))
     (case $answer (((proc:exited 0 $out "") (nt:contains $out "(BARE true false)")) ($bad False)))))
(= (har:targets)
   (let* (($root (nt:required-env "TEST_REPOSITORY"))
          ($files ("lib_mettaclaw.metta" "src/skills.metta" "src/command_dispatch_hooks.metta"
                   "src/undelivered_prose.metta" "src/skills_help.metta" "src/command_arity.metta"
                   "src/skills_help_pages.metta"))
          ($python (re:compile "skills_help\\.py|command_arity\\.py|py-call[^\n]*(?:skills_help|command_arity)"))
          ($bad (filter-atom $files $name
                (let $source (fs:read-text (path:join $root $name)) (re:is-match $python $source))))
          ($dispatcher (fs:read-text (path:join $root "src/command_dispatch_hooks.metta")))
          ($skills (fs:read-text (path:join $root "src/skills.metta"))))
     (and (== $bad ())
       (and (nt:contains $skills "!(import! &self ./src/skills_help.metta)")
         (and (nt:contains $dispatcher "!(import! &self ./src/skills_help.metta)")
              (nt:contains $dispatcher "(help:command-error $command)"))))))

!(let* ((($h $v $a $b $pages $arity) (match &self (HarCounts $h0 $v0 $a0 $b0 $p0 $n0) ($h0 $v0 $a0 $b0 $p0 $n0)))
        ($table (match &self (HarTables $hash) $hash))
        ($_ (nt:require all-help-pages-and-aliases-match (har:cases help $h)))
        ($_ (nt:require all-syntax-verdicts-match (har:cases verdict $v)))
        ($_ (nt:require all-command-splits-match (har:cases split $v)))
        ($_ (nt:require all-command-argument-errors-match (har:cases argument $a)))
        ($_ (nt:require bare-command-detection-matches (har:cases bare $b)))
        ($_ (nt:require catalogue-and-raw-equations-match
              (and (and (== (size-atom (help:page-rows)) $pages) (== (size-atom (arity:rows)) $arity))
                   (== (har:digest ((har:arity-table) (har:equation-table) (help:command-names-text))) $table))))
        ($_ (nt:require canonical-pages-are-well-formed-and-current (har:page-check)))
        ($_ (nt:require bare-command-recognition-needs-only-the-command-catalogue (har:bare-without-help)))
        ($_ (nt:require native-help-is-connected-at-the-dispatch-boundary (har:targets)))
        ($_ (nt:all-ran 9)))
   (println! UNIT_HELP_ARITY_REPLAY_OK))
