!(import! &self ../native_test_support.metta)
!(import! &self ../../src/utils.metta)
!(import! &self ../../src/command_dispatch_cetta.metta)
!(import! &self ../../src/command_pipeline.metta)

; The command batch a response reads as, printed.
(= (rpb:batch $text)
   (repr (model-response-commands (model-response-read (model-response-envelope (model-response-balance $text))))))

(= (rpb:nontext ($value $kind))
   (and (nt:equal (collapse (catch (model-response-balance $value)))
                  ((Error balance:parentheses (Unsolvable (ExpectedText $kind)))))
        (nt:equal (collapse (catch (model-response-undelivered-prose $value))) (""))))

!(let* (($payload (str:from-codepoints (120 0 121)))
        ($response (str:join "" ("(send \"" $payload "\")")))
        ($expected (str:concat "(" (str:concat $response ")")))
        ($results (collapse (catch (model-response-balance (model-response-normalize $response)))))
        ($_ (nt:require valid-nul-response-keeps-the-balanced-bytes
              (== $results ($expected))))
        ($result (car-atom $results))
        ($envelope (model-response-envelope $result))
        ($batch (model-response-commands (model-response-read $envelope)))
        ($_ (nt:require the-command-reader-keeps-the-same-nul-payload
              (and (== $envelope $expected) (== $batch ((send $payload))))))
        ($_ (nt:require an-ordinary-balanced-response-keeps-its-symbol-type
              (== (get-metatype (model-response-balance "(send \"x\")")) Symbol)))
        ($_ (nt:require nontext-errors-and-empty-prose
              (let $seen (map-atom ((12 Number) (1.5 Number) (-3 Number) (True Bool) (False Bool)
                                   (() ()) ((a "b") (%Undefined% String)))
                             $row (rpb:nontext $row))
                (== $seen (True True True True True True True)))))
        ($invalid (str:byte-slice "λ" 0 1))
        ($_ (nt:require truncated-utf8-remains-an-explicit-text-error
              (and (nt:equal (collapse (catch (model-response-balance $invalid)))
                             ((Error balance:parentheses (Unsolvable (ExpectedText String)))))
                   (nt:equal (collapse (catch (model-response-undelivered-prose
                                 (str:concat "(send \"ok\") " $invalid))))
                             ((Error prose:undelivered (Unsolvable invalid-utf8)))))))
        ($_ (nt:require undelivered-text-keeps-nul
              (let $raw (str:concat $payload " (pin \"x\")")
                (== (collapse (catch (model-response-undelivered-prose $raw))) ($payload)))))
        ($_ (nt:require symbol-and-grounded-function-carriers
              (and (and (== (repr (model-response-balance send)) "((send))")
                        (== (model-response-undelivered-prose send) ""))
                   (and (== (get-metatype not) Grounded)
                        (== (repr (model-response-balance not)) "()")))))
        ($_ (nt:require open-string-refuses-the-batch
              (let* (($balanced (model-response-balance "(send \"ok\") (pin \"never closed)"))
                     ($parsed (model-response-read (model-response-envelope $balanced)))
                     ($commands (model-response-commands $parsed)))
                (and (nt:contains (repr $balanced) "\"never closed")
                     (== $commands ())))))
        ($_ (nt:require whitespace-between-outer-parentheses-carries-nothing
              (let $seen (map-atom (("(\n(send \"a\")\n(pin \"b\")\n)" "((send \"a\") (pin \"b\"))")
                                    ("( (send \"a\") (pin \"b\") )" "((send \"a\") (pin \"b\"))")
                                    ("(\r\n\t(send \"a\")\r\n\t(pin \"b\")\r\n)" "((send \"a\") (pin \"b\"))")
                                    ("((send \"a\") (pin \"b\"))" "((send \"a\") (pin \"b\"))")
                                    ("(\n(send \"a\")\n)" "((send \"a\"))")
                                    ("( ( send \"a\" ) )" "((send \"a\"))"))
                             $row (let ($written $reads-as) $row (if (== (rpb:batch $written) $reads-as) True False)))
                (== $seen (True True True True True True)))))
        ($_ (nt:all-ran 9)))
   (println! UNIT_RESPONSE_BALANCE_BYTES_OK))
