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

;; A structured request advertises one skill a line, in the agent and the
;; coding mode alike.
!(initMemory)
!(configure commchannel telegram)

(= (skills-a-line $mode)
   (let* (($_ (loop-mode:set $mode))
          ($turn (process-periphery (initLoop)))
          ($prompt (request:render (coding-request-prompt (turnRequest $turn (NEW_ACTIVITY: first)))))
          ($_ (cut)))
     (pc:one-skill-a-line $prompt (getSkills))))

!(assertEqual (skills-a-line "godelclaw") True)
!(assertEqual (skills-a-line "coding") True)

;; The display must respect an Iter transformation that replaced the
;; advertisement. A literal marker in a tool description is also data.
!(let* (($lines "one's _newline_\n(request-read \"id\" 0)")
        ($encoded (string-safe $lines))
        ($original (coding-prepared-request (iter-process-prepare-request system activity $encoded 0)))
        ($custom (coding-prepared-request (iter-process-prepare-request system activity "replacement" 0)))
        ($wrapped (coding-with-catalogue $custom $encoded $lines))
        ($_ (assertEqual (coding-request-prompt $wrapped) (coding-request-prompt $custom)))
        ($_ (assertEqual (coding-request-observations $wrapped) (coding-request-observations $custom)))
        ((RoleContext $_ $actual $_ $_ $_ $_ $_)
          (coding-request-prompt (coding-with-catalogue $original $encoded $lines))))
   (assertEqual $actual $lines))
!(println! ADVERTISED_SKILLS_OK)
