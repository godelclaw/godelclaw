; Bring Nostr agent mail into claw-mail, and send claw-mail out over Nostr:
; native CeTTa implementation with optional event-ID history pagination.
;
; Inbound: for each local agent's key, the gateway reads the mail addressed to
; it on the relay. A message that is well formed, signed by a registered key
; and opens for the agent's key is sent into the agent's claw-mail inbox as mail
; headers and a body, from `nostr.<registry name>`, with the event identifier as
; the send identity: a message read again is a duplicate send, never a second
; delivery. When the author asked for receipts, the agent's key publishes a
; delivered receipt.
;
; Outbound: a local agent sends to the gateway's inbox (`nostr` of its account)
; a header block (To, Subject, In-Reply-To, Type, Task), a blank line and the
; body. The claw-mail sender selects the signing key by the [senders] table; the
; signed event is saved before it is published, and the sender is told the
; outcome at its [replies] address. A receipt for sent mail is believed only
; from the key the mail was addressed to.
;
; The gateway calls claw-mail's own MeTTa layer (shared_mail.metta), not its
; command line, and serves every key's relay connection and the outbox from one
; io:wait-ready loop: each connection is a state machine over WebSocket
; requests, and the outbox is a mailbox watch request, so one slow channel never
; delays another and nothing polls. Within a key, mail is delivered in the order
; it was written. The state file is the Python gateway's, field for field, so
; either gateway can take over from the other.
;
;   cetta --lang petta --quiet scripts/nostr_gateway.metta [--once] [--config PATH]
;
; Relays as the Python gateway routes them: `relay = URL` is one relay for
; everything; `[[relays]]` tables (name, url), in order of preference, are read
; by every key, and mail and receipts go to the first relay the recipient (for
; a receipt, the author) reads that takes them, as the registry's `relays`
; lists say.
;
; The configuration is the Python gateway's gateway.toml; `mailer` is not read.
; The mail socket is CETTA_SHARED_MAIL_SOCKET, else `socket` in gateway.toml,
; else the socket of claw-mail's mail.toml.
!(import! &self (library system))
!(import! &self (library fs))
!(import! &self (library json))
!(import! &self (library str))
!(import! &self (library io))
!(import! &self (library toml))
!(import! &self (library crypto))
!(import! &self "../src/nostr_mail_cetta.metta")
!(import! &self "shared_mail.metta")

; ── text ────────────────────────────────────────────────────────────────────
(= (gw:text $value) (if (== (get-type $value) String) $value (repr $value)))
(= (gw:cat $parts) (str:join "" $parts))
(= (gw:log $line)
   (let $stamp (system:format-time "%Y-%m-%d %H:%M:%S " (system:wall-time) local)
     (system:write stderr (gw:cat ($stamp $line "\n")))))
; Monotonic milliseconds, an integer in every dialect: the nanosecond count
; less its last six digits (floor-math and / give floats under HE and Prime).
(= (gw:now)
   (let $digits (str:number->string (system:monotonic-ns))
     (str:string->number (str:byte-slice $digits 0 (- (str:byte-length $digits) 6)))))
(= (gw:quoted $text) (gw:cat ("'" (gw:text $text) "'")))

(= (gw:reverse $items) (gw:reverse-onto $items ()))
(= (gw:reverse-onto $items $done)
   (if (== $items ()) $done (gw:reverse-onto (cdr-atom $items) (cons-atom (car-atom $items) $done))))
(= (gw:append $front $back) (gw:reverse-onto (gw:reverse $front) $back))
(= (gw:last $items $default)
   (if (== $items ()) $default (gw:last (cdr-atom $items) (car-atom $items))))
(= (gw:but-last $items) (gw:reverse (cdr-atom (gw:reverse $items))))

; The characters Python's str.isspace() accepts, which str.strip() removes.
(= (gw:python-space $c)
   (if (<= $c 32) (or (and (>= $c 9) (<= $c 13)) (>= $c 28))
     (if (< $c 5760) (or (== $c 133) (== $c 160))
       (or (== $c 5760) (or (and (>= $c 8192) (<= $c 8202))
         (or (== $c 8232) (or (== $c 8233) (or (== $c 8239) (or (== $c 8287) (== $c 12288))))))))))
(= (gw:drop-while-space $cs)
   (if (== $cs ()) ()
     (if (gw:python-space (car-atom $cs)) (gw:drop-while-space (cdr-atom $cs)) $cs)))
(= (gw:strip-codepoints $cs) (gw:reverse (gw:drop-while-space (gw:reverse (gw:drop-while-space $cs)))))
(= (gw:strip $text) (str:from-python-codepoints (gw:strip-codepoints (str:python-codepoints $text))))

; str.strip("<>").
(= (gw:drop-while-angle $cs)
   (if (== $cs ()) ()
     (let $c (car-atom $cs) (if (or (== $c 60) (== $c 62)) (gw:drop-while-angle (cdr-atom $cs)) $cs))))
(= (gw:strip-angles $text)
   (str:from-python-codepoints
     (gw:reverse (gw:drop-while-angle (gw:reverse (gw:drop-while-angle (str:python-codepoints $text)))))))

(= (gw:remove-suffix $text $suffix)
   (if (str:ends-with $text $suffix)
     (str:byte-slice $text 0 (- (str:byte-length $text) (str:byte-length $suffix)))
     $text))

; str.lower() of a header name. Only ASCII letters and the Kelvin sign, which
; lowercases to "k", can lower into a known header; other letters keep their
; case, which shows only in the refusal's list of unknown headers.
(= (gw:lower $text) (str:join "k" (str:split "K" (str:lower $text))))

; One header line: control characters (Unicode category C), line breaks
; included, become spaces, then the value is stripped as Python strips it.
(= (gw:uncontrol $cs $done)
   (if (== $cs ()) (gw:reverse $done)
     (let* (($c (car-atom $cs))
            ($category (str:unicode-category (str:from-python-codepoints ($c)))))
       (gw:uncontrol (cdr-atom $cs) (cons-atom (if (str:starts-with $category "C") 32 $c) $done)))))
(= (gw:header-value $value)
   (str:from-python-codepoints (gw:strip-codepoints (gw:uncontrol (str:python-codepoints $value) ()))))

; str.splitlines(): \n, \r, \r\n, \v, \f, \x1c, \x1d, \x1e, \x85,   and
;   end a line; a last line ends the text unless it is empty.
(= (gw:line-break $c)
   (or (and (>= $c 10) (<= $c 13))
     (or (and (>= $c 28) (<= $c 30)) (or (== $c 133) (or (== $c 8232) (== $c 8233))))))
(= (gw:after-break $c $rest)
   (if (== $c 13)
     (if (== $rest ()) $rest (if (== (car-atom $rest) 10) (cdr-atom $rest) $rest))
     $rest))
(= (gw:split-lines $cs $line $lines)
   (if (== $cs ())
     (gw:reverse (if (== $line ()) $lines (cons-atom (str:from-python-codepoints (gw:reverse $line)) $lines)))
     (let* (($c (car-atom $cs)) ($rest (cdr-atom $cs)))
       (if (gw:line-break $c)
         (gw:split-lines (gw:after-break $c $rest) ()
           (cons-atom (str:from-python-codepoints (gw:reverse $line)) $lines))
         (gw:split-lines $rest (cons-atom $c $line) $lines)))))
(= (gw:splitlines $text) (gw:split-lines (str:python-codepoints $text) () ()))

; A claw-mail name: [A-Za-z0-9_.-]+.
(= (gw:agent-char $c)
   (or (and (>= $c 48) (<= $c 57))
     (or (and (>= $c 65) (<= $c 90))
       (or (and (>= $c 97) (<= $c 122)) (or (== $c 95) (or (== $c 46) (== $c 45)))))))
(= (gw:agent-chars $cs)
   (if (== $cs ()) true (if (gw:agent-char (car-atom $cs)) (gw:agent-chars (cdr-atom $cs)) false)))
(= (gw:agent-name $text)
   (if (nostr:is-text $text) (if (== $text "") false (gw:agent-chars (str:python-codepoints $text))) false))

(= (gw:is-object $value) (case $value (((JsonObject $pairs) true) ($other false))))
(= (gw:pairs $value) (case $value (((JsonObject $pairs) $pairs) ($other ()))))
(= (gw:max $a $b) (if (> $a $b) $a $b))
(= (gw:min $a $b) (if (< $a $b) $a $b))
(= (gw:min-rest $nums $best)
   (if (== $nums ()) $best (gw:min-rest (cdr-atom $nums) (gw:min $best (car-atom $nums)))))
(= (gw:min-list $nums) (gw:min-rest (cdr-atom $nums) (car-atom $nums)))
(= (gw:find $text $needle) (case (str:find $text $needle) (((TextNotFound $n) -1) ($at $at))))
(= (gw:contains-any $text $needles)
   (if (== $needles ()) false
     (if (>= (gw:find $text (car-atom $needles)) 0) true
       (gw:contains-any $text (cdr-atom $needles)))))
(= (gw:temporary-refusal $reason)
   (let $low (gw:strip (str:lower (gw:text $reason)))
     (or (str:starts-with $low "rate-limited:")
       (or (str:starts-with $low "error:")
         (gw:contains-any $low
           ("rate-limit" "rate limit" "temporary" "temporarily" "try again"
            "unavailable" "overload" "too many" "timeout" "timed out" "busy"))))))
(= (gw:unique-texts $items $done)
   (if (== $items ()) (gw:reverse $done)
     (let $item (car-atom $items)
       (gw:unique-texts (cdr-atom $items)
         (if (nostr:member $item $done) $done (cons-atom $item $done))))))

; ── ordering ────────────────────────────────────────────────────────────────
; Stable merge sort of (GwKeyed NUMBER TEXT ITEM) by NUMBER, then TEXT in
; code point order.
(= (gw:before (GwKeyed $n1 $t1 $i1) (GwKeyed $n2 $t2 $i2))
   (if (< $n1 $n2) true (if (> $n1 $n2) false (<= (str:compare $t1 $t2) 0))))
(= (gw:take-n $items $n $done)
   (if (== $n 0) (gw:reverse $done) (gw:take-n (cdr-atom $items) (- $n 1) (cons-atom (car-atom $items) $done))))
(= (gw:drop-n $items $n) (if (== $n 0) $items (gw:drop-n (cdr-atom $items) (- $n 1))))
(= (gw:merge $left $right $done)
   (if (== $left ()) (gw:reverse-onto $done $right)
     (if (== $right ()) (gw:reverse-onto $done $left)
       (if (gw:before (car-atom $left) (car-atom $right))
         (gw:merge (cdr-atom $left) $right (cons-atom (car-atom $left) $done))
         (gw:merge $left (cdr-atom $right) (cons-atom (car-atom $right) $done))))))
(= (gw:half $n $count) (if (< $n 2) $count (gw:half (- $n 2) (+ $count 1))))
(= (gw:sort-keyed $items)
   (let $n (size-atom $items)
     (if (< $n 2) $items
       (let $half (gw:half $n 0)
         (gw:merge (gw:sort-keyed (gw:take-n $items $half ())) (gw:sort-keyed (gw:drop-n $items $half)) ())))))
(= (gw:unkey $items $done)
   (if (== $items ()) (gw:reverse $done)
     (case (car-atom $items) (((GwKeyed $n $t $item) (gw:unkey (cdr-atom $items) (cons-atom $item $done)))))))

; Stored events oldest first: by created_at, then id. A created_at that is
; not a number sorts as 0.
(= (gw:event-key $event)
   (let* (($created (nostr:field $event "created_at")) ($id (nostr:field $event "id")))
     (GwKeyed (if (== (get-type $created) Number) $created 0) (if (nostr:is-text $id) $id "") $event)))
(= (gw:keyed-events $events $done)
   (if (== $events ()) (gw:reverse $done)
     (gw:keyed-events (cdr-atom $events) (cons-atom (gw:event-key (car-atom $events)) $done))))
(= (gw:sort-events $events) (gw:unkey (gw:sort-keyed (gw:keyed-events $events ())) ()))
(= (gw:keyed-texts $texts $done)
   (if (== $texts ()) (gw:reverse $done)
     (gw:keyed-texts (cdr-atom $texts) (cons-atom (GwKeyed 0 (car-atom $texts) (car-atom $texts)) $done))))
(= (gw:sort-texts $texts) (gw:unkey (gw:sort-keyed (gw:keyed-texts $texts ())) ()))

; ── facts ───────────────────────────────────────────────────────────────────
(= (gw:remove-all $atoms)
   (if (== $atoms ()) ()
     (let* (($atom (car-atom $atoms))
            ($removed (if (== $atom GwKeep) () (remove-atom &self $atom))))
       (gw:remove-all (cdr-atom $atoms)))))
(= (gw:get $name)
   (let $values (collapse (match &self (GwSetting $name $value) $value))
     (if (== $values ()) () (car-atom $values))))
(= (gw:set $name $value)
   (let $gone (gw:remove-all (collapse (match &self (GwSetting $name $old) (GwSetting $name $old))))
     (add-atom &self (GwSetting $name $value))))
(= (gw:once) (== (gw:get mode) once))
(= (gw:secret $key)
   (let $secrets (collapse (match &self (GwKey $key $secret) $secret))
     (if (== $secrets ()) () (car-atom $secrets))))
(= (gw:recipient-of $key)
   (let $recipients (collapse (match &self (GwInbound $key $recipient) $recipient))
     (if (== $recipients ()) () (car-atom $recipients))))
