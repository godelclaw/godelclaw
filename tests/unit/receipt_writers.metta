; Two native writer processes at once, on one receipt file and one public
; worklog: every receipt line arrives whole and once, each writer's lines keep
; its own order (the order the file witnessed, not the launch order), and the
; worklog's lock serializes the notes: their sequence numbers run 1..2N with
; none repeated, and the state ends at 2N.
!(import! &self ../native_test_support.metta)
!(import! &self (library list))

(= (rw:root) (nt:required-env "TEST_REPOSITORY"))
(= (rw:home) (nt:required-env "HOME"))
(= (rw:engine) (path:join (nt:required-env "NATIVE_TEST_CORE") "cetta"))
(= (rw:n) 25)
(= (rw:dir) (path:join (rw:home) "writers"))
(= (rw:pick $pairs $key $default)
   (if (== $pairs ()) $default
     (case (car-atom $pairs)
       (((JsonPair $name $found) (if (== $name $key) $found (rw:pick (cdr-atom $pairs) $key $default)))
        ($odd (rw:pick (cdr-atom $pairs) $key $default))))))
(= (rw:get $object $key $default)
   (case $object (((JsonObject $pairs) (rw:pick $pairs $key $default)) ($other $default))))
(= (rw:lines $path)
   (if (not (fs:exists $path)) () (filter-atom (str:split "\n" (fs:read-text $path)) $line (not (== $line "")))))

; A writer: tests/fixtures/receipt_writer.metta with its placeholders filled.
(= (rw:fill $text $mark $value) (str:join $value (str:split $mark $text)))
(= (rw:program $k)
   (let* (($template (fs:read-text (path:join (rw:root) "tests/fixtures/receipt_writer.metta")))
          ($a (rw:fill $template "{root}" (rw:root)))
          ($b (rw:fill $a "{work}" (path:join (rw:dir) "work")))
          ($c (rw:fill $b "{n}" (repr (rw:n)))))
     (rw:fill $c "{k}" (repr $k))))
(= (rw:env)
   (list:append (nt:environment (path:join (rw:dir) "home"))
     (("TMPDIR" (rw:dir)) ("TZ" "Europe/Paris") ("METTACLAW_ENGINE" "cetta") ("METTACLAW_ACTIVE_ENGINE" "cetta")
      ("METTACLAW_SKIP_INITIALIZE" "1") ("METTACLAW_OBSERVED_STRATEGY" "0") ("METTACLAW_PUBLIC_TOOL_RECEIPTS" "0")
      ("METTACLAW_EFFECT_RECEIPT_PATH" (path:join (rw:dir) "receipts.jsonl"))
      ("METTACLAW_PUBLIC_WORK_DIR" (path:join (rw:dir) "work")))))
(= (rw:spawn $k)
   (let* (($source (path:join (rw:dir) (str:concat "writer-" (str:concat (repr $k) ".metta"))))
          ($_ (fs:write $source (rw:program $k))))
     (proc:spawn ((rw:engine) "--lang" "petta" "--import-mode" "ancestor-walk" $source)
                 ((cwd (rw:root)) (env (rw:env)) (lifetime owner)))))
(= (rw:done $handle)
   (case (proc:await $handle)
     (((proc:result (proc:exited 0) $how $out $err $capture)
       (if (or (nt:contains $out "(Rounds true)") (nt:contains $out "(Rounds True)")) True
         (let $_ (println! (RW_WRITER_SAID $out $err)) False)))
      ($other (let $_ (println! (RW_WRITER_FAILED $other)) False)))))
; Both writers, started together; True once both ended well.
(= (rw:write)
   (let* (($_ (nt:exit-ok (proc:run ("mkdir" "-p" (path:join (rw:dir) "home") (path:join (rw:dir) "work")) (rw:home)
                                    (nt:environment (rw:home)) 30000 65536)))
          ($_ (fs:write (path:join (rw:dir) "work/state.json") "{\"enabled\": true, \"seq\": 0, \"epoch\": 7}"))
          ($one (rw:spawn 1)) ($two (rw:spawn 2)))
     (and (rw:done $one) (rw:done $two))))
!(bind! &rw-wrote (new-state unknown))
(= (rw:wrote) (let $seen (get-state &rw-wrote) (if (== $seen unknown) (let* (($w (rw:write)) ($_ (change-state! &rw-wrote $w))) $w) $seen)))

(= (rw:receipts) (map-atom (rw:lines (path:join (rw:dir) "receipts.jsonl")) $line (json:parse-python $line)))
(= (rw:occurrences) (map-atom (rw:receipts) $r (rw:get $r "occurrence" "")))
(= (rw:upto $i $n) (if (> $i $n) () (cons-atom $i (rw:upto (+ $i 1) $n))))
(= (rw:expected $k) (map-atom (rw:upto 1 (rw:n)) $i (str:concat (str:concat "occ-" (repr $k)) (str:concat "-" (repr $i)))))
(= (rw:mine $k) (filter-atom (rw:occurrences) $o (str:starts-with $o (str:concat "occ-" (str:concat (repr $k) "-")))))
(= (rw:seqs) (map-atom (rw:lines (path:join (rw:dir) "work/notes.jsonl")) $line (rw:get (json:parse-python $line) "seq" 0)))

!(nt:require both-writers-finish (rw:wrote))
!(nt:require every-receipt-arrives-whole-and-once
   (and (== (size-atom (rw:receipts)) (* 2 (rw:n)))
        (== (list:sort (rw:occurrences)) (list:sort (list:append (rw:expected 1) (rw:expected 2))))))
!(nt:require each-writer-keeps-its-own-order (and (== (rw:mine 1) (rw:expected 1)) (== (rw:mine 2) (rw:expected 2))))
!(nt:require the-worklog-lock-numbers-notes-1-to-2n
   (and (== (rw:seqs) (rw:upto 1 (* 2 (rw:n))))
        (== (rw:get (json:parse-python (fs:read-text (path:join (rw:dir) "work/state.json"))) "seq" 0) (* 2 (rw:n)))))

!(let $_ (nt:all-ran 4) (println! UNIT_RECEIPT_WRITERS_OK))
