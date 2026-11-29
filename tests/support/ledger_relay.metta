; The relay of tests/fixtures/dropping_unix_relay.c for the input ledger
; units, built once per unit home. (lrl:relay NAME UPSTREAM RELEASED DROPS)
; starts one at HOME/NAME.sock: DROPS "1" loses the reply to the first ledger
; call after the server committed and holds that client until its release
; file exists, made at once when RELEASED; DROPS "0" only counts connections.
; (lrl:end RELAY) stops it and answers the lines it logged; (lrl:marking NAME
; UPSTREAM MARK) loses nothing and logs "marked" for each request with MARK.
!(import! &self ../native_test_support.metta)
!(import! &self (library io))
!(import! &self (library list))

(= (lrl:home) (nt:required-env "HOME"))
(= (lrl:root) (nt:required-env "TEST_REPOSITORY"))
(= (lrl:pause $ms) (let (io:pending $id) (io:submit (timer:after $ms)) (io:wait $id 30000)))
(= (lrl:lines $path)
   (if (fs:exists $path) (filter-atom (str:split "\n" (fs:read-text $path)) $line (not (== $line ""))) ()))
(= (lrl:stop $label $seen) (let $_ (println! (LRL_STEP_FAILED $label $seen)) (system:exit 1)))
!(bind! &lrl-binary (new-state none))
(= (lrl:binary)
   (case (get-state &lrl-binary)
     ((none
       (let* (($binary (path:join (lrl:home) "dropping-relay")) ($root (lrl:root)) ($env (nt:environment (lrl:home)))
              ($source (path:join $root "tests/fixtures/dropping_unix_relay.c"))
              ($built (proc:run ("cc" "-std=c11" "-O2" "-Wall" "-Wextra" "-Werror" $source "-o" $binary) $root $env 60000 65536)))
         (case $built
           (((proc:exited 0 $out $err) (let $_ (change-state! &lrl-binary $binary) $binary))
            ($failed (lrl:stop relay-build $failed))))))
      ($binary $binary))))
(= (lrl:wait-path $path $handle $left)
   (if (fs:exists $path) True
     (if (or (<= $left 0) (not (== (proc:status $handle) proc:pending))) False
       (let $_ (lrl:pause 10) (lrl:wait-path $path $handle (- $left 1))))))
(= (lrl:relay $name $upstream $released $drops) (lrl:relay-with $name $upstream $released $drops ()))
; A relay that loses nothing and logs "marked" for each request containing MARK.
(= (lrl:marking $name $upstream $mark) (lrl:relay-with $name $upstream True "0" ($mark)))
(= (lrl:relay-with $name $upstream $released $drops $mark)
   (let* (($home (lrl:home)) ($binary (lrl:binary))
          ($listen (path:join $home (str:concat $name ".sock")))
          ($events (path:join $home (str:concat $name ".events")))
          ($release (path:join $home (str:concat $name ".release")))
          ($_ (if $released (fs:write $release "") True))
          ($env (nt:environment $home))
          ($options ((cwd $home) (env $env) (lifetime owner)))
          ($argv (list:append ($binary $listen $upstream $events $release "120" $drops) $mark))
          ($handle (proc:spawn $argv $options)))
     (if (lrl:wait-path $listen $handle 500) (LrlRelayV1 $handle $listen $events $release) (lrl:stop relay-not-listening $name))))
(= (lrl:socket (LrlRelayV1 $handle $listen $events $release)) $listen)
(= (lrl:events (LrlRelayV1 $handle $listen $events $release)) $events)
(= (lrl:release (LrlRelayV1 $handle $listen $events $release)) $release)
(= (lrl:end (LrlRelayV1 $handle $listen $events $release))
   (let* (($_ (proc:cancel $handle)) ($_ (proc:wait $handle 5000))) (lrl:lines $events)))
(= (lrl:has-line? $path $line) (not (== (filter-atom (lrl:lines $path) $seen (== $seen $line)) ())))
(= (lrl:wait-line $path $line $left)
   (if (lrl:has-line? $path $line) True
     (if (<= $left 0) False (let $_ (lrl:pause 10) (lrl:wait-line $path $line (- $left 1))))))
; The events of a relay that lost one reply and let its retry through.
(= (lrl:lost-once) ("connection" "dropped" "connection"))
