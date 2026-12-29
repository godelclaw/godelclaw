; The bare-command vocabulary has one owner, the arity table: a command's
; arity follows its equations, a command named only by its equations joins,
; and retired names do not; the help checks a command's arguments against the
; same table, and an expression that is no command is refused by name.
!(import! &self ../native_test_support.metta)
!(import! &self ../../src/command_arity.metta)
!(import! &self ../../src/skills_help.metta)

!(nt:require equations-refine-the-named-commands
   (and (== (arity:bounds "request-page") (ArityBoundsV1 1 2))
   (and (== (arity:bounds "recent-messages") (ArityBoundsV1 2 3))
   (and (== (arity:bounds "rest") (ArityBoundsV1 0 3))
        (== (arity:bounds "shell") (ArityBoundsV1 1 2))))))
!(nt:require commands-named-only-by-equations-join
   (== (filter-atom (arity:equation-commands) $name (not (== (collapse (not (arity:known? $name))) (False)))) ()))
!(nt:require retired-names-are-not-commands
   (== (filter-atom ("rest-command" "background-model" "model-adopt" "task-resolve") $name (not (== (collapse (arity:known? $name)) (False)))) ()))
!(nt:require the-names-are-listed-in-order
   (== (arity:names-text) (str:join "\n" (sort-strings (arity:names)))))
!(nt:require the-help-checks-arguments-against-the-same-table
   (str:starts-with (help:command-error (pins extra)) "COMMAND_ERROR: wrong number of arguments"))
!(nt:require only-commands-run
   (and (str:starts-with (help:command-error (2,1)) "COMMAND_ERROR: there is no command \"2,1\".") (== (help:command-error (pins)) "")))

!(nt:require quota-optional-scope
   (and (== (arity:bounds "llm-quota") (ArityBoundsV1 0 1))
     (and (== (help:command-error (llm-quota)) "")
       (and (== (help:command-error (llm-quota "all")) "")
            (str:starts-with (help:command-error (llm-quota "all" "extra")) "COMMAND_ERROR: wrong number of arguments")))))

!(println! UNIT_COMMAND_ARITY_OK)
