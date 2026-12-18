; The stand-in for systemd (scripts/without-systemd) does what the program asks
; of the real one: it says what runs, lists it, and ends it with all it started.
!(import! &self ../native_test_support.metta)
!(import! &self (library list))

(= (ws:call $program $arguments)
   (let* (($root (nt:required-env "TEST_REPOSITORY")) ($home (nt:required-env "HOME")) ($path (path:join $root (str:concat "scripts/without-systemd/" $program))))
     (proc:run (cons-atom $path $arguments) $home (append (nt:environment $home) (("XDG_STATE_HOME" (path:join $home "state")))) 20000 65536)))
(= (ws:says $program $arguments $code $text)
   (case (ws:call $program $arguments)
     (((proc:exited $code $out $err) (if (== (str:trim $out) $text) True (let $_ (println! (SAID $out $err)) False)))
      ($other (let $_ (println! (GAVE $other)) False)))))

!(nt:require a-scope-runs-in-front-and-passes-its-end-on
   (ws:says "systemd-run" ("--user" "--scope" "-q" "-p" "MemoryMax=1G" "bash" "-c" "echo in front; exit 4") 4 "in front"))
!(nt:require what-a-scope-leaves-behind-still-counts
   (let $_ (ws:call "systemd-run" ("--user" "--scope" "--quiet" "--collect" "--unit=one-a" "--" "bash" "-c" "sleep 60 > /dev/null 2>&1 & true"))
     (and (ws:says "systemctl" ("--user" "is-active" "one-a.scope") 0 "active")
          (ws:says "systemctl" ("--user" "list-units" "--type=scope" "--state=active" "--plain" "--no-legend" "one-*") 0 "one-a.scope loaded active running one-a.scope"))))
!(nt:require stopping-ends-it
   (let $_ (ws:call "systemctl" ("--user" "stop" "one-a.scope")) (ws:says "systemctl" ("--user" "is-active" "--quiet" "one-a.scope") 3 "")))
!(nt:require a-service-runs-on-by-itself
   (let* (($_ (ws:call "systemd-run" ("--user" "--quiet" "--collect" "--unit" "web-b" "-p" "MemoryMax=1G" "sleep" "60"))) ($_ (ws:call "systemctl" ("--user" "is-active" "web-b")))
          ($_ (proc:run ("sleep" "0.3") "/" inherit 5000 64)) ($runs (ws:says "systemctl" ("--user" "is-active" "web-b") 0 "active"))
          ($_ (ws:call "systemctl" ("--user" "stop" "web-b"))))
     (and $runs (ws:says "systemctl" ("--user" "is-active" "web-b") 3 "inactive"))))
!(nt:require a-unit-nobody-started-is-not-active (ws:says "systemctl" ("--user" "is-active" "never") 3 "inactive"))
!(let $_ (nt:all-ran 5) (println! UNIT_WITHOUT_SYSTEMD_OK))
