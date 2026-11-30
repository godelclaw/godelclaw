; Run the response reader against retained oracle data. Parsed commands are
; compared as data. This driver never dispatches a command.
!(import! &self ../native_test_support.metta)
!(import! &self ../../src/utils.metta)
!(import! &self ../../src/command_dispatch_cetta.metta)
!(import! &self ../../src/command_pipeline.metta)
!(import! &self ../../src/turn_additions.metta)

(= (rpp:expected (JsonArray ((JsonString $carrier) (JsonString $text))))
   ($carrier $text))
(= (rpp:matches $value ("String" $text))
   (and (== (get-type $value) String) (== $value $text)))
(= (rpp:matches $value ("Bool" $text))
   (and (== (get-type $value) Bool) (== (repr $value) $text)))
; The spelling of a loaded function can be a grounded function atom. The
; reference used the symbol conversion once after receiving the Python text.
(= (rpp:matches $value ("Symbol" $text))
   (let $carrier (str:string->symbol $text)
     (and (== (get-metatype $value) (get-metatype $carrier))
          (and (=alpha (get-type $value) (get-type $carrier)) (== (repr $value) $text)))))
(= (rpp:single $values $expected)
   (case $values
     ((($value) (rpp:matches $value (rpp:expected $expected)))
      ($other False))))
(= (rpp:balance $raw) (collapse (catch (model-response-balance $raw))))
(= (rpp:prose $raw) (collapse (catch (model-response-undelivered-prose $raw))))

; The Python comparator used the same parser for the two readings, feeding
; the second directly from the reference output. Keep its empty/error
; projection here so a shift in the live command stage is independently seen.
(= (rpp:reference-commands $parsed)
   (case $parsed
     (((Error $call $reason) ())
      ((no_commands_parsed) ())
      ((()) ())
      ($batch $batch))))
(= (rpp:equal-stage $actual $expected)
   (let* (($checks ((== (get-metatype $actual) (get-metatype $expected))
                    (=alpha (get-type $actual) (get-type $expected))
                    (== (repr $actual) (repr $expected))
                    (=alpha $actual $expected))))
     (if (== $checks (True True True True)) True
       (progn (println! (RESPONSE_DETAIL $checks (repr $actual) (repr $expected))) False))))
(= (rpp:stage $stage $correct)
   (if $correct True (progn (println! (RESPONSE_STAGE $stage)) False)))

(= (rpp:turn $raw $normal $expected)
   (let* ((($carrier $wire) (rpp:expected $expected))
          ($normalized (model-response-normalize $raw))
          ($balanced (collapse (catch (addition-balance-response $raw)))))
     (if (and (rpp:stage normalize (== $normalized $normal))
              (rpp:stage balance (rpp:single $balanced $expected)))
       (rpp:turn-read (car-atom $balanced) $expected $wire)
       False)))

(= (rpp:turn-read $balanced $expected $wire)
   (let* (($envelope (addition-envelope-response $balanced))
          ($comparator (catch (sread (utils:decode-safe $wire))))
          ($parsed (addition-read-response $envelope))
          ($commands (addition-command-sequence $parsed))
          ($expected-commands (rpp:reference-commands $comparator)))
     (and (rpp:stage envelope (rpp:matches $envelope (rpp:expected $expected)))
          (and (rpp:stage read (rpp:equal-stage $parsed $comparator))
               (rpp:stage commands (rpp:equal-stage $commands $expected-commands))))))

(= (rpp:check "turn" (JsonArray ((JsonString $raw) (JsonString $normal) $plain $observed)))
   (if (== (system:getenv-or-default "METTACLAW_OBSERVED_STRATEGY" "0") "1")
     (rpp:turn $raw $normal $observed)
     (rpp:turn $raw $raw $plain)))
(= (rpp:check "envelopes" (JsonArray ((JsonString $raw) (JsonString $normal) (JsonString "normalization"))))
   (let $expected (if (== (system:getenv-or-default "METTACLAW_OBSERVED_STRATEGY" "0") "1") $normal $raw)
     (== (collapse (model-response-normalize $raw)) ($expected))))
(= (rpp:check $group (JsonArray ((JsonString $raw) $expected)))
   (let $answers (if (== $group "prose") (rpp:prose $raw) (rpp:balance $raw))
     (rpp:single $answers $expected)))

(= (rpp:one $group $row)
   (if (== (collapse (rpp:check $group $row)) (True))
     1
     (let $description (repr $row)
       (progn (println! (RESPONSE_MISMATCH $group (str:char-slice $description 0 160)))
              (system:exit 1)))))
(= (rpp:run $group)
   (let* (($root (system:getcwd))
          ($path (path:join $root "tests/fixtures/response_parser_reference.json.gz"))
          ($json (nt:exit-ok (proc:run ("gzip" "-dc" $path) $root
                       (nt:environment (nt:required-env "HOME")) 15000 12582912)))
          ($document (json-parse $json))
          ($rows (json:array-items (json:get $document $group)))
          ($checked (map-atom $rows $row (rpp:one $group $row))))
     (if (== (size-atom $checked) (size-atom $rows))
       (println! (RESPONSE_CASES $group (size-atom $checked)))
       (system:exit 1))))

!(rpp:run (nt:required-env "RESPONSE_ORACLE_GROUP"))