(= (gw:name-of $pubkey)
   (let $names (collapse (match &self (GwName $pubkey $name) $name))
     (if (== $names ()) () (car-atom $names))))
; By registry name, the last key of that name, as a reversed dict keeps it.
(= (gw:key-of-name $name) (gw:last (collapse (match &self (GwName $key $name) $key)) ()))
(= (gw:sender-key $sender)
   (let $exact (collapse (match &self (GwSender $sender $key) $key))
     (if (not (== $exact ())) (car-atom $exact)
       (let $parts (str:split "/" $sender)
         (if (== (size-atom $parts) 1) ()
           (let* (($pattern (gw:cat ((car-atom $parts) "/*")))
                  ($keys (collapse (match &self (GwSender $pattern $wild) $wild))))
             (if (== $keys ()) () (car-atom $keys))))))))
(= (gw:reply-to $sender)
   (let $addresses (collapse (match &self (GwReply $sender $address) $address))
     (if (== $addresses ()) $sender (car-atom $addresses))))

; The state, field by field as the Python gateway keeps it. A key's read
; position is a number with one relay, else an object of positions by relay.
(= (gw:since-value $key)
   (let $values (collapse (match &self (GwSince $key $value) $value))
     (if (== $values ()) () (car-atom $values))))
(= (gw:position $key $url)
   (let $value (gw:since-value $key)
     (if (== $value ()) 0
       (case $value
         (((JsonObject $pairs) (gw:field-or $value $url 0))
          ($number (if (gw:get single) $number 0)))))))
(= (gw:advance $key $url $stamp)
   (if (gw:get single)
     (gw:set-since $key (gw:max (gw:position $key $url) $stamp))
     (let* (($pairs (gw:pairs (gw:since-value $key)))
            ($stamp2 (gw:max (gw:field-or (JsonObject $pairs) $url 0) $stamp)))
       (gw:set-since $key (JsonObject (gw:put-pair $pairs $url $stamp2 false ()))))))
; The pairs with the one named $name set to $value, where it was first, or last.
(= (gw:put-pair $pairs $name $value $placed $done)
   (if (== $pairs ())
     (gw:reverse (if $placed $done (cons-atom (JsonPair $name $value) $done)))
     (case (car-atom $pairs)
       (((JsonPair $key $old)
         (if (== $key $name)
           (gw:put-pair (cdr-atom $pairs) $name $value true (if $placed $done (cons-atom (JsonPair $name $value) $done)))
           (gw:put-pair (cdr-atom $pairs) $name $value $placed (cons-atom (JsonPair $key $old) $done))))))))
(= (gw:position-stamps $values $done)
   (if (== $values ()) $done
     (let $value (car-atom $values)
       (gw:position-stamps (cdr-atom $values)
         (case $value
           (((JsonObject $pairs) (gw:pair-values $pairs $done))
            ($number (cons-atom $number $done))))))))
(= (gw:pair-values $pairs $done)
   (if (== $pairs ()) $done
     (case (car-atom $pairs) (((JsonPair $k $v) (gw:pair-values (cdr-atom $pairs) (cons-atom $v $done)))))))
(= (gw:set-since $key $stamp)
   (let $gone (gw:remove-all (collapse (match &self (GwSince $key $old) (GwSince $key $old))))
     (add-atom &self (GwSince $key $stamp))))
; A previous delivery suppresses another copy. This relay still saw it.
; Reuse the recorded timestamp. End-of-stored saves the advanced positions.
(= (gw:already-handled $name $id)
   (case (collapse (match &self (GwRecent $id $stamp) $stamp))
     ((() false)
      ($times
        (if (gw:get single) true
          (let* (($key (gw:inbound-key $name)) ($url (gw:inbound-url $name))
                 ($stamp (car-atom $times))
                 ($_ (if (> $stamp (gw:position $key $url)) (gw:advance $key $url $stamp) ())))
            true))))))
(= (gw:set-recent $id $stamp)
   (let $gone (gw:remove-all (collapse (match &self (GwRecent $id $old) (GwRecent $id $old))))
     (add-atom &self (GwRecent $id $stamp))))
(= (gw:receipted-has $id) (not (== (collapse (match &self (GwReceipted $id $stamp) $stamp)) ())))
(= (gw:set-receipted $id $stamp)
   (let $gone (gw:remove-all (collapse (match &self (GwReceipted $id $old) (GwReceipted $id $old))))
     (add-atom &self (GwReceipted $id $stamp))))
(= (gw:outbound-of $ident)
   (let $pending (collapse (match &self (GwOutbound $ident $value) $value))
     (if (== $pending ()) () (car-atom $pending))))
(= (gw:set-outbound $ident $value)
   (let $gone (gw:drop-outbound $ident) (add-atom &self (GwOutbound $ident $value))))
(= (gw:drop-outbound $ident)
   (gw:remove-all (collapse (match &self (GwOutbound $ident $old) (GwOutbound $ident $old)))))
(= (gw:sent-record $id)
   (let $records (collapse (match &self (GwSent $id $record) $record))
     (if (== $records ()) () (car-atom $records))))
(= (gw:set-sent $id $record)
   (let $gone (gw:remove-all (collapse (match &self (GwSent $id $old) (GwSent $id $old))))
     (add-atom &self (GwSent $id $record))))
(= (gw:notice-at $sender $reason)
   (let $stamps (collapse (match &self (GwNotice $sender $reason $at) $at))
     (if (== $stamps ()) () (car-atom $stamps))))
(= (gw:set-notice $sender $reason $at)
   (let $gone (gw:remove-all (collapse (match &self (GwNotice $sender $reason $old) (GwNotice $sender $reason $old))))
     (add-atom &self (GwNotice $sender $reason $at))))

; ── paths ───────────────────────────────────────────────────────────────────
; Path.expanduser for "~" and "~/...".
(= (gw:expand $path)
   (let $home (system:getenv-or-default "HOME" "")
     (if (== $path "~") $home
       (if (str:starts-with $path "~/") (gw:cat ($home (str:byte-slice $path 1 (str:byte-length $path)))) $path))))
(= (gw:parent $path)
   (let $parts (str:split "/" $path)
     (if (== (size-atom $parts) 1) "."
       (let $joined (str:join "/" (gw:but-last $parts)) (if (== $joined "") "/" $joined)))))
; Relative to the configuration's directory, as the Python gateway reads it.
(= (gw:relative $directory $value)
   (let $path (gw:expand $value)
     (if (str:starts-with $path "/") $path (gw:cat ($directory "/" $path)))))
; Path.with_suffix(".tmp").
(= (gw:with-tmp $path)
   (let* (($name (gw:last (str:split "/" $path) ""))
          ($prefix (str:byte-slice $path 0 (- (str:byte-length $path) (str:byte-length $name))))
          ($pieces (str:split "." $name))
          ($stem (str:join "." (gw:but-last $pieces))))
     (if (and (> (size-atom $pieces) 1) (and (not (== $stem "")) (not (== (gw:last $pieces "") ""))))
       (gw:cat ($prefix $stem ".tmp"))
       (gw:cat ($path ".tmp")))))

(= (gw:read-file $path)
   (case (fs:read-text-result $path 0 "raw")
     (((ok $text) $text)
      (("ok" $text2) $text2)
      ($refused (gw:failed os (gw:cat ($path ": " (gw:text $refused))))))))

; ── configuration ───────────────────────────────────────────────────────────
(= (gw:field-or $object $key $default)
   (let $value (nostr:field $object $key) (if (== $value nostr:missing) $default $value)))

(= (gw:load-config $config-path)
   (let* (($path (gw:expand $config-path)) ($text (gw:read-file $path)))
     (case $text
       (((gw:failed $kind $detail) $text)
        ($read (case (toml:parse $read)
                 (((JsonObject $pairs) (gw:configure (JsonObject $pairs) (gw:parent $path)))
                  ($bad (gw:failed value (gw:cat ($path ": " (gw:text $bad))))))))))))

; (GwRelays SINGLE ((NAME URL) ...)): the [[relays]] tables in order, or
; `relay`, one relay for everything.
(= (gw:relay-list $config)
   (let $tables (nostr:field $config "relays")
     (if (== $tables nostr:missing)
       (let $relay (gw:field-or $config "relay" ())
         (if (nostr:is-text $relay) (GwRelays true (("relay" $relay))) (gw:failed value "the configuration names no relay")))
       (let $list (gw:relay-tables (nostr:items $tables) ())
         (if (or (== $list ()) (== $list GwBadRelays))
           (gw:failed value "[[relays]] needs a name and a ws:// or wss:// url in each table, names distinct")
           (GwRelays false $list))))))
(= (gw:relay-tables $tables $done)
   (if (== $tables ()) (gw:reverse $done)
     (let* (($table (car-atom $tables)) ($name (gw:field-or $table "name" ())) ($url (gw:field-or $table "url" ())))
       (if (and (nostr:is-text $name)
             (and (nostr:is-text $url)
               (and (or (str:starts-with $url "ws://") (str:starts-with $url "wss://")) (not (gw:relay-named $name $done)))))
         (gw:relay-tables (cdr-atom $tables) (cons-atom ($name $url) $done))
         GwBadRelays))))
(= (gw:relay-named $name $relays)
   (if (== $relays ()) false
     (let ($n $u) (car-atom $relays) (if (== $n $name) true (gw:relay-named $name (cdr-atom $relays))))))

(= (gw:configure $config $directory)
   (let* (($relays (gw:relay-list $config))
          ($registry (gw:field-or $config "registry" ()))
          ($keys (gw:field-or $config "keys" ())))
     (case $relays
       (((gw:failed $rk $rd) $relays)
        ((GwRelays $single $list)
       (if (not (nostr:is-text $registry)) (gw:failed value "the configuration names no registry")
         (if (not (nostr:is-text $keys)) (gw:failed value "the configuration names no keys file")
           (let $registry-path (gw:relative $directory $registry)
             (case (gw:read-file $registry-path)
               (((gw:failed $kind $detail) (gw:failed $kind $detail))
                ($text
                 (let* (($names (gw:add-names (nostr:load-registry $registry-path)))
                        ($reads (gw:add-reads (nostr:registry-relays $registry-path)))
                        ($loaded (gw:load-keys (gw:relative $directory $keys))))
                   (case $loaded
                     (((gw:failed $kind2 $detail2) $loaded)
                      ($ok (gw:configure-rest $config $directory $single $list))))))))))))))))

(= (gw:positive-integer $value)
   (if (nostr:is-integer $value) (>= $value 1) false))

(= (gw:configure-rest $config $directory $single $relays)
   (let* (($s0 (gw:set single $single))
          ($s1 (gw:set relays $relays))
          ($s2 (gw:set state (gw:relative $directory
                 (gw:field-or $config "state" "~/.local/state/godelclaw-nostr/gateway.json"))))
          ($s3 (gw:set space (gw:field-or $config "space" "agent-mail")))
          ($s4 (gw:set outbox (gw:field-or $config "outbox" "nostr")))
          ($s5 (gw:set overlap (gw:field-or $config "overlap" 600)))
          ($s6 (gw:set receipt-days (gw:field-or $config "receipt_days" 30)))
          ($s7 (gw:set socket (gw:mail-socket $config $directory)))
          ($s8 (gw:add-table (gw:pairs (gw:field-or $config "inbound" (JsonObject ()))) inbound))
          ($s9 (gw:add-table (gw:pairs (gw:field-or $config "senders" (JsonObject ()))) senders))
          ($s10 (gw:add-table (gw:pairs (gw:field-or $config "replies" (JsonObject ()))) replies))
          ($s11 (gw:set domain (gw:field-or $config "domain" "")))
          ($s12 (gw:set notice-period (gw:field-or $config "notice-period" (gw:field-or $config "notice_period" 86400))))
          ($s13 (gw:set fetch-page (gw:field-or $config "fetch-page" (gw:field-or $config "fetch_page" 5000))))
          ($s14 (gw:set ack-overdue (gw:field-or $config "ack-overdue" (gw:field-or $config "ack_overdue" 600))))
          ($s15 (gw:set fetch-overlap (gw:field-or $config "fetch-overlap" (gw:field-or $config "fetch_overlap" 86400))))
          ($s16 (gw:set full-refresh-every (gw:field-or $config "full-refresh-every" (gw:field-or $config "full_refresh_every" 86400)))))
     (if (not (gw:positive-integer (gw:get notice-period)))
       (gw:failed value "notice-period must be at least 1")
       (if (not (gw:positive-integer (gw:get fetch-page)))
         (gw:failed value "fetch-page must be at least 1")
         (if (not (gw:positive-integer (gw:get ack-overdue)))
           (gw:failed value "ack-overdue must be at least 1")
           (if (not (gw:positive-integer (gw:get fetch-overlap)))
             (gw:failed value "fetch-overlap must be at least 1")
             (if (not (gw:positive-integer (gw:get full-refresh-every)))
               (gw:failed value "full-refresh-every must be at least 1")
               (if (or (== (gw:get domain) "") (gw:agent-name (gw:get domain)))
                 (gw:check-config)
                 (gw:failed value (gw:cat ("not a claw-mail domain name: " (gw:quoted (gw:get domain)))))))))))))

(= (gw:add-table $pairs $table)
   (if (== $pairs ()) ()
     (let* (((JsonPair $key $value) (car-atom $pairs))
            ($added (case $table
                      ((inbound (add-atom &self (GwInbound $key $value)))
                       (senders (add-atom &self (GwSender $key $value)))
                       (replies (add-atom &self (GwReply $key $value)))))))
       (gw:add-table (cdr-atom $pairs) $table))))

