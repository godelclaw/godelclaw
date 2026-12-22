; The installed browser itself, without the network: Lightpanda takes every
; option a read passes, so a host that has no address is reported as that; and
; its server starts with every option browse passes and runs until it is stopped.
!(import! &self ../native_test_support.metta)
!(import! &self ../../src/webbrowse_cetta.metta)

(= (wb:browser) (system:getenv-or-default "METTACLAW_LIGHTPANDA_BIN" ""))
!(if (== (wb:browser) "")
   (progn (nt:skip a-read-fails-only-for-the-host "METTACLAW_LIGHTPANDA_BIN names no browser")
          (nt:skip the-server-runs-until-it-is-stopped "METTACLAW_LIGHTPANDA_BIN names no browser")
          (println! UNIT_WEB_BROWSER_OK))
   (let* (($read (web:read "https://no-such-host.invalid/" ""))
          ($_ (println! $read))
          ($_ (nt:require a-read-fails-only-for-the-host (nt:contains $read "unknown host")))
          ($served (proc:run (cons-atom "timeout" (cons-atom "2" (browse:serve-argv (wb:browser) "9531" False))) "/" inherit 10000 4096))
          ($_ (println! $served))
          ($_ (nt:require the-server-runs-until-it-is-stopped (case $served (((proc:exited 124 $_ $_) True) ($other False))))))
     (println! UNIT_WEB_BROWSER_OK)))
