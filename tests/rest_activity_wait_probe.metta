; Without input, idle polls leave bare rest parked until a due heartbeat.
!(import! &self (library lib_import))
!(import! &self ./src/utils)
!(import! &self ./src/weak_process_core)
!(import! &self ./src/open_assemblage)
!(import! &self ./src/loop_policy)
; This probe loads no channel. Its wakes stand for ones that hand back the
; whole bank (the operator's, mail or a job); allowance wakes have their own
; probe through the full turn.
(= (channel:full-wake?) True)
(= (channel:wake-allowance) 10)
!(import! &self ./src/loop)
(= (assertEqual $a $b) (assert (== $a $b)))
!(add-atom &self (= (sleepInterval) 1))

(= (wait-probe:beat $state $now)
   (applyHeartbeat $state $now (heartbeatDue $state $now)))

(= (wait-probe:check-due $state $bank $now)
   (let* (($beat (wait-probe:beat $state $now))
          ($_ (assertEqual (loop-budget $beat) (fuel:refuel $bank 50)))
          ($_ (assertEqual (coordinate-get-or banked-loops 0 $beat) 0))
          ($_ (assertEqual (coordinate-get-or rest-await-input 0 $beat) 0))
          ($_ (assertEqual (loop-last-heartbeat $beat) $now))
          ($_ (assertEqual (loop-sleep $beat) 1))
          ($_ (assertEqual (loop-resting $beat) 0)))
     (assertEqual (wait-probe:beat $beat $now) $beat)))

!(let* (($_ (working:rest-cancel))
         ($start (coordinate loops 43
          (coordinate sleep-interval 1
            (coordinate active-policy godelclaw
              (coordinate banked-loops 0
                (coordinate rest-await-input 1
                  (coordinate rest-request 1 coordinates-empty)))))))
         ($parked (applyRestBanking $start))
         ($_ (assertEqual (loop-budget $parked) 0))
         ($_ (assertEqual (loop-sleep $parked) (policy-idle-wait godelclaw)))
         ($_ (assertEqual (coordinate-get-or banked-loops 0 $parked) 43))
         ($_ (assertEqual (loop-resting $parked) 1))
         ($_ (assertEqual (restoreAfterWait $parked 1) $parked))
         ($interval (heartbeatInterval))
         ($_ (assertEqual (wait-probe:beat $parked (- $interval 1)) $parked))
         ($_ (assertEqual (policy-next-autonomous-ready godelclaw 0 1 (loop-resting $parked)) 0))
         ($woken (restoreAfterWait $parked 0))
         ($_ (assertEqual (loop-budget $woken) 43))
         ($_ (assertEqual (coordinate-get-or banked-loops 0 $woken) 0))
         ($_ (assertEqual (coordinate-get-or rest-await-input 0 $woken) 0))
         ($_ (assertEqual (loop-resting $woken) 0))
         ($_ (assertEqual (loop-sleep $woken) 1))
         ($raced (applyObservedWake $parked True))
         ($_ (assertEqual (loop-budget $raced) 43))
         ($_ (assertEqual (coordinate-get-or rest-await-input 0 $raced) 0))
         ($empty (coordinate-set banked-loops 0 $parked))
         ($_ (assertEqual (loop-resting $empty) 1))
         ($_ (assertEqual (loop-budget (restoreAfterWait $empty 1)) 0))
         ($_ (if (> $interval 0)
                 (progn (wait-probe:check-due $empty 0 $interval)
                        (wait-probe:check-due $parked 43 $interval))
                 (assertEqual (wait-probe:beat $parked 86400) $parked)))
         ($timed (coordinate-set rest-await-input 0 $parked))
         ($_ (assertEqual (loop-budget (restoreAfterWait $timed 1)) 43)))
   (println! REST_ACTIVITY_WAIT_OK))
