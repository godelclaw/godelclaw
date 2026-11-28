; The receipts of transformation authoring, as the agent's skills get them:
; a write installs exactly the bytes given and names the revision before it
; and the one the next capture will see; a replacement binds the prior bytes
; and the new; a source that does not parse is installed all the same and
; reported as failing; disabling and enabling move the next capture away and
; back; the listing names active and disabled entries and the revision; a name
; is one plain .metta entry, nothing else (no path, no hidden entry); direct
; authoring files no promotion proposal; and a directory sync that cannot be
; confirmed after the rename still reports the installed effect.
!(import! &self ../native_test_support.metta)
!(import! &self ../../src/turn_frame_cetta.metta)
!(import! &self ../../src/effect_receipt_values_cetta.metta)
!(import! &self ../../src/iter_authoring_cetta.metta)
!(import! &self (library json))

!(bind! &iar-env (new-state ()))
(= (iar:lookup $rows $name)
   (if (== $rows ()) IarUnset
     (let (($key $value) $rest) (decons-atom $rows) (if (== $key $name) $value (iar:lookup $rest $name)))))
!(match &self (= (system:getenv-or-default $name $default) $body)
   (remove-atom &self (= (system:getenv-or-default $name $default) $body)))
(= (system:getenv-or-default $name $default)
   (let $set (iar:lookup (get-state &iar-env) $name)
     (if (== $set IarUnset) (__cetta_lib_system_getenv_or_default $name $default) $set)))

; A fresh case: its own transformation directory and proposal store.
(= (iar:case $home $name)
   (let* (($root (path:join $home $name)) ($made (fs:make-directories $root 448))
          ($set (change-state! &iar-env (("METTACLAW_ITER_PROCESS_DIR" (path:join $root "transformations"))
                                          ("METTACLAW_SELFMOD_PROPOSAL_STORE" (path:join $root "proposals"))))))
     $root))
(= (iar:dir $root) (path:join $root "transformations"))
(= (iar:source $value)
   (str:join "" ("(= (iter-transform\n      (coding-view $messages $advertised))\n   (success\n     (coding-view\n"
                 "       (coding-message-append-one\n         $messages (coding-message user " $value "))\n       $advertised)))\n")))
(= (iar:receipt $text) (json:parse $text))
(= (iar:field $receipt $key) (sf:get $receipt $key IarMissing))
(= (iar:revision $root) (case (author:snapshot (iar:dir $root)) (((AuthorSnapshotV1 $_ $revision) $revision) ($bad $bad))))
(= (iar:names $rows) (case $rows (((JsonArray $items) (map-atom $items $row (sf:get $row "name" ""))) ($other $other))))

!(let* (($home (nt:required-env "HOME"))
        ($root (iar:case $home "write"))
        ($before (iar:revision $root))
        ($source (iar:source "next"))
        ($receipt (iar:receipt (author:run "write" "10_value.metta" $source)))
        ($after (iar:revision $root)))
   (nt:require a-write-installs-the-exact-bytes-for-the-next-capture
     (and (and (== (iar:field $receipt "state") "installed") (== (iar:field $receipt "syntax") "pass"))
          (and (and (== (iar:field $receipt "before_revision") $before) (== (iar:field $receipt "activation_revision") $after))
               (and (and (!= $before $after) (== (iar:field $receipt "sha256") (str:sha256 $source)))
                    (== (fs:read-text (path:join (iar:dir $root) "10_value.metta")) $source))))))

!(let* (($home (nt:required-env "HOME"))
        ($root (iar:case $home "replace"))
        ($old (iar:source "old")) ($new (iar:source "new"))
        ($first (author:run "write" "10_value.metta" $old))
        ($receipt (iar:receipt (author:run "write" "10_value.metta" $new))))
   (nt:require a-replacement-binds-the-prior-and-the-new-bytes
     (and (and (== (iar:field $receipt "prior_sha256") (str:sha256 $old)) (== (iar:field $receipt "sha256") (str:sha256 $new)))
          (== (fs:read-text (path:join (iar:dir $root) "10_value.metta")) $new))))

