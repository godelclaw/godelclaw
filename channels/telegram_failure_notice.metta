; The failure notice: when model turns fail, or older work cannot be summarized,
; the person is told once per failure episode, by the command responder, without
; a model call, and no crash between its steps loses the notice or sends a
; second one.
;
; - An episode is the turn health record's failure_episode, open until a
;   completed turn resolves it (src/turn_health_cetta.metta). A new outage
;   after that is a new episode with a notice of its own.
; - The notice is reserved in the ledger before it is published: the ledger
;   keeps the first intent (key and bytes) written under the episode's id and
;   answers it to every later attempt, so a retry publishes the same key with
;   the same bytes. Publishing writes the intent into the mode outbox, which
;   the responder's pump submits (channels/telegram_control_io.metta); the
;   ledger then marks it queued, and a queued notice is never published again,
;   after a restart either. This process remembers the queued episodes it has
;   seen, so it does not ask the ledger again every cycle.
; - Without a ledger, while it cannot answer, or without an operator chat or
;   outbox, nothing is published; the next cycle tries again.
; - The text names only host labels and the configured provider and model:
;   provider bodies and exception text may carry credentials.
; - A failure that a retry recovers is not news: an episode is announced only
;   once it has stayed open for the grace period
;   (METTACLAW_FAILURE_NOTICE_GRACE_SECONDS, 180 by default), so a stream cut
;   that the next attempt repairs reaches nobody. A refused authorization needs
;   the operator and is announced at once. The console's status line shows an
;   open episode as it happens.
!(import! &self (library json))
!(import! &self (library math))
!(import! &self (library str))
!(import! &self (library system))
!(import! &self ./src/turn_health_cetta.metta)
!(import! &self ./src/ledger_client.metta)
!(import! &self ./src/effect_receipt_values_cetta.metta)
!(import! &self ./channels/telegram_control_io.metta)

!(bind! &fnote-queued (new-space))

(= (fnote:socket) (system:getenv-or-default "METTACLAW_INPUT_LEDGER_SOCKET" ""))

; The open episode of the health record, or None.
(= (fnote:open-episode $record)
   (case (sf:get $record "failure_episode" JsonNull)
     (((JsonObject $pairs)
       (let $episode (JsonObject $pairs)
         (if (== $pairs ()) None
           (if (health:truthy? (sf:get $episode "resolved_at" JsonNull)) None $episode))))
      ($other None))))

(= (fnote:grace)
   (case (catch (str:string->number (system:getenv-or-default "METTACLAW_FAILURE_NOTICE_GRACE_SECONDS" "180")))
     (((Error $_ $_) 180) ($seconds $seconds))))
; Whether the open episode is due its notice at NOW.
(= (fnote:due? $episode $now)
   (let* (($kind (sf:get $episode "kind" ""))
          ($first (sf:get $episode "first_at" FnoteMissing)))
     (if (or (== $kind "chatgpt-usage-limit") (fnote:needs-person? $kind)) True
       (if (not (== (get-type $first) Number)) False
         (>= (- $now $first) (fnote:grace))))))

; Refused authorization (401, 403) and a payment stop (402) need a person:
; retries cannot repair them, so they are announced at once. A rate limit
; (429) is retried and waits out the grace period like any other failure.
(= (fnote:needs-person? $kind)
   (or (== $kind "provider-rejected-401") (or (== $kind "provider-rejected-403") (== $kind "provider-rejected-402"))))
(= (fnote:reason $kind)
   (if (== $kind "chatgpt-usage-limit")
     (str:join "" ("ChatGPT reported a plan or app usage limit. Check https://chatgpt.com/settings/usage. "
                   "I'll retry automatically with growing pauses, up to one hour. Send a message or change models with /models to try sooner."))
     (fnote:other-reason $kind)))
(= (fnote:other-reason $kind)
   (if (== $kind "provider-rate-limited-429")
     "HTTP 429: the provider is limiting requests (rate or quota) and retries have not got through. Check its limits/balance, or choose a model with /models."
     (if (== $kind "provider-rejected-402")
       "HTTP 402: the provider requires payment. Check the account's billing or credit, or choose a model with /models."
       (if (or (== $kind "provider-rejected-401") (== $kind "provider-rejected-403"))
         "The provider refused authorization. Check its credentials/access, or choose a model with /models."
         (str:join "" ("The turn failed: " (erv:str $kind)
                       ". /activity reports the retry or blocked state; /models remains available."))))))

; A summary of older work that keeps failing is an episode of its own, whatever
; the turns beside it say: the ledger's record of it (src/context_compaction.metta)
; is open until a summary is made. A failure the next attempt repairs is no news.
(= (fnote:summary-episode $record)
   (let* (($first (sf:get $record "first_at" 0)) ($attempts (sf:get $record "streak" 0)))
     (if (or (== $first 0) (< $attempts 2)) None
       (JsonObject ((JsonPair "id" (str:join "" ("summary-" (sf:get $record "digest" "") "-" (repr $first))))
                    (JsonPair "kind" "summary") (JsonPair "reason" (sf:get $record "reason" "")) (JsonPair "attempts" $attempts)
                    (JsonPair "model" (sf:get $record "model" "")) (JsonPair "first_at" $first))))))
