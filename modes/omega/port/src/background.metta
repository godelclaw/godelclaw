; Python threads as processes.  Upstream's channel modules each start a thread that runs a
; blocking loop, while Omega's own thread takes what it received and gives it the replies.
; Here such a module runs in a process of its own, as upstream wrote it: wherever it waits
; (background.until) it also answers the main program's calls, which is where Python's
; threads would switch.  Its variables need no locks, and a call sees them between two waits.
!(import! &self (library str))
!(import! &self (library io))
!(import! &self (library host_io))
!(import! &self (library proc))
!(import! &self (library system))
!(import! &self (library fs))
!(import! &self (library path))
!(import! &self py.metta)
!(import! &self pyclass.metta)
!(import! &self omega.metta)
!(import! &self config.metta)

; ---------------------------------------------------------------- in the main program
; A channel whose class runs in a process of its own.
!(py.class! "BackgroundChannel" "CommChannel")
!(py.method! "BackgroundChannel" "start" background.start)
!(py.method! "BackgroundChannel" "stop" background.stop)
!(py.method! "BackgroundChannel" "receive" background.receive)
!(py.method! "BackgroundChannel" "send" background.send)
(= (background.channel $class) (PyObject "BackgroundChannel" $class))
(= (background.start (PyObject $channel $class))
   (let $process (background.open $class) (if (py.raised? $process) $process (background.invoke $class "start" ()))))
(= (background.stop (PyObject $channel $class)) (background.invoke $class "stop" ()))
(= (background.receive (PyObject $channel $class)) (background.invoke $class "receive" ()))
(= (background.send (PyObject $channel $class) $message) (background.invoke $class "send" ($message)))

; The processes, one for a class: ((class (Process job connection input)) ...).
!(bind! &background-processes (new-state ()))
(= (background.others $class) (filter-atom (get-state &background-processes) $entry (!= (car-atom $entry) $class)))
(= (background.process $class)
   (let $found (filter-atom (get-state &background-processes) $entry (== (car-atom $entry) $class))
     (if (== $found ()) None (car-atom (cdr-atom (car-atom $found))))))
(= (background.open $class)
   (let* (($path (str:join "" ("/tmp/omega-" (system:uuid4-hex) ".sock")))
          ($listener (host:listen $path 1))
          ($program (path:join (omega.root) "port/channel.metta"))
          ($argv (list:append ((system:executable) "--lang" "petta" "--profile" "extended" "--import-mode" "ancestor-walk" "--quiet"
                               $program $class $path) (get-state &config-command-line)))
          ($job (proc:spawn $argv ((env inherit) (lifetime owner) (stdout inherit) (stderr inherit))))
          ($connection (background.accept $listener $job))
          ($_ (host:close $listener))
          ($_ (fs:remove $path)))
     (if (py.raised? $connection) $connection
       (let* (($input (buffer:new 268435456 bytes)) ($others (background.others $class))
              ($_ (change-state! &background-processes (cons-atom ($class (Process $job $connection $input)) $others))))
         None))))
(= (background.accept $listener $job)
   (case (host:accept $listener)
     (((HostAccepted $connection $peer) $connection)
      (HostPending
        (if (== (proc:poll $job) proc:pending)
            (let $_ (host:wait (($listener read)) 100) (background.accept $listener $job))
            (py.raise "RuntimeError" "the channel's process ended before it was ready")))
      ($refused (py.raise "RuntimeError" (repr $refused))))))

; A call is a line [method, [argument, ...]], its answer [value] or [class, text].
(= (background.invoke $class $method $arguments)
   (case (background.process $class)
     ((None None)
      ((Process $job $connection $input)
       (let $written (background.write $connection (str:concat (py.json-dumps ($method $arguments)) "\n") 0)
         (if $written (background.answer $class (background.line $connection $input)) (background.ended $class)))))))
(= (background.write $connection $text $offset)
   (case (host:write $connection $text $offset)
     (((HostWritten $count)
       (if (>= (+ $offset $count) (str:byte-length $text)) True (background.write $connection $text (+ $offset $count))))
      (HostPending (let $_ (host:wait (($connection write)) 1000) (background.write $connection $text $offset)))
      ($closed False))))
