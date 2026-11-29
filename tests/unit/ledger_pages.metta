; A read whose answer is larger than one wire value carries is read in pages
; (input-ledger:page). One wire value holds at most 65536 nodes and the
; server's allowance of bytes; a reply larger than either fails alike
; (reply-limit). The ledger's server answers LedgerPage with one page of a
; read: a list answer's rows [start, start + count), or a record whose
; expression fields are cut so. The client turns to pages when a call's answer
; is too large (ledger-client:call) and halves a page that is still too large;
; it computes a read once and slices it from the server's page cache, and it
; never pages a write.
!(import! &self ../cognition_fixture.metta)
!(import! &self (library list))
!(import! &self (library store))

(= (pages:pad $n) (let $text (repr $n) (str:concat (tcf:repeat "0" (- 5 (str:char-length $text))) $text)))
(= (pages:key $n) (str:concat "page:" (pages:pad $n)))
(= (pages:text $n) (str:join "" ("{\"n\":" (repr $n) ",\"text\":\"" (tcf:repeat "x" 40) "\"}")))
(= (pages:entry $n) (let* (($key (pages:key $n)) ($text (pages:text $n))) ($key $text)))
(= (pages:meta $n) (let* (($key (pages:key $n)) ($text (pages:text $n))) (ledger:meta $key $text)))
; The guest client in MODE with a value-byte allowance (none: the default):
; the lines it printed that are values.
(= (pages:guest $mode $value-bytes $extra)
   (let* (($root (nt:required-env "TEST_REPOSITORY"))
          ($flags (if (== $value-bytes none) () ("--value-bytes" (repr $value-bytes))))
          ($argv (list:append (list:append ((path:join (nt:required-env "NATIVE_TEST_CORE") "cetta")) $flags)
                              ("--lang" "petta" "--import-mode" "ancestor-walk" (path:join $root "tests/fixtures/ledger_pages_guest.metta"))))
          ($env (list:append (list:append (nt:environment (nt:required-env "HOME")) (("LEDGER_SOCKET" (tcf:socket)) ("PAGES_MODE" $mode))) $extra)))
     (case (proc:run $argv $root $env 600000 16777216)
       (((proc:exited 0 $out $err)
         (if (tcf:has-text $out "PAGES_OK")
           (filter-atom (str:split "\n" $out) $line (and (str:starts-with $line "(") (not (== $line "(PAGES_OK)"))))
           (let $_ (println! (LP_GUEST_UNFINISHED $mode $out $err)) unfinished)))
        ($failed (let $_ (println! (LP_GUEST_FAILED $mode $failed)) failed))))))
(= (pages:stats) (case (tcf:call "page-cache-stats" ()) (((page-cache-stats $computed $hits $other) ($computed $hits)) ($odd (odd $odd)))))
(= (pages:rss-kb)
   (let $lines (filter-atom (str:split "\n" (fs:read-text (str:concat "/proc/" (str:concat (tcf:server-pid) "/status")))) $line
                 (str:starts-with $line "VmRSS:"))
     (case $lines ((($vm) (str:string->number (index-atom (str:split-whitespace $vm) 1))) ($missing 0)))))

!(let* (($_ (tcf:start-sized "small" 65536))
        ($imported (map-atom (list:range 0 6) $chunk
                     (let* (($first (* $chunk 500))
                            ($rows (map-atom (list:range $first (+ $first 500)) $n (pages:meta $n)))
                            ($expect (if (== $chunk 0) empty any)))
                       ; built, not written: (empty ...) written out would call empty
                       (tcf:call "import" (cons-atom $expect ($rows))))))
        ($socket (tcf:socket))
        ($whole (ledger-client:call $socket "meta-prefix" ("page:")))
        ($one (ledger-client:page $socket "meta-prefix" ("page:") 2998 5))
        ($plain (ledger-client:session $socket LedgerCall (LedgerCallV1 "meta-prefix" ("page:")) 3))
        ($write (ledger-client:page $socket "ensure" () 0 5))
        ($first-entry (pages:entry 0)) ($next-to-last (pages:entry 2998)) ($last-entry (pages:entry 2999)))
   (nt:require an-answer-larger-than-one-wire-value-is-read-whole
     (and (and (== $imported (True True True True True True))
               (and (== (size-atom $whole) 3000) (== (size-atom (unique-atom $whole)) 3000)))
          (and (and (== $whole (sort-atom $whole)) (and (== (index-atom $whole 0) $first-entry) (== (index-atom $whole 2999) $last-entry)))
               (and (== $one (page last ($next-to-last $last-entry)))
                    ; The whole answer in one value is refused once, not tried again as a lost reply.
                    (and (== $plain (Error ledger-client:call (unanswered ((ServiceFailedV1 reply-limit)))))
                         (== $write (Error input-ledger:page (not-a-read "ensure")))))))))

