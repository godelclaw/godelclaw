; Checks of a rendered request, for the runtime probes that read one.
!(import! &self (library json))
!(import! &self (library list))
!(import! &self (library str))
(= (pc:has? $text $part) (case (str:find $text $part) (((TextNotFound $_) False) ($at True))))
(= (pc:count $text $part) (- (size-atom (str:split $part $text)) 1))
(= (pc:member? $x $items) (if (== $items ()) False (if (== (car-atom $items) $x) True (pc:member? $x (cdr-atom $items)))))
(= (pc:text $value) (if (== (get-type $value) String) $value (utils:py-str ($value))))

; A role-context packet's messages as (role content) pairs, or Plain.
(= (pc:packet $text)
   (if (not (str:starts-with $text "{")) Plain
     (case (catch (json-parse $text))
       (((JsonObject $pairs)
         (if (== (json:get (JsonObject $pairs) "kind") (JsonString "role-context-v1"))
           (case (json:get (JsonObject $pairs) "messages")
             (((JsonArray $messages) (Packet (map-atom $messages $m (pc:message $m))))
              ($other Plain)))
           Plain))
        ($other Plain)))))
(= (pc:message $m)
   ((case (json:get $m "role") (((JsonString $r) $r) ($o "")))
    (case (json:get $m "content") (((JsonString $c) $c) ($o-2 "")))))
(= (pc:with-roles $messages $roles) (filter-atom $messages $m (pc:member? (car-atom $m) $roles)))
(= (pc:contents $messages) (map-atom $messages $m (index-atom $m 1)))

; The system message ends with the commands as they were written, quotes and
; line breaks included; a printed MeTTa term would not do.
(= (pc:commands-as-written? $prompt $commands)
   (case (pc:packet $prompt)
     (((Packet $messages)
       (let $system (pc:contents (pc:with-roles $messages ("system")))
         (and (== (size-atom $system) 1)
              (str:ends-with (car-atom $system) (str:concat "# Your commands\n\n" $commands)))))
      ($other False))))

; What lets a provider reuse a request it has read: two requests from turns in
; a row are the same up to the message that says how things stand now, and the
; system message holds nothing that changes every turn. (A transformation may
; add messages of its own after that one.) The answer is the list of
; violations, empty when sound.
(= (pc:per-turn-marks) ("steps before you rest" "The machine: " "after your last step"))
(= (pc:before-now $messages $seen)
   (if (== $messages ()) NoNowMessage
     (let ($role $text) (car-atom $messages)
       (if (and (== $role "user") (pc:has? $text "[now]")) (Before (list:reverse $seen))
         (pc:before-now (cdr-atom $messages) (cons-atom ($role $text) $seen))))))
(= (pc:layout-violations $first $second)
   (case ((pc:packet $first) (pc:packet $second))
     ((((Packet $a) (Packet $b))
       (let* (($system (str:join "\n" (pc:contents (pc:with-roles $a ("system")))))
              ($before-a (pc:before-now $a ())) ($before-b (pc:before-now $b ())))
         (list:append (if (== $before-a $before-b) () ("something before how things stand now differs"))
           (list:append (if (== $before-a NoNowMessage) ("no message says how things stand now") ())
             (map-atom (filter-atom (pc:per-turn-marks) $m (pc:has? $system $m)) $m (str:concat "in the standing text: " $m))))))
      ($plain ("not a conversation with roles")))))
(= (pc:layout-sound? $first $second)
   (let $problems (pc:layout-violations $first $second)
     (if (== $problems ()) True (let $_ (println! (PROMPT_LAYOUT_VIOLATIONS $problems)) False))))
