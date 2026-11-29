; Delegate to the real ledger, but leave every conversation read uncertain, as
; a transport that lost its reply: the warm delta and the whole rows alike.
; Each such read appends a line to <store>/../conversation-reads.
!(import! &self ../../src/input_ledger_server.metta)
!(import! &self (library fs))
!(import! &self (library system))

(= (ucl:marker) (str:concat (system:getenv-or-default "CETTA_DB_SOURCE" "") "/../conversation-reads"))
(= (ucl:route $route)
   (case $route
     (((ServiceRouteV1 LedgerCall Write ledger-server:call) (ServiceRouteV1 LedgerCall Write ucl:call))
      ($other $other))))
(= (ucl:configuration)
   (case (db-server:configuration)
     (((ValueServiceV2 $socket $data $routes $limits $maintenance)
       (ValueServiceV2 $socket $data (map-atom $routes $route (ucl:route $route)) $limits $maintenance))
      ($other $other))))
(= (ucl:conversation-read? $verb) (or (== $verb "conversation-rows") (== $verb "conversation-delta")))
(= (ucl:call $call)
   (case $call
     (((ServiceCallV1 $configuration $peer $source (LedgerCallV1 $verb $arguments))
       (if (ucl:conversation-read? $verb)
         (let $_ (fs:append-text (ucl:marker) "x\n") (StoreRemoteUncertain "socket" "reply is not a value response"))
         (ledger-server:call $call)))
      ($other (ledger-server:call $call)))))
