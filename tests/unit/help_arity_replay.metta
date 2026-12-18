!(import! &self ../native_test_support.metta)
!(import! &self ../../src/skills_help.metta)
!(import! &self ../../src/undelivered_prose.metta)
!(import! &self ../fixtures/help_arity_reference.metta)

; A page's words may change freely: an answer is compared with its page named.
(= (har:page-named $answer $rows)
   (if (== $rows ()) $answer
     (let (HelpPageV1 $name $text) (car-atom $rows)
       (har:page-named (if (== $text "") $answer (claw-text:replace $answer $text (str:join "" ("<page " $name ">")))) (cdr-atom $rows)))))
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
     ((($answer) (if (== (get-type $answer) String) (har:page-named $answer (help:page-rows)) $answer)) ($wrong HarAmbiguous))))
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

; Every page opens with how to write the command; two commands are written
; like another and share its page, and one is no longer needed.
(= (har:pages-open-with-usage)
   (== (filter-atom (help:page-rows) $row (let (HelpPageV1 $name $text) $row
       (not (or (== $text "") (or (str:starts-with $text "usage: (") (== $name "task-resolve")))))) ()))

!(let* ((($h $v $a $b) (match &self (HarCounts $h0 $v0 $a0 $b0) ($h0 $v0 $a0 $b0)))
        ($_ (nt:require all-help-pages-and-aliases-match (har:cases help $h)))
        ($_ (nt:require all-syntax-verdicts-match (har:cases verdict $v)))
        ($_ (nt:require all-command-splits-match (har:cases split $v)))
        ($_ (nt:require all-command-argument-errors-match (har:cases argument $a)))
        ($_ (nt:require bare-command-detection-matches (har:cases bare $b)))
        ($_ (nt:require every-page-opens-with-its-usage (har:pages-open-with-usage)))
        ($_ (nt:require canonical-pages-are-well-formed-and-current (har:page-check)))
        ($_ (nt:require bare-command-recognition-needs-only-the-command-catalogue (har:bare-without-help)))
        ($_ (nt:require native-help-is-connected-at-the-dispatch-boundary (har:targets)))
        ($_ (nt:all-ran 9)))
   (println! UNIT_HELP_ARITY_REPLAY_OK))
