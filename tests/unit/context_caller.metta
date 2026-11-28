; The context bundle through the turn's own caller (addition-context-sources),
; with the Telegram renderers as fixtures: the conversation is the chat window
; in chat mode (always without the observed strategy, and for an operator
; event with it) and the route view in task mode; a fresh process knows no
; projection, so nothing starts stale; and a source that fails (here a goals
; file that is not UTF-8) costs only itself: stale-known while the others stay
; as they are, known again once it recovers.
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
   (let $parts (str:split (str:join "" ("SOURCE[" $id "] status=")) $bundle)
     (if (< (size-atom $parts) 2) missing (car-atom (str:split " " (index-atom $parts 1))))))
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
              (and (not (nt:contains $fresh "status=stale-known")) (== (cc:status $fresh "work-state") "known"))))
        ($_ (nt:require without-the-strategy-the-conversation-is-the-chat-window
              (and (nt:contains $fresh "SOURCE[conversation] status=known") (nt:contains $fresh "\nCHAT WINDOW"))))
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
   (nt:require with-the-strategy-a-task-turn-sees-the-route-and-an-operator-event-the-chat
     (and (nt:contains $task "\nROUTE VIEW") (nt:contains $operator "\nCHAT WINDOW"))))

!(println! UNIT_CONTEXT_CALLER_OK)
