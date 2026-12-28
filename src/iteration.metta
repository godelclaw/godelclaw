; One transition of AgentRuntime.module, including its imported Iter loop. Only closed terms enter Transform.
; Keep model text, tool arguments, handles and file paths with their owners.
!(import! &self (library tcalc))
!(import! &self (library math))
!(import! &self ./iteration_rules.metta)

(= (iteration:bit $b) (if $b ("On") ("Off")))
(= (iteration:phase $post) (if $post ("Auto") ("Focus")))

; Every command, including a resumption, uses the same decorated relation.
; An open observation must not ask the matcher to invent a grant or a reply.
(= (iteration:step $instruction $grant $funds $history)
   (let* (($program (iteration:program))
          ($before ("Log" ("Pay" ("Permit" $instruction $grant) $funds) $history)))
     (if (not (is-ground $before)) (Error iteration:step open-input)
       (case (tcalc:step $program "step=one" ($before))
         ((($_ (successor ("Log" ("Pay" ("Permit" $next $grant) $remaining) $record))
               (stepped (successors 1) (finished true)))
            (Transition $next $remaining $record))
          (($_ (stepped (successors 0) (finished true))) Refused)
          ($other (Error iteration:step incomplete-or-ambiguous)))))))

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
(= (iteration:reserve $kind $admitted $available)
   (let* (($whole (if (== (get-type $available) Number)
                   (and (>= $available 1) (== (math:floor $available) $available)) False))
          ($one (if $whole ("Credit" $kind ("None")) ("None"))))
     (case (iteration:issue $kind $admitted $one ("Nil"))
       (((Transition ("Issued" $kind) ("None") ("Sent" $kind ("Nil")))
         (Reserved (- $available 1) ("Sent" $kind ("Nil"))))
        (Refused Refused)
        ($bad (Error iteration:reserve invalid-receipt))))))

(= (iteration:debit $kind $admitted $available)
   (case (iteration:reserve $kind $admitted $available)
     (((Reserved $left $_) (Spent $left)) ($other $other))))
(= (iteration:resolve $kind $verdict $pending)
   (iteration:step ("Report" $kind $verdict) ("Refuse") ("None") $pending))

; Settlement comes from the ledger. Only the source can supply an ack.
(= (iteration:delivery $source $settled $grant)
   (let $record (case $settled
                  ((True ("Settled" $source ("Nil")))
                   (False ("Open" $source ("Nil")))
                   ($fault ("Unknown" $source ("Nil")))))
     (iteration:step ("Inspect" $source) $grant ("None") $record)))
