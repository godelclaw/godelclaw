!(import! &self ../native_test_support.metta)
!(import! &self ../../src/utils.metta)
!(import! &self ../../src/open_assemblage.metta)
!(import! &self ../../src/loop_policy.metta)
!(import! &self ../../src/mode_state.metta)

(= (lc:pick $path $name $canonical $alias?)
   (let* (($written (fs:write $path (json:stringify
                    (JsonObject ((JsonPair "mode" $name) (JsonPair "autonomy_paused" True))))))
          ($current (loop-mode:current))
          ($reply (mode:set $name))
          ($saved (json:parse (fs:read-text $path))))
     (and (== $current $canonical)
       (and (== (nt:contains $reply "from alias") $alias?)
         (and (nt:contains $reply "persists across restarts")
              (== $saved (JsonObject ((JsonPair "mode" $canonical)))))))))

!(let* (($mode-path (nt:required-env "METTACLAW_LOOP_MODE_PATH"))
        ($_ (nt:require missing-mode-file-selects-godelclaw (== (mode:process) godelclaw)))
        ($aliases (("default" "godelclaw") ("generic" "godelclaw") ("agent" "godelclaw")
                   ("claw23" "godelclaw") ("iter-coding" "coding")))
        ($results (map-atom $aliases $row
                    (let ($name $canonical) $row (lc:pick $mode-path $name $canonical True))))
        ($_ (nt:require aliases-reopen-and-persist-the-canonical-mode-only
              (== $results (True True True True True))))
        ($names (loop-mode:names))
        ($canonical (map-atom $names $selected (lc:pick $mode-path $selected $selected False)))
        ($_ (nt:require canonical-modes-are-direct-selections
              (and (== $names ("godelclaw" "coding" "iter" "omega"))
                   (== $canonical (True True True True)))))
        ($prior (fs:read-text $mode-path))
        ($rejected (mode:set "unknown"))
        ($_ (nt:require unknown-mode-never-changes-selection
              (and (nt:contains $rejected "mode-set failed")
                   (== (fs:read-text $mode-path) $prior))))
        ($_ (fs:write $mode-path "{\"mode\":\"agent\",\"autonomy_paused\":true}"))
        ($_ (nt:require stale-pause-does-not-suspend-godelclaw
              (== (policy-next-autonomous-ready (mode:process) 0 1 0) 1)))
        ($_ (fs:write $mode-path "{\"mode\":\"iter-coding\"}"))
        ($_ (nt:require coding-alias-has-burst-renewal
              (== (policy-next-autonomous-ready (mode:process) 0 1 0) 1)))
        ($_ (nt:require wait-result-only-reports-timeout
              (== (map-atom ("rested 60s" "woken by operator message") $message
                    (mode:wait-timed-out $message)) (1 0))))
        ($_ (nt:all-ran 7)))
   (println! UNIT_LOOP_CONTROLS_OK))
