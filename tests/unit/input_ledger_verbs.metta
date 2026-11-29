; The input ledger's verbs run directly on a store, as the ledger server runs
; them (src/input_ledger.metta): batches of processed inputs (each id once, at
; its first time; empty ids skipped; quotes, backslashes and non-ASCII ids;
; reopened and second processes), notices (keys, lanes, collisions, states,
; receipts and message ids, restarts), notice keys over awkward strings, the
; store half of the cleanup pass (due order and limit, expiry, wait, the
; delete path), and the one failure shape of every verb, closed handles
; included. Each case is a golden program of tests/fixtures/input_ledger_verbs.json,
; recorded once from tests whose assertions accepted every output: its
; programs run in order, each in a fresh engine process, in a directory of
; the case's own, and print exactly the recorded lines. Every write verb is
; built from its normalizer.
!(import! &self ../native_test_support.metta)
!(import! &self (library json))
!(import! &self (library list))

(= (ivu:root) (nt:required-env "TEST_REPOSITORY"))
(= (ivu:home) (nt:required-env "HOME"))
(= (ivu:has? $text $part) (case (str:find $text $part) (((TextNotFound $missing) False) ($found True))))
(= (ivu:pair $pairs $key)
   (if (== $pairs ()) (Error ivu:field (missing $key))
     (case (car-atom $pairs)
       (((JsonPair $name $value) (if (== $name $key) $value (ivu:pair (cdr-atom $pairs) $key)))
        ($odd (Error ivu:field $odd))))))
(= (ivu:field (JsonObject $pairs) $key) (ivu:pair $pairs $key))
(= (ivu:items (JsonArray $items)) $items)
(= (ivu:cases)
   (ivu:items (ivu:field (json:parse-python (fs:read-text (path:join (ivu:root) "tests/fixtures/input_ledger_verbs.json"))) "cases")))

; TEXT with every PLACEHOLDER replaced by VALUE.
(= (ivu:replace $text $placeholder $value) (str:join $value (str:split $placeholder $text)))
(= (ivu:program $text $directory)
   (let $here (ivu:replace $text "{dir}" $directory)
     (ivu:replace $here "{module}" (path:join (ivu:root) "src/input_ledger"))))
; The lines a program prints that start with "(", or (IvuFailedV1 how).
(= (ivu:run $directory $n $text)
   (let* (($file (path:join $directory (str:concat "p" (str:concat (repr $n) ".metta"))))
          ($_ (fs:write $file $text))
          ($engine (path:join (nt:required-env "NATIVE_TEST_CORE") "cetta"))
          ($env (nt:environment (ivu:home)))
          ($ran (proc:run ($engine "--lang" "petta" $file) $directory $env 120000 16777216)))
     (case $ran
       (((proc:exited 0 $out $err) (filter-atom (str:split "\n" $out) $line (str:starts-with $line "(")))
        ($failed (IvuFailedV1 $failed))))))
(= (ivu:programs-ok $name $directory $programs $n)
   (if (== $programs ()) True
     (let* (($program (car-atom $programs))
            ($text (ivu:program (ivu:field $program "program") $directory))
            ($expected (ivu:items (ivu:field $program "output")))
            ($got (ivu:run $directory $n $text)))
       (if (== $got $expected) (ivu:programs-ok $name $directory (cdr-atom $programs) (+ $n 1))
         (let $_ (println! (IVU_CASE_DIFFERS $name $n $got $expected)) False)))))
(= (ivu:case-ok $index $case)
   (let* (($name (ivu:field $case "name"))
          ($directory (path:join (ivu:home) (str:concat "c" (repr $index))))
          ($_ (fs:make-directories $directory 448))
          ($programs (ivu:items (ivu:field $case "programs"))))
     (ivu:programs-ok $name $directory $programs 0)))
(= (ivu:indexed $items $n)
   (if (== $items ()) () (let $rest (ivu:indexed (cdr-atom $items) (+ $n 1)) (cons-atom ($n (car-atom $items)) $rest))))
!(bind! &ivu-ran (new-state 0))
; Every case of CLASS runs and prints its recorded lines.
(= (ivu:class-ok $class)
   (let* (($mine (filter-atom (ivu:indexed (ivu:cases) 0) $entry (== (ivu:field (index-atom $entry 1) "class") $class)))
          ($results (map-atom $mine $entry (ivu:case-ok (index-atom $entry 0) (index-atom $entry 1))))
          ($_ (change-state! &ivu-ran (+ (get-state &ivu-ran) (size-atom $mine)))))
     (and (not (== $mine ())) (== (unique-atom $results) (True)))))

; The source shape of the verbs: each is built from its normalizer, so no
; verb shapes its answers beside the one failure shape.
(= (ivu:verb-uses? $source $verb $normalizer)
   (case (str:find $source (str:concat "(= (input-ledger:" (str:concat $verb " $db")))
     (((TextNotFound $missing) False)
      ($at (let* (($rest (str:byte-slice $source $at (str:byte-length $source)))
                  ($body (car-atom (str:split "\n\n" $rest))))
             (ivu:has? $body (str:concat "(input-ledger:" $normalizer)))))))
(= (ivu:built-from-normalizers)
   (let* (($source (fs:read-text (path:join (ivu:root) "src/input_ledger.metta")))
          ($pairs (("register" "register-answer") ("receipt" "receipt-answer") ("check" "check-answer")
                   ("submitted" "done-answer") ("mark-processed" "done-answer")))
          ($results (map-atom $pairs $pair (ivu:verb-uses? $source (index-atom $pair 0) (index-atom $pair 1)))))
     (== (unique-atom $results) (True))))

!(nt:require processed-batches-record-each-id-once-at-its-first-time (ivu:class-ok "InputLedgerTest"))
!(nt:require notices-keep-their-keys-lanes-states-and-message-ids (ivu:class-ok "InputNoticeTest"))
!(nt:require notice-keys-follow-their-derivation-over-awkward-strings (ivu:class-ok "InputKeyTest"))
!(nt:require the-store-half-of-the-cleanup-pass-checks-due-notices-in-order (ivu:class-ok "PumpStoreHalfTest"))
!(nt:require every-verb-has-one-failure-shape (ivu:class-ok "OutcomeNormalizationTest"))
!(nt:require every-write-verb-is-built-from-its-normalizer (ivu:built-from-normalizers))
!(nt:require every-recorded-case-ran (== (get-state &ivu-ran) (size-atom (ivu:cases))))

!(let $_ (nt:all-ran 7) (println! UNIT_INPUT_LEDGER_VERBS_OK))