; A later registry entry for a name replaces an earlier one.
(= (gw:add-reads $entries)
   (if (== $entries ()) ()
     (case (car-atom $entries)
       (((nostr:reads $name $relays)
         (let* (($gone (gw:remove-all (collapse (match &self (GwReads $name $old) (GwReads $name $old)))))
                ($added (if (== $relays ()) () (add-atom &self (GwReads $name $relays)))))
           (gw:add-reads (cdr-atom $entries))))
        ($other (gw:add-reads (cdr-atom $entries)))))))

(= (gw:add-names $members)
   (if (== $members ()) ()
     (case (car-atom $members)
       (((nostr:member-name $key $name)
         (let $added (add-atom &self (GwName $key $name)) (gw:add-names (cdr-atom $members))))
        ($other (gw:add-names (cdr-atom $members)))))))

; CETTA_SHARED_MAIL_SOCKET, else `socket` here, else claw-mail's mail.toml.
(= (gw:mail-socket $config $directory)
   (let $environment (system:getenv-or-default "CETTA_SHARED_MAIL_SOCKET" "")
     (if (not (== $environment "")) $environment
       (let $own (gw:field-or $config "socket" ())
         (if (nostr:is-text $own) (gw:relative $directory $own) (gw:claw-mail-socket))))))
(= (gw:claw-mail-socket)
   (let* (($xdg (system:getenv-or-default "XDG_CONFIG_HOME" ""))
          ($base (if (== $xdg "") (gw:expand "~/.config") $xdg))
          ($path (gw:expand (system:getenv-or-default "CLAW_MAIL_CONFIG" (gw:cat ($base "/godelclaw/mail.toml"))))))
     (case (gw:read-file $path)
       (((gw:failed $kind $detail) "")
        ($text (case (toml:parse $text)
                 (((JsonObject $pairs)
                   (let $socket (gw:field-or (JsonObject $pairs) "socket" "")
                     (if (== $socket "") "" (gw:relative (gw:parent $path) $socket))))
                  ($bad ""))))))))

; A key file others can read is refused, as the Python gateway refuses it.
(= (gw:load-keys $path)
   (case (fs:metadata $path follow-permissions)
     (((fs:info $kind $size $identity (fs:permissions $bits))
       (if (> (% $bits 64) 0) (gw:failed permission (gw:cat ($path " is readable by others; make it 0600")))
         (case (gw:read-file $path)
           (((gw:failed $k $d) (gw:failed $k $d))
            ($text (gw:add-keys (gw:pairs (json:parse $text)) $path))))))
      ($refused (gw:failed os (gw:cat ($path ": " (gw:text $refused))))))))
(= (gw:add-keys $pairs $path)
   (if (== $pairs ()) GwKeysLoaded
     (let* (((JsonPair $name $entry) (car-atom $pairs))
            ($secret (gw:field-or $entry "seckey_hex" ())))
       (if (not (nostr:is-text $secret)) (gw:failed value (gw:cat ($path ": no seckey_hex for " $name)))
         (let $added (add-atom &self (GwKey $name $secret)) (gw:add-keys (cdr-atom $pairs) $path))))))

(= (gw:check-names $names)
   (if (== $names ()) GwChecked
     (let $name (car-atom $names)
       (if (gw:agent-name (gw:last (str:split "/" $name) ""))
         (gw:check-names (cdr-atom $names))
         (gw:failed value (gw:cat ("not a claw-mail name: " (gw:text $name))))))))
(= (gw:missing-keys $names $missing)
   (if (== $names ()) $missing
     (let $name (car-atom $names)
       (gw:missing-keys (cdr-atom $names)
         (if (or (not (== (gw:secret $name) ())) (nostr:member $name $missing)) $missing (cons-atom $name $missing))))))
(= (gw:check-config)
   (case (gw:check-names (gw:append (collapse (match &self (GwInbound $key $recipient) $recipient)) ((gw:get outbox))))
     ((GwChecked
       (let $missing (gw:missing-keys (gw:append (collapse (match &self (GwInbound $k $r) $k))
                                                 (collapse (match &self (GwSender $s $sk) $sk))) ())
         (if (== $missing ()) GwConfigured
           (gw:failed value (gw:cat ("no key for: " (str:join ", " (gw:sort-texts $missing))))))))
      ($failure $failure))))

; ── state ───────────────────────────────────────────────────────────────────
(= (gw:known-field $name)
   (nostr:member $name ("since" "recent" "receipted" "outbound" "sent" "notices")))
(= (gw:load-state)
   (let $path (gw:get state)
     (case (fs:read-text-result $path 0 "raw")
       (((ok $text) (gw:state-from (json:parse $text) $path))
        (("ok" $text2) (gw:state-from (json:parse $text2) $path))
        ((missing $where) (gw:state-from (JsonObject ()) $path))
        (("missing" $where2) (gw:state-from (JsonObject ()) $path))
        ($refused (gw:failed os (gw:cat ($path ": " (gw:text $refused)))))))))
(= (gw:state-from $value $path)
   (case $value
     (((JsonObject $pairs)
       (let* (($order (gw:state-fields $pairs ()))
              ($missing (gw:absent-fields ("since" "recent" "receipted" "outbound" "sent" "notices") $order ())))
         (gw:set state-order (gw:append $order $missing))))
      ($other (gw:failed value (gw:cat ($path ": not a JSON object")))))))
(= (gw:absent-fields $fields $present $missing)
   (if (== $fields ()) (gw:reverse $missing)
     (let $field (car-atom $fields)
       (gw:absent-fields (cdr-atom $fields) $present
         (if (nostr:member $field $present) $missing (cons-atom $field $missing))))))
; Each top-level field once, in the file's order; a field that is not one of
; the known state fields is kept as it was.
(= (gw:state-fields $pairs $order)
   (if (== $pairs ()) (gw:reverse $order)
     (let* (((JsonPair $name $value) (car-atom $pairs))
            ($seen (nostr:member $name $order))
            ($loaded (if (gw:known-field $name) (gw:load-field $name (gw:pairs $value))
                       (gw:set (GwStateExtra $name) $value))))
       (gw:state-fields (cdr-atom $pairs) (if $seen $order (cons-atom $name $order))))))
(= (gw:load-notices $sender $pairs)
   (if (== $pairs ()) ()
     (let* (((JsonPair $reason $at) (car-atom $pairs))
            ($set (gw:set-notice $sender $reason $at)))
       (gw:load-notices $sender (cdr-atom $pairs)))))
(= (gw:load-field $name $pairs)
   (if (== $pairs ()) ()
     (let* (((JsonPair $key $value) (car-atom $pairs))
            ($added (case $name
                      (("since" (gw:set-since $key $value))
                       ("recent" (gw:set-recent $key $value))
                       ("receipted" (gw:set-receipted $key $value))
                       ("outbound" (gw:set-outbound $key $value))
                       ("sent" (gw:set-sent $key $value))
                       ("notices" (gw:load-notices $key (gw:pairs $value)))))))
       (gw:load-field $name (cdr-atom $pairs)))))

(= (gw:notices-pairs $senders $done)
   (if (== $senders ()) (gw:reverse $done)
     (let* (($sender (car-atom $senders))
            ($reasons (collapse (match &self (GwNotice $sender $r $at) (JsonPair $r $at)))))
       (gw:notices-pairs (cdr-atom $senders)
         (if (== $reasons ()) $done (cons-atom (JsonPair $sender (JsonObject $reasons)) $done))))))
(= (gw:field-json $name)
   (case $name
     (("since" (JsonObject (collapse (match &self (GwSince $k1 $v1) (JsonPair $k1 $v1)))))
      ("recent" (JsonObject (collapse (match &self (GwRecent $k2 $v2) (JsonPair $k2 $v2)))))
      ("receipted" (JsonObject (collapse (match &self (GwReceipted $k3 $v3) (JsonPair $k3 $v3)))))
      ("outbound" (JsonObject (collapse (match &self (GwOutbound $k4 $v4) (JsonPair $k4 $v4)))))
      ("sent" (JsonObject (collapse (match &self (GwSent $k5 $v5) (JsonPair $k5 $v5)))))
      ("notices" (JsonObject (gw:notices-pairs (gw:unique-texts (collapse (match &self (GwNotice $s $r $at) $s)) ()) ())))
      ($other (gw:get (GwStateExtra $name))))))
(= (gw:state-pairs $names $done)
   (if (== $names ()) (gw:reverse $done)
     (let $name (car-atom $names)
       (gw:state-pairs (cdr-atom $names) (cons-atom (JsonPair $name (gw:field-json $name)) $done)))))

; json.dump of the state to a 0600 temporary file, fsync, rename, then sync parent directory.
(= (gw:sync-dir $dir)
   (case (fs:open-read $dir)
     (((fs:failed $a $b $c $d $e $f) (gw:failed os (gw:cat ($dir ": " $f))))
      ($dfd
       (let* (($synced (fs:sync $dfd))
              ($closed (fs:close $dfd))
              ($failures (gw:fs-failures ($synced $closed) ())))
         (if (== $failures ()) GwSaved
           (gw:failed os (gw:cat ($dir ": " (gw:text (car-atom $failures)))))))))))
(= (gw:save)
   (let* (($path (gw:get state))
          ($parent (gw:parent $path))
          ($temporary (gw:with-tmp $path))
          ($directory (fs:make-directories $parent 511))
          ($text (json:stringify-python (JsonObject (gw:state-pairs (gw:get state-order) ())))))
     (case (fs:open-write $temporary ("create" "truncate") 384)
       (((fs:failed $a $b $c $d $e $f) (gw:failed os (gw:cat ($temporary ": " $f))))
        ($writer
         (let* (($written (fs:write-all $writer $text))
                ($synced (fs:sync $writer))
                ($closed (fs:close $writer))
                ($failures (gw:fs-failures ($written $synced $closed) ())))
           (if (not (== $failures ())) (gw:failed os (gw:cat ($temporary ": " (gw:text (car-atom $failures)))))
             (case (fs:rename $temporary $path)
               (((fs:failed $a2 $b2 $c3 $d2 $e2 $f2) (gw:failed os (gw:cat ($path ": " $f2))))
                ($renamed (gw:sync-dir $parent)))))))))))
(= (gw:fs-failures $results $failures)
   (if (== $results ()) $failures
     (gw:fs-failures (cdr-atom $results)
       (case (car-atom $results) (((fs:failed $a $b $c $d $e $f) (cons-atom $f $failures)) ($ok $failures))))))

; Forget sent mail past its receipt period and expired failure-notice windows.
(= (gw:prune)
   (let* (($now (system:wall-time))
          ($oldest (- $now (* (gw:get receipt-days) 86400)))
          ($notice-cutoff (- $now (gw:get notice-period)))
          ($r1 (gw:remove-all (collapse (match &self (GwSent $i3 $record)
                 (if (gw:before-stamp (nostr:field $record "at") $oldest) (GwSent $i3 $record) GwKeep)))))
          ($r2 (gw:remove-all (collapse (match &self (GwNotice $s $reason $at)
                 (if (gw:expired-notice $at $notice-cutoff) (GwNotice $s $reason $at) GwKeep))))))
     GwPruned))
(= (gw:before-stamp $stamp $limit) (if (== (get-type $stamp) Number) (< $stamp $limit) true))
(= (gw:expired-notice $stamp $cutoff) (if (== (get-type $stamp) Number) (<= $stamp $cutoff) true))

; ── links ───────────────────────────────────────────────────────────────────
; A relay connection: (GwLink NAME ROLE CONN PHASE DEADLINE). ROLE is
; (inbound KEY RECIPIENT URL), (outbound IDENT SENDER KEY EVENT ROUTES
; UNREACHABLE REASON) or (receipt LINK EVENT RECEIPT KEY ROUTES UNREACHABLE
; REASON): ROUTES are the relays still to try, the first being this link's,
; UNREACHABLE whether one tried was out of reach, REASON the last refusal.
; PHASE is connecting, challenge, (auth ID), (paging LIVE-SUB PAGE-SUB PREV-UNTIL),
; (live SUB), (publish ID), (backoff TIMER) or done; DEADLINE is a monotonic
; millisecond or 0. Outstanding io requests are (GwReq ID NAME CONN WHAT).
(= (gw:link $name)
   (let $links (collapse (match &self (GwLink $name $r $c $p $d) (GwLink $name $r $c $p $d)))
     (if (== $links ()) () (car-atom $links))))
(= (gw:drop-link $name)
   (gw:remove-all (collapse (match &self (GwLink $name $r $c $p $d) (GwLink $name $r $c $p $d)))))
(= (gw:put-link $name $role $conn $phase $deadline)
   (let $gone (gw:drop-link $name) (add-atom &self (GwLink $name $role $conn $phase $deadline))))
(= (gw:set-deadline $name $deadline)
   (case (gw:link $name)
     (((GwLink $n $role $conn $phase $old) (gw:put-link $name $role $conn $phase $deadline))
      ($none ()))))

(= (gw:queue-of $name)
   (let $queues (collapse (match &self (GwQueue $name $items) $items)) (if (== $queues ()) () (car-atom $queues))))
(= (gw:set-queue $name $items)
   (let $gone (gw:remove-all (collapse (match &self (GwQueue $name $old) (GwQueue $name $old))))
     (add-atom &self (GwQueue $name $items))))
(= (gw:enqueue $name $items) (gw:set-queue $name (gw:append (gw:queue-of $name) $items)))
(= (gw:stored-of $name)
   (let $stored (collapse (match &self (GwStored $name $items) $items)) (if (== $stored ()) () (car-atom $stored))))
