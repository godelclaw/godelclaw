; The activity worker controller: its options from the command line, then
; its loop until the service answers what it cannot accept. A configuration,
; transport or journal fault exits 78 and names its class and reason code,
; never a path or a value.
!(import! &self ./activity_worker_cetta.metta)
(= (actw:arguments) (map-atom (system:args) $argument (if (== (get-type $argument) String) $argument (repr $argument))))
(= (actw:attention $why)
   (let $_ (system:write stderr (str:join "" ("activity-worker: configuration, transport or journal requires attention (" (repr $why) ")\n")))
     (system:exit 78)))
!(let $options (actw:options (actw:arguments))
   (case $options
     (((AwRefusedV1 $why) (actw:attention $why))
      ($valid
        (if (is-alpha-member "--check" (actw:arguments))
          (system:write stdout "activity-worker: configuration valid; no task acquired\n")
          (let $controller (actw:controller $options)
            (case $controller
              (((AwRefusedV1 $refused) (actw:attention $refused))
               ($ready (actw:attention (actw:loop $ready)))))))))))
