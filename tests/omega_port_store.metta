; What the Omega port's units on a live memory share: a space service of the unit's
; own with an empty store, and deterministic embeddings, a unit vector from a text's
; SHA-256, as in the oracles.
!(import! &self ./omega_port_support.metta)
!(import! &self ../src/semantic_memory_cetta.metta)
!(import! &self (library lib_tensor))
!(import! &self (library io))

(= (opm:wait-file $path $left)
   (if (fs:exists $path) True
     (if (<= $left 0) False
       (let* (((io:pending $timer) (io:submit (timer:after 20))) ($_ (io:wait $timer 1000))) (opm:wait-file $path (- $left 1))))))
; A socket's path has a length limit a gate's directories may pass.
(= (opm:socket) (str:concat "/tmp/opm-" (str:concat (str:byte-slice (system:uuid4-hex) 0 12) ".sock")))
(= (opm:serve $home $socket $dimensions)
   (let* (($data (path:join $home "data")) ($_ (fs:make-directories $data 448))
          ($server (proc:spawn ((path:join (nt:required-env "NATIVE_TEST_CORE") "cetta-space-service") "--socket" $socket "--data" $data)
                               ((max-bytes 65536) (lifetime owner))))
          ($_ (nt:require space-service-ready (opm:wait-file $socket 200)))
          ($_ (fs:write (nt:required-env "METTACLAW_MEMORY_BACKEND_CONFIG")
                (str:join "" ("{\"mode\":\"native\",\"name\":\"omega-port\",\"socket\":\"" $socket "\"}"))))
          ($description (str:join "" ("{\"embedding_output_dim\":" (str:number->string $dimensions) "}")))
          ($seeded (case (space:open $socket "omega-port" native)
                     (((reply $id ok $space) (hm:commit $socket $space ((add (MemoryProfile "unit-profile" $description)))))
                      ($refused $refused)))))
     (nt:require store-seeded (== (car-atom (cdr-atom (cdr-atom $seeded))) ok))))

(= (opm:numbers $text $count)
   (let* (($hex (py.sha256-hex $text))
          ($values (map-atom (list:range 0 $count) $i (- (opm:byte (str:char-slice $hex (* 2 $i) (+ 2 (* 2 $i)))) 127.5)))
          ($norm (sqrt-math (foldl-atom $values 0.0 $sum $value (+ $sum (* $value $value))))))
     (map-atom $values $value2 (/ $value2 $norm))))
(= (opm:byte $hex) (+ (* 16 (opm:digit (str:char-slice $hex 0 1))) (opm:digit (str:char-slice $hex 1 2))))
(= (opm:digit $digit) (str:find-index $digit "0123456789abcdef"))
