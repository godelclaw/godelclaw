!(import! &self ../native_test_support.metta)
!(import! &self (library io))

; Exercise the native watch in the same open-writer situation as a service
; committing to an existing journal. Excluded bookkeeping must remain quiet.
!(let* (($home (nt:required-env "HOME"))
        ($ledger (path:join $home "journal.wal"))
        ($lock (path:join $home "owner.lock"))
        ($writer (fs:open-write $ledger ("create" "append") 384))
        ($lock-writer (fs:open-write $lock ("create" "append") 384))
        ($_ (fs:write-all $writer "earlier record\n"))
        ($_ (fs:write-all $lock-writer "earlier bookkeeping\n"))
        ((io:pending $watch) (io:submit (fs:changed $home (except "owner.lock") modified)))
        ((io:pending $unfiltered) (io:submit (fs:changed $home () modified)))
        ((io:pending $closed-only) (io:submit (fs:changed $home ("journal.wal"))))
        ($_ (fs:write-all $lock-writer "updated bookkeeping\n"))
        ($_ (nt:require bookkeeping-does-not-wake-the-reader (== (io:wait-ready $watch 30) (io:idle))))
        ($_ (nt:require unfiltered-watch-sees-the-bookkeeping-write
              (case (io:poll $unfiltered)
                (((io:event $_ (fs:changed $_ "owner.lock" $_)) True) ($not-seen False)))))
        ($_ (fs:write-all $writer "committed record\n"))
        ($ready (io:wait-ready $watch 1000))
        ($event (io:poll $watch))
        ($_ (nt:require an-open-writers-append-wakes-before-close
              (and (== $ready (io:ready ($watch)))
                (case $event
                  (((io:event $owner (fs:changed $directory "journal.wal" $_))
                    (and (== $owner $watch) (== $directory $home)))
                   ($other False))))))
        ($_ (nt:require close-only-watch-cannot-see-an-open-writers-commit
              (== (io:wait-ready $closed-only 30) (io:idle))))
        ($_ (fs:close $writer))
        ($_ (nt:require close-only-watch-sees-the-close
              (case (io:wait $closed-only 1000)
                (((io:event $_ (fs:changed $_ "journal.wal" $_)) True) ($not-seen False)))))
        ($_ (fs:close $lock-writer))
        ($_ (nt:all-ran 5)))
   (println! UNIT_DURABLE_WAKE_OK))
