!(import! &self ../native_test_support.metta)
!(import! &self ../../modes/runtime_host_cetta.metta)

(= (mcb:denied? $destination)
   (case (mode-host:send "cannot be sent" $destination)
     (((Error managed-channel (Forbidden $_)) True) ($other False))))

(= (mcb:send-from $repo $home $guest $mode $label)
   (let* (($env (("PATH" "/usr/bin:/bin") ("HOME" $home) ("LANG" "C.UTF-8")
                 ("METTACLAW_MODE_STATE_ROOT" $home) ("METTACLAW_ACTIVE_LOOP_MODE" $mode)
                 ("METTACLAW_TELEGRAM_PRIMARY_CHAT_ID" "42")
                 ("METTACLAW_TELEGRAM_SERVICE_SOCKET" (path:join $home "unreachable.sock"))
                 ("MCB_GUEST_TEXT" $label)))
          ($result (proc:run ((system:executable) "--no-results" "--lang" "petta" "--profile" "extended"
                   "--import-mode" "ancestor-walk" $guest) $repo $env 10000 65536)))
     (case $result
       (((proc:exited 0 $stdout $_) (str:trim $stdout)) ($bad $bad)))))

(= (mcb:intent? $folder $key $text)
   (let* (($file (path:join $folder (str:concat $key ".json")))
          ($stored (sf:native-object $file)))
     (and (== (sf:get $stored "key" "") $key)
       (== (sf:get $stored "commands" JsonNull) (JsonArray ((JsonArray ("send" $text "plain"))))))))

!(let* (($home (nt:required-env "HOME"))
        ($repo (nt:required-env "TEST_REPOSITORY"))
        ($outbox (tio:outbox))
        ($denied (map-atom ("../operator" "telegram_m84_5" "other" "telegram_0_0")
                   $name (mcb:denied? $name)))
        ($_ (nt:require sender-text-cannot-create-a-route
              (and (== $denied (True True True True)) (not (fs:exists $outbox)))))
        ($_ (fs:make-directories $outbox 448))
        ($_ (fs:write (path:join $outbox "sequence") "8000000000000000000\n"))
        ($guest (path:join $home "send.metta"))
        ($_ (fs:write $guest (str:join "\n"
              ((str:join "" ("!(import! &self " (path:join $repo "modes/runtime_host_cetta.metta") ")"))
               "!(let $out (mode-host:send (system:getenv-or-default \"MCB_GUEST_TEXT\" \"\") \"telegram\") (system:write stdout $out))"))))
        ($first (mcb:send-from $repo $home $guest "iter" "first"))
        ($second (mcb:send-from $repo $home $guest "omega" "second"))
        ($a "42.0.08000000000000000001")
        ($b "42.0.08000000000000000002")
        ($_ (nt:require independent-mode-senders-return-durable-queue-receipts-without-transport
              (and (== $first (str:concat "durably queued: " $a))
                   (== $second (str:concat "durably queued: " $b)))))
        ($_ (nt:require shared-sequence-gives-distinct-ordered-intents
              (and (== (tio:intents $outbox) ((str:concat $a ".json") (str:concat $b ".json")))
                   (and (mcb:intent? $outbox $a "first") (mcb:intent? $outbox $b "second")))))
        ($_ (nt:all-ran 3)))
   (println! UNIT_MODE_CHANNEL_BOUNDARY_OK))
