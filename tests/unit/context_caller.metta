; The context bundle through the turn's own caller (addition-context-sources),
; with the Telegram renderers as fixtures: without the ledger the conversation
; is the chat window, with it only where the agent can write; a fresh process
; knows no projection, so nothing starts stale; and a source that fails (here a
; goals file that is not UTF-8) costs only itself: last known while the others
; stay as they are, known again once it recovers.
!(import! &self ../native_test_support.metta)
!(import! &self ../../src/turn_additions.metta)

(= (tg:conversation-events) 64)
(= (tg:get $key $default) $default)
(= (tg:conversation-window-for $events $chat) "CHAT WINDOW")
(= (tg:route-view) "ROUTE VIEW")

!(bind! &cc-env (new-state ()))
!(bind! &cc-trigger (new-state "continuation-tick"))
(= (cc:lookup $rows $name)
   (if (== $rows ()) CcUnset
     (let (($key $value) $rest) (decons-atom $rows) (if (== $key $name) $value (cc:lookup $rest $name)))))
!(match &self (= (system:getenv-or-default $name $default) $body)
   (remove-atom &self (= (system:getenv-or-default $name $default) $body)))
(= (system:getenv-or-default $name $default)
   (let $set (cc:lookup (get-state &cc-env) $name)
     (if (== $set CcUnset) (__cetta_lib_system_getenv_or_default $name $default) $set)))
!(match &self (= (turn:trigger) $body) (remove-atom &self (= (turn:trigger) $body)))
(= (turn:trigger) (get-state &cc-trigger))

(= (cc:status $bundle $id)
   (let $heading (ctx:heading $id)
     (if (nt:contains $bundle (str:concat $heading ":\n(could not be read now; this was last known)\n")) "stale-known"
       (if (nt:contains $bundle (str:concat $heading ":\n(none now)")) "absent"
         (if (nt:contains $bundle (str:concat $heading ":\n")) "known" missing)))))
(= (cc:statuses $bundle)
   (map-atom ("work-state" "pins" "relevant-files" "development-state" "conversation") $id ($id (cc:status $bundle $id))))
(= (cc:statuses-but $bundle $id $status)
   (map-atom (cc:statuses $bundle) $pair (let ($key $value) $pair (if (== $key $id) ($key $status) $pair))))

!(let* (($home (nt:required-env "HOME"))
        ($goals (path:join $home "goals.metta"))
        ($_ (fs:write $goals "(goal fixture Work sti:0.5 lti:0.5 vibes:() blocked-by:none last-verified:never note:\"caller fixture\")\n"))
        ($_ (fs:write (path:join $home "pins.txt") "[01-01 00:00] a pin\n"))
        ($_ (fs:write (path:join $home "registry.json") "{\"schema\":1,\"projects\":[]}"))
        ($_ (change-state! &cc-env (("METTACLAW_GOALS_PATH" $goals) ("METTACLAW_PINS_PATH" (path:join $home "pins.txt"))
                                     ("METTACLAW_HISTORY_PATH" (path:join $home "history.metta"))
                                     ("METTACLAW_PROJECT_REGISTRY_PATH" (path:join $home "registry.json"))
                                     ("METTACLAW_ITER_PROCESS_DIR" (path:join $home "iter"))
                                     ("METTACLAW_PROJECT_ROOT" $home) ("METTACLAW_OBSERVED_STRATEGY" "0"))))
        ($fresh (addition-context-sources))
        ($_ (nt:require a-fresh-process-starts-with-nothing-stale
              (and (not (nt:contains $fresh "last known")) (== (cc:status $fresh "work-state") "known"))))
        ($_ (nt:require without-the-strategy-the-conversation-is-the-chat-window
              (nt:contains $fresh "Where you can write:\nCHAT WINDOW")))
        ($_ (nt:exit-ok (proc:run ("sh" "-c" "printf '(goal bad \\377)\\n' > \"$0\"" $goals) $home
                                  (("PATH" (__cetta_lib_system_getenv_or_default "PATH" "/usr/bin:/bin"))) 30000 4096)))
        ($failed (addition-context-sources))
        ($_ (fs:write $goals "(goal fixture Work sti:0.5 lti:0.5 vibes:() blocked-by:none last-verified:never note:\"recovered\")\n"))
        ($recovered (addition-context-sources)))
   (nt:require a-failing-source-costs-only-itself-and-recovers
     (and (and (== (cc:status $failed "work-state") "stale-known") (nt:contains $failed "caller fixture"))
          (and (== (cc:statuses $failed) (cc:statuses-but $fresh "work-state" "stale-known"))
               (and (== (cc:status $recovered "work-state") "known") (nt:contains $recovered "recovered"))))))

!(let* (($_ (change-state! &cc-env (cons-atom ("METTACLAW_OBSERVED_STRATEGY" "1") (get-state &cc-env))))
        ($_ (change-state! &cc-trigger "continuation-tick"))
        ($task (addition-context-sources))
        ($_ (change-state! &cc-trigger "operator-event"))
        ($operator (addition-context-sources)))
   (nt:require with-the-ledger-the-chat-is-read-as-the-conversation-not-again-as-a-window
     (and (nt:contains $task "\nROUTE VIEW") (and (nt:contains $operator "\nROUTE VIEW") (not (nt:contains $operator "CHAT WINDOW"))))))

; A goal can change only in the middle of a long note. It must still be
; news through the actual context source and standing-facts path.
!(let* (($home (nt:required-env "HOME"))
        ($goals (path:join $home "goals.metta"))
        ($long (str:join "" (map-atom ("a" "b" "c" "d" "e" "f" "g" "h" "i" "j") $x
                  (str:join "" ("The draft is in the archive under " $x ". ")))))
        ($head "(goal fixture Work sti:0.5 lti:0.5 vibes:() blocked-by:none last-verified:never note:")
        ($_ (fs:write $goals (str:join "" ($head $long "pending. " $long ")"))))
        ($before (addition-context-sources))
        ($_ (fs:write $goals (str:join "" ($head $long "withdrawn. " $long ")"))))
        ($after (addition-context-sources))
        ($change (stands:new $after ($before))))
   (nt:require a-middle-only-note-change-reaches-the-turn
     (and (> (str:char-length $long) 180)
          (and (nt:contains $change "withdrawn.") (not (nt:contains $change "Goal attention:"))))))
!(nt:all-ran 5)
!(println! UNIT_CONTEXT_CALLER_OK)
