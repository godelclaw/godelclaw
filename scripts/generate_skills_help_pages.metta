; Format the canonical native help data. A page has a name and literal
; text. Reading the file here does not execute its contents.
!(import! &self ../src/state_file_cetta.metta)
!(import! &self (library re))

!(bind! &hpg-row (new-state
  (re:compile "\\A\\(HelpPageV1\\s+(\"(?:\\\\.|[^\"\\\\])*\")\\s+(\"(?:\\\\.|[^\"\\\\])*\")\\)\\z")))

(= (hpg:literal $text) (json:stringify-python-with $text ((ensure-ascii False))))
(= (hpg:page $line)
   (case (re:captures (get-state &hpg-row) $line)
     ((re:no-match (HelpPagesInvalid "expected a literal HelpPageV1 row"))
      ($match
       (let* (($name (json:parse-python (re:group-text $match $line 1)))
              ($body (json:parse-python (re:group-text $match $line 2))))
         (if (and (== (get-type $name) String) (== (get-type $body) String))
           (HelpPageText $name (str:join "" ("(HelpPageV1 " (hpg:literal $name) " " (hpg:literal $body) ")")))
           (HelpPagesInvalid "invalid help page text")))))))
(= (hpg:row? $row) (case $row (((HelpPageText $_ $_) True) ($other False))))
(= (hpg:normalize $input)
   (let* (($lines (map-atom (str:split "\n" $input) $line (str:strip-python $line)))
          ($facts (filter-atom $lines $text (and (!= $text "") (not (str:starts-with $text ";")))))
          ($rows (map-atom $facts $fact (hpg:page $fact))))
     (if (or (== $rows ()) (!= (filter-atom $rows $row (not (hpg:row? $row))) ()))
       (HelpPagesInvalid "no pages or malformed help data")
       (let* (($names (map-atom $rows $row (let (HelpPageText $name $_) $row $name)))
              ($bodies (map-atom $rows $item (let (HelpPageText $_ $text) $item $text))))
         (if (!= (size-atom (unique-atom $names)) (size-atom $names))
           (HelpPagesInvalid "duplicate help page name")
           (HelpPagesReady (str:join "" (
             "; Canonical native help pages. Format with scripts/generate_skills_help_pages.metta.\n"
             "; Literal data only: lookup and progressive disclosure live in skills_help.metta.\n"
             (str:join "\n" (sort-strings $bodies)) "\n"))))))))
(= (hpg:finish $path $input $check (HelpPagesReady $normalized))
   (if $check
     (if (== $normalized $input) 0
       (let $_ (system:write stderr "src/skills_help_pages.metta needs formatting\n") 1))
     (case (fs:metadata $path no-follow-permissions)
       (((fs:info regular $_ $_ (fs:permissions $mode))
         (if (== (sf:replace $path $normalized $mode True) True) 0
           (let $_ (system:write stderr "could not write help pages\n") 1)))
        ($bad (let $_ (system:write stderr "help page source is not a regular file\n") 1))))))
(= (hpg:finish $_ $_ $_ (HelpPagesInvalid $reason))
   (let $_ (system:write stderr (str:concat $reason "\n")) 1))
(= (hpg:run $check)
   (let $path (path:join (path:dirname (system:entry-directory)) "src/skills_help_pages.metta")
     (case (fs:read-text-result $path 0 "raw")
       ((("ok" $text) (hpg:finish $path $text $check (hpg:normalize $text)))
        ($bad (let $_ (system:write stderr "could not read help pages\n") 1))))))

!(system:exit
   (case (system:args)
     ((() (hpg:run False))
      (("--check") (hpg:run True))
      ((--check) (hpg:run True))
      ($other (let $_ (system:write stdout "generate_skills_help_pages [--check]\n")
               (if (or (== $other ("--help")) (== $other (--help))) 0 2))))))
