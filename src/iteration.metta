; One transition of Iter.module. Only closed control tags enter Transform.
; Keep model text, tool arguments, handles and file paths with their owners.
!(import! &self (library tcalc))
!(import! &self (library math))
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

; One step of a compiled Transform program. Open variables, missing
; successors, ambiguity and incomplete exploration all fail explicitly.
(= (iteration:transition $where $program $input)
   (if (not (is-ground $input))
     (Error $where open-input)
     (case (tcalc:step $program "step=one" ($input))
       ((($_ (successor $next) (stepped (successors 1) (finished true))) $next)
        (($_ (stepped (successors 0) (finished true))) (Error $where unknown-input))
        ($other (Error $where incomplete-or-ambiguous))))))
(= (iteration:loop $input)
   (iteration:transition iteration:loop (iteration:loop-program) $input))
(= (iteration:protocol $input)
   (iteration:transition iteration:protocol (iteration:protocol-program) $input))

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

; A notice has a local owner. Project the observation about this exact
; occurrence, keeping the opaque id with the caller. The history selects
; the action. Only a settled observation can carry a recovery grant.
(= (iteration:delivery $source $settled)
   (let* (($record (case $settled
                    ((True ("Settled" $source ("Nil")))
                     (False ("Open" $source ("Nil")))
                     ($fault ("Unknown" $source ("Nil"))))))
          ($grant (if (== $settled True) ("Ack" $source ("Refuse")) ("Refuse"))))
     (iteration:step ("Inspect" $source) $grant ("None") $record)))
