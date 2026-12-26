; Exercise the installed listener against two fixtures: a claw-mail that always has the
; same letter, and a Codex with its shared app server. Neither reaches a mailbox or a
; model.
!(import! &self ../native_test_support.metta)
!(import! &self (library list))

(= (cmt:home) (nt:required-env "HOME"))
(= (cmt:at $name) (path:join (cmt:home) $name))
(= (cmt:bin) (cmt:at "bin"))
(= (cmt:state $name) (path:join (cmt:at "state/claw-mail-codex") $name))
(= (cmt:install $target $options)
   (let* (($repo (nt:required-env "TEST_REPOSITORY"))
          ($argv (list:append ("sh" (path:join $repo "scripts/install_claw_mail.sh") "--bin-dir" $target) $options)))
     (case (proc:run $argv $repo (nt:environment (cmt:home)) 15000 65536)
       (((proc:exited $code $_ $_) $code) ($other -1)))))
(= (cmt:executable $name $lines)
   (let* (($path (path:join (cmt:bin) $name))
          ($_ (fs:write $path (str:join "\n" $lines))))
     (== (fs:set-mode $path 448) fs:mode-set)))
(= (cmt:mail)
   ("#!/bin/sh"
    "[ \"$1 $3\" = \"--json review-42\" ] || exit 91"
    "if [ \"$2\" = wait ] && [ ! -e waited ]; then : > waited; exit 4; fi"
    "printf '%s\\n' '{\"status\":\"delivery\",\"id\":\"d-1\",\"from\":\"ada\",\"text\":\"Hello\"}'"
    ""))
(= (cmt:codex)
   (let $program (path:join (nt:required-env "TEST_REPOSITORY") "tests/unit/claw_mail_codex_fixture.py")
     (let $run (str:join "" ("exec python3 '" $program "' \"$@\""))
       ("#!/bin/sh" $run ""))))
(= (cmt:id) "00000000-0000-4000-8000-000000000001")
(= (cmt:call $words $settings)
   (let* (($path (str:concat (cmt:bin) ":/usr/bin:/bin"))
          ($env (list:append (("HOME" (cmt:home)) ("LANG" "C.UTF-8") ("PATH" $path)
                              ("XDG_STATE_HOME" (cmt:at "state")) ("CLAW_MAIL_CODEX_PAUSE" "1"))
                  $settings)))
     (proc:run (list:append ((cmt:at "bin/claw-mail-codex")) $words) (cmt:home) $env 30000 65536)))
(= (cmt:ended? $result $expected $part)
   (case $result
     (((proc:exited $code $out $err)
       (and (== $code $expected) (nt:contains (str:concat $out $err) $part)))
      ($other False))))
(= (cmt:seen) (fs:read-text (cmt:at "seen")))

; Inject a failure after the configuration link exists. A nonzero process
; exit alone does not establish that the filesystem operation had no effect.
(= (cmt:missing? $path)
   (case (fs:metadata $path no-follow)
     (((fs:failed fs:missing $_ $_ $_ $_ $_) True) ($other False))))
(= (cmt:late-config-failure $target $config)
   (let* (($repo (nt:required-env "TEST_REPOSITORY"))
          ($tools (cmt:at "publish-tools")) ($_ (fs:make-directories $tools 448))
          ($shim (path:join $tools "ln"))
          ($_ (fs:write $shim (str:join "\n"
                ("#!/bin/sh" "set -eu" "/usr/bin/ln \"$@\""
                 "if [ -f \"$TEST_CONFIG\" ]; then"
                 "  printf published > \"$HOME/published\"" "  exit 71" "fi" ""))))
          ($_ (fs:set-mode $shim 448))
          ($env (("HOME" (cmt:home)) ("LANG" "C.UTF-8") ("TEST_CONFIG" $config)
                 ("PATH" (str:concat $tools ":/usr/bin:/bin"))))
          ($argv ("/bin/sh" (path:join $repo "scripts/install_claw_mail.sh")
                 "--engine" (system:executable) "--bin-dir" $target "--codex" "--no-skill"
                 "--agent" "fixture" "--config" $config)))
     (case (proc:run $argv $repo $env 15000 65536)
       (((proc:exited $code $_ $_) $code) ($other -1)))))

