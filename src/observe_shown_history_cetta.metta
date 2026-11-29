; Mark observed the receipts the conversation carried before its current window.
;
; While answered prompts did not mark the results they carried, receipts
; reported in that time stayed unobserved however often the model saw them:
; they could not be attested or finished, and two of them held the protected
; view (lean/pettaclaw/ObservedReceipts.lean: unmarked_view_starves). An
; answered prompt now marks what it carried, but entries before the
; conversation's saved window start are not carried again.
;
; The window only moves forward, and a compaction keeps its newest entries, so
; every entry before the saved start was carried by an earlier prompt. This
; treats the calls of those entries as carried and marks their actions by the
; rule an answered prompt uses (the ledger's presented-receipts): the receipt
; exists and every attempt has its result among the carried calls. An action
; whose calls straddle the start (its calls are consecutive entries) has the
; rest in the window, which every answered prompt since the start was saved
; carried: those count as carried too.
;
; Without --apply it lists what it would mark. With --apply it marks them and
; lists them, so the change can be undone.
!(import! &self ./src/ledger_client)
!(import! &self ./src/cli_values_cetta)
!(import! &self (library json))
!(import! &self (library list))
!(import! &self (library re))
!(import! &self (library system))

(= (osh:chunk) 500)        ; actions per read
(= (osh:write-chunk) 20)   ; marks per transaction: a transaction's own edits are searched linearly
(= (osh:straddle) 64)      ; entries read past the start for the calls of an action that straddles it

(= (osh:failed? $value) (case $value (((Error $where $why) True) ($other False))))
!(bind! &osh-integer (new-state (re:compile "\\A-?(?:0|[1-9][0-9]*)\\z")))

; The integer "start" of a saved window's JSON text, else none.
(= (osh:start-of $text)
   (case (catch (json-parse $text))
     (((JsonObject $pairs)
       (let $found (filter-atom $pairs $pair (case $pair (((JsonPair $name $value) (== $name "start")) ($other-pair False))))
         (if (== $found ()) none
           (case (car-atom $found)
             (((JsonPair $start-name (JsonNumber $digits))
               (if (re:is-match (get-state &osh-integer) $digits) (str:string->number $digits) none))
              ($other-start none))))))
      ($not-an-object none))))

; The saved start of the conversation window, and its key: (KEY START), else (none 0).
(= (osh:first-start $entries)
   (if (== $entries ()) (none 0)
     (let* ((($key $text) (car-atom $entries))
            ($start (osh:start-of $text)))
       (if (== $start none) (osh:first-start (cdr-atom $entries)) ($key $start)))))
(= (osh:window-start $socket)
   (let $entries (ledger-client:call $socket "meta-prefix" ("task_window:conversation:"))
     (if (osh:failed? $entries) $entries (osh:first-start $entries))))

; An entry is (serial request position command record ticket disposition); the
; input entries have serial -1. The calls with a recorded result, as (ticket position).
(= (osh:recorded-call? $entry)
   (case $entry
     ((($serial $request $position $command $record $ticket $disposition)
       (and (not (== $serial -1)) (and (not (== $ticket none)) (not (== $record none)))))
      ($other-entry False))))
(= (osh:calls $socket $offset $count)
   (case (ledger-client:call $socket "conversation-history" ($offset $count))
     (((history $total $entries)
       (map-atom (filter-atom $entries $entry (osh:recorded-call? $entry)) $kept
         (let ($serial $request $position $command $record $ticket $disposition) $kept ($ticket $position))))
      ((Error $where $why) (Error $where $why))
      ($unexpected (Error osh:calls (unexpected-history (repr $unexpected)))))))

; The calls before START, and the window calls of the action whose calls straddle it.
(= (osh:straddler $before $window)
   (if (== $window ()) ()
     (let ($ticket $position) (car-atom $window)
       ; calls of one action are consecutive: the straddler's come first
       (if (osh:member? $ticket $before)
         (cons-atom ($ticket $position) (osh:straddler $before (cdr-atom $window)))
         ()))))
(= (osh:member? $item $items) (not (== (filter-atom $items $other (== $other $item)) ())))
(= (osh:carried-before $socket $start)
   (if (<= $start 0) ()
     (let $calls (osh:calls $socket 0 $start)
       (if (osh:failed? $calls) $calls
         (let $window (osh:calls $socket $start (osh:straddle))
           (if (osh:failed? $window) $window
             (list:append $calls (osh:straddler (map-atom $calls $call (car-atom $call)) $window))))))))

; Tickets in code point order, and each ticket's calls in carried order.
(= (osh:ticket-order $left $right) (<= (str:compare $left $right) 0))
(= (osh:call-order $left $right) (osh:ticket-order (car-atom $left) (car-atom $right)))
(= (osh:between? $call $first $last)
   (let $ticket (car-atom $call) (and (>= (str:compare $ticket $first) 0) (<= (str:compare $ticket $last) 0))))
; The (ticket digest) pairs of the presented receipts, CHUNK tickets per read:
; TICKETS sorted, SORTED the calls in ticket order.
(= (osh:presented $socket $tickets $sorted $pairs)
   (if (== $tickets ()) $pairs
     (let* (($chunk (list:take (osh:chunk) $tickets))
            ($first (car-atom $chunk)) ($last (index-atom $chunk (- (size-atom $chunk) 1)))
            ($calls (filter-atom $sorted $call (osh:between? $call $first $last)))
            ($answer (ledger-client:call $socket "presented-receipts" ($calls))))
       (if (osh:failed? $answer) $answer
         (osh:presented $socket (list:drop (osh:chunk) $tickets) $sorted (list:append $pairs $answer))))))
; Mark PAIRS, WRITE-CHUNK per transaction; the first failure ends it.
(= (osh:mark $socket $pairs)
   (if (== $pairs ()) True
     (let $answer (catch (ledger-client:call $socket "observe" ((list:take (osh:write-chunk) $pairs) (str:concat "rq1." (system:uuid4-hex)))))
       (if (osh:failed? $answer) $answer (osh:mark $socket (list:drop (osh:write-chunk) $pairs))))))

(= (osh:report $key $start $calls $applied $pairs)
   (json:stringify-python-with
     (JsonObject ((JsonPair "window" (if (== $key none) JsonNull (JsonString $key)))
                  (JsonPair "start" (JsonNumber (repr $start)))
                  (JsonPair "carried_calls" (JsonNumber (repr (size-atom $calls))))
                  (JsonPair "applied" (JsonBool $applied))
                  (JsonPair "tickets" (JsonArray (map-atom $pairs $pair (JsonString (car-atom $pair)))))))
     ((indent 2))))

(= (osh:usage) "usage: observe_shown_history [--socket SOCKET] [--apply]")
(= (osh:parse $args $socket $apply)
   (if (== $args ()) (OshArgs $socket $apply)
     (let ($head $rest) ((car-atom $args) (cdr-atom $args))
       (if (== $head "--apply") (osh:parse $rest $socket True)
         (if (== $head "--socket")
           (if (== $rest ()) (OshUsage "--socket requires a value") (osh:parse (cdr-atom $rest) (car-atom $rest) $apply))
           (if (or (== $head "--help") (== $head "-h")) (OshHelp)
             (OshUsage (str:concat "unrecognized argument: " $head))))))))
(= (osh:fail $code $message) (let $_ (system:write stderr (str:concat $message "\n")) $code))
(= (osh:run $socket $apply)
   (let $window (osh:window-start $socket)
     (if (osh:failed? $window) (osh:fail 1 (repr $window))
       (let* ((($key $start) $window)
              ($calls (osh:carried-before $socket $start)))
         (if (osh:failed? $calls) (osh:fail 1 (repr $calls))
           (let* (($tickets (list:sort-by osh:ticket-order (list:unique (map-atom $calls $call (car-atom $call)))))
                  ($pairs (osh:presented $socket $tickets (list:sort-by osh:call-order $calls) ())))
             (if (osh:failed? $pairs) (osh:fail 1 (repr $pairs))
               (let $marked (if $apply (osh:mark $socket $pairs) True)
                 (if (osh:failed? $marked) (osh:fail 1 (repr $marked))
                   (let $_ (system:write stdout (str:concat (osh:report $key $start $calls $apply $pairs) "\n")) 0))))))))))
(= (osh:main $args)
   (case (osh:parse (cli:strings $args) (system:getenv-or-default "METTACLAW_INPUT_LEDGER_SOCKET" "") False)
     (((OshArgs $socket $apply)
       (if (== $socket "") (osh:fail 2 (str:concat (osh:usage) "\nerror: no native ledger: pass --socket or set METTACLAW_INPUT_LEDGER_SOCKET"))
         (osh:run $socket $apply)))
      ((OshHelp) (let $_ (system:write stdout (str:concat (osh:usage) "\n")) 0))
      ((OshUsage $message) (osh:fail 2 (str:join "" ((osh:usage) "\nerror: " $message)))))))
