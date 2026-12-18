; An answer in a model's own form of tool call is read as the commands it names
; (src/own_calls_cetta.metta). The first three are answers DeepSeek gave in a
; maze, one of them with the argument straight inside the call.
!(import! &self ../native_test_support.metta)
!(import! &self ../../src/own_calls_cetta.metta)
!(import! &self ../../src/commentary_contract_cetta.metta)

(= (oc:bar) (str:from-codepoints (65372 65372 68 83 77 76 65372 65372 32)))
(= (oc:calls $inside) (str:join "" ("\n\n<" (oc:bar) "calls>\n" $inside "\n</" (oc:bar) "calls>")))
(= (oc:call $name $inside) (str:join "" ("<" (oc:bar) "invoke name=\"" $name "\">\n" $inside "\n</" (oc:bar) "invoke>")))
(= (oc:argument $name $kind $text) (str:join "" ("<" (oc:bar) "parameter name=\"" $name "\" string=\"" $kind "\">" $text "</" (oc:bar) "parameter>")))
(= (oc:reads-as $answer $commands)
   (let $read (own-calls:read $answer) (and (== (str:trim $read) $commands) (== (get-metatype (sread $read)) Expression))))

!(nt:require a-call-is-read-as-the-command-it-names
   (oc:reads-as (oc:calls (oc:call "shell" (oc:argument "command" "true" "cd /task/workspace && python3 act.py left")))
     "((shell \"cd /task/workspace && python3 act.py left\"))"))
!(nt:require a-script-keeps-its-quotes-brackets-and-lines
   (let $script "python3 - <<'EOF'\nimport json\ncells = {\"3,0\":\"free\"}\njson.dump(cells, open('s.json','w'), indent=1)\nEOF"
     (oc:reads-as (oc:calls (oc:call "shell" (oc:argument "command" "true" $script))) (str:join "" ("((shell " (repr $script) "))")))))
!(nt:require an-argument-straight-inside-the-call-counts
   (oc:reads-as (oc:calls (str:join "" ("<" (oc:bar) "invoke name=\"read-file\" string=\"true\">/observations/environment_description.md</" (oc:bar) "parameter>\n</" (oc:bar) "invoke>")))
     "((read-file \"/observations/environment_description.md\"))"))
!(nt:require several-calls-are-one-answer-in-order
   (oc:reads-as (oc:calls (str:join "\n" ((oc:call "shell" (str:join "" ((oc:argument "command" "true" "ls") (oc:argument "seconds" "false" "60")))) (oc:call "nop" ""))))
     "((shell \"ls\" 60) (nop))"))
; Another model's tags, and a name written with underscores.
!(nt:require words-before-the-calls-stay-words
   (== (own-calls:read "Let me look.\n\n<invoke name=\"read_file\"><parameter name=\"path\">a \"b\" \\ c</parameter></invoke>")
       "Let me look.\n\n\n((read-file \"a \\\"b\\\" \\\\ c\"))"))
; Arguments written into the call's own tag, and a tag that never closes.
!(nt:require arguments-in-the-tag-count
   (and (oc:reads-as (oc:calls (str:join "" ("<" (oc:bar) "invoke name=\"read-file\" path=\"/a b\"/>\n<" (oc:bar) "calls>\n<" (oc:bar)
                                             "invoke name=\"shell\" string=\"true\">ls -la 2>&1</" (oc:bar) "parameter>\n</" (oc:bar) "invoke>")))
          "((read-file \"/a b\") (shell \"ls -la 2>&1\"))")
        (oc:reads-as (oc:calls (str:join "" ("<" (oc:bar) "invoke name=\"read-file\" \"a.md\" 20000</" (oc:bar) "parameter>\n</" (oc:bar) "invoke>")))
          "((read-file \"a.md\" 20000))")))
!(nt:require our-own-form-is-left-alone-whatever-its-texts-contain
   (let $ours "((shell \"echo '<x invoke name=\\\"shell\\\">'\"))" (== (own-calls:read $ours) $ours)))
!(nt:require words-are-left-alone
   (and (== (own-calls:read "just <b>words</b>") "just <b>words</b>") (and (== (own-calls:read "") "") (== (own-calls:read ()) ()))))
!(let $_ (nt:all-ran 8) (println! UNIT_OWN_CALLS_OK))
