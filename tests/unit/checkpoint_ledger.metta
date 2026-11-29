; The native checkpoint transport (src/checkpoint_ledger_cetta.metta), each
; client a process of its own (tests/fixtures/checkpoint_guest.metta) with the
; ledger socket its case names. A missing checkpoint is distinct from an empty
; one and from an unreachable ledger; one occurrence replays, a collision on
; its id is refused, and a new occurrence of an equal payload applies; a large
; text of any characters survives a restart; a write the server refuses keeps
; the checkpoint and the server; a stalled peer cannot refresh the deadline.
!(import! &self ../task_context_fixture.metta)
!(import! &self (library list))

(= (ckl:guest $case $socket $text)
   (let* (($root (nt:required-env "TEST_REPOSITORY"))
          ($argv ((path:join (nt:required-env "NATIVE_TEST_CORE") "cetta") "--value-bytes" "268435456" "--lang" "petta"
                  "--import-mode" "ancestor-walk" (path:join $root "tests/fixtures/checkpoint_guest.metta")))
          ($env (list:append (nt:environment (nt:required-env "HOME"))
                  (("METTACLAW_INPUT_LEDGER_SOCKET" $socket) ("CHECKPOINT_CASE" $case) ("CHECKPOINT_TEXT" $text)))))
     (case (proc:run $argv $root $env 120000 16777216)
       (((proc:exited 0 $out $err)
         (let $lines (filter-atom (str:split "\n" $out) $line (str:starts-with $line "("))
           (if (tcf:has-text $out "CHECKPOINT_GUEST_DONE") (car-atom $lines)
             (let $_ (println! (CKL_GUEST_UNFINISHED $case $out $err)) unfinished))))
        ($failed (let $_ (println! (CKL_GUEST_FAILED $case $failed)) failed))))))
(= (ckl:here $case) (ckl:guest $case (tcf:socket) ""))
(= (ckl:committed $id) (tcf:call "committed" (($id))))
(= (ckl:file $name) (path:join (nt:required-env "HOME") $name))
; True once PATH exists, waiting up to LEFT times 20 ms on the process SERVER.
(= (ckl:wait-file $server $path $left)
   (if (fs:exists $path) True
     (if (<= $left 0) False (let $_ (proc:wait $server 20) (ckl:wait-file $server $path (- $left 1))))))
(= (ckl:shell $script) (proc:run ("/bin/sh" "-c" $script) (nt:required-env "HOME") (nt:environment (nt:required-env "HOME")) 60000 65536))

!(let* (($_ (tcf:start "missing"))
        ($missing (ckl:here "read"))
        ($_ (ckl:here "write-empty"))
        ($empty (ckl:here "read"))
        ($absent (ckl:guest "failed-read" (ckl:file "missing.sock") ""))
        ($unset (ckl:guest "failed-read" "" "")))
   (nt:require missing-is-distinct-from-empty-and-unavailable
     (and (and (== $missing "(READ (0))") (== $empty "(READ (1 \"\"))"))
          (and (== $absent "(FAILED true)") (== $unset "(FAILED true)")))))

!(let* (($_ (tcf:start "occurrences"))
        ($answers (ckl:here "occurrences"))
        ($committed (map-atom ("one" "two") $id (ckl:committed $id))))
   (nt:require one-occurrence-replays-a-collision-is-refused-and-a-new-one-applies
     (and (== $answers "(OCCURRENCES true true true (1 \"B\") true (1 \"B\") true (1 \"A\"))")
          (== $committed (True True)))))

!(let* (($_ (tcf:start "full")))
   (nt:require full-writes-allocate-distinct-occurrences-for-equal-payloads
     (== (ckl:here "full-writes") "(FULL true true true (1 \"A\"))")))

; Two MiB of a NUL, CJK, a carriage return and a line feed, again and again.
!(let* (($text (ckl:file "payload"))
        ($_ (ckl:shell (str:join "" ("printf 'λ\\000雪\\r\\n' > " $text "; for i in 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18;"
                                     " do cat " $text " " $text " > " $text ".2 && mv " $text ".2 " $text "; done; printf END >> " $text))))
        ($size (fs:size $text))
        ($_ (tcf:start "large"))
        ($wrote (ckl:guest "write-text" (tcf:socket) $text))
        ($_ (tcf:start "large"))
        ($after-restart (ckl:guest "same-text" (tcf:socket) $text)))
   (nt:require large-text-of-any-characters-survives-a-restart
     (and (== $size 2097155) (and (== $wrote "(WROTE true true)") (== $after-restart "(SAME true)")))))

!(let* (($text (ckl:file "too-large"))
        ($_ (ckl:shell (str:join "" ("head -c 131072 /dev/zero | tr '\\000' x > " $text))))
        ($_ (tcf:start-sized "refusing" 65536))
        ($answers (ckl:guest "refused" (tcf:socket) $text))
        ($refused-committed (ckl:committed "refused")))
   (nt:require a-refused-write-keeps-the-checkpoint-and-the-server
     (and (== $answers "(REFUSED true true (1 \"before\") true (1 \"after\"))") (not (== $refused-committed True)))))

; A peer that accepts and never answers: the call fails at its deadline, and
; no retry opens a second connection.
!(let* (($peer (ckl:file "stalled-peer"))
        ($built (proc:run ("cc" "-std=c11" "-O2" "-Wall" "-Wextra" "-Werror"
                           (path:join (nt:required-env "TEST_REPOSITORY") "tests/fixtures/stalled_unix_peer.c") "-o" $peer)
                          (nt:required-env "TEST_REPOSITORY") (nt:environment (nt:required-env "HOME")) 60000 65536))
        ($socket (ckl:file "stalled.sock")) ($count (ckl:file "connections"))
        ($server (proc:spawn ($peer $socket $count "10")
                   ((cwd (nt:required-env "HOME")) (env (nt:environment (nt:required-env "HOME"))) (max-bytes 65536) (lifetime owner))))
        ($ready (ckl:wait-file $server $socket 250))
        ($failed (ckl:guest "stalled" $socket ""))
        ($connections (if (fs:exists $count) (filter-atom (str:split "\n" (fs:read-text $count)) $line (== $line "connection")) ()))
        ($_ (proc:cancel $server)) ($_ (proc:wait $server 5000)))
   (nt:require a-stalled-peer-cannot-refresh-the-deadline-on-retry
     (and (and (case $built (((proc:exited 0 $out $err) True) ($other False))) $ready)
          (and (== $failed "(FAILED true)") (== (size-atom $connections) 1)))))

!(let* (($_ (tcf:stop)) ($_ (nt:all-ran 6))) (println! UNIT_CHECKPOINT_LEDGER_OK))