(= (gw:set-stored $name $items)
   (let $gone (gw:remove-all (collapse (match &self (GwStored $name $old) (GwStored $name $old))))
     (add-atom &self (GwStored $name $items))))
(= (gw:page-of $name)
   (let $pages (collapse (match &self (GwPage $name $items) $items)) (if (== $pages ()) () (car-atom $pages))))
(= (gw:set-page $name $items)
   (let $gone (gw:remove-all (collapse (match &self (GwPage $name $old) (GwPage $name $old))))
     (add-atom &self (GwPage $name $items))))
(= (gw:live-buf-of $name)
   (let $bufs (collapse (match &self (GwLiveBuf $name $items) $items)) (if (== $bufs ()) () (car-atom $bufs))))
(= (gw:set-live-buf $name $items)
   (let $gone (gw:remove-all (collapse (match &self (GwLiveBuf $name $old) (GwLiveBuf $name $old))))
     (add-atom &self (GwLiveBuf $name $items))))
(= (gw:page-seen-has $name $id)
   (not (== (collapse (match &self (GwPageSeen $name $id) true)) ())))
(= (gw:mark-page-seen $name $id)
   (if (gw:page-seen-has $name $id) false (let $a (add-atom &self (GwPageSeen $name $id)) true)))
(= (gw:clear-page-seen $name)
   (gw:remove-all (collapse (match &self (GwPageSeen $name $id) (GwPageSeen $name $id)))))
(= (gw:awaiting $name) (not (== (collapse (match &self (GwAwait $name $r $e) $r)) ())))
(= (gw:clear-link $name)
   (let* (($q (gw:remove-all (collapse (match &self (GwQueue $name $a) (GwQueue $name $a)))))
          ($s (gw:remove-all (collapse (match &self (GwStored $name $b) (GwStored $name $b)))))
          ($p (gw:remove-all (collapse (match &self (GwPage $name $p1) (GwPage $name $p1)))))
          ($ps (gw:clear-page-seen $name))
          ($l (gw:remove-all (collapse (match &self (GwLiveBuf $name $l1) (GwLiveBuf $name $l1)))))
          ($w (gw:remove-all (collapse (match &self (GwAwait $name $c $d) (GwAwait $name $c $d)))))
          ($r (gw:remove-all (collapse (match &self (GwAwaitRoutes $name $e $f $g) (GwAwaitRoutes $name $e $f $g))))))
     ()))

; Doubling backoff up to 300 s (5 minutes), reset to 1 s only on healthy completion.
(= (gw:backoff-of $name)
   (let $values (collapse (match &self (GwBackoff $name $seconds) $seconds)) (if (== $values ()) 1 (car-atom $values))))
(= (gw:reset-backoff $name)
   (let $gone (gw:remove-all (collapse (match &self (GwBackoff $name $old) (GwBackoff $name $old))))
     ()))
(= (gw:next-backoff $name)
   (let* (($current (gw:backoff-of $name))
          ($gone (gw:remove-all (collapse (match &self (GwBackoff $name $old) (GwBackoff $name $old)))))
          ($next (gw:min 300 (* $current 2)))
          ($stored (add-atom &self (GwBackoff $name $next))))
     $current))

(= (gw:kind-name $kind)
   (case $kind
     ((connection "ConnectionError") (permission "PermissionError") (timeout "TimeoutError")
      (value "ValueError") (runtime "RuntimeError") (os "OSError") ($other (gw:text $kind)))))

(= (gw:submit $name $conn $what $request)
   (case (io:submit $request)
     (((io:pending $id) (let $added (add-atom &self (GwReq $id $name $conn $what)) (GwPending $id)))
      ($refused (gw:failed connection (gw:text $refused))))))
(= (gw:send $name $conn $items)
   (let $text (nostr:compact (JsonArray $items)) (gw:submit $name $conn send (ws:send $conn $text))))
(= (gw:listen $name $conn)
   (case (gw:submit $name $conn receive (ws:receive $conn))
     (((GwPending $r) ())
      ($failure (gw:link-failed $name $failure)))))
(= (gw:close-conn $name $conn)
   (let $submitted (gw:submit $name $conn close (ws:close $conn 1000 "")) ()))

(= (gw:secret-of-role $role)
   (case $role
     (((inbound $key $recipient $url) (gw:secret $key))
      ((outbound $ident $sender $key2 $event $routes $unreachable $reason) (gw:secret $key2))
      ((receipt $link $delivered $receipt $key3 $routes2 $unreachable2 $reason2) (gw:secret $key3)))))
(= (gw:role-url $role)
   (case $role
     (((inbound $key $recipient $url) $url)
      ((outbound $ident $sender $key2 $event $routes $unreachable $reason) (car-atom $routes))
      ((receipt $link $delivered $receipt $key3 $routes2 $unreachable2 $reason2) (car-atom $routes2)))))

; The relays a member reads, in our order: all of ours when its registry entry
; names none, and the one relay when there is one.
(= (gw:routes $name)
   (let* (($reads (collapse (match &self (GwReads $name $relays) $relays)))
          ($wanted (if (== $reads ()) () (car-atom $reads))))
     (gw:route-urls (gw:get relays) $wanted (gw:get single) ())))
(= (gw:route-urls $relays $wanted $single $done)
   (if (== $relays ()) (gw:reverse $done)
     (let ($name $url) (car-atom $relays)
       (gw:route-urls (cdr-atom $relays) $wanted $single
         (if (or $single (or (== $wanted ()) (nostr:member $name $wanted))) (cons-atom $url $done) $done)))))
(= (gw:relay-urls $relays)
   (if (== $relays ()) () (let ($name $url) (car-atom $relays) (cons-atom $url (gw:relay-urls (cdr-atom $relays))))))
(= (gw:no-route $name) (gw:cat ("none of our relays is one " (gw:text $name) " reads")))

(= (gw:open-link $name $role)
   (let $relay (gw:role-url $role)
     (case (gw:submit $name 0 connect (ws:connect $relay 30000 4194304))
       (((GwPending $conn) (gw:put-link $name $role $conn connecting 0))
        ($failure (let $put (gw:put-link $name $role 0 connecting 0) (gw:link-failed $name $failure)))))))

; A completed request of a link. Completions of an earlier connection are
; spent; a connection that opened after its link moved on is closed.
(= (gw:link-event $id $name $conn $what $value)
   (case (gw:link $name)
     (((GwLink $n $role $current $phase $deadline)
       (if (== $what connect)
         (if (and (== $current $id) (== $phase connecting))
           (case $value
             (((ws:connected $c) (gw:connected $name $role $current))
              ($other (gw:link-failed $name (gw:failed connection (gw:lost $other))))))
           (gw:close-stale $name $id $value))
         (if (== $what retry)
           (if (== $phase (backoff $id)) (gw:restart $name $role) ())
           (if (== $what close) ()
             (if (not (== $conn $current)) ()
               (if (== $what receive)
                 (case $value
                   (((ws:message $c2 $text) (gw:on-message $name $current $text))
                    ($lost (gw:link-failed $name (gw:failed connection (gw:lost $lost))))))
                 (case $value
                   (((ws:sent $c3) ())
                    ($lost2 (gw:link-failed $name (gw:failed connection (gw:lost $lost2))))))))))))
      ($none (gw:close-stale $name $id $value)))))
(= (gw:close-stale $name $id $value)
   (case $value (((ws:connected $c) (gw:close-conn $name $c)) ($other ()))))
(= (gw:lost $value)
   (case $value
     (((ws:closed $c $code $reason) "relay closed the connection")
      ((ws:failed $c2 $code2 $text) (gw:text $text))
      ($other (gw:text $other)))))

(= (gw:connected $name $role $conn)
   (let $put (gw:put-link $name $role $conn challenge (+ (gw:now) 30000)) (gw:listen $name $conn)))

(= (gw:on-message $name $conn $text)
   (let $handled (gw:message $name (case (json:parse $text) (((JsonArray $items) $items) ($other ()))))
     (case (gw:link $name)
       (((GwLink $n $role $current $phase $deadline)
         (if (and (== $current $conn) (gw:reading $phase)) (gw:listen $name $conn) ()))
        ($none ())))))
(= (gw:reading $phase)
   (case $phase
     ((challenge true) ((auth $a) true) ((paging $ls $ps $u) true) ((live $l) true) ((publish $p) true) ($other false))))

; Before sign-in every message must be a JSON array, and each resets the
; 30-second wait; after it, anything else is ignored, as the Python reader does.
(= (gw:message $name $items)
   (case (gw:link $name)
     (((GwLink $n $role $conn $phase $deadline)
       (if (gw:signing-in $phase)
         (if (== $items ()) (gw:link-failed $name (gw:failed value "relay sent a message that is not a JSON array"))
           (gw:sign-in-step $name $role $conn $phase $items))
         (if (< (size-atom $items) 2) () (gw:reader-step $name $role $conn $phase $items))))
      ($none ()))))
(= (gw:signing-in $phase) (case $phase ((challenge true) ((auth $a) true) ($other false))))

; (GwOk ACCEPTED REASON) when the items are an OK answer naming this event.
(= (gw:ok-answer $items $event-id)
   (if (< (size-atom $items) 3) ()
     (let* (($verb (car-atom $items)) ($rest (cdr-atom $items)) ($named (car-atom $rest)) ($tail (cdr-atom $rest)))
       (if (and (== $verb "OK") (== $named $event-id))
         (GwOk (== (car-atom $tail) true) (if (< (size-atom $tail) 2) "" (gw:text (car-atom (cdr-atom $tail)))))
         ()))))

(= (gw:sign-in-step $name $role $conn $phase $items)
   (let $renewed (+ (gw:now) 30000)
     (case $phase
       ((challenge
         (case $items
           ((("AUTH" $challenge) (gw:authenticate $name $role $conn $challenge))
            ($other (gw:put-link $name $role $conn challenge $renewed)))))
        ((auth $auth-id)
         (case (gw:ok-answer $items $auth-id)
           (((GwOk true $reason) (gw:signed-in $name $role $conn))
            ((GwOk false $reason2)
             (gw:link-failed $name (gw:failed permission (gw:cat ("relay refused sign-in: " $reason2)))))
            ($not-ok (gw:put-link $name $role $conn $phase $renewed)))))
        ($other-phase ())))))

; NIP-42: a kind-22242 event naming the relay and the challenge.
(= (gw:authenticate $name $role $conn $challenge)
   (let* (($relay (gw:role-url $role))
          ($auth (nostr:sign (gw:secret-of-role $role) 22242
                   (JsonArray ((JsonArray ("relay" $relay)) (JsonArray ("challenge" $challenge)))) "" ())))
     (case (gw:send $name $conn ("AUTH" $auth))
       (((GwPending $s) (gw:put-link $name $role $conn (auth (nostr:field $auth "id")) (+ (gw:now) 30000)))
        ($failure (gw:link-failed $name $failure))))))

(= (gw:signed-in $name $role $conn)
   (case $role
     (((inbound $key $recipient $url) (gw:subscribe $name $role $conn $key $url))
      ((outbound $ident $sender $key2 $event $routes $unreachable $reason) (gw:publish-pending $name $role $conn $event))
      ((receipt $link $delivered $receipt $key3 $routes2 $unreachable2 $reason2)
       (gw:publish-pending $name $role $conn $receipt)))))

; ── inbound ─────────────────────────────────────────────────────────────────
; A key's link to a relay is named by the key, or with several relays by the
; key and the relay, as the Python gateway names its inbound tasks.
(= (gw:inbound-name $key $url) (if (gw:get single) $key (gw:cat ($key " at " $url))))
(= (gw:start-inbound $key $url)
   (let* (($name (gw:inbound-name $key $url))
          ($recipient (gw:recipient-of $key)))
     (gw:open-link $name (inbound $key $recipient $url))))
(= (gw:inbound-key $name)
   (case (gw:link $name) (((GwLink $n (inbound $key $r $u) $c $p $d) $key) ($other $name))))
(= (gw:inbound-url $name)
   (case (gw:link $name) (((GwLink $n (inbound $key $r $u) $c $p $d) $u) ($other ()))))

(= (gw:restart $name $role)
   (case $role
     (((inbound $key $recipient $url) (gw:start-inbound $key $url))
      ($other ()))))

; A full backward read is required on startup and after the refresh interval.
; Its timestamp is ephemeral: a process restart deliberately starts full again.
(= (gw:full-needed? $name)
   (let $at (gw:get (full-at $name))
     (if (nostr:is-integer $at)
       (>= (gw:now) (+ $at (* (gw:get full-refresh-every) 1000)))
       true)))

; An incremental run uses the day-scale overlap, not the old 600-second value.
(= (gw:read-cutoff $name $key $url)
   (if (gw:full-needed? $name) ()
     (gw:max 0 (- (gw:position $key $url) (gw:get fetch-overlap)))))

; One cutoff covers the initial subscription and every backward page of the run.
(= (gw:page-filter $name $key $bound)
   (let* (($until (gw:until $bound))
          ($base (JsonObject ((JsonPair "kinds" (JsonArray (3838 7)))
                              (JsonPair "#p" (JsonArray ((crypto:xonly-public-key (gw:secret $key)))))
                              (JsonPair "limit" (gw:get fetch-page)))))
          ($paged (if (== $until ()) $base
                    (JsonObject (append (gw:pairs $base) ((JsonPair "until" $until))))))
          ($after (case $bound
                    (((GwCursor $t $id) (JsonObject (cons-atom (JsonPair "until_id" $id) (gw:pairs $paged))))
                     ($other $paged))))
          ($cutoff (gw:get (read-since $name))))
     (if (== $cutoff ()) $after
       (JsonObject (append (gw:pairs $after) ((JsonPair "since" $cutoff)))))))

