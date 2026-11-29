; A process of the LLM call ledger's callers for tests/unit/llm_ledger_records.metta,
; with the ledger at METTACLAW_INPUT_LEDGER_SOCKET. LLM_GUEST names what it does:
;   claim  admits a call and claims it for the activity LLM_ACTIVITY in the lane
;          LLM_LANE (purpose coding), prints (CLAIMED <answer>), and holds the
;          claim until its input closes: a claimant that exited would have its
;          call recovered.
;   fail   records the failure of the call LLM_TICKET (HTTP 429, sent) with its
;          cooldown until LLM_UNTIL, under the request id LLM_REQUEST, and
;          prints (FAILED <answer>).
!(import! &self ../../src/native_lifetime_cetta.metta)
!(import! &self (library system))
!(import! &self (library str))
!(import! &self (library json))

(= (llg:env $name) (system:getenv-or-default $name ""))
(= (llg:claim)
   (let* (($ticket (str:concat "claim-" (system:uuid4-hex)))
          ($activity (llg:env "LLM_ACTIVITY")) ($lane (llg:env "LLM_LANE"))
          ($admitted (lp:admit $ticket "anthropic" 10 "" (system:wall-time)))
          ($metadata (json:parse (str:join "" ("{\"id\":\"" $ticket "\",\"epoch\":\"e\",\"guard\":null,\"cap\":1024,\"activity\":\""
                                               $activity "\",\"lane\":\"" $lane "\",\"purpose\":\"coding\",\"sent\":false}"))))
          ($claimed (nl:claim $metadata (system:wall-time)))
          ($_ (println! (CLAIMED $claimed)))
          ($_ (system:read-line)))
     held))
(= (llg:fail)
   (let* (($ticket (llg:env "LLM_TICKET")) ($until (str:string->number (llg:env "LLM_UNTIL"))) ($request (llg:env "LLM_REQUEST"))
          ($answer (ledger-client:call (lp:socket) "llm-fail"
                     ($ticket none "godelclaw" none "{\"http_status\":429,\"sent\":true}" $until "failed" none 0 "turn" 1100.0 $request))))
     (FAILED $answer)))

!(let $mode (llg:env "LLM_GUEST")
   (if (== $mode "claim") (llg:claim) (if (== $mode "fail") (println! (llg:fail)) (println! (UNKNOWN_MODE $mode)))))
!(println! LLM_GUEST_DONE)
