; CLI presentation only. Mailbox transitions remain in the engine library.
!(import! &self mailbox)
!(import! &self json)
!(import! &self str)

!(import! &self (library system))
!(import! &self (library fs))
!(import! &self (library path))

; The address of the terminal beside this agent, "" without one.
(= (shared-mail:terminal)
   (let* (($socket (system:getenv-or-default "METTACLAW_MAIL_SOCKET" ""))
          ($state (system:getenv-or-default "METTACLAW_ENGINE_STATE_PATH" "")))
     (if (or (== $socket "") (== $state "")) ""
       (case (fs:try-canonical-path (path:join (path:dirname $state) "terminal-client"))
         (((FS:CanonicalPath $dir)
           (case (shared-mail:identity $socket)
             (((shared-mail:account $_ $user $_)
               (str:join "" ($user "/console-" (str:byte-slice (str:sha256 $dir) 0 24))))
              ($error ""))))
          ($missing ""))))))
(= (shared-mail:same? $a $b)
   (if (or (== $a "") (== $b "")) False
     (if (== $a $b) True
       (case (fs:try-canonical-path $a)
         (((FS:CanonicalPath $path) (== (fs:try-canonical-path $b) (FS:CanonicalPath $path)))
          ($missing False))))))
(= (shared-mail:destination $socket $name)
   (if (== $name "terminal")
     (if (shared-mail:same? $socket (system:getenv-or-default "METTACLAW_MAIL_SOCKET" ""))
       (shared-mail:terminal) $name)
     $name))

; The owner can use the durable mailbox identity check. A restricted member
; must use the shaped append path, which does not require reading other mail;
; the service then keeps one message per id under the grant's uniqueness
; rule. In its own inbox a member holds every right, and the same identity
; check keeps one message per id there.
(= (shared-mail:post $socket $name $id $to $agent $body)
   (let $target (shared-mail:destination $socket $to)
     (if (== $target "") (MailboxFailure terminal-unavailable)
       (case (str:split "/" $target)
         ((($account $recipient)
           (shared-mail:post-in $socket (str:concat "mail@" $account) $id $recipient $agent $body))
          ($bare (shared-mail:post-in $socket $name $id $target $agent $body)))))))
(= (shared-mail:post-in $socket $name $id $to $agent $body)
   (case (space:whoami $socket)
     (((reply $rid ok (principal $account owner))
       (mailbox:send $socket (shared-mail:owner-space $name $account) $id $to (from $account $agent) $body))
      ((reply $rid ok (principal $account member))
       (if (== $name (shared-mail:owner-space "" $account))
         (mailbox:send $socket $name $id $to (from $account $agent) $body)
         (mailbox:post $socket (if (== $name "") "agent-mail" $name) $id $to $agent $body)))
      ($error $error))))

; Bare recipients stay on the agent bus. Qualified recipients select an
; account inbox, as native mail does; an explicit empty space selects self.
(= (shared-mail:owner-space $name $account)
   (if (== $name "")
     (case $account
       (((account $uid $login) (str:concat "mail@" (repr $login)))
        ((account $uid) (str:concat "mail@" (repr $uid)))))
     $name))

(= (shared-mail:identity $socket)
   (case (space:whoami $socket)
     (((reply $rid ok (principal (account $uid $login) $role))
       (shared-mail:account $uid (repr $login) $role))
      ((reply $rid ok (principal (account $uid) $role))
       (shared-mail:account $uid (repr $uid) $role))
      ($error $error))))

(= (shared-mail:next $socket $agent $milliseconds)
   (case (shared-mail:identity $socket)
     (((shared-mail:account $uid $login $role)
       (let $name (str:join "" ("mail@" $login))
         (let $space (mailbox:open $socket $name)
           (case (mailbox:next-in $socket $space $agent)
             (((mailbox:idle)
               (if (> $milliseconds 0)
                 (case (mailbox:watch $socket $space $milliseconds)
                   (((reply $rid ok $changed) (mailbox:next $socket $name $agent))
                    ($error $error)))
                 (mailbox:idle)))
              ($result $result))))))
      ($error $error))))