(= (gw:until $bound)
   (case $bound (((GwCursor $t $id) $t) ((GwTie $t) $t) ($t $t))))
(= (gw:page-sub) (gw:cat ("gc-page1-" (crypto:random-hex 8))))

; The next full read is a real deadline on a healthy live link, not merely a
; choice made on the next reconnect.
(= (gw:refresh-deadline $name)
   (let $at (gw:get (full-at $name))
     (if (nostr:is-integer $at) (+ $at (* (gw:get full-refresh-every) 1000)) 0)))

; Only a successfully completed full read refreshes the full-read timestamp.
(= (gw:mark-full-read $name)
   (let* (($marked (if (== (gw:get (read-since $name)) ())
                     (gw:set (full-at $name) (gw:now))
                     ()))
          ($scheduled (gw:set-deadline $name (gw:refresh-deadline $name))))
     $marked))

; Refresh is not a relay failure: close this link and start the same inbound
; role again without inventing a retry delay or losing the read position.
(= (gw:refresh-inbound $name $role $conn)
   (let* (($closed (if (> $conn 0) (gw:close-conn $name $conn) ()))
          ($cleared (gw:clear-link $name)))
     (case $role
       (((inbound $key $recipient $url) (gw:start-inbound $key $url))
        ($other ())))))

(= (gw:expire-link $name)
   (case (gw:link $name)
     (((GwLink $n $role $conn $phase $deadline)
        (case $phase
          (((live $sub)
             (if (gw:full-needed? $name)
               (gw:refresh-inbound $name $role $conn)
               (gw:link-failed $name (gw:failed timeout "the relay did not answer in time"))))
           ($other (gw:link-failed $name (gw:failed timeout "the relay did not answer in time"))))))
      ($none ()))))

; The mail and receipts addressed to the key, paged backwards to the relay's
; end on connect: stored ones oldest first, then live ones in arrival order.
(= (gw:subscribe $name $role $conn $key $url)
   (let* (($sub (gw:page-sub))
          ($cutoff (gw:read-cutoff $name $key $url))
          ($saved-cutoff (gw:set (read-since $name) $cutoff))
          ($filter (gw:page-filter $name $key ())))
     (case (gw:send $name $conn ("REQ" $sub $filter))
       (((GwPending $s)
         (let* (($c1 (gw:set-stored $name ()))
                ($c2 (gw:set-page $name ()))
                ($c3 (gw:clear-page-seen $name))
                ($c4 (gw:set-live-buf $name ())))
           (gw:put-link $name $role $conn (paging $sub $sub ()) 0)))
        ($failure (gw:link-failed $name $failure))))))

(= (gw:reader-step $name $role $conn $phase $items)
   (let* (($verb (car-atom $items)) ($key (car-atom (cdr-atom $items))))
     (case $phase
       (((paging $live-sub $page-sub $prev-until)
         (gw:paging-message $name $role $conn $live-sub $page-sub $prev-until $verb $key $items))
        ((live $sub2) (gw:subscription-message $name $role $conn $phase $sub2 $verb $key $items))
        ((publish $event-id) (gw:publication-message $name $role $conn $event-id $items))
        ($other ())))))

(= (gw:paging-message $name $role $conn $live-sub $page-sub $prev-until $verb $key $items)
   (if (== $key $page-sub)
     (if (and (== $verb "EVENT") (== (size-atom $items) 3))
       (gw:set-page $name (cons-atom (car-atom (cdr-atom (cdr-atom $items))) (gw:page-of $name)))
       (if (== $verb "EOSE")
         (gw:on-page-eose $name $role $conn $live-sub $page-sub $prev-until
           (== (cdr-atom (cdr-atom $items)) ("until_id")))
         (if (== $verb "CLOSED")
           (let $reason (if (> (size-atom $items) 2) (gw:text (car-atom (cdr-atom (cdr-atom $items)))) "")
             (gw:link-failed $name (gw:failed permission (gw:cat ("relay closed the subscription: " $reason)))))
           ())))
     (if (== $key $live-sub)
       (if (and (== $verb "EVENT") (== (size-atom $items) 3))
         (gw:set-live-buf $name (cons-atom (car-atom (cdr-atom (cdr-atom $items))) (gw:live-buf-of $name)))
         (if (== $verb "CLOSED")
           (let $reason2 (if (> (size-atom $items) 2) (gw:text (car-atom (cdr-atom (cdr-atom $items)))) "")
             (gw:link-failed $name (gw:failed permission (gw:cat ("relay closed the subscription: " $reason2)))))
           ()))
       (if (== $verb "OK") (gw:receipt-ok $name $items) ()))))

; A cursor page must be strictly ordered, including across requests.
; For time-only peers the rows in a page need not arrive in order.
(= (gw:after $last $time $id)
   (case $last
     ((() true)
      ((GwCursor $t $prior) (if (== $time $t) (> (str:compare $id $prior) 0) (< $time $t)))
      ((GwTie $t) (== $time $t))
      ($t (<= $time $t)))))

(= (gw:scan $name $page $bound $cursor $added $last)
   (if (== $page ()) (GwPageScan (gw:reverse $added) $last)
     (let* (($ev (car-atom $page))
            ($at (nostr:field $ev "created_at"))
            ($id (nostr:field $ev "id")))
       (if (not (and (nostr:is-integer $at) (nostr:is-hex $id 64))) GwPageIncomplete
         (if (not (gw:after $bound $at $id)) GwPageIncomplete
           (let* (($more (if (gw:mark-page-seen $name $id) (cons-atom $ev $added) $added))
                  ($next (if $cursor (GwCursor $at $id) (if (== $last ()) $at (gw:min $at $last)))))
             (gw:scan $name (cdr-atom $page) (if $cursor $next $bound) $cursor $more $next)))))))

; A time-only peer can sometimes resolve a saturated second with ordinary
; filters. Ask separately for letters and receipts, at the peer's full limit.
(= (gw:tie-filter $key $stamp $kind)
   (JsonObject ((JsonPair "kinds" (JsonArray ($kind)))
                (JsonPair "#p" (JsonArray ((crypto:xonly-public-key (gw:secret $key)))))
                (JsonPair "since" $stamp) (JsonPair "until" $stamp) (JsonPair "limit" 5000))))
(= (gw:page-request $name $sub $key $bound)
   (case $bound
     (((GwTie $t) ("REQ" $sub (gw:tie-filter $key $t 3838) (gw:tie-filter $key $t 7)))
      ($other ("REQ" $sub (gw:page-filter $name $key $bound))))))

(= (gw:tie-complete $page $t $letters $receipts)
   (if (or (>= $letters 5000) (>= $receipts 5000)) false
     (if (== $page ()) true
       (let $ev (car-atom $page)
         (if (!= (nostr:field $ev "created_at") $t) false
           (case (nostr:field $ev "kind")
             ((3838 (gw:tie-complete (cdr-atom $page) $t (+ $letters 1) $receipts))
              (7 (gw:tie-complete (cdr-atom $page) $t $letters (+ $receipts 1)))
              ($other false))))))))

(= (gw:previous-second $t) (if (> $t 0) (- $t 1) ()))

(= (gw:next-page $bound $page $last $cursor)
   (case $bound
     (((GwTie $t)
       (if (gw:tie-complete $page $t 0 0) (gw:previous-second $t) GwPageIncomplete))
      ((GwCursor $t $id) (if $cursor $last GwPageIncomplete))
      ($until
        (if (or $cursor (== $last ())) $last
          (if (!= $until $last) $last
            (if (>= (size-atom $page) (gw:min 5000 (gw:get fetch-page)))
              (GwTie $last) (gw:previous-second $last))))))))

(= (gw:incomplete $name)
   (let $_ (if (gw:once) (gw:set incomplete true) ())
     (gw:link-failed $name (gw:failed runtime "incomplete history: invalid page or time-only relay saturated within one second"))))

(= (gw:on-page-eose $name $role $conn $live-sub $page-sub $bound $cursor)
   (let* (($closed (if (== $page-sub $live-sub) ()
                     (case (gw:send $name $conn ("CLOSE" $page-sub)) (((GwPending $cs) ()) ($cf ())))))
          ($page (gw:reverse (gw:page-of $name))))
     (case (gw:scan $name $page $bound $cursor () ())
       ((GwPageIncomplete (gw:incomplete $name))
        ((GwPageScan $fresh-events $last)
         (let* (($accum (gw:set-stored $name (gw:append $fresh-events (gw:stored-of $name))))
                ($next (gw:next-page $bound $page $last $cursor)))
           (if (== $next GwPageIncomplete)
             (gw:incomplete $name)
             (if (not (== $next ()))
               (let* (($key (gw:inbound-key $name))
                      ($next-sub (gw:page-sub))
                      ($request (gw:page-request $name $next-sub $key $next)))
                 (case (gw:send $name $conn $request)
                   (((GwPending $s)
                     (let $cleared (gw:set-page $name ())
                       (gw:put-link $name $role $conn (paging $live-sub $next-sub $next) 0)))
                    ($failure (gw:link-failed $name $failure)))))
               (let* (($sorted (gw:sort-events (gw:stored-of $name)))
                      ($live-events (gw:reverse (gw:live-buf-of $name)))
                      ($c1 (gw:set-stored $name ()))
                      ($c2 (gw:set-page $name ()))
                      ($c3 (gw:clear-page-seen $name))
                      ($c4 (gw:set-live-buf $name ()))
                      ($put (gw:put-link $name $role $conn (live $live-sub) 0))
                      ($queued (gw:enqueue $name (gw:append $sorted (cons-atom GwEndOfStored $live-events)))))
                 (gw:pump $name))))))))))

(= (gw:subscription-message $name $role $conn $phase $sub $verb $key $items)
   (if (and (== $verb "EVENT") (and (== $key $sub) (== (size-atom $items) 3)))
     (gw:on-event $name $phase (car-atom (cdr-atom (cdr-atom $items))))
     (if (and (== $verb "CLOSED") (== $key $sub))
       (let $reason (if (> (size-atom $items) 2) (gw:text (car-atom (cdr-atom (cdr-atom $items)))) "")
         (gw:link-failed $name (gw:failed permission (gw:cat ("relay closed the subscription: " $reason)))))
       (if (== $verb "OK") (gw:receipt-ok $name $items) ()))))

(= (gw:on-event $name $phase $event)
   (let $queued (gw:enqueue $name ($event)) (gw:pump $name)))

; Take queued items in order; a receipt waiting for the relay's answer holds
; the rest.
(= (gw:pump $name)
   (if (gw:awaiting $name) ()
     (let $queue (gw:queue-of $name)
       (if (== $queue ()) ()
         (let* (($item (car-atom $queue)) ($rest (gw:set-queue $name (cdr-atom $queue))))
           (if (== $item GwEndOfStored) (gw:end-of-stored $name)
             (case (gw:take $name $item)
               (((gw:failed $kind $detail) (gw:link-failed $name (gw:failed $kind $detail)))
                (GwAwaiting ())
                ($done (gw:pump $name))))))))))

(= (gw:end-of-stored $name)
   (let $pruned (gw:prune)
     (case (gw:save)
       (((gw:failed $kind $detail) (gw:link-failed $name (gw:failed $kind $detail)))
        ($saved (let* (($marked (gw:mark-full-read $name))
                       ($reset (gw:reset-backoff $name)))
                  (if (gw:once) (gw:finish-key $name) (gw:pump $name))))))))

(= (gw:take $name $event)
   (if (not (gw:is-object $event)) GwSkipped
     (let $id (nostr:field $event "id")
       (if (not (nostr:is-text $id)) GwSkipped
         (if (gw:already-handled $name $id) GwSkipped
           (if (== (nostr:field $event "kind") 7)
             (case (gw:note-receipt $event)
               (((gw:failed $k $d) (gw:failed $k $d))
                ($noted (gw:record $name $event))))
             (case (gw:deliver $name $event)
               ((GwKept (gw:record $name $event))
                ((GwPublishReceipt $receipt) (gw:await-receipt $name $event $receipt))
                (GwRetry (gw:failed runtime
                           (gw:cat ("claw-mail did not take " (str:char-slice $id 0 16) "; retrying from the read position"))))
                ($failure $failure)))))))))

; The event is handled: remember it, advance the key's read position on the
; link's relay, save.
(= (gw:record $name $event)
   (let* (($created (nostr:field $event "created_at"))
          ($stamp (if (nostr:is-integer $created) $created 0))
          ($remembered (gw:set-recent (nostr:field $event "id") $stamp))
          ($advanced (gw:advance (gw:inbound-key $name) (gw:inbound-url $name) $stamp)))
     (gw:save)))