(= (fnote:summary-text $episode)
   (let* (($why (str:join " " (str:split "-" (last (str:split "context-compaction-" (sf:get $episode "reason" ""))))))
          ($since (system:format-time "%Y-%m-%d %H:%M UTC" (math:floor (sf:get $episode "first_at" 0)) "utc")))
     (str:join "" ("Older work cannot be summarized at the moment: " $why ", " (repr (sf:get $episode "attempts" 0)) " attempts with " (sf:get $episode "model" "")
       " since " $since ". The agent works on without that part in view and tries again at growing intervals. Nothing is lost. Another model may manage it: /models."))))

; The notice's text, or None when the episode lacks its kind, provider or
; first failure time.
(= (fnote:text $episode)
   (if (== (sf:get $episode "kind" FnoteMissing) "summary") (fnote:summary-text $episode) (fnote:turn-text $episode)))
(= (fnote:turn-text $episode)
   (let* (($kind (sf:get $episode "kind" FnoteMissing))
          ($provider (sf:get $episode "provider" FnoteMissing))
          ($first (sf:get $episode "first_at" FnoteMissing)))
     (if (or (== $kind FnoteMissing) (or (== $provider FnoteMissing) (not (== (get-type $first) Number)))) None
       (let* (($identity (json:stringify-python-with
                           (JsonObject ((JsonPair "provider" $provider) (JsonPair "model" (sf:get $episode "model" ""))))
                           ((ensure-ascii True))))
              ($stamp (system:format-time "%Y-%m-%d %H:%M:%S UTC" (math:floor $first) "utc")))
         (str:join "" ("Turn failure observed at " $stamp ": " (fnote:reason $kind)
                       "\nAttempted configuration: " $identity
                       "\nYour messages are retained. No model was switched automatically. /activity shows the current state."))))))

(= (fnote:queued? $id) (not (== (collapse (match &fnote-queued (FnoteQueuedV1 $id) True)) ())))
(= (fnote:remember-queued $id)
   (if (fnote:queued? $id) True (add-atom &fnote-queued (FnoteQueuedV1 $id))))

; The intent an answer of the ledger names, or None: (INTENT QUEUED) with
; INTENT the stored JSON text.
(= (fnote:intent-of $text)
   (case (catch (json:parse $text))
     (((JsonObject $pairs)
       (let $key (sf:get (JsonObject $pairs) "key" JsonNull)
         (if (and (== (get-type $key) String) (not (== $key ""))) (FnoteIntentV1 $key (JsonObject $pairs)) None)))
      ($other None))))

; Publish the stored intent and mark it queued: 1 when the ledger recorded
; that, else 0.
(= (fnote:publish $socket $id $text)
   (case (fnote:intent-of $text)
     ((None 0)
      ((FnoteIntentV1 $key $intent)
       (if (not (== (tio:store-intent $key $intent) True)) 0
         (case (catch (ledger-client:call $socket "provider-notice-queued" ($id (system:uuid4-hex))))
           ((True (let $_ (fnote:remember-queued $id) 1))
            ($unanswered 0))))))))

; Reserve a new intent under the episode and publish whichever intent the
; ledger keeps.
(= (fnote:reserve $socket $id $episode)
   (let $text (fnote:text $episode)
     (if (== $text None) 0
       (let $key (tio:operator-key)
         (if (not (== (get-type $key) String)) 0
           (let* (($intent (JsonObject ((JsonPair "key" $key)
                                        (JsonPair "commands" (JsonArray ((JsonArray ("send" $text "plain"))))))))
                  ($encoded (json:stringify-python-with $intent ((ensure-ascii False)))))
             (case (catch (ledger-client:call $socket "provider-notice-reserve" ($id $encoded (system:uuid4-hex))))
               ((($stored 0) (fnote:publish $socket $id $stored))
                (($stored 1) (let $_ (fnote:remember-queued $id) 0))
                ($unanswered 0)))))))))

; Called once per responder cycle: how many notices this cycle published. The
; ledger is asked about summaries once a minute.
!(bind! &fnote-asked (new-state 0))
(= (fnote:notify)
   (let* (($now (system:wall-time)) ($turn (fnote:notify-of (fnote:open-episode (health:read)))))
     (if (or (== (fnote:socket) "") (< (- $now (get-state &fnote-asked)) 60)) $turn
       (let* (($_ (change-state! &fnote-asked $now)) ($records (catch (ledger-client:call (fnote:socket) "meta-prefix" ("context_failure:")))))
         (+ $turn (fnote:notify-summaries $records))))))
(= (fnote:notify-summaries $records)
   (case $records
     ((() 0)
      ((Error $_ $_) 0)
      ($some
       (let* ((($key $raw) (car-atom $some)) ($record (catch (json:parse $raw)))
              ($told (case $record (((JsonObject $_) (fnote:notify-of (fnote:summary-episode $record))) ($other 0)))))
         (+ $told (fnote:notify-summaries (cdr-atom $some))))))))
(= (fnote:notify-of $episode)
   (if (or (== $episode None) (not (fnote:due? $episode (system:wall-time)))) 0
       (let* (($id (sf:get $episode "id" JsonNull)) ($socket (fnote:socket)))
         (if (not (and (== (get-type $id) String) (not (== $socket "")))) 0
           (if (fnote:queued? $id) 0
             (case (catch (ledger-client:call $socket "provider-notice" ($id)))
               ((none (fnote:reserve $socket $id $episode))
                (($stored 0) (fnote:publish $socket $id $stored))
                (($stored 1) (let $_ (fnote:remember-queued $id) 0))
                ($unanswered 0))))))))