;; A wait that names its waiter, the agent, with the waiter's generation:
;; copies of one waiter hold one slot of the service, and the newest keeps it.
;; An older copy's wait ends "superseded".
(= (shared-mail:next-as $socket $agent $milliseconds $generation)
   (case (shared-mail:identity $socket)
     (((shared-mail:account $uid $login $role)
       (let $name (str:join "" ("mail@" $login))
         (let $space (mailbox:open $socket $name)
           (case (mailbox:next-in $socket $space $agent)
             (((mailbox:idle)
               (if (> $milliseconds 0)
                 (case (mailbox:watch-as $socket $space $milliseconds $agent $generation)
                   (((reply $rid ok $changed) (mailbox:next $socket $name $agent))
                    ($error $error)))
                 (mailbox:idle)))
              ($result $result))))))
      ($error $error))))

(= (shared-mail:ack $socket $agent $id)
   (case (shared-mail:identity $socket)
     (((shared-mail:account $uid $login $role)
       (let $name (str:join "" ("mail@" $login))
         (mailbox:ack $socket $name $agent $id)))
      ($error $error))))

(= (shared-mail:sender $sender)
   (case $sender
     (((from (account $uid $login) $agent)
       (str:join "" ((repr $login) "/" $agent)))
      ((from (account $uid) $agent)
       (str:join "" ((repr $uid) "/" $agent)))
      ($other (if (== (get-type $other) String) $other (repr $other))))))

(= (shared-mail:json $result)
   (case $result
     (((mailbox:sent $id $status)
       (JsonObject ((JsonPair "status" (JsonString (repr $status)))
                    (JsonPair "id" (JsonString $id)))))
      ((mailbox:delivery $id $sender $body)
       (JsonObject ((JsonPair "status" (JsonString "delivery"))
                    (JsonPair "id" (JsonString $id))
                    (JsonPair "from" (JsonString (shared-mail:sender $sender)))
                    (JsonPair "text" (JsonString $body)))))
      ((mailbox:acked $id $status)
       (JsonObject ((JsonPair "status" (JsonString (repr $status)))
                    (JsonPair "id" (JsonString $id)))))
      ((mailbox:idle) (JsonObject ((JsonPair "status" (JsonString "idle")))))
      ((shared-mail:account $uid $login $role)
       (JsonObject ((JsonPair "status" (JsonString "identity"))
                    (JsonPair "uid" (JsonNumber (repr $uid)))
                    (JsonPair "account" (JsonString $login))
                    (JsonPair "role" (JsonString (repr $role)))
                    (JsonPair "inbox" (JsonString (str:join "" ("mail@" $login)))))))
      ((shared-mail:inbox-result $count $items)
       (JsonObject ((JsonPair "status" (JsonString "inbox"))
                    (JsonPair "count" (JsonNumber (repr $count)))
                    (JsonPair "items" (JsonArray (shared-mail:items-json $items)))
                    (JsonPair "truncated" (JsonBool (> $count (size-atom $items)))))))
      ((shared-mail:busy)
       (JsonObject ((JsonPair "status" (JsonString "error"))
                    (JsonPair "reason" (JsonString "inbox changed while reading"))
                    (JsonPair "retryable" (JsonBool True)))))
      ((space:unavailable $id $why)
       (shared-mail:transport-json $id $why))
      ((space:uncertain $id $why)
       (shared-mail:transport-json $id $why))
      ($error
       (JsonObject ((JsonPair "status" (JsonString "error"))
                    (JsonPair "reason" (JsonString (repr $error)))))))))

(= (shared-mail:print $result)
   (println! (json-stringify (shared-mail:json $result))))

; Inbox inspection never takes or settles a delivery. Every observation must
; have the opening revision; a concurrent writer makes the whole read retry.
(= (shared-mail:inbox $socket $agent $limit)
   (case (shared-mail:identity $socket)
     (((shared-mail:account $uid $login $role)
       (let $name (str:join "" ("mail@" $login))
         (let $space (mailbox:open $socket $name)
           (case $space
             (((space $uuid $sid $name $backend $kind $rev $count)
               (let $result
                 (if (== $limit 0)
                   (shared-mail:count-in $socket $space $agent)
                   (shared-mail:list-in $socket $space $agent $limit $rev))
                 (case $result
                   (((shared-mail:inbox-result $total $items)
                     (case (space:describe $socket $space)
                       (((reply $rid ok (space $u $s $n $b $k $after $c))
                         (if (== $rev $after) $result (shared-mail:busy)))
                        ($error $error))))
                    ($error $error)))))
              ($error $error))))))
      ($error $error))))

(= (shared-mail:count-in $socket $space $agent)
   (case (space:count $socket $space (MailboxReady 1 $id $agent 0 () $id))
     (((reply $rid ok $ready)
       (case (space:count $socket $space (MailboxPending 1 $agent $q $sender $id))
         (((reply $other ok $pending) (shared-mail:inbox-result (+ $ready $pending) ()))
          ($error $error))))
      ($error $error))))