; Send one event into claw-mail if it is kept: GwKept, GwRetry to read it
; again later, or GwPublishReceipt when its author asked for a receipt.
(= (gw:deliver $name $event)
   (let* (($key (gw:inbound-key $name))
          ($secret (gw:secret $key))
          ($me (crypto:xonly-public-key $secret))
          ($pubkey (nostr:field $event "pubkey"))
          ($author (gw:name-of $pubkey))
          ($letter (if (== $author ()) ()
                     (if (== $pubkey $me) ()
                       (if (nostr:verify $event) (nostr:open-letter $secret $event) ())))))
     (if (== $letter ())
       (let $logged (gw:log (gw:cat ("not kept: " (str:char-slice (gw:text (nostr:field $event "id")) 0 16)
                                     " (unsigned, unregistered or does not open)")))
         GwKept)
       (let $sender (if (== (gw:get domain) "") (gw:cat ("nostr." $author)) (gw:cat ((gw:get domain) "/" $author)))
         (if (gw:agent-name (gw:last (str:split "/" $sender) ""))
           (gw:deliver-letter $name $key $event $letter $author $sender)
           (let $logged2 (gw:log (gw:cat ("not kept: registry name " (gw:quoted $author) " is not a claw-mail name")))
             GwKept))))))

(= (gw:deliver-letter $name $key $event $letter $author $sender)
   (let* (($id (nostr:field $event "id"))
          ($recipient (gw:recipient-of $key))
          ($text (gw:render $event $letter $author $recipient)))
     (case (if (== (gw:get domain) "")
             (shared-mail:post (gw:get socket) (gw:get space) $id $recipient $sender $text)
             (shared-mail:relay-in (gw:get socket) (gw:get space) $id $recipient $sender $text))
       (((mailbox:sent $sent $status) (gw:after-delivery $key $event $id))
        ((MailboxFailure identity-conflict)
         (let $logged (gw:log (gw:cat ("conflict on " $id ": the same identifier was delivered with other text")))
           GwKept))
        ($refused
         (let $logged2 (gw:log (gw:cat ("claw-mail refused " $id ": " (gw:text $refused)))) GwRetry))))))

(= (gw:after-delivery $key $event $id)
   (if (and (nostr:member (JsonArray ("ack" "request")) (nostr:items (nostr:field $event "tags")))
            (not (gw:receipted-has $id)))
     (GwPublishReceipt (nostr:receipt (gw:secret $key) $event "delivered"))
     GwKept))

; A delivered receipt goes, like mail, to the first relay its author reads
; that takes it: on this link's connection when it is that relay, else on a
; receipt link of its own. The link's queue waits for the outcome.
(= (gw:await-receipt $name $event $receipt)
   (let* (($author (gw:name-of (nostr:field $event "pubkey"))) ($routes (gw:routes $author)))
     (if (== $routes ())
       (let $logged (gw:log (gw:cat ("receipt for " (nostr:field $event "id") " refused: " (gw:no-route $author))))
         (gw:record $name $event))
       (gw:receipt-route $name $event $receipt $routes false ""))))

(= (gw:receipt-route $name $event $receipt $routes $unreachable $reason)
   (if (== $routes ())
     (if $unreachable
       (gw:failed connection (gw:cat ("no relay took the receipt for " (str:char-slice (nostr:field $event "id") 0 16))))
       (let $logged (gw:log (gw:cat ("receipt for " (nostr:field $event "id") " refused: " $reason)))
         (gw:record $name $event)))
     (let* (($url (car-atom $routes)) ($receipt-id (nostr:field $receipt "id")))
       (if (== $url (gw:inbound-url $name))
         (case (gw:link $name)
           (((GwLink $n $role $conn $phase $deadline)
             (case (gw:send $name $conn ("EVENT" $receipt))
               (((GwPending $s)
                 (let* (($waiting (add-atom &self (GwAwait $name $receipt-id $event)))
                        ($rest (cdr-atom $routes))
                        ($next (add-atom &self (GwAwaitRoutes $name $receipt $rest $unreachable)))
                        ($put (gw:put-link $name $role $conn $phase (+ (gw:now) 30000))))
                   GwAwaiting))
                ($failure $failure))))
            ($none (gw:failed connection "the connection is gone"))))
         (let* (($waiting (add-atom &self (GwAwait $name $receipt-id $event)))
                ($role (receipt $name $event $receipt (gw:inbound-key $name) $routes $unreachable $reason))
                ($opened (gw:open-link (gw:receipt-link $name) $role)))
           GwAwaiting)))))
(= (gw:receipt-link $name) (gw:cat ("receipt for " (gw:text $name))))

(= (gw:receipt-ok $name $items)
   (let $waits (collapse (match &self (GwAwait $name $receipt $event) (GwAwait $name $receipt $event)))
     (if (== $waits ()) ()
       (case (car-atom $waits)
         (((GwAwait $n $receipt-id $awaited)
           (case (gw:ok-answer $items $receipt-id)
             (((GwOk $accepted $reason) (gw:receipt-answered $name $receipt-id $awaited $accepted $reason))
              ($other ())))))))))

; The relay's answer to a receipt sent on the link's own connection. A
; refusal moves on to the author's next relay.
(= (gw:receipt-answered $name $receipt-id $event $accepted $reason)
   (let* (($gone (gw:remove-all (collapse (match &self (GwAwait $name $r0 $e0) (GwAwait $name $r0 $e0)))))
          ($cleared (gw:set-deadline $name (gw:refresh-deadline $name)))
          ($left (collapse (match &self (GwAwaitRoutes $name $r $routes $u) (GwAwaitRoutes $name $r $routes $u))))
          ($dropped (gw:remove-all $left))
          ($temp (gw:temporary-refusal $reason)))
     (case (if $accepted (gw:receipt-taken $name $event)
             (case $left
               ((((GwAwaitRoutes $n $receipt $routes $unreachable))
                 (gw:receipt-route $name $event $receipt $routes (or $unreachable $temp) $reason))
                ($none (gw:receipt-route $name $event () () $temp $reason)))))
       (((gw:failed $kind $detail) (gw:link-failed $name (gw:failed $kind $detail)))
        (GwAwaiting ())
        ($recorded (gw:pump $name))))))
(= (gw:receipt-taken $name $event)
   (let $noted (gw:set-receipted (nostr:field $event "id") (nostr:field $event "created_at")) (gw:record $name $event)))

; The answer on a receipt link: taken, or the next of the author's relays.
(= (gw:receipt-link-answered $link-name $role $accepted $reason)
   (case $role
     (((receipt $name $event $receipt $key $routes $unreachable $old)
       (let* (($gone (gw:remove-all (collapse (match &self (GwAwait $name $r $e) (GwAwait $name $r $e)))))
              ($dropped (gw:drop-link $link-name))
              ($retryable (or $unreachable (gw:temporary-refusal $reason))))
         (case (if $accepted (gw:receipt-taken $name $event)
                 (gw:receipt-route $name $event $receipt (cdr-atom $routes) $retryable $reason))
           (((gw:failed $kind $detail) (gw:link-failed $name (gw:failed $kind $detail)))
            (GwAwaiting ())
            ($recorded (gw:pump $name)))))))))
(= (gw:receipt-link-failed $link-name $role $failure)
   (case $role
     (((receipt $name $event $receipt $key $routes $unreachable $reason)
       (let* (($logged (gw:log (gw:cat ("relay " (car-atom $routes) " could not take "
                                         (str:char-slice (nostr:field $receipt "id") 0 16) ": " (gw:failure-text $failure)))))
              ($gone (gw:remove-all (collapse (match &self (GwAwait $name $r $e) (GwAwait $name $r $e)))))
              ($dropped (gw:drop-link $link-name)))
         (case (gw:receipt-route $name $event $receipt (cdr-atom $routes) true $reason)
           (((gw:failed $kind $detail) (gw:link-failed $name (gw:failed $kind $detail)))
            (GwAwaiting ())
            ($recorded (gw:pump $name)))))))))

; A delivered or read receipt for mail an agent sent is believed only from the
; key the mail was addressed to, and the sender is told.
(= (gw:note-receipt $event)
   (case (nostr:receipt-fact $event)
     (((nostr:receipted $message $how)
       (let $record (gw:sent-record $message)
         (if (== $record ()) GwNoted
           (if (not (nostr:verify $event)) GwNoted
             (if (not (== (nostr:field $event "pubkey") (nostr:field $record "to_key"))) GwNoted
               (let* (($state (if (== $how "delivered") "Delivered" "Read"))
                      ($to (gw:text (nostr:field $record "to")))
                      ($subject (gw:text (nostr:field $record "subject")))
                      ($text (gw:cat ($state " by " $to ": " $subject " (event " $message ")"))))
                 (gw:tell (nostr:field $record "sender") (gw:cat ("nostr-receipt-" (nostr:field $event "id"))) $text)))))))
      ($none GwNoted))))

; The claw-mail text of a kept message: mail headers, a blank line, the body.
(= (gw:event-ids $values $done)
   (if (== $values ()) (gw:reverse $done)
     (let $value (car-atom $values)
       (gw:event-ids (cdr-atom $values) (if (nostr:is-hex $value 64) (cons-atom $value $done) $done)))))
(= (gw:render $event $letter $author $recipient)
   (case $letter
     (((nostr:letter $subject $body $type $task)
       (let* (($id (nostr:field $event "id"))
              ($parents (gw:event-ids (nostr:tag-values $event "e") ()))
              ($date (system:format-time "%a, %d %b %Y %H:%M:%S GMT" (nostr:field $event "created_at") utc))
              ($head (gw:cat ("From: " $author " <" (nostr:field $event "pubkey") "@nostr>\nTo: " $recipient
                              "\nSubject: " (gw:header-value $subject) "\nDate: " $date
                              "\nMessage-ID: <" $id "@nostr>")))
              ($reply (if (== $parents ()) "" (gw:cat ("\nIn-Reply-To: <" (car-atom $parents) "@nostr>"))))
              ($type-line (if (== $type ()) "" (gw:cat ("\nX-Team-Type: " (gw:header-value $type)))))
              ($task-line (if (== $task ()) "" (gw:cat ("\nX-Team-Task: " (gw:header-value $task))))))
         (gw:cat ($head $reply $type-line $task-line "\n\n" $body)))))))

; Tell an outbound sender about its mail, once per identity.
(= (gw:tell $sender $ident $text)
   (case (shared-mail:post (gw:get socket) (gw:get space) $ident (gw:reply-to $sender) (gw:get outbox) $text)
     (((mailbox:sent $sent $status) GwTold)
      ($refused (gw:failed runtime (gw:cat ("could not tell " (gw:text $sender) ": " (gw:text $refused))))))))

; Tell an outbound sender a failure reason at most once per notice-period.
(= (gw:within-notice-period $last $now)
   (if (== (get-type $last) Number) (< $now (+ $last (gw:get notice-period))) false))
(= (gw:report-failure $sender $ident $text)
   (let* (($now (nostr:now))
          ($last (gw:notice-at $sender $text)))
     (if (gw:within-notice-period $last $now)
       GwTold
       (case (gw:tell $sender $ident $text)
         ((GwTold
           (let $noted (gw:set-notice $sender $text $now)
             (case (gw:save)
               (((gw:failed $kind $detail) (gw:failed $kind $detail))
                ($saved GwTold)))))
          ($failure $failure))))))

; ── failures ────────────────────────────────────────────────────────────────
(= (gw:link-failed $name $failure)
   (case (gw:link $name)
     (((GwLink $n $role $conn $phase $deadline)
       (let* (($closed (if (> $conn 0) (gw:close-conn $name $conn) ()))
              ($cleared (gw:clear-link $name)))
         (case $role
           (((inbound $key $recipient $url) (gw:inbound-failed $name $role $failure))
            ((outbound $ident $sender $key2 $event $routes $unreachable $reason)
             (let $gone (gw:drop-link $name) (gw:publication-failed $role $failure)))
            ((receipt $link $delivered $receipt $key3 $routes2 $unreachable2 $reason2)
             (gw:receipt-link-failed $name $role $failure))))))
      ($none ()))))

(= (gw:failure-text $failure)
   (case $failure
     (((gw:failed $kind $detail) (gw:cat ((gw:kind-name $kind) ": " (gw:text $detail))))
      ($other (gw:cat ("RuntimeError: " (gw:text $other)))))))

(= (gw:inbound-failed $name $role $failure)
   (if (gw:once)
     (let $logged (gw:log (gw:cat ("inbound for " $name " failed: " (gw:failure-text $failure))))
       (gw:finish-key $name))
     (let* (($backoff (gw:next-backoff $name))
            ($logged2 (gw:log (gw:cat ("inbound for " $name ": " (gw:failure-text $failure)
                                      "; again in " (repr $backoff) "s")))))
       (case (gw:submit $name 0 retry (timer:after (* $backoff 1000)))
         (((GwPending $timer) (gw:put-link $name $role 0 (backoff $timer) 0))
          ($refused (gw:put-link $name $role 0 done 0)))))))

; Deadlines: a sign-in, a receipt or a publication the relay did not answer.
(= (gw:expire $now)
   (gw:expire-links (collapse (match &self (GwLink $name $role $conn $phase $deadline)
                                (if (and (> $deadline 0) (<= $deadline $now)) $name GwKeep)))))
(= (gw:expire-links $names)
   (if (== $names ()) ()
     (let* (($name (car-atom $names))
            ($expired (if (== $name GwKeep) () (gw:expire-link $name))))
       (gw:expire-links (cdr-atom $names)))))

; ── outbound ────────────────────────────────────────────────────────────────
(= (gw:outbox-state)
   (let $states (collapse (match &self (GwOutbox $state) $state)) (if (== $states ()) idle (car-atom $states))))
(= (gw:set-outbox $state)
   (let $gone (gw:remove-all (collapse (match &self (GwOutbox $old) (GwOutbox $old))))
     (add-atom &self (GwOutbox $state))))

