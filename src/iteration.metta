; One transition of Iter.module. Only closed control tags enter Transform.
; Keep model text, tool arguments, handles and file paths with their owners.
!(import! &self (library tcalc))
!(import! &self ./iteration_rules.metta)

(= (iteration:bit $b) (if $b ("On") ("Off")))
(= (iteration:phase $post) (if $post ("Auto") ("Focus")))

; A missing successor is refusal, not success. Ambiguity and incomplete
; exploration cannot authorize an effect.
(= (iteration:step $instruction $grant $funds $history)
   (let* (($program (iteration:program))
          ($before ("Log" ("Pay" ("Permit" $instruction $grant) $funds) $history)))
     (case (tcalc:step $program "step=one" ($before))
       ((($_ (successor ("Log" ("Pay" ("Permit" $next $grant) $remaining) $record))
             (stepped (successors 1) (finished true)))
         (Transition $next $remaining $record))
        (($_ (stepped (successors 0) (finished true))) Refused)
        ($other (Error iteration:step incomplete-or-ambiguous))))))

; A control decision brings no spending authority and needs none.
(= (iteration:read $instruction)
   (case (iteration:step $instruction ("Refuse") ("None") ("Nil"))
     (((Transition $next ("None") $record) $next)
      ($other (Error iteration:read $other)))))
(= (iteration:prepare $input $fresh $post)
   (iteration:read ("Poll" $input (iteration:bit $fresh) (iteration:phase $post))))
(= (iteration:finish $nop $full)
   (iteration:read ("Finish" (iteration:bit $nop) (iteration:bit $full))))
(= (iteration:response $answer) (iteration:read ("Response" $answer)))
(= (iteration:edit $valid) (iteration:read ("Fold" (iteration:bit $valid))))
(= (iteration:issue $kind $admitted $purse $history)
   (let $grant (if $admitted ("Allow" $kind ("Refuse")) ("Refuse"))
     (iteration:step ("Issue" $kind) $grant $purse $history)))
(= (iteration:publication $maintenance $anthropic $fresh)
   (let* (($visit (if $maintenance ("Maintenance") ("Ordinary")))
          ($provider (if $anthropic ("Anthropic") ("Other"))))
     (iteration:step ("Complete" $visit $provider (iteration:bit $fresh))
                     ("Refuse") ("None") ("Nil"))))

; Expose only the head of the account to a one-step rewrite. The rest
; stays with its owner as an integer, even for very large allowances. The
; owner commits the remainder to the same account under its existing lock.
(= (iteration:debit $kind $admitted $available)
   (let $one (if (> $available 0) ("Credit" $kind ("None")) ("None"))
     (case (iteration:issue $kind $admitted $one ("Nil"))
       (((Transition ("Issued" $kind) ("None") ("Sent" $kind ("Nil"))) (Spent (- $available 1)))
        (Refused Refused)
        ($bad (Error iteration:debit invalid-receipt))))))
