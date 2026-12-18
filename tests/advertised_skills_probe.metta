!(import! &self (library lib_import))
!(import! &self ./lib_mettaclaw)
!(import! &self ./tests/prompt_checks.metta)

(= (assertEqual $A $B) (assert (== $A $B)))
!(bind! &help-effects (new-state 0))
(= (help-effect-witness) (change-state! &help-effects 1))
!(help help-effect-witness)
!(assertEqual (get-state &help-effects) 0)
!(assertEqual (help (help-effect-witness)) "help: expected a skill name")
!(assertEqual (get-state &help-effects) 0)
!(assertEqual (str:starts-with (help vitals) "usage: (vitals)") True)

;; The commands stand in the system message as they were written, in the agent
;; and the coding mode alike.
!(initMemory)
!(configure commchannel telegram)

(= (commands-as-written $mode)
   (let* (($_ (loop-mode:set $mode))
          ($turn (process-periphery (initLoop)))
          ($prompt (request:render (coding-request-prompt (turnRequest $turn (NEW_ACTIVITY: "first"))))))
     (pc:commands-as-written? $prompt (utils:py-str (loop:lines (getSkills))))))

!(assertEqual (unique-atom (collapse (commands-as-written "godelclaw"))) (True))
!(assertEqual (unique-atom (collapse (commands-as-written "coding"))) (True))

;; A transformation that made something else of the list is respected, and a
;; marker in a command's description is only text.
!(let* (($lines "one's _newline_\n(request-read \"id\" 0)")
        ((RoleContext $m1 $written $o1 $h1 $f1 $i1)
          (coding-request-prompt (coding-prepared-request (iter-process-prepare-request "system" "activity" $lines 0))))
        ((RoleContext $m2 $changed $o2 $h2 $f2 $i2)
          (iter-process-render-request (iter-native-result
            (coding-view (request:initial-messages "system" "activity") (coding-capability-list nothing coding-capabilities-empty)) iter-observations-empty)))
        ($_ (assertEqual $written $lines)))
   (assertEqual $changed "(coding-capability-list nothing coding-capabilities-empty)"))
!(println! ADVERTISED_SKILLS_OK)
