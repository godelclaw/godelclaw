; What an answer says to do and what it says besides (src/answer_reading_cetta.metta).
; Most answers here are shortened from ones that models gave at work.
!(import! &self ../native_test_support.metta)
!(import! &self ../../src/utils.metta)
!(import! &self ../../src/command_dispatch_cetta.metta)
!(import! &self ../../src/command_pipeline.metta)

(= (ar:reads $answer $commands $words)
   (let $read (answer:read $answer)
     (if (== $read (AnswerV1 $commands $words)) True (let $shown (println! (READ $read WANTED $commands $words)) False))))
; What runs: the commands after the reader, as text.
(= (ar:runs $answer) (repr (model-response-commands (model-response-read (answer:commands (answer:read $answer))))))
(= (ar:notice $answer)
   (let $read (answer:read $answer) (answer:notice $read (model-response-read (answer:commands $read)))))

!(nt:require a-list-of-commands-is-read-in-order
   (and (ar:reads "((shell \"ls\" 60) (send \"a (b) \\\"c\\\"\"))" "((shell \"ls\" 60) (send \"a (b) \\\"c\\\"\"))" "")
        (== (ar:runs "(shell \"ls\")\n\n(send \"x\")") "((shell \"ls\") (send \"x\"))")))
!(nt:require parentheses-around-commands-carry-nothing
   (== (map-atom ("(\n(send \"a\")\n(pin \"b\")\n)" "( (send \"a\") (pin \"b\") )" "(\r\n\t(send \"a\")\r\n\t(pin \"b\")\r\n)"
                  "(((send \"a\") (pin \"b\")))" "((send \"a\") (pin \"b\")" "(send \"a\") (pin \"b\"))))" "((send \"a\")) ((pin \"b\"" "( (send \"a\")\n) () (pin \"b\")")
                 $answer (ar:runs $answer))
       ("((send \"a\") (pin \"b\"))" "((send \"a\") (pin \"b\"))" "((send \"a\") (pin \"b\"))" "((send \"a\") (pin \"b\"))"
        "((send \"a\") (pin \"b\"))" "((send \"a\") (pin \"b\"))" "((send \"a\") (pin \"b\"))" "((send \"a\") (pin \"b\"))")))
!(nt:require lists-in-a-sentence-are-words
   (and (ar:reads "I am at (2,1), by (test at (1,0)). I must use (shell \"...\").\n\n((shell \"walk left\"))"
                  "((shell \"walk left\"))" "I am at (2,1), by (test at (1,0)). I must use (shell \"...\").")
        (ar:reads "(row, col) is how I count:\n(0,1) is free.\n- then (rest 5)" "()" "(row, col) is how I count:\n(0,1) is free.\n- then (rest 5)")))
!(nt:require quotes-in-the-words-do-not-reach-the-commands
   (ar:reads "It said \"go and the board is 7\" wide.\n(shell \"ls\")" "((shell \"ls\"))" "It said \"go and the board is 7\" wide."))
!(nt:require a-command-may-follow-a-tag
   (and (ar:reads "<analysis>\nAt (2,1).\n</analysis>((shell \"ls\"))" "((shell \"ls\"))" "<analysis>\nAt (2,1).\n</analysis>")
   (and (ar:reads "<task>((shell \"ls\") (nop))</task>" "((shell \"ls\") (nop))" "")
        (ar:reads "im|>(send \"hi\")(rest)" "((send \"hi\") (rest))" "im|>"))))
!(nt:require words-between-and-after-commands-stay
   (ar:reads "(send \"a\")\nNow the second.\n(send \"b\") and that is all" "((send \"a\") (send \"b\"))" "Now the second.\n\n and that is all"))
; Nothing but lists: as it stands, so that the dispatcher can name what is wrong.
!(nt:require a-wrong-name-among-nothing-but-lists-is-kept
   (and (ar:reads "((shell \"ls\") (sendd \"x\"))" "((shell \"ls\") (sendd \"x\"))" "") (ar:reads "(foo 1)" "((foo 1))" "")))
!(nt:require no-commands-no-run
   (== (map-atom ("" " \n" "()" "(())" "just words" "pins") $answer (ar:runs $answer)) ("()" "()" "()" "()" "()" "()")))
!(nt:require a-text-that-never-ends-stops-the-whole-answer
   (let $answer "Both:\n(send \"ok\") (pin \"never closed)"
     (and (== (ar:runs $answer) "()")
          (and (str:starts-with (ar:notice $answer) "None of this ran") (nt:contains (ar:notice $answer) "((send \"ok\") (pin \"never closed)")))))
!(nt:require the-notice-names-words-that-went-nowhere
   (and (== (ar:notice "Hello there.\n(nop)") "Words outside a command reach nobody; these did not arrive: Hello there.") (== (ar:notice "(nop)") "")))
; In a model's own form the words beside its calls stand in the conversation.
!(nt:require words-beside-calls-are-not-said-twice
   (and (== (answer:notice (AnswerV1 "(nop)" "Hello there.") ((nop)) True) "What you said beside your calls reached nobody.")
        (== (answer:notice (AnswerV1 "()" "Hello there.") () True) "Words outside a command reach nobody; these did not arrive: Hello there.")))
!(nt:require a-mood-is-not-a-message (ar:reads "(send \"hi\")\n⋄⟨Cn:.5 J:.6⟩" "((send \"hi\"))" ""))
!(nt:require a-models-own-tool-call-is-a-command
   (ar:reads "<analysis>At (2,1).\n\n<|X| calls>\n<|X| invoke name=\"shell\">\n<|X| parameter name=\"command\" string=\"true\">ls (a)</|X| parameter>\n</|X| invoke>\n</|X| calls>"
             "((shell \"ls (a)\"))" "<analysis>At (2,1)."))
!(nt:require what-is-not-text-asks-for-nothing
   (== (map-atom (12 True () (a "b")) $value (answer:read $value)) ((AnswerV1 "()" "") (AnswerV1 "()" "") (AnswerV1 "()" "") (AnswerV1 "()" ""))))
!(nt:require every-byte-of-a-text-arrives
   (let* (($odd (str:from-codepoints (120 0 121))) ($read (answer:read (str:join "" ("(send \"" $odd "\")")))))
     (== (model-response-commands (model-response-read (answer:commands $read))) ((send $odd)))))
!(nt:require history-writes-commands-without-quotes (== (get-metatype (answer:commands (answer:read "(send \"x\")"))) Symbol))
; Deep and long answers are read in one pass.
(= (ar:many $n $text) (if (== $n 0) "" (str:concat $text (ar:many (- $n 1) $text))))
!(nt:require long-answers-are-read-whole
   (let* (($prose (ar:many 2000 "at (1,0) \"then\" (2,0)\n")) ($read (answer:read (str:join "" ($prose "((send \"done\"))")))))
     (let (AnswerV1 $commands $words) $read (and (== $commands "((send \"done\"))") (== (str:byte-length $words) (- (str:byte-length $prose) 1))))))
!(let $_ (nt:all-ran 17) (println! UNIT_ANSWER_READING_OK))
