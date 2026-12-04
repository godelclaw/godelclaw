; What the Omega port's scenario units share.  An oracle file holds what
; upstream's Python answered, per scenario, in a scratch Omega tree: {root}
; stands for the tree, (Cps n ...) for a text of those code points, (Float
; "repr") for a float, (Dict ((k v) ...)) for a dict.  Each scenario runs in a
; process of its own, whose OMEGA_DIR and working directory are its tree.
!(import! &self native_test_support.metta)
!(import! &self (library str))
!(import! &self (library list))
!(import! &self (library float))
!(import! &self (library fs))
!(import! &self (library path))
!(import! &self (library proc))
!(import! &self (library system))
!(import! &self ../modes/omega/port/src/py.metta)
!(import! &self ../modes/omega/port/src/logging.metta)

; ---------------------------------------------------------------- oracle values
(= (ops:headed? $x $head)
   (if (== (get-metatype $x) Expression) (if (== $x ()) False (== (car-atom $x) $head)) False))
(= (ops:text $x) (if (ops:headed? $x Cps) (str:from-python-codepoints (cdr-atom $x)) $x))
(= (ops:value $x $root)
   (if (!= (get-metatype $x) Expression) (if (== (get-type $x) String) (ops:subst $x $root) $x)
     (if (ops:headed? $x Cps) (ops:subst $x $root)
       (if (ops:headed? $x Float) (float:parse (car-atom (cdr-atom $x)))
         (if (ops:headed? $x Dict)
             (Dict (map-atom (car-atom (cdr-atom $x)) $pair
                     (let ($k $v) $pair ((ops:value $k $root) (ops:value $v $root)))))
             (map-atom $x $element (ops:value $element $root)))))))
(= (ops:subst $text $root) (str:join $root (str:split "{root}" (ops:text $text))))
(= (ops:texts $texts $root) (map-atom $texts $text (ops:subst $text $root)))
; A call's answer, and the oracle's, as (Value v) or (Raises class message).
(= (ops:answer $got)
   (if (py.raised? $got) (Raises (py.exc-class $got) (py.exc-text $got)) (Value $got)))
(= (ops:expected $want $root)
   (case $want
     (((Value $v) (Value (ops:value $v $root)))
      ((Raises $class $message) (Raises $class (ops:subst $message $root))))))

; ---------------------------------------------------------------- log lines
(= (ops:start-capture)
   (let* (($_ (logging.drop (Captured $a $b $c))) ($_ (logging.drop (Capture $d))))
     (add-atom &omega-logging (Capture 0))))
(= (ops:lines) (let (Capture $n) (logging.one (Capture $c) (Capture 0)) (ops:lines-from 0 $n)))
(= (ops:lines-from $i $n)
   (if (>= $i $n) ()
     (let* (($texts (collapse (match &omega-logging (Captured $i $s $text) $text)))
            ($lines (str:split "\n" (car-atom $texts))))
       (list:append (filter-atom $lines $line (!= $line "")) (ops:lines-from (+ $i 1) $n)))))

; ---------------------------------------------------------------- scenarios
; A file's text, or "->target" for a symbolic link.
(= (ops:write-files $root $files)
   (if (== $files ()) ok
     (let* ((($rel $content) (car-atom $files))
            ($path (path:join $root (ops:text $rel)))
            ($text (ops:text $content))
            ($_ (fs:make-directories (path:dirname $path) 493))
            ($_ (if (str:starts-with $text "->")
                    (let (proc:exited 0 $out $err)
                         (proc:run ("ln" "-s" (str:char-slice $text 2 (str:char-length $text)) $path) "." inherit 10000 0)
                      ok)
                    (let (fs:encoded $bytes) (fs:os-encode $text) (fs:write $path $bytes)))))
       (ops:write-files $root (cdr-atom $files)))))
; The scenario run by the child file, with SCENARIO its id: ok, or what it printed.
(= (ops:run $child $id $files $env)
   (let* (($root (path:join (system:getenv-or-default "OMEGA_DIR" "") (str:concat "s-" $id)))
          ($_ (fs:make-directories $root 493))
          ($_ (ops:write-files $root $files))
          ($overrides (cons-atom ("OMEGA_DIR" $root)
                        (cons-atom ("SCENARIO" $id) (map-atom $env $pair (let ($k $v) $pair ((ops:text $k) (ops:text $v)))))))
          ($run (proc:run ((system:executable) "--lang" "petta" "--profile" "extended" "--import-mode" "ancestor-walk"
                           "--quiet" (path:join (system:cwd) $child))
                          $root (inherit $overrides) 120000 0)))
     (let (proc:exited $code $out $err) $run
       (if (py.contains $out "(Scenario ok)") ok (scenario $id $code $out $err)))))
(= (ops:scenario-id) (system:getenv-or-default "SCENARIO" ""))
; ok when there are COUNT verdicts and each is ok: a check that answered
; nothing is a missing verdict.
(= (ops:verdict $verdicts $count)
   (let $bad (filter-atom $verdicts $v (!= $v ok))
     (if (== $bad ()) (if (== (size-atom $verdicts) $count) ok (answered (size-atom $verdicts) of $count))
       $bad)))
(= (ops:all-ok $verdicts $count)
   (let $verdict (ops:verdict $verdicts $count)
     (if (== $verdict ok) True (let $_ (println! $verdict) False))))
