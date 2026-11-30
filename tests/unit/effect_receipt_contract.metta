; Local diagnostics keep their exact authority and order. Atlas context
; records require both the view revision and the receipt that attests it.
!(import! &self ../native_test_support.metta)
!(import! &self ../../src/effect_receipts_native.metta)
!(import! &self ../../src/mcp_bridge_cetta.metta)

(= (erc:atlas $text)
   (mcp:atlas-record "fixture" "atlas_query" (json:parse $text)))

(= (erc:configured $path)
   (let* (($returned (effect-receipts:record-command 4 "returned" (send-file "report.md")
                      "partial(send-file failed: no chat)"))
          ($first (fs:read-text $path))
          ($suffix (effect-receipts:record-suffix 4 "withheld" ((tmux-peek "fixture:1") (pin "done")) "new_stimulus"))
          ($second (fs:read-text $path))
          ($dispositions (map-atom (fs:read-lines $path) $line (json:get (json:parse $line) "disposition")))
          ($_ (nt:require disabled-public-feed-still-keeps-local-receipts
                (and (== (effect-receipts:capture-public-epoch 4) 0)
                     (and (== ($returned $suffix) (1 1))
                          (not (fs:exists (nt:required-env "METTACLAW_PUBLIC_WORK_DIR")))))))
          ($_ (nt:require receipt-wire-is-append-only
                (and (str:starts-with $second $first) (== $dispositions ("returned" "withheld")))))
          ($accepted (erc:atlas "{\"structuredContent\":{\"view_id\":\"view:fixture\",\"state_revision\":\"state:fixture\",\"receipt\":{\"receipt_id\":\"receipt:fixture\"}}}"))
          ($before-refusal (fs:read-text $path))
          ($refused (erc:atlas "{\"structuredContent\":{\"view_id\":\"view:unattested\",\"state_revision\":\"state:fixture\"}}"))
          ($unpaired (erc:atlas "{\"structuredContent\":{\"view_id\":\"view:fixture\",\"receipt\":{\"receipt_id\":\"receipt:fixture\"}}}"))
          ($view (effect-receipts:view)))
     (progn
       (nt:require returned-and-withheld-labels-describe-only-observed-effects
         (and (nt:contains $view "returned means only")
         (and (nt:contains $view "partial(send-file failed: no chat)")
         (and (nt:contains $view "withheld/deferred commands did not run")
         (and (nt:contains $view "disposition=withheld") (not (nt:contains $view "disposition=success")))))))
       (nt:require atlas-context-requires-the-paired-identities
         (and (== ($accepted $refused $unpaired) (1 0 0))
         (and (== (fs:read-text $path) $before-refusal)
         (and (nt:contains $view "view:fixture")
         (and (nt:contains $view "state:fixture") (nt:contains $view "receipt:fixture"))))))
       (nt:all-ran 4)
       (println! UNIT_EFFECT_RECEIPT_CONTRACT_OK))))

!(let $path (er:path)
   (if (== $path "")
     (progn
       (nt:require missing-receipt-path-is-a-no-op
         (and (== (effect-receipts:record-command 1 "returned" (send "fixture") "ok") 0)
              (== (effect-receipts:view) "")))
       (nt:all-ran 1)
       (println! UNIT_EFFECT_RECEIPT_NO_PATH_OK))
     (erc:configured $path)))
