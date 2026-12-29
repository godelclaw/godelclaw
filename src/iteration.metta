; AgentRuntime.module and its imported Iter loop. Only closed terms enter Transform.
; Keep model text, tool arguments, handles and file paths with their owners.
!(import! &self (library tcalc))
!(import! &self (library math))
!(import! &self ./iteration_rules.metta)

(= (iteration:bit $b) (if $b ("On") ("Off")))
(= (iteration:phase $post) (if $post ("Auto") ("Focus")))

; The outer loop and individual receipts share one prepared program and
; observation profile. A failed premise can leave other branches stuck.
; Require a complete, acyclic search and a unique closed return.
(= (iteration:result $observations)
   (case $observations
     ((($_ (outcome (turn $answer)) (explored $_ $_ (finished true) (cycle false) (other-outcomes $_)))
       (if (is-ground $answer) $answer (Error iteration:result open-answer)))
      (($_ (explored $_ $_ (finished true) (cycle false) (other-outcomes $_))) Refused)
      ($bad (Error iteration:result incomplete-or-ambiguous)))))

; A live turn runs in Transform until the module yields an operation.
(= (iteration:effect $state)
   (let $program (iteration:program)
     (iteration:drive $program $state "outcomes=turn")))
(= (iteration:drive $program $state $profile)
   (if (not (is-ground $state)) (Error iteration:drive open-input)
     (if (not (is-alpha-member (car-atom $state) ("Run" @apply)))
       (Error iteration:drive expected-running-state)
       (case (iteration:result (tcalc:outcomes-with $program $profile ((turn $state))))
         ((("Yield" $effect) $effect)
          ($bad (Error iteration:drive expected-one-complete-effect)))))))

; Every command, including a resumption, uses the same decorated relation.
; An open observation must not ask the matcher to invent a grant or a reply.
(= (iteration:step $instruction $grant $funds $history)
   (let* (($program (iteration:program))
          ($before ("Log" ("Pay" ("Permit" $instruction $grant) $funds) $history)))
     (if (not (is-ground $before)) (Error iteration:step open-input)
       (case (iteration:result (tcalc:outcomes-with $program "outcomes=turn"
               ((focus "Receipt" (e. $before) (r. (@ (turn (@apply r unit))))))))
         ((("Log" ("Pay" ("Permit" $next $grant) $remaining) $record)
            (Transition $next $remaining $record))
          (Refused Refused)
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
