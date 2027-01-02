; Who said something, where and when: the first line of every message that
; somebody sends the agent, the same for every place they can speak.
!(import! &self (library str))
!(import! &self (library re))
!(import! &self (library json))
!(import! &self (library list))
!(import! &self (library system))
!(import! &self (library fs))

; A message arrives under a record line: its channel, and every fact the
; channel knows as a name and a quoted value, so that no name or title can
; pass for another fact. The agent reads the same facts in words:
;   [telegram from="@ada" name="Ada" chat_type="private" chat_id="7" ...]
;   [from Ada (@ada), in a private Telegram chat (id 7), 2026-12-18 10:51]
!(bind! &heard-record (new-state (re:compile
   "(?m)^\\[(telegram|terminal|mail|chat)((?: [a-z_]+=(?:\"(?:[^\"\\\\]|\\\\.)*\"|true|false))+)\\]$")))
!(bind! &heard-field (new-state (re:compile "([a-z_]+)=(\"(?:[^\"\\\\]|\\\\.)*\"|true|false)")))
; Mail recorded before it had a record line.
!(bind! &heard-old-mail (new-state (re:compile "(?m)^\\[(automatic )?mail from ([^;\\]\\n]+); id=[^\\]\\n]+\\] ")))
!(bind! &heard-terminal (new-state (re:compile "\\A[^/]+/console-[0-9a-f]{24}\\z")))
!(bind! &heard-plain (new-state (re:compile "\\A[^\\[\\]\",()\\n\\r]+\\z")))
; A line inside somebody's text or a command's output that begins like one of
; our own first lines gets a backslash.
!(bind! &heard-own-line (new-state (re:compile "\\n\\[(?=(?:from |result|now\\]|earlier\\]|notice\\]|watch |job ended\\]|automatic message ))")))

(= (heard:plain-lines $text) (re:replace-literal (get-state &heard-own-line) $text "\n\\["))
(= (heard:present $parts) (filter-atom $parts $part (not (== $part ""))))
(= (heard:plain $value)
   (if (re:is-match (get-state &heard-plain) $value) $value (json-stringify (JsonString $value))))

(= (heard:value $raw)
   (if (str:starts-with $raw "\"")
     (case (json-parse $raw) (((JsonString $words) $words) ($unread $raw)))
     $raw))
(= (heard:fact-list $found $fields)
   (case $found
     ((LNil ())
      ((LCons $pair $others)
        (let* (($key (re:group-text $pair $fields 1)) ($value (heard:value (re:group-text $pair $fields 2)))
               ($tail (heard:fact-list $others $fields)))
          (cons-atom (HeardFact $key $value) $tail))))))
(= (heard:facts $fields)
   (let (re:matches $pairs) (re:find-all (get-state &heard-field) $fields)
     (heard:fact-list $pairs $fields)))
(= (heard:fact $facts $name)
   (if (== $facts ()) ""
     (let (HeardFact $key $value) (car-atom $facts)
       (if (== $key $name) $value (heard:fact (cdr-atom $facts) $name)))))

; A person by the name they go by, with the handle beside it.
(= (heard:who $facts)
   (let* (($handle (heard:fact $facts "from")) ($name (heard:fact $facts "name"))
          ($doubt (heard:fact $facts "provenance")) ($id (heard:fact $facts "from_id"))
          ($about (heard:present
             ((if (or (== $name "") (or (== $name $handle) (== $handle ""))) "" (heard:plain $handle))
              (if (== (heard:fact $facts "from_is_bot") "true") "a bot" "")
              $doubt (if (or (== $doubt "") (== $id "")) "" (str:concat "id " $id)))))
          ($called (heard:plain (if (== $name "") $handle $name))))
     (if (== $about ()) $called
       (str:join "" ($called " (" (str:join ", " $about) ")")))))
(= (heard:line $who $place $when $more)
   (str:join "" ("[from " (str:join ", " (heard:present (union-atom ($who $place $when) $more))) "]")))