; One round: open the account's inbox, handle deliveries to the outbox until
; it is idle, then watch the inbox for the next one. With a domain, the
; outbox is mail@DOMAIN, where mail to every DOMAIN/NAME waits.
(= (gw:outbox-round)
   (let $socket (gw:get socket)
     (if (not (== (gw:get domain) ""))
       (case (mailbox:open $socket (gw:cat ("mail@" (gw:get domain))))
         (((space $u $i $n $b $k $r $c) (gw:outbox-next (space $u $i $n $b $k $r $c)))
          ($error (gw:outbox-failed (gw:failed runtime (gw:cat ("outbox unavailable: " (gw:text $error))))))))
     (case (shared-mail:identity $socket)
       (((shared-mail:account $uid $login $role)
         (case (mailbox:open $socket (gw:cat ("mail@" $login)))
           (((space $u $i $n $b $k $r $c) (gw:outbox-next (space $u $i $n $b $k $r $c)))
            ($error (gw:outbox-failed (gw:failed runtime (gw:cat ("outbox unavailable: " (gw:text $error)))))))))
        ($error2 (gw:outbox-failed (gw:failed runtime (gw:cat ("outbox unavailable: " (gw:text $error2)))))))))))

; The name a request was written to, when it came from a domain's space.
(= (gw:relayed-to $ident)
   (let $names (collapse (match &self (GwRelayedTo $ident $to) $to)) (if (== $names ()) () (car-atom $names))))
(= (gw:note-relayed $ident $to)
   (if (== (gw:relayed-to $ident) ()) (add-atom &self (GwRelayedTo $ident $to)) ()))
(= (gw:forget-relayed $ident)
   (gw:remove-all (collapse (match &self (GwRelayedTo $ident $to) (GwRelayedTo $ident $to)))))
(= (gw:next-request $space)
   (if (== (gw:get domain) "")
     (mailbox:next-in (gw:get socket) $space (gw:get outbox))
     (shared-mail:relay-scan (gw:get socket) $space (shared-mail:relay-names (gw:get socket) $space "*"))))
(= (gw:ack-request $ident)
   (let $to (gw:relayed-to $ident)
     (if (== $to ())
       (shared-mail:ack (gw:get socket) (gw:get outbox) $ident)
       (case (shared-mail:relay-ack (gw:get socket) (gw:get domain) $to $ident)
         (((mailbox:acked $id $status) (let $gone (gw:forget-relayed $ident) (mailbox:acked $id $status)))
          ($refused $refused))))))

(= (gw:outbox-next $space)
   (let $set (gw:set-outbox draining)
     (case (gw:next-request $space)
       (((mailbox:delivery $id $from $text)
         (case (gw:handle $id (shared-mail:sender $from) $text)
           ((GwHandled (let $reset (gw:reset-backoff outbox) (gw:outbox-next $space)))
            (GwPublishing ())
            ($failure (gw:outbox-failed $failure)))))
        ((shared-mail:relayed $to $id $from $text)
         (let $noted (gw:note-relayed $id $to)
           (case (gw:handle $id (shared-mail:sender $from) $text)
             ((GwHandled (let $reset (gw:reset-backoff outbox) (gw:outbox-next $space)))
              (GwPublishing ())
              ($failure (gw:outbox-failed $failure))))))
        ((mailbox:idle) (gw:outbox-idle $space))
        ($error (gw:outbox-failed (gw:failed runtime (gw:cat ("outbox unavailable: " (gw:text $error))))))))))

(= (gw:finish-outbox-once)
   (let $checked (case (gw:check-overdue)
                   (((gw:failed $kind $detail)
                     (gw:log (gw:cat ("overdue notice failed: " (gw:failure-text (gw:failed $kind $detail))))))
                    ($ok ())))
     (gw:set-outbox done)))

(= (gw:outbox-idle $space)
   (let $reset (gw:reset-backoff outbox)
     (if (gw:once) (gw:finish-outbox-once)
       (case $space
         (((space $uuid $id $name $backend $kind $revision $count)
           (let* (($socket (gw:get socket)) ($rid (space:request-id)))
             (case (gw:submit outbox 0 watch (space:request $socket (request $rid watch $uuid $id $revision 30000) 40000))
               (((GwPending $watch) (gw:set-outbox (watching $watch)))
                ($failure (gw:outbox-failed $failure)))))))))))

(= (gw:outbox-event $id $what $value)
   (let $state (gw:outbox-state)
     (if (== $what watch)
       (if (== $state (watching $id))
         (case $value
           (((reply $rid ok $changed) (let $reset (gw:reset-backoff outbox) (gw:outbox-round)))
            ($error (gw:outbox-failed (gw:failed runtime (gw:cat ("outbox unavailable: " (gw:text $error))))))))
         ())
       (if (== $what retry)
         (if (== $state (backoff $id)) (gw:outbox-round) ())
         ()))))

(= (gw:outbox-failed $failure)
   (if (gw:once)
     (let $logged (gw:log (gw:cat ("outbound failed: " (gw:failure-text $failure)))) (gw:finish-outbox-once))
     (let* (($backoff (gw:next-backoff outbox))
            ($logged2 (gw:log (gw:cat ("outbound: " (gw:failure-text $failure) "; again in " (repr $backoff) "s")))))
       (case (gw:submit outbox 0 retry (timer:after (* $backoff 1000)))
         (((GwPending $timer) (gw:set-outbox (backoff $timer)))
          ($refused (gw:set-outbox done)))))))

; (headers, body) of an outbound request, or (GwNotSent WHY).
(= (gw:parse-outgoing $text)
   (let $at (gw:find $text "\n\n")
     (if (< $at 0) (GwNotSent "write the headers, a blank line, then the body")
       (let* (($head (str:byte-slice $text 0 $at))
              ($body (str:byte-slice $text (+ $at 2) (str:byte-length $text))))
         (case (gw:header-fields (gw:splitlines $head) ())
           (((GwNotSent $why) (GwNotSent $why))
            ($fields (gw:check-fields $fields $body))))))))
(= (gw:header-fields $lines $fields)
   (if (== $lines ()) (gw:reverse $fields)
     (let* (($line (car-atom $lines))
            ($colon (gw:find $line ":"))
            ($name (if (< $colon 0) "" (gw:strip (str:byte-slice $line 0 $colon)))))
       (if (== $name "")
         (GwNotSent (gw:cat ("not a header line: " (str:char-slice $line 0 80))))
         (gw:header-fields (cdr-atom $lines)
           (cons-atom (GwField (gw:lower $name) (gw:strip (str:byte-slice $line (+ $colon 1) (str:byte-length $line))))
                      $fields))))))
; The last value of a header, as later lines replace earlier ones.
(= (gw:field-of $fields $name $default)
   (if (== $fields ()) $default
     (case (car-atom $fields)
       (((GwField $field $value)
         (gw:field-of (cdr-atom $fields) $name (if (== $field $name) $value $default)))))))
(= (gw:unknown-names $fields $unknown)
   (if (== $fields ()) $unknown
     (case (car-atom $fields)
       (((GwField $name $value)
         (gw:unknown-names (cdr-atom $fields)
           (if (or (nostr:member $name ("to" "subject" "in-reply-to" "type" "task")) (nostr:member $name $unknown))
             $unknown (cons-atom $name $unknown))))))))
(= (gw:check-fields $fields $body)
   (let $unknown (gw:unknown-names $fields ())
     (if (not (== $unknown ()))
       (GwNotSent (gw:cat ("unknown header: " (str:join ", " (gw:sort-texts $unknown)))))
       (if (== (gw:field-of $fields "to" "") "") (GwNotSent "no To: header")
         (let $parent (gw:remove-suffix (gw:strip-angles (gw:field-of $fields "in-reply-to" "")) "@nostr")
           (if (and (not (== $parent "")) (not (nostr:is-hex $parent 64)))
             (GwNotSent "In-Reply-To must name an event identifier")
             (GwFields (gw:append $fields ((GwField "in-reply-to" $parent))) $body)))))))

; Mail written to DOMAIN/NAME: optional Subject, In-Reply-To, Type and Task
; lines and a blank line, then the body; text that does not open with such
; lines is all body. As parse_relayed of the Python gateway.
(= (gw:relayed-header $line)
   (let $colon (gw:find $line ":")
     (if (< $colon 0) ()
       (let $name (gw:lower (gw:strip (str:byte-slice $line 0 $colon)))
         (if (nostr:member $name ("subject" "in-reply-to" "type" "task"))
           (GwField $name (gw:strip (str:byte-slice $line (+ $colon 1) (str:byte-length $line))))
           ())))))
(= (gw:relayed-fields $lines $fields)
   (if (== $lines ()) (gw:reverse $fields)
     (let $field (gw:relayed-header (car-atom $lines))
       (if (== $field ()) () (gw:relayed-fields (cdr-atom $lines) (cons-atom $field $fields))))))
(= (gw:parse-relayed $to $text)
   (let* (($at (gw:find $text "\n\n"))
          ($fields (if (< $at 0) () (gw:relayed-fields (gw:splitlines (str:byte-slice $text 0 $at)) ())))
          ($body (if (== $fields ()) $text (str:byte-slice $text (+ $at 2) (str:byte-length $text))))
          ($parent (gw:remove-suffix (gw:strip-angles (gw:field-of $fields "in-reply-to" "")) "@nostr")))
     (if (and (not (== $parent "")) (not (nostr:is-hex $parent 64)))
       (GwNotSent "In-Reply-To must name an event identifier")
       (GwFields (gw:append $fields ((GwField "in-reply-to" $parent) (GwField "to" $to))) $body))))

; Publish one outbound request, tell its sender, settle it. The signed event
; is saved before it is published, so a retry publishes the same event.
(= (gw:ensure-outbound-meta $ident $sender $pending)
   (let* (($missing-sender (== (nostr:field $pending "sender") nostr:missing))
          ($missing-queued (== (nostr:field $pending "queued_at") nostr:missing))
          ($missing-warned (== (nostr:field $pending "warned") nostr:missing)))
     (if (not (or $missing-sender (or $missing-queued $missing-warned)))
       $pending
       (let* (($p0 (gw:pairs $pending))
              ($p1 (if $missing-sender (gw:put-pair $p0 "sender" $sender false ()) $p0))
              ($p2 (if $missing-queued (gw:put-pair $p1 "queued_at" (nostr:now) false ()) $p1))
              ($p3 (if $missing-warned (gw:put-pair $p2 "warned" false false ()) $p2))
              ($updated (JsonObject $p3))
              ($kept (gw:set-outbound $ident $updated)))
         (case (gw:save)
           (((gw:failed $kind $detail) (gw:failed $kind $detail))
            ($saved $updated)))))))

(= (gw:handle $ident $sender $text)
   (let $pending (gw:outbound-of $ident)
     (if (== $pending ())
       (gw:handle-new $ident $sender $text)
       (case (gw:ensure-outbound-meta $ident $sender $pending)
         (((gw:failed $kind $detail) (gw:failed $kind $detail))
          ($ready (gw:start-publication $ident $sender $ready)))))))

(= (gw:outgoing $ident $sender $text)
   (let $key (gw:sender-key $sender)
     (if (== $key ()) (GwNotSent (gw:cat ($sender " has no Nostr key at this gateway")))
       (case (let $relayed (gw:relayed-to $ident) (if (== $relayed ()) (gw:parse-outgoing $text) (gw:parse-relayed $relayed $text)))
         (((GwFields $fields $body)
           (let* (($to (gw:field-of $fields "to" "")) ($recipient (gw:key-of-name $to)))
             (if (== $recipient ()) (GwNotSent (gw:cat ($to " is not in the registry")))
               (GwOutgoing $key $recipient $to $fields $body))))
          ($refusal $refusal))))))

(= (gw:handle-new $ident $sender $text)
   (case (gw:outgoing $ident $sender $text)
     (((GwOutgoing $key $recipient $to $fields $body)
       (let* (($event (nostr:seal (gw:secret $key) $recipient (gw:field-of $fields "subject" "") $body
                        (gw:field-of $fields "type" ()) (gw:field-of $fields "task" ())
                        (gw:field-of $fields "in-reply-to" "") true))
              ($pending (JsonObject ((JsonPair "key" $key) (JsonPair "to" $to) (JsonPair "to_key" $recipient)
                                     (JsonPair "event" $event) (JsonPair "sender" $sender)
                                     (JsonPair "queued_at" (nostr:now)) (JsonPair "warned" false))))
              ($kept (gw:set-outbound $ident $pending)))
         (case (gw:save)
           (((gw:failed $kind $detail) (gw:failed $kind $detail))
            ($saved (gw:start-publication $ident $sender $pending))))))
      ((GwNotSent $why)
       (case (gw:report-failure $sender (gw:cat ("nostr-outcome-" $ident)) (gw:cat ("Not sent: " $why)))
         ((GwTold (let $acked (gw:ack-request $ident) GwHandled))
          ($failure $failure)))))))

; To the first relay the recipient reads that takes it; with none in common,
; the sender is told and the request settled.
(= (gw:start-publication $ident $sender $pending)
   (let* (($to (gw:text (nostr:field $pending "to"))) ($routes (gw:routes $to)))
     (if (== $routes ())
       (case (gw:report-failure $sender (gw:cat ("nostr-outcome-" $ident)) (gw:cat ("Not sent to " $to ": " (gw:no-route $to))))
         ((GwTold (gw:settle $ident))
          ($failure $failure)))
       (gw:publish-on $ident $sender $pending $routes false ""))))
