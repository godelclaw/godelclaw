; The ledger's server (src/input_ledger_server.metta), counting the candidate
; reads it serves: each DbCandidateNextV1 a client sends, whether answered as
; a next or a step, appends one line to CANDIDATE_COUNT_FILE. The server's own
; verbs read the store directly and are not counted.
!(import! &self ../../src/input_ledger_server.metta)
!(import! &self (library fs))
!(import! &self (library system))

(= (counting:tick) (fs:append-text (system:getenv-or-default "CANDIDATE_COUNT_FILE" "") "x\n"))
!(match &self (= (db-server:next $call) $body) (add-atom &self (= (counting:next $call) $body)))
!(match &self (= (db-server:next $call) $body) (remove-atom &self (= (db-server:next $call) $body)))
(= (db-server:next $call) (let $_ (counting:tick) (counting:next $call)))
!(match &self (= (db-server:step $call) $body) (add-atom &self (= (counting:step $call) $body)))
!(match &self (= (db-server:step $call) $body) (remove-atom &self (= (db-server:step $call) $body)))
(= (db-server:step $call) (let $_ (counting:tick) (counting:step $call)))