(= (heard:telegram-place $facts)
   (let* (($type (heard:fact $facts "chat_type")) ($topic (heard:fact $facts "thread_id")))
     (str:join ""
       ((if (== $type "private") "in a private Telegram chat"
          (str:join "" ("in the Telegram " (if (== $type "channel") "channel " "group ")
                        (heard:plain (heard:fact $facts "chat_title")))))
        " (id " (heard:fact $facts "chat_id") ")"
        (if (== $topic "") "" (str:concat " topic " $topic))))))
(= (heard:named $words $value) (if (== $value "") "" (str:concat $words $value)))
(= (heard:quoted $words $text) (if (== $text "") "" (str:concat $words (json-stringify (JsonString $text)))))
(= (heard:answering $facts)
   (if (== (heard:fact $facts "is_reply") "true")
     (str:join "" ("answering message " (heard:fact $facts "reply_to_message_id") " from "
                   (heard:plain (heard:fact $facts "reply_to_from"))
                   (heard:quoted ": " (heard:fact $facts "reply_to_excerpt"))))
     ""))
(= (heard:telegram $facts)
   (let* (($edited (heard:fact $facts "edited_at"))
          ($forwarded (heard:fact $facts "forward_from")) ($forwarded-chat (heard:fact $facts "forward_from_chat")))
     (heard:line (heard:who $facts) (heard:telegram-place $facts) (heard:fact $facts "sent_at")
       ((heard:named "message " (heard:fact $facts "message_id"))
        (heard:named "edited " $edited)
        (heard:named "posting as " (heard:fact $facts "sender_chat"))
        (heard:named "through " (heard:fact $facts "via_bot"))
        (if (== $forwarded "") "" (str:concat "forwarded from " (heard:plain $forwarded)))
        (if (== $forwarded-chat "") "" (str:concat "forwarded from " (heard:plain $forwarded-chat)))
        (heard:answering $facts)
        (heard:quoted "answering a message elsewhere: " (heard:fact $facts "external_reply_excerpt"))
        (heard:quoted "quoting " (heard:fact $facts "quote"))))))

; Who sits at the terminal: the name in the terminal's own settings, else the
; name this agent was given for the person it works with. Without either, only
; the place is known.
!(bind! &heard-terminal-name (new-state ""))
(= (heard:terminal-name)
   (let $known (get-state &heard-terminal-name)
     (if (!= $known "") $known
       (let* (($path (system:expanduser "~/.config/godelclaw/console.json"))
              ($settings (case (catch (json-parse (fs:read-text $path))) (((JsonObject $fields) (JsonObject $fields)) ($unset (JsonObject ())))))
              ($name (heard:setting $settings ("name" "operator_name")))
              ($called (if (== $name "") (str:trim (system:getenv-or-default "METTACLAW_OWNER" "")) $name))
              ($_ (change-state! &heard-terminal-name $called)))
         $called))))
(= (heard:setting $settings $keys)
   (if (== $keys ()) ""
     (case (json-object-get $settings (car-atom $keys))
       (((JsonString $value) (if (== $value "") (heard:setting $settings (cdr-atom $keys)) $value))
        ($unset (heard:setting $settings (cdr-atom $keys)))))))
(= (heard:terminal $name $when)
   (if (== $name "") (heard:line "the terminal" "" $when ())
     (heard:line (heard:plain $name) "in the terminal" $when ())))
(= (heard:mail $from $automatic $when)
   (if (re:is-match (get-state &heard-terminal) $from)
     (heard:terminal (heard:terminal-name) $when)
     (if $automatic
       (str:join "" ("[automatic message from " (str:join ", " (heard:present ((heard:plain $from) $when))) "]"))
       (heard:line (heard:plain $from) "by mail" $when ()))))

; Whether what somebody SAID, as it is read, is a person's word: not mail, not a
; bot's, not automatic.
(= (heard:from-person? $said)
   (let $line (car-atom (str:split "\n" $said))
     (and (str:starts-with $line "[from ") (not (or (heard:says? $line ", by mail") (heard:says? $line "a bot"))))))
(= (heard:says? $line $words) (> (size-atom (str:split $words $line)) 1))