!(let* (($home (nt:required-env "HOME"))
        ($root (iar:case $home "syntax"))
        ($receipt (iar:receipt (author:run "write" "10_broken.metta" "(= broken\n"))))
   (nt:require a-source-that-does-not-parse-is-installed-and-reported
     (and (and (== (iar:field $receipt "state") "installed") (== (iar:field $receipt "syntax") "fail"))
          (and (!= (iar:field $receipt "syntax_error") "") (fs:exists (path:join (iar:dir $root) "10_broken.metta"))))))

!(let* (($home (nt:required-env "HOME"))
        ($root (iar:case $home "toggle"))
        ($written (author:run "write" "10_value.metta" (iar:source "active")))
        ($active (iar:revision $root))
        ($disabled (iar:receipt (author:run "disable" "10_value.metta" "")))
        ($off (iar:revision $root))
        ($enabled (iar:receipt (author:run "enable" "10_value.metta" "")))
        ($on (iar:revision $root)))
   (nt:require disabling-and-enabling-move-the-next-capture-away-and-back
     (and (and (== (iar:field $disabled "state") "disabled") (!= $active $off))
          (and (== (iar:field $enabled "state") "enabled") (== $on $active)))))

!(let* (($home (nt:required-env "HOME"))
        ($root (iar:case $home "listing"))
        ($a (author:run "write" "10_active.metta" (iar:source "active")))
        ($b (author:run "write" "20_disabled.metta" (iar:source "off")))
        ($c (author:run "disable" "20_disabled.metta" ""))
        ($listing (iar:receipt (author:list))))
   (nt:require the-listing-names-active-and-disabled-entries-and-the-revision
     (and (and (== (iar:field $listing "state") "observed") (== (iar:names (iar:field $listing "active")) ("10_active.metta")))
          (and (== (iar:names (iar:field $listing "disabled")) ("_20_disabled.metta"))
               (== (iar:field $listing "revision") (iar:revision $root))))))

!(let* (($home (nt:required-env "HOME"))
        ($root (iar:case $home "names"))
        ($states (map-atom ("../escape.metta" "/tmp/escape.metta" "_hidden.metta" "plain" "") $name
                   (iar:field (iar:receipt (author:run "write" $name (iar:source "x"))) "state"))))
   (nt:require a-name-is-one-plain-metta-entry
     (and (== $states ("error" "error" "error" "error" "error")) (not (fs:exists (path:join $root "escape.metta"))))))

!(let* (($home (nt:required-env "HOME"))
        ($root (iar:case $home "proposal"))
        ($receipt (iar:receipt (author:run "write" "10_direct.metta" (iar:source "x")))))
   (nt:require direct-authoring-files-no-promotion-proposal
     (and (== (iar:field $receipt "state") "installed")
          (and (not (fs:exists (path:join $root "proposals"))) (== (iar:field $receipt "promotion") IarMissing)))))

; The directory sync after the rename fails: the effect stands, unconfirmed.
!(let* (($home (nt:required-env "HOME"))
        ($root (iar:case $home "sync"))
        ($saved (collapse (match &self (= (sf:sync-directory $dir) $body) ($dir $body))))
        ($removed (map-atom $saved $pair (let ($dir $body) $pair (remove-atom &self (= (sf:sync-directory $dir) $body)))))
        ($added (add-atom &self (= (sf:sync-directory $dir) (Error sf:sync-directory "unsupported"))))
        ($source (iar:source "durability-unconfirmed"))
        ($receipt (iar:receipt (author:run "write" "10_value.metta" $source)))
        ($dropped (remove-atom &self (= (sf:sync-directory $dir) (Error sf:sync-directory "unsupported"))))
        ($restored (map-atom $saved $pair (let ($dir $body) $pair (add-atom &self (= (sf:sync-directory $dir) $body))))))
   (nt:require an-unconfirmed-directory-sync-still-reports-the-installed-effect
     (and (and (== (iar:field $receipt "state") "installed") (== (iar:field $receipt "directory_sync") "unconfirmed"))
          (== (fs:read-text (path:join (iar:dir $root) "10_value.metta")) $source))))

!(println! UNIT_ITER_AUTHORING_RECEIPTS_OK)
