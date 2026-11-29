; A client of the ledger at LEDGER_SOCKET for tests/unit/ledger_pages.metta,
; run with the --value-bytes allowance the case chooses. PAGES_MODE names what
; it does:
;   rows    prints (ROWSDATA <task-1's conversation rows 0 .. 5000>)
;   repeat  reads those rows PAGES_REPEAT times, then prints (REPEATED n)
;   retire  prints (WRITE <request-retire of "retire-big:", request id PAGES_ID>)
;   limit   answers every whole call as a decode-capacity failure, printing
;           each such attempt, then prints the rows and a retire as above.
!(import! &self ../../src/ledger_client)
!(import! &self (library system))
!(import! &self (library str))

(= (lpg:socket) (system:getenv-or-default "LEDGER_SOCKET" ""))
(= (lpg:mode) (system:getenv-or-default "PAGES_MODE" ""))
(= (lpg:rows) (ledger-client:call (lpg:socket) "conversation-rows" ("task-1" 0 5000)))
(= (lpg:repeat $n) (if (<= $n 0) 0 (let $_ (lpg:rows) (+ 1 (lpg:repeat (- $n 1))))))
(= (lpg:retire) (ledger-client:call (lpg:socket) "request-retire" ("retire-big:" "retired" (system:getenv-or-default "PAGES_ID" ""))))

; The decode-capacity fault: the client's own attempt is kept as
; lpg:actual-attempt, and a whole call (LedgerCall) fails as though its answer
; were larger than this client decodes; pages (LedgerPage) go through.
(= (lpg:limited $socket $route $request)
   (if (== $route LedgerCall)
     (let $_ (println! (DECODE_LIMIT_ATTEMPT $request)) (Error ledger-client:call (unanswered ((StoreRemoteFailed limit)))))
     (lpg:actual-attempt $socket $route $request)))
(= (lpg:install-limit)
   (let* (($kept (collapse (match &self (= (ledger-client:attempt $s $route $req) $body)
                             (let $_ (add-atom &self (= (lpg:actual-attempt $s $route $req) $body))
                               (remove-atom &self (= (ledger-client:attempt $s $route $req) $body))))))
          ($added (add-atom &self (= (ledger-client:attempt $s2 $route2 $req2) (lpg:limited $s2 $route2 $req2)))))
     installed))
(: lpg:actual-attempt (-> %Undefined% %Undefined% %Undefined% %Undefined%))

!(if (== (lpg:mode) "limit") (lpg:install-limit) unchanged)
!(if (or (== (lpg:mode) "rows") (== (lpg:mode) "limit")) (println! (ROWSDATA (lpg:rows))) skipped)
!(if (== (lpg:mode) "repeat") (println! (REPEATED (lpg:repeat (str:string->number (system:getenv-or-default "PAGES_REPEAT" "0"))))) skipped)
!(if (or (== (lpg:mode) "retire") (== (lpg:mode) "limit")) (println! (WRITE (lpg:retire))) skipped)
!(println! PAGES_OK)
