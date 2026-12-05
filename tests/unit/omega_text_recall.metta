; A terminal Omega's memory search: a whole phrase, then keywords, never the JSON around a row.
!(import! &self ../native_test_support.metta)
!(import! &self ../../modes/omega/native/history.metta)
!(let* (($root (nt:required-env "METTACLAW_MODE_RUNTIME")) ($_ (fs:make-directories $root 448))
        ($_ (omega-host:remember "Stand-alone memory λ"))
        ($_ (omega-host:remember "The user's favourite colour is teal."))
        ($_ (omega-host:remember "The deployment runs on Fridays."))
        ($_ (nt:require a-whole-phrase-is-found-across-case
              (nt:contains (omega-host:query "STAND-ALONE MEMORY Λ") "Stand-alone memory λ")))
        ($keywords (omega-host:query "user favourite colour color preference teal saved memory"))
        ($_ (nt:require keywords-find-the-line-holding-most-of-them
              (str:starts-with $keywords "{")))
        ($_ (nt:require the-best-line-comes-first
              (nt:contains (car-atom (collapse (str:split "\n" $keywords))) "teal")))
        ($_ (nt:require a-line-without-the-words-is-left-out
              (not (nt:contains $keywords "Fridays"))))
        ($_ (nt:require the-json-around-a-row-is-not-searched
              (== (omega-host:query "time text") "")))
        ($_ (nt:require nothing-found-is-empty (== (omega-host:query "quantum chromodynamics") "")))
        ($_ (nt:all-ran 6)))
   (println! UNIT_OMEGA_TEXT_RECALL_OK))
