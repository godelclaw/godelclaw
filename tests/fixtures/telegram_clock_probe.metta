!(import! &self ../native_test_support.metta)
!(import! &self ../../channels/telegram_clock.metta)
!(import! &self ./telegram_clock_cases.metta)

(= (tcp:zone-index $zone)
   (case $zone (("UTC" 0) ("Europe/Berlin" 1) ("America/New_York" 2) ("Asia/Kolkata" 3))))
(: tcp:compare (-> Atom String String %Undefined%))
(= (tcp:compare $source $label $expected)
   (let $observed (collapse (eval $source))
     (if (== $observed ($expected)) matched (ClockMismatch $label $expected $observed))))
(: tcp:refuses (-> Atom Bool))
(= (tcp:refuses $term)
   (case (collapse (catch (eval $term)))
     ((((Error $name $reason)) True) ($other False))))

(= (tcp:fixed $zone)
   (let* (($index (tcp:zone-index $zone))
          ($answers (collapse (match &self (ClockCase $label $source $expected)
                               (tcp:compare $source $label (index-atom $expected $index)))))
          ($differences (filter-atom $answers $answer (!= $answer matched)))
          ($_ (if (== $differences ()) () (println! (TELEGRAM_CLOCK_DIFFERENCES $zone $differences))))
          ($_ (nt:require every-fixed-case-matches
                (and (== (size-atom $answers) 138) (== $differences ())))))
     (println! (TELEGRAM_CLOCK_FIXED $zone (size-atom $answers)))))

(= (tcp:padding)
   (let* (($_ (nt:require pad-rejects-invalid-text-and-nonfinite-numbers
                (and (and (tcp:refuses (tg-clock:pad20 "x")) (tcp:refuses (tg-clock:pad20 "1.5")))
                     (and (tcp:refuses (tg-clock:pad20 (/ 0.0 0.0)))
                          (tcp:refuses (tg-clock:pad20 (* 1e308 10)))))))
          ($_ (nt:require pad-reads-decimal-text
                (== (tg-clock:pad20 "12") "00000000000000000012")))
          ($_ (nt:require pad-keeps-signed-unicode-decimal-and-whitespace
                (== (tg-clock:pad20 " -١_٢ ") "-0000000000000000012")))
          ($_ (nt:require pad-rejects-misplaced-underscores-and-control-whitespace
                (and (tcp:refuses (tg-clock:pad20 "1__2"))
                     (tcp:refuses (tg-clock:pad20 (str:from-codepoints (28 49 50)))))))
          ($_ (nt:require pad-coerces-booleans-to-their-integer-values
                (== ((tg-clock:pad20 True) (tg-clock:pad20 False))
                    ("00000000000000000001" "00000000000000000000")))))
     (println! TELEGRAM_CLOCK_PADDING)))

; Compare each live stamp with the surrounding host-clock readings.
(= (tcp:contains-stamp? $stamp $first $last)
   (if (> $first $last) False
     (if (== $stamp (system:format-time "%Y-%m-%dT%H:%M:%S%z" $first "local")) True
       (tcp:contains-stamp? $stamp (+ $first 1) $last))))
(= (tcp:live)
   (let* (($before (system:wall-time)) ($now (tg-clock:now)) ($iso (tg-clock:now-iso))
          ($sleep (tg-clock:sleep 0.25)) ($later (tg-clock:now)) ($after (system:wall-time))
          ($_ (nt:require live-time-is-fractional-and-within-the-host-readings
                (and (nt:contains (repr $now) ".")
                     (and (<= $before (+ $now 0.001)) (<= $later (+ $after 0.001))))))
          ($_ (nt:require the-timer-waits-for-the-requested-interval
                (and (== $sleep ()) (>= (- $later $now) 0.249))))
          ($_ (nt:require iso-stamp-uses-the-live-local-clock
                (tcp:contains-stamp? $iso (- (math:floor $before) 1) (+ (math:floor $later) 1)))))
     (println! TELEGRAM_CLOCK_LIVE)))

(= (tcp:client)
   (let* (($root (nt:required-env "TEST_REPOSITORY"))
          ($client (path:join $root "channels/telegram.metta"))
          ($_ (import! &self (library lib_import)))
          ($_ (import! &self $client))
          ($_ (nt:require telegram-exports-native-clock-and-key-format
                (== ((tg:clock "1790000000") (tg:clock "") (tg:pad20 -5))
                    ("2026-09-21 14:13:20" "" "-0000000000000000005"))))
          ($_ (nt:require telegram-exports-the-native-rest-notice
                (str:starts-with (tg:rest-notice-text 61) "💤 resting — wakes in 1m01s (at "))))
     (println! TELEGRAM_CLOCK_CLIENT)))

!(let* (($zone (nt:required-env "TZ"))
        ($_ (tcp:fixed $zone))
        ($_ (if (== $zone "UTC") (tcp:padding) ()))
        ($_ (if (or (== $zone "UTC") (== $zone "Asia/Kolkata")) (tcp:live) ()))
        ($_ (if (== $zone "UTC") (tcp:client) ()))
        ($_ (nt:all-ran (case $zone (("UTC" 11) ("Asia/Kolkata" 4) ($other 1))))))
   (println! TELEGRAM_CLOCK_PROBE_OK))