; A channel named by its kind only.
(= (heard:chat $facts)
   (let $kind (heard:fact $facts "on")
     (heard:line (heard:who $facts)
       (str:concat "on " (case $kind (("irc" "IRC") ("mattermost" "Mattermost") ($other $other))))
       (heard:fact $facts "at") ())))

(= (heard:record $match $text)
   (let* (($channel (re:group-text $match $text 1)) ($facts (heard:facts (re:group-text $match $text 2))))
     (if (== $channel "telegram") (heard:telegram $facts)
       (if (== $channel "terminal")
         (heard:terminal (heard:fact $facts "name") (heard:fact $facts "at"))
         (if (== $channel "chat") (heard:chat $facts)
           (heard:mail (heard:fact $facts "from") (== (heard:fact $facts "automatic") "true") (heard:fact $facts "at")))))))
(= (heard:old-mail $match $text)
   (let (re:match $start $end $groups) $match
     (str:concat (heard:mail (re:group-text $match $text 2)
                   (str:starts-with (str:byte-slice $text $start $end) "[automatic ") "") "\n")))

(= (heard:rewrite $pattern $words $text)
   (let (re:matches $found) (re:find-all (get-state $pattern) $text)
     (heard:splice $found $words $text 0 ())))
(= (heard:splice $found $words $text $from $out)
   (case $found
     ((LNil (if (== $out ()) $text
              (str:join "" (list:reverse (cons-atom (str:byte-slice $text $from (str:byte-length $text)) $out)))))
      ((LCons $match $others)
        (let* (((re:match $start $end $groups) $match)
               ($shown ($words $match $text)) ($before (str:byte-slice $text $from $start)))
          (heard:splice $others $words $text $end (cons-atom $shown (cons-atom $before $out))))))))
(= (heard:renamed $text $old $new)
   (if (str:starts-with $text $old)
     (str:concat $new (str:byte-slice $text (str:byte-length $old) (str:byte-length $text))) $text))
; What somebody said is read again with every step. One that cannot be shown as
; it should is shown as it was recorded, in one line: it must not hide the rest.
(= (heard:view $recorded)
   (case (collapse (once (catch (heard:shown $recorded))))
     ((($shown) (if (== (get-type $shown) String) $shown (heard:as-recorded $recorded))) ($nothing (heard:as-recorded $recorded)))))
(= (heard:as-recorded $recorded)
   (str:concat "[notice]\nThis cannot be shown as usual; as it was recorded:\n" (json-stringify (JsonString (heard:text $recorded)))))
; When the same messages were handed over again, together with later ones, the
; ledger keeps the first place and says where they went.
(= (heard:shown $recorded)
   (if (str:starts-with $recorded "[input batch covered by ")
     "[notice]\nWhat was said here stands again further down, with what was said after it."
     (heard:words-of $recorded)))
(= (heard:words-of $recorded)
   (let* (($named (heard:renamed (heard:renamed $recorded "[runtime] " "[notice] ") "[job completion] " "[job ended] "))
          ($safe (heard:plain-lines $named))
          ($records (heard:rewrite &heard-record heard:record $safe)))
     (str:trim (heard:rewrite &heard-old-mail heard:old-mail $records))))

; The record line a channel writes for what it received, and the words under
; it. A line of the words that begins like a record line gets a backslash.
!(bind! &heard-forged (new-state (re:compile "(?m)^\\[(?=(?:telegram|terminal|mail|chat) [a-z_]+=)")))
(= (heard:words $text) (re:replace-literal (get-state &heard-forged) (heard:text $text) "\\["))
; Whatever arrives is read as text. Mail can carry any value, a bare symbol
; too, and a message that cannot be shown would stop everything behind it.
(= (heard:text $value) (if (== (get-type $value) String) $value (format-args "{}" (cons-atom $value ()))))
(= (heard:head $channel $facts $text)
   (str:join "" ("[" $channel
     (str:join "" (map-atom $facts $fact (let ($name $value) $fact
       (if (== $value "") "" (str:join "" (" " $name "="
         (if (== $value true) "true" (json-stringify (JsonString (heard:text $value))))))))))
     "]\n" (heard:words $text))))