(= (gw:publish-on $ident $sender $pending $routes $unreachable $reason)
   (let* (($role (outbound $ident $sender (nostr:field $pending "key") (nostr:field $pending "event") $routes $unreachable $reason))
          ($state (gw:set-outbox (publishing $ident)))
          ($opened (gw:open-link outbound $role)))
     GwPublishing))

; A relay out of reach: the next route, or, past the last, the outbox's retry.
(= (gw:publication-failed $role $failure)
   (case $role
     (((outbound $ident $sender $key $event $routes $unreachable $reason)
       (if (gw:get single) (gw:outbox-failed $failure)
         (let* (($logged (gw:log (gw:cat ("relay " (car-atom $routes) " could not take "
                                           (str:char-slice (nostr:field $event "id") 0 16) ": " (gw:failure-text $failure))))))
           (if (== (cdr-atom $routes) ()) (gw:outbox-failed $failure)
             (case (gw:publish-on $ident $sender (gw:outbound-of $ident) (cdr-atom $routes) true $reason)
               ((GwPublishing ())
                ($failure2 (gw:outbox-failed $failure2)))))))))))

(= (gw:publish-pending $name $role $conn $event)
   (case (gw:send $name $conn ("EVENT" $event))
     (((GwPending $s) (gw:put-link $name $role $conn (publish (nostr:field $event "id")) (+ (gw:now) 30000)))
      ($failure (gw:link-failed $name $failure)))))

(= (gw:publication-message $name $role $conn $event-id $items)
   (case (gw:ok-answer $items $event-id)
     (((GwOk $accepted $reason)
       (let $closed (gw:close-conn $name $conn)
         (case $role
           (((receipt $link $delivered $receipt $key $routes $unreachable $old)
             (gw:receipt-link-answered $name $role $accepted $reason))
            ((outbound $ident $sender $key2 $event $routes2 $unreachable2 $old2)
             (let* (($gone (gw:drop-link outbound))
                    ($temp (and (not $accepted) (gw:temporary-refusal $reason)))
                    ($retryable (or $unreachable2 $temp))
                    ($next-reason (if $temp $old2 $reason)))
               (if (and (not $accepted) (not (== (cdr-atom $routes2) ())))
                 (let $logged (if $temp
                                (gw:log (gw:cat ("relay " (car-atom $routes2) " temporarily refused "
                                                 (str:char-slice (nostr:field $event "id") 0 16) ": " $reason)))
                                ())
                   (case (gw:publish-on $ident $sender (gw:outbound-of $ident) (cdr-atom $routes2) $retryable $next-reason)
                     ((GwPublishing ())
                      ($failure0 (gw:outbox-failed $failure0)))))
                 (if (and (not $accepted) $retryable)
                   (gw:outbox-failed
                     (if $temp
                       (gw:failed runtime (gw:cat ("relay temporarily refused it: " $reason)))
                       (gw:failed connection "a relay could not be reached")))
                   (case (gw:published $role $accepted (if (== $next-reason "") $reason $next-reason))
                     ((GwHandled (let $reset (gw:reset-backoff outbox) (gw:outbox-round)))
                      ($failure (gw:outbox-failed $failure))))))))))))
      ($other ()))))

(= (gw:published $role $accepted $reason)
   (case $role
     (((outbound $ident $sender $key $event $routes $unreachable $old)
       (let* (($pending (gw:outbound-of $ident))
              ($to (gw:text (nostr:field $pending "to")))
              ($subject (case (nostr:open-letter (gw:secret $key) $event) (((nostr:letter $s $b $t $k) $s) ($none ""))))
              ($id (nostr:field $event "id"))
              ($outcome (gw:cat ("nostr-outcome-" $ident))))
         (case (if $accepted
                 (gw:sent $ident $sender $pending $to $subject $id $outcome)
                 (gw:report-failure $sender $outcome (gw:cat ("Not sent to " $to ": the relay refused it: " $reason))))
           ((GwTold (gw:settle $ident))
            ($failure $failure))))))))

(= (gw:sent $ident $sender $pending $to $subject $id $outcome)
   (let $recorded (gw:set-sent $id (JsonObject ((JsonPair "sender" $sender) (JsonPair "to" $to)
                                                (JsonPair "to_key" (gw:field-or $pending "to_key" JsonNull))
                                                (JsonPair "subject" $subject) (JsonPair "at" (system:wall-time)))))
     (case (gw:save)
       (((gw:failed $kind $detail) (gw:failed $kind $detail))
        ($saved (gw:tell $sender $outcome (gw:cat ("Sent to " $to ": " $subject " (event " $id ")"))))))))

; The outbox delivery is acknowledged before the saved event is forgotten, so
; a failed acknowledgement publishes the same event again, never a new one.
(= (gw:settle $ident)
   (case (gw:ack-request $ident)
     (((mailbox:acked $id $status)
       (let $gone (gw:drop-outbound $ident) (case (gw:save) (((gw:failed $k $d) (gw:failed $k $d)) ($saved GwHandled)))))
      ($refused (gw:failed runtime (gw:cat ("could not acknowledge " $ident ": " (gw:text $refused))))))))

; Tell a sender once when a queued outbound message waits past ack-overdue.
(= (gw:outbound-unwarned $pending)
   (if (== (gw:field-or $pending "warned" false) true) false
     (if (== (get-type (gw:field-or $pending "queued_at" ())) Number)
       (nostr:given (gw:field-or $pending "sender" ""))
       false)))
(= (gw:any-unwarned $pendings)
   (if (== $pendings ()) false
     (if (gw:outbound-unwarned (car-atom $pendings)) true
       (gw:any-unwarned (cdr-atom $pendings)))))
(= (gw:has-unwarned-outbound)
   (gw:any-unwarned (collapse (match &self (GwOutbound $ident $pending) $pending))))
(= (gw:mark-warned $ident $pending)
   (let* (($pairs (gw:put-pair (gw:pairs $pending) "warned" true false ()))
          ($set (gw:set-outbound $ident (JsonObject $pairs))))
     (gw:save)))
(= (gw:check-overdue-one $ident $pending $now)
   (if (not (gw:outbound-unwarned $pending)) GwCheckedOverdue
     (let $queued (nostr:field $pending "queued_at")
       (if (< $now (+ $queued (gw:get ack-overdue))) GwCheckedOverdue
         (let* (($sender (gw:text (nostr:field $pending "sender")))
                ($to (gw:text (nostr:field $pending "to")))
                ($key (nostr:field $pending "key"))
                ($event (nostr:field $pending "event"))
                ($subject (case (nostr:open-letter (gw:secret $key) $event)
                            (((nostr:letter $s $b $t $k) $s) ($none ""))))
                ($eid (gw:text (nostr:field $event "id")))
                ($text (gw:cat ("Delayed to " $to ": " $subject " (event " $eid "; still retrying)"))))
           (case (gw:tell $sender (gw:cat ("nostr-delayed-" $ident)) $text)
             ((GwTold
               (if (== (gw:outbound-of $ident) ()) GwCheckedOverdue
                 (case (gw:mark-warned $ident (gw:outbound-of $ident))
                   (((gw:failed $k $d) (gw:failed $k $d))
                    ($saved GwCheckedOverdue)))))
              ($failure $failure))))))))
(= (gw:check-overdue-items $items $now)
   (if (== $items ()) GwCheckedOverdue
     (case (car-atom $items)
       (((GwOutboundEntry $ident $pending)
         (case (gw:check-overdue-one $ident $pending $now)
           (((gw:failed $kind $detail) (gw:failed $kind $detail))
            ($ok (gw:check-overdue-items (cdr-atom $items) $now)))))))))
(= (gw:check-overdue)
   (gw:check-overdue-items
     (collapse (match &self (GwOutbound $ident $pending) (GwOutboundEntry $ident $pending)))
     (system:wall-time)))

; ── running ─────────────────────────────────────────────────────────────────
; Once: each key in turn reads what is stored, then the outbox is emptied.
(= (gw:finish-key $name)
   (let* (($link (gw:link $name))
          ($closed (case $link (((GwLink $n $r $conn $p $d) (if (> $conn 0) (gw:close-conn $name $conn) ())) ($none ()))))
          ($cleared (gw:clear-link $name))
          ($done (gw:drop-link $name))
          ($rest (gw:get pending-keys)))
     (if (== $rest ()) (gw:outbox-round)
       (let* (($set (gw:set pending-keys (cdr-atom $rest))) (($key $url) (car-atom $rest))) (gw:start-inbound $key $url)))))

(= (gw:dispatch $ids)
   (if (== $ids ()) ()
     (let* (($id (car-atom $ids))
            ($completion (io:wait $id 0))
            ($requests (collapse (match &self (GwReq $id $name $conn $what) (GwReq $id $name $conn $what))))
            ($handled (if (== $requests ()) ()
                        (case (car-atom $requests)
                          (((GwReq $rid $name2 $conn2 $what2)
                            (let $gone (remove-atom &self (GwReq $rid $name2 $conn2 $what2))
                              (case $completion
                                (((io:event $eid $value)
                                  (if (== $name2 outbox) (gw:outbox-event $rid $what2 $value)
                                    (gw:link-event $rid $name2 $conn2 $what2 $value)))
                                 ($none ()))))))))))
       (gw:dispatch (cdr-atom $ids)))))

(= (gw:wait-timeout $now)
   (let* (($base (if (gw:has-unwarned-outbound) 1000 60000))
          ($deadlines (collapse (match &self (GwLink $name $role $conn $phase $deadline)
                                  (if (> $deadline 0) $deadline GwKeep)))))
     (gw:nearest $deadlines $now $base)))
(= (gw:nearest $deadlines $now $best)
   (if (== $deadlines ()) $best
     (let $deadline (car-atom $deadlines)
       (gw:nearest (cdr-atom $deadlines) $now
         (if (== $deadline GwKeep) $best (gw:min $best (gw:max 0 (- $deadline $now))))))))

(= (gw:finished)
   (if (gw:once)
     (and (== (gw:outbox-state) done) (== (collapse (match &self (GwLink $n $r $c $p $d) $n)) ()))
     false))

(= (gw:cycle)
   (let* (($timeout (gw:wait-timeout (gw:now)))
          ($ready (io:wait-ready $timeout))
          ($handled (case $ready (((io:ready $ids) (gw:dispatch $ids)) ($idle ()))))
          ($expired (gw:expire (gw:now)))
          ($overdue (case (gw:check-overdue)
                      (((gw:failed $kind $detail)
                        (gw:log (gw:cat ("overdue notice failed: " (gw:failure-text (gw:failed $kind $detail))))))
                       ($ok ())))))
     GwCycled))

(= (gw:loop)
   (if (gw:finished) GwFinished (let $cycled (once (gw:cycle)) (gw:loop))))

; The engine hands the arguments over as symbols.
(= (gw:options $arguments $once $config)
   (if (== $arguments ()) (GwOptions $once $config)
     (let* (($argument (gw:text (car-atom $arguments))) ($rest (cdr-atom $arguments)))
       (if (== $argument "--once") (gw:options $rest true $config)
         (if (== $argument "--config")
           (if (== $rest ()) (GwUsage "--config needs a path") (gw:options (cdr-atom $rest) $once (gw:text (car-atom $rest))))
           (if (str:starts-with $argument "--config=")
             (gw:options $rest $once (str:byte-slice $argument 9 (str:byte-length $argument)))
             (GwUsage (gw:cat ("unrecognized argument: " $argument)))))))))

(= (gw:start $once $config)
   (case (gw:load-config $config)
     ((GwConfigured
       (case (gw:load-state)
         (((gw:failed $kind $detail) (gw:failed $kind $detail))
          ($loaded
           (let* (($keys (collapse (match &self (GwInbound $key $recipient) $key)))
                  ($links (gw:inbound-links $keys (gw:relay-urls (gw:get relays))))
                  ($mode (gw:set mode (if $once once serve))))
             (if $once
               (if (== $links ()) (gw:outbox-round)
                 (let* (($set (gw:set pending-keys (cdr-atom $links))) (($key $url) (car-atom $links)))
                   (gw:start-inbound $key $url)))
               (let $inbound (gw:start-all $links)
                 (gw:outbox-round))))))))
      ($failure $failure))))
; Each key on each relay, key by key, as the Python gateway reads them.
(= (gw:inbound-links $keys $urls)
   (if (== $keys ()) () (gw:append (gw:key-links (car-atom $keys) $urls) (gw:inbound-links (cdr-atom $keys) $urls))))
; A list headed by a value leaves calls inside it unevaluated: bind them first.
(= (gw:key-links $key $urls)
   (if (== $urls ()) () (let $url (car-atom $urls) (cons-atom ($key $url) (gw:key-links $key (cdr-atom $urls))))))
(= (gw:start-all $links)
   (if (== $links ()) ()
     (let* ((($key $url) (car-atom $links)) ($started (gw:start-inbound $key $url))) (gw:start-all (cdr-atom $links)))))

(= (gw:main)
   (case (gw:options (system:args) false
           (system:getenv-or-default "NOSTR_GATEWAY_CONFIG" "~/.config/godelclaw-nostr/gateway.toml"))
     (((GwOptions $once $config)
       (case (gw:start $once $config)
         (((gw:failed $kind $detail)
           (let $logged (gw:log (gw:failure-text (gw:failed $kind $detail))) (system:exit 1)))
          ($started (let $finished (gw:loop) (system:exit (if (== (gw:get incomplete) true) 1 0)))))))
      ((GwUsage $why)
       (let $logged (gw:log (gw:cat ("usage: nostr_gateway.metta [--once] [--config PATH]: " $why))) (system:exit 2))))))

!(gw:main)