(= (background.line $connection $input)
   (case (buffer:line $input)
     (((HostLine $line) $line)
      ($incomplete
        (case (host:read $connection 65536)
          (((HostBytes $bytes) (let $_ (buffer:append $input $bytes) (background.line $connection $input)))
           (HostPending (let $_ (host:wait (($connection read)) 1000) (background.line $connection $input)))
           ($closed None)))))))
(= (background.answer $class $line)
   (if (== $line None) (background.ended $class)
     (let $answer (py.json-loads $line)
       (if (== (cdr-atom $answer) ()) (car-atom $answer) (py.raise (car-atom $answer) (car-atom (cdr-atom $answer)))))))
; A module whose process has ended receives nothing more.
(= (background.ended $class) (let* (($others (background.others $class)) ($_ (change-state! &background-processes $others))) ""))

; ---------------------------------------------------------------- in the module's process
; &background: (Background connection call object), the call being the request that waits for
; the next one, or None in a program that nothing calls.
!(bind! &background (new-state None))
!(bind! &background-thread (new-state None))

; Wait until the request ID has an answer, or for at most MS milliseconds: (io:ready ids) or
; (io:idle), as io:wait-ready.
(= (background.until $id $ms) (background.until-time $id (+ (system:monotonic-ns) (* 1000000 $ms))))
(= (background.until-time $id $deadline)
   (let* (($state (get-state &background))
          ($left (background.left $deadline)))
     (if (== $state None) (io:wait-ready $id $left)
       (let (Background $connection $call $object) $state
         ; Engines up to 51b8dd54 do not see the answer to one of several requests while an
         ; answer outside them waits to be read, as the thread's own does during a call.
         (if (!= (io:wait-ready $id 0) (io:idle)) (io:ready ($id))
           (case (io:wait-ready (io:ids $id $call) (min $left 100))
             (((io:ready $ids)
               (if (py.in $id $ids) (io:ready ($id))
                 (let $_ (background.serve) (background.until-time $id $deadline))))
              ($idle (if (== $left 0) $idle (background.until-time $id $deadline))))))))))
(= (background.left $deadline)
   (let $left (- $deadline (system:monotonic-ns)) (if (> $left 0) (+ 1 (py.int (/ $left 1000000))) 0)))
; time.sleep(seconds).
(= (background.sleep $seconds)
   (let* (((io:pending $timer) (io:submit (timer:after (py.int (* 1000 $seconds)))))
          ($_ (background.until $timer (+ 1000 (py.int (* 1000 $seconds)))))
          ($_ (io:poll $timer)))
     None))

; threading.Thread(target=function).start(): the process runs it once the call that started it
; has been answered.
(= (background.thread! $function) (let $_ (change-state! &background-thread $function) None))

; The module's process: it answers calls on an object of CLASS until the main program ends.
(= (background.main $class $path)
   (let* (((io:pending $opening) (io:submit (tcp:connect (str:concat "unix://" $path) 5000 268435456 lines)))
          ((io:event $_ (tcp:connected $connection)) (io:wait $opening 10000))
          ($name (str:concat $class ""))
          ($_ (background.expect $connection (PyObject $name ()))))
     (background.run)))
(= (background.expect $connection $object)
   (let* (((io:pending $call) (io:submit (tcp:receive $connection)))) (change-state! &background (Background $connection $call $object))))
(= (background.run)
   (let* (($thread (get-state &background-thread))
          ($_ (if (== $thread None) (background.next-call)
                (let* (($_ (change-state! &background-thread None)) ($run (cons-atom $thread ()))) (reduce $run)))))
     (background.run)))
(= (background.next-call)
   (let* (((Background $connection $call $object) (get-state &background)))
     (case (io:wait-ready $call 3600000) (((io:ready $ids) (background.serve)) ($idle None)))))
(= (background.serve)
   (let* (((Background $connection $call $object) (get-state &background)))
     (case (io:poll $call)
       (((io:event $id (tcp:received $c $line))
         (let* (($_ (background.expect $connection $object))
                (($method $arguments) (py.json-loads $line))
                ($value (py.invoke $object $method $arguments))
                ($answer (if (py.raised? $value) ((py.exc-class $value) (py.exc-text $value)) ($value)))
                ((io:pending $sending) (io:submit (tcp:send $connection (str:concat (py.json-dumps $answer) "\n")))))
           (io:wait $sending 60000)))
        ($ended (system:exit 0))))))