; Materialize only the requested previews, and always close their snapshot.
; The service's exhaustive query limit fails explicitly rather than truncating.
(= (shared-mail:select $socket $space $pattern $template $limit)
   (case (space:query $socket $space $pattern $template 65536 30000)
     (((reply $rid ok (snapshot $boot $cursor $source $rev $total $lease))
       (let* (($snapshot (snapshot $boot $cursor $source $rev $total $lease))
              ($fetched (shared-mail:pages $socket $snapshot 0 (if (< $limit $total) $limit $total) ()))
              ($closed (space:close $socket $snapshot)))
         (case $fetched
           (((shared-mail:fetched $refs) (shared-mail:rows $rev $total $refs))
            ($error $error)))))
      ($error $error))))

; The service serves at most 1024 rows a page, so a longer preview is fetched
; page by page from the same snapshot, in its order.
(= (shared-mail:page-rows) 1024)
(= (shared-mail:pages $socket $snapshot $offset $want $fetched)
   (if (<= $want 0) (shared-mail:fetched $fetched)
     (case (space:fetch $socket $snapshot $offset
             (if (< $want (shared-mail:page-rows)) $want (shared-mail:page-rows)))
       (((reply $page-id ok (page $a $b $rows $c $d))
         (let $got (cdr-atom $rows)
           (if (== $got ()) (shared-mail:fetched $fetched)
             (shared-mail:pages $socket $snapshot (+ $offset (size-atom $got))
               (- $want (size-atom $got)) (mailbox:append $fetched $got)))))
        ($error $error)))))

(= (shared-mail:list-in $socket $space $agent $limit $rev)
   (case (shared-mail:select $socket $space (MailboxReady 1 $id $agent 0 () $id)
            (shared-mail:ref $id ready) $limit)
     (((shared-mail:rows $rrev $ready $refs)
       (if (== $rrev $rev)
         (case (shared-mail:select $socket $space (MailboxPending 1 $agent $q $sender $id)
                 (shared-mail:ref $id pending) (- $limit (size-atom $refs)))
           (((shared-mail:rows $prev $pending $more)
             (if (== $prev $rev)
               (case (shared-mail:bodies $socket $space $agent
                       (mailbox:append $refs $more) $rev)
                 (((shared-mail:items $items) (shared-mail:inbox-result (+ $ready $pending) $items))
                  ($error $error)))
               (shared-mail:busy)))
            ($error $error)))
         (shared-mail:busy)))
      ($error $error))))

(= (shared-mail:bodies $socket $space $agent $refs $rev)
   (if (== $refs ()) (shared-mail:items ())
     (let (shared-mail:ref $id $state) (car-atom $refs)
       (case (mailbox:one $socket $space (MailboxMessage 1 $id $agent $q $sender $body)
               (shared-mail:item $id $sender $body $state))
         (((mailbox:found $observed ($item))
           (if (== $observed $rev)
             (case (shared-mail:bodies $socket $space $agent (cdr-atom $refs) $rev)
               (((shared-mail:items $rest) (shared-mail:items (cons-atom $item $rest)))
                ($error $error)))
             (shared-mail:busy)))
          ((mailbox:found $observed ())
           (if (== $observed $rev) (MailboxFailure missing-body) (shared-mail:busy)))
          ($error $error))))))

(= (shared-mail:items-json $items)
   (if (== $items ()) ()
     (let (shared-mail:item $id $sender $body $state) (car-atom $items)
       (cons-atom
         (JsonObject ((JsonPair "id" (JsonString $id))
                      (JsonPair "from" (JsonString (shared-mail:sender $sender)))
                      (JsonPair "text" (JsonString $body))
                      (JsonPair "state" (JsonString (repr $state)))))
         (shared-mail:items-json (cdr-atom $items))))))

; A reply that never came is transient too: a read repeats safely, a repeated
; take or ack finds the same delivery, and a send retried with its id is
; recognized as a duplicate.
(= (shared-mail:transport-json $id $why)
   (JsonObject ((JsonPair "status" (JsonString "error"))
                (JsonPair "reason" (JsonString (repr $why)))
                (JsonPair "retryable"
                  (JsonBool (or (== $why connect)
                            (or (== $why socket)
                              (or (== $why send)
                                (or (== $why disconnect)
                                  (or (== $why timeout) (== $why timeout-or-disconnect)))))))))))