!(let* (($legacy (cog:scenario "pages"))
        ($socket (tcf:socket))
        ($reads (("task-view" (all)) ("turn-dump" ()) ("request-rows" (all)) ("conversation-rows" ("task-1" 0 40))
                 ("conversation-rows" ("task-1" 2 0)) ("conversation-history" (1 0)) ("actions" ("all")) ("meta-prefix" (""))))
        ($same (map-atom $reads $read
                 (let ($verb $arguments) $read
                   (let $whole-answer (ledger-client:call $socket $verb $arguments)
                     (map-atom (1 2 5) $count (== $whole-answer (ledger-client:pages $socket $verb $arguments 0 $count none))))))))
   (nt:require pages-of-any-size-join-to-the-whole-answer
     (and (== $same (map-atom $reads $each (True True True))) (> $legacy 2))))

!(let* (($legacy (cog:scenario "limits"))
        ($batches (map-atom (list:range 3 15) $n
                    (let* (($serial (cog:serial (tcf:capture "task-1" (str:concat "b" (repr $n)) (cog:router) "")))
                           ($shell (tcf:strings ("shell" (str:concat "ls " (repr $n)))))
                           ($commands (JsonArray ($shell)))
                           ($ticket (cog:ticket (tcf:decide $serial "command" "batch"
                                      (tcf:encoded (JsonObject ((JsonPair "commands" $commands) (JsonPair "limit" (JsonNumber "1"))))))))
                           ($_ (tcf:call "task-proposal" ($serial "task-1" (tcf:encoded $commands) "admitted" (tcf:rid))))
                           ($_ (tcf:attempt $ticket 0 $shell (cog:returned (tcf:repeat (str:concat "row " (str:concat (repr $n) " é\n")) 350))))
                           ($_ (tcf:report $ticket (str:concat "batch " (repr $n)))))
                      $ticket)))
        ($answer (ledger-client:call (tcf:socket) "conversation-rows" ("task-1" 0 6000)))
        ((StoreEncoded $bytes) (store:encode (LedgerAnswersV1 ($answer))))
        ($size (str:byte-length $bytes))
        ($allowance (/ (- $size (% $size 4)) 4))
        (($computed-before $hits-before) (pages:stats))
        ($paged (pages:guest "rows" $allowance ()))
        (($computed-after $hits-after) (pages:stats))
        ($whole (pages:guest "rows" none ()))
        ; 100 reads of the large ledger leave the server's resident memory flat.
        ($_ (pages:guest "repeat" none (("PAGES_REPEAT" "5"))))
        ($rss-before (pages:rss-kb))
        ($hundred (pages:guest "repeat" none (("PAGES_REPEAT" "100"))))
        ($rss-after (pages:rss-kb))
        ; A write whose reply exceeds the client's allowance is never paged, nor retried as lost.
        ($_ (map-atom (list:range 0 80) $k (tcf:accept (str:concat "retire-big:" (str:char-slice (pages:pad $k) 1 5)) "r")))
        ($stats-before-write (pages:stats))
        ($over (pages:guest "retire" 1024 (("PAGES_ID" "req-retire-over"))))
        ($stats-after-write (pages:stats))
        ; The decode-capacity failure pages a read once and never a write.
        ($limited (pages:guest "limit" none (("PAGES_ID" "req-retire-limit"))))
        ($expected-rows (pages:guest "rows" none ()))
        ($expected-row (car-atom $expected-rows)))
   (nt:require the-client-pages-a-read-from-the-cache-and-never-a-write
     (and (and (and (> $allowance 4096) (== $paged $whole))
               (and (== (- $computed-after $computed-before) 1) (preq:member? (- $hits-after $hits-before) (4 5))))
          (and (and (== $hundred ("(REPEATED 100)")) (<= (- $rss-after $rss-before) 4096))
               (and (and (== $over ("(WRITE (Error ledger-client:call (unanswered ((ServiceFailedV1 reply-limit)))))"))
                         (== $stats-before-write $stats-after-write))
                    (== $limited ("(DECODE_LIMIT_ATTEMPT (LedgerCallV1 \"conversation-rows\" (\"task-1\" 0 5000)))"
                                  $expected-row
                                  "(DECODE_LIMIT_ATTEMPT (LedgerCallV1 \"request-retire\" (\"retire-big:\" \"retired\" \"req-retire-limit\")))"
                                  "(WRITE (Error ledger-client:call (unanswered ((StoreRemoteFailed limit)))))")))))))

!(let* (($_ (tcf:stop)) ($_ (nt:all-ran 3))) (println! UNIT_LEDGER_PAGES_OK))
