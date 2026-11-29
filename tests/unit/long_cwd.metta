; An engine started in a working directory longer than PATH_MAX, entered one
; short step at a time, reports that directory in full through system:getcwd
; and system:cwd, with only native libraries imported, and writes nothing in it.
!(import! &self ../native_test_support.metta)
!(import! &self (library list))

(= (lc:home) (nt:required-env "HOME"))
(= (lc:engine) (path:join (nt:required-env "NATIVE_TEST_CORE") "cetta"))
(= (lc:upto $i $n) (if (> $i $n) () (cons-atom $i (lc:upto (+ $i 1) $n))))
(= (lc:part $n) (str:concat (str:concat "level-" (if (< $n 10) (str:concat "0" (repr $n)) (repr $n)))
                            "-xxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxx"))
(= (lc:parts) (map-atom (lc:upto 0 59) $n (lc:part $n)))
(= (lc:root) (path:join (lc:home) "deep"))
(= (lc:expected) (str:concat (lc:root) (str:concat "/" (str:join "/" (lc:parts)))))
(= (lc:program)
   (let $source (path:join (lc:home) "cwd.metta")
     (let $_ (fs:write $source (str:join "\n"
               ("!(import! &self (library system))" "!(import! &self (library json))"
                "!(println! (Wire (json:stringify-python-with (JsonArray ((system:getcwd) (system:cwd))) ((ensure-ascii True)))))"
                "")))
       $source)))
; Make the tree, enter it step by step (cd -P: one relative chdir per step,
; as a logical cd would give up at PATH_MAX), start the engine there; then
; count what is in the deepest directory.
(= (lc:script)
   "root=$1; engine=$2; program=$3; shift 3; mkdir -p \"$root\" && cd \"$root\" || exit 9
for part in \"$@\"; do mkdir \"$part\" && cd -P \"$part\" || exit 8; done
\"$engine\" --lang petta --import-mode ancestor-walk \"$program\"
code=$?
printf 'ENTRIES %s\\n' \"$(ls -A | wc -l | tr -d ' ')\"
exit $code")
!(bind! &lc-ran (new-state unknown))
(= (lc:ran)
   (let $seen (get-state &lc-ran)
     (if (not (== $seen unknown)) $seen
       (let* (($run (proc:run (list:append ("/bin/sh" "-c" (lc:script) "lc" (lc:root) (lc:engine) (lc:program)) (lc:parts))
                              (lc:home) (nt:environment (lc:home)) 60000 1048576))
              ($out (case $run (((proc:exited 0 $o $e) $o) ($other (let $_ (println! (LC_RUN_FAILED $other)) "")))))
              ($_ (change-state! &lc-ran $out)))
         $out))))
(= (lc:wire $e) (str:concat "[\\\"" (str:concat $e (str:concat "\\\", \\\"" (str:concat $e "\\\"]")))))

!(nt:require the-directory-is-longer-than-path-max (> (str:byte-length (lc:expected)) 4096))
!(nt:require getcwd-and-cwd-report-the-whole-directory (nt:contains (lc:ran) (lc:wire (lc:expected))))
!(nt:require the-engine-writes-nothing-where-it-starts (nt:contains (lc:ran) "ENTRIES 0"))
!(nt:require the-tree-is-removable
   (let $_ (nt:exit-ok (proc:run ("rm" "-rf" (lc:root)) (lc:home) (nt:environment (lc:home)) 60000 65536))
     (not (fs:exists (lc:root)))))

!(let $_ (nt:all-ran 4) (println! UNIT_LONG_CWD_OK))