!(let* (($bin (cmt:bin)) ($_ (fs:make-directories $bin 448))
         ($conflict (cmt:at "conflict/bin")) ($_ (fs:make-directories $conflict 448))
         ($occupied (path:join $conflict "claw-mail-codex")) ($_ (fs:write $occupied "keep"))
         ($_ (nt:require regular-companion-refused-even-with-force
               (== (cmt:install $conflict ("--engine" (system:executable) "--codex" "--force-links" "--no-skill")) 2)))
         ($_ (nt:require refusal-publishes-no-partial-command
               (and (not (fs:exists (path:join $conflict "claw-mail"))) (== (fs:read-text $occupied) "keep"))))
         ($target (cmt:at "late/bin")) ($config (cmt:at "late/mail.toml"))
         ($failed (cmt:late-config-failure $target $config))
         ($_ (nt:require late-failure-reached-publication
               (and (!= $failed 0) (== (fs:read-text (cmt:at "published")) "published"))))
         ($_ (nt:require late-failure-restores-both-commands
               (and (cmt:missing? (path:join $target "claw-mail"))
                    (cmt:missing? (path:join $target "claw-mail-codex")))))
         ($_ (nt:require late-config-rollback (cmt:missing? $config)))
         ($_ (nt:require fixture-mail-installed (cmt:executable "claw-mail" (cmt:mail))))
         ($_ (nt:require fixture-codex-installed (cmt:executable "codex" (cmt:codex))))
         ($_ (nt:require listener-alone-needs-no-engine
               (== (cmt:install $bin ("--codex-only" "--no-skill")) 0)))
         ($_ (nt:require repeated-install-is-idempotent
               (== (cmt:install $bin ("--codex-only" "--no-skill")) 0)))
         ($_ (nt:require installation-starts-nothing (not (fs:exists (cmt:at "state")))))
         ($_ (nt:require bad-name-refused (cmt:ended? (cmt:call ("a b" "codex") ()) 2 "agent name")))
         ($_ (nt:require nothing-to-switch-off (cmt:ended? (cmt:call ("review-42" "--off") ()) 1 "no active listener")))
         ($_ (nt:require without-an-id-only-a-hint
               (cmt:ended? (cmt:call ("review-42" "codex" "-s" "x  y") ()) 5 "!claw-mail-codex review-42")))
         ($_ (nt:require then-codex-runs-unchanged (== (cmt:seen) "codex [-s] [x  y]\n")))
         ($_ (nt:require then-no-listener-starts (not (fs:exists (cmt:at "state")))))
         ($_ (fs:remove (cmt:at "seen"))) ($id (cmt:id))
         ; The home is relative, since the name of a socket has at most 107 characters.
         ($run (cmt:call ("review-42" "codex" "-s" "x  y" "resume" $id)
                 (("CODEX_HOME" "codex-home") ("TEST_STATES" "notLoaded notLoaded notLoaded refuse active idle idle systemError"))))
         ($_ (nt:require with-an-id-codex-ends-as-usual (cmt:ended? $run 0 "")))
         ; The first start is refused after the letter was accepted. The retry
         ; waits for an active turn. Later the started turn itself fails.
         ($_ (nt:require one-letter-and-a-second-try
               (== (cmt:seen) (str:join "" ("codex [-s] [x  y] [resume] [" $id "]\n"
                 "letter: Ack: claw-mail ack review-42 d-1 /  / Hello\nturn refused\nits turn ends\nturn with input []\nturn with input []\n")))))
         ($log (fs:read-text (cmt:state "review-42.log")))
         ($_ (nt:require the-log-tells
               (and (nt:contains $log "superseded") (and (nt:contains $log "delivered d-1 from ada")
                 (nt:contains $log "began again on d-1")))))
         ($_ (nt:require warns-once-when-not-loaded
               (== (size-atom (str:split "waiting for Codex to load" $log)) 2)))
         ($_ (nt:require warns-once-when-unacknowledged
               (== (size-atom (str:split "waiting for acknowledgement of d-1" $log)) 2)))
         ($_ (nt:require the-listener-ends-with-codex (not (fs:exists (cmt:state "review-42.pid"))))))
   (let $_ (nt:all-ran 21) (println! UNIT_CLAW_MAIL_CODEX_OK)))
