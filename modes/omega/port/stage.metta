; Stages an upstream Omega tree to run on the port: the tree as authored, except
; that Omega's MeTTa calls the port's functions where it called Python.
;
;   cetta --lang petta --profile extended --import-mode ancestor-walk \
;     modes/omega/port/stage.metta UPSTREAM_TREE STAGED_TREE
;
; (py-call (m.f a ...)) becomes (py.returned (m.f a ...)), an import of a .py
; file becomes the port's module of that name, and OMEGA_DIR names the staged
; tree when it runs (boot.metta).  A function Omega calls that the port does not
; have answers with port.missing, which says its name and raises, or returns None
; where OMEGA_PORT_MISSING is "continue".
!(import! &self (library str))
!(import! &self (library list))
!(import! &self (library fs))
!(import! &self (library path))
!(import! &self (library proc))
!(import! &self (library system))
!(import! &self records/call-sites.metta)
!(import! &self records/src/channels.metta)
!(import! &self records/src/config.metta)
!(import! &self records/src/fileio.metta)
!(import! &self records/src/helper.metta)
!(import! &self records/src/logger.metta)
!(import! &self records/src/plugin.metta)
!(import! &self records/src/providers.metta)
!(import! &self records/src/utils.metta)
!(import! &self records/src/embedding_models.metta)
!(import! &self records/src/memory_export.metta)
!(import! &self records/src/rag.metta)
!(import! &self records/src/websearch.metta)
!(import! &self records/channels/delivery_queue.metta)
!(import! &self records/profile/policy.metta)
!(import! &self records/plugins/openclaw/openclaw.metta)
!(import! &self records/providers/lib_llm_ext.metta)
!(import! &self analysis/src/channels.metta)
!(import! &self analysis/src/config.metta)
!(import! &self analysis/src/fileio.metta)
!(import! &self analysis/src/helper.metta)
!(import! &self analysis/src/logger.metta)
!(import! &self analysis/src/plugin.metta)
!(import! &self analysis/src/providers.metta)
!(import! &self analysis/src/utils.metta)
!(import! &self analysis/src/embedding_models.metta)
!(import! &self analysis/src/memory_export.metta)
!(import! &self analysis/src/rag.metta)
!(import! &self analysis/lib_chromadb.metta)
!(import! &self analysis/src/websearch.metta)
!(import! &self analysis/channels/delivery_queue.metta)
!(import! &self analysis/profile/policy.metta)
!(import! &self analysis/plugins/openclaw.metta)
!(import! &self analysis/providers/lib_llm_ext.metta)

(= (stage.replace $text $old $new) (str:join $new (str:split $old $text)))
(= (stage.run! $argv)
   (let (proc:exited $code $out $err) (proc:run $argv "." inherit 600000 0)
     (if (== $code 0) ok (raise (StageFailed $argv $err)))))

; ---------------------------------------------------------------- Omega's MeTTa
; Python calls, Prolog goals, repr (PeTTa's swrite), and two places where CeTTa differs from PeTTa: argv
; answers for a known index only, a head pattern named like a function that a later
; file defines (the skill metta) becomes a call to it, and a function is called from
; its own space, so a plug-in is loaded into this one.
(= (stage.rewrites)
   (("(py-call (" "(py.returned (call.") ("(translatePredicate (" "(prolog.goal (") ("(argv " "(prolog.argv ")
    ("(repr " "(swrite ")
    ("(loadPlugin (metta $name $location))" "(loadPlugin (cons metta (cons $name (cons $location ()))))")
    ("(let $space (atom-concat & (atom-concat plugin- $name)) ())" "(let $space &self ())")))
(= (stage.rewrite $text)
   (str:join "\n" (map-atom (str:split "\n" (stage.rewrite-all $text (stage.rewrites))) $line (stage.declaration $line))))
; Omega's types are PeTTa 1.0.4's: there a parameter of type Expression is passed
; unevaluated and Atom is any type; here those are Atom and %Undefined%.
(= (stage.declaration $line)
   (if (str:starts-with $line "(: ")
       (str:join " " (map-atom (str:split " " $line) $word
                       (if (== $word "Atom") "%Undefined%" (if (== $word "Expression") "Atom" $word))))
       $line))
(= (stage.rewrite-all $text $rewrites)
   (if (== $rewrites ()) $text
     (let ($old $new) (car-atom $rewrites) (stage.rewrite-all (stage.replace $text $old $new) (cdr-atom $rewrites)))))
(= (stage.rewrite-files $paths)
   (if (== $paths ()) ok
     (let* (($path (car-atom $paths))
            ($text (stage.rewrite (fs:read-text $path)))
            ($_ (fs:write $path (if (str:ends-with $path "lib_omega.metta") $text (stage.without-python $text)))))
       (stage.rewrite-files (cdr-atom $paths)))))
; A plug-in imports its own Python file, whose port is loaded with the library.
(= (stage.without-python $text)
   (str:join "\n" (map-atom (str:split "\n" $text) $line
                    (if (if (str:starts-with $line "!(import! &self (library Omega ") (py-file? $line) False) "" $line))))

; lib_omega.metta's imports, one to a line.
(= (stage.import-line $line $out)
   (if (str:starts-with $line "!(git-import!") ""
     (let $parts (str:split "(library Omega " $line)
       (if (== (cdr-atom $parts) ()) (stage.library-import $line $out)
         (let* (($name (car-atom (str:split "))" (car-atom (cdr-atom $parts)))))
                ($module (if (str:starts-with $name "./") (str:char-slice $name 2 (str:char-length $name)) $name)))
           (if (py-file? $module) (stage.port-import (stage.last (str:split "/" $module)) $out)
             (str:join "" ("!(import! &self " $module ")"))))))))
(= (py-file? $text) (!= (str:find $text ".py") (TextNotFound ".py")))
(= (stage.last $parts) (if (== (cdr-atom $parts) ()) (car-atom $parts) (stage.last (cdr-atom $parts))))
(= (stage.port-import $file $out)
   (let $module (str:char-slice $file 0 (- (str:char-length $file) 3))
     (if (== (fs:exists (path:join $out (str:join "" ("port/" $module ".metta")))) True)
         (str:join "" ("!(import! &self port/" $module ")"))
         "")))
; A library of PeTTa, or the port's module of that name: for one written in
; Python, and for the one Omega fetches with git, (library FETCHED NAME).
(= (stage.library-import $line $out)
   (if (str:starts-with $line "!(import! &self (library ")
       (let* (($names (str:split " " (car-atom (str:split "))" (car-atom (cdr-atom (str:split "(library " $line)))))))
              ($port (stage.port-import (str:concat (stage.last $names) ".py") $out)))
         (if (!= $port "") $port (if (== (cdr-atom $names) ()) $line "")))
       $line))
(= (stage.library $text $out)
   (str:join "\n" (map-atom (str:split "\n" $text) $line (stage.import-line $line $out))))

; ---------------------------------------------------------------- the calls
; Each function Omega calls, as call.m.f: the port's function on the arguments
; as Python receives them, or port.missing.
(= (stage.called) (list:unique (collapse (match &self (OmegaCallSite $file $line py-call $function $resolves) $function))))
(= (stage.port-function $function)
   (collapse (match &self (PortStatus $file $name (Ported $function)) (stage.arities $file $name))))
(= (stage.missing) (filter-atom (stage.called) $f (== (stage.port-function $f) ())))
; The argument counts a Python signature takes: from its parameters without a
; default to all of them.
; A function outside upstream's tree has its argument count in analysis/.
(= (stage.arities $file $name)
   (let $given (collapse (match &self (PortArity $file $name $count) $count))
     (if (== $given ()) (stage.signature-arities $file $name) $given)))
(= (stage.signature-arities $file $name)
   (let* (($lists (collapse (match &self (OmegaFunction $file $name $l $s $a (Params $p) $r $d $c $x $y $g $e $k) $p)))
          ($parameters (if (== $lists ()) () (car-atom $lists)))
          ($required (filter-atom $parameters $p1 (== (car-atom (cdr-atom (cdr-atom $p1))) ""))))
     (stage.from-to (size-atom $required) (size-atom $parameters))))
(= (stage.from-to $n $m) (if (> $n $m) () (cons-atom $n (stage.from-to (+ $n 1) $m))))
(= (stage.variables $n) (list:take $n ("$a" "$b" "$c" "$d" "$e" "$f" "$g" "$h")))
(= (stage.wrapper $function $n)
   (let $variables (stage.variables $n)
     (str:join "" ("(= (call." $function (str:join "" (map-atom $variables $v (str:concat " " $v))) ") (" $function
                   (str:join "" (map-atom $variables $v2 (str:join "" (" (py.given " $v2 ")")))) "))\n"))))
(= (stage.stub $function $n)
   (str:join "" ("(= (call." $function (str:join "" (map-atom (stage.variables $n) $v (str:concat " " $v)))
                 ") (port.missing \"" $function "\"))\n")))
(= (stage.call $function)
   (let $found (stage.port-function $function)
     (if (== $found ())
         (str:join "" (map-atom (0 1 2 3 4 5) $n (stage.stub $function $n)))
         (str:join "" (map-atom (car-atom $found) $m (stage.wrapper $function $m))))))
(= (stage.calls)
   (str:join "" ("; Generated by stage.metta.\n!(import! &self (library system))\n!(import! &self (library str))\n"
                 "!(import! &self bridge)\n"
                 "(= (port.missing $name) (let $_ (system:write stderr (str:join \"\" (\"MISSING \" $name \"\\n\")))\n"
                 "   (if (== (system:getenv-or-default \"OMEGA_PORT_MISSING\" \"raise\") \"continue\") None\n"
                 "     (raise (PyExc \"NotImplementedError\" $name)))))\n"
                 (str:join "" (map-atom (stage.called) $function (stage.call $function))))))

(= (stage.modules) ("prolog" "bridge" "lib_llm" "utils" "logger" "helper" "fileio" "config" "plugin" "providers"
                      "lib_llm_ext" "channels" "policy" "embedding_models" "delivery_queue" "websearch" "rag" "lib_chromadb" "openclaw" "calls"))
(= (stage.stage $upstream $out)
   (let* (($_ (stage.run! ("cp" "-r" $upstream $out)))
          ($_ (stage.run! ("rm" "-rf" (path:join $out ".git") (path:join $out "tests") (path:join $out "Autotests"))))
          ($_ (stage.run! ("cp" "-r" "modes/omega/port/src" (path:join $out "port"))))
          ((fs:glob-matches $paths) (fs:glob (path:join $out "**/*.metta") True False))
          ($upstream-paths (filter-atom $paths $p (== (str:find $p "/port/") (TextNotFound "/port/"))))
          ($_ (stage.rewrite-files $upstream-paths))
          ($library (path:join $out "lib_omega.metta"))
          ($_ (fs:write (path:join $out "port/calls.metta") (stage.calls)))
          ($host (path:join $out "port/host.metta"))
          ($_ (fs:write $host (stage.replace (fs:read-text $host) "../../../../" (str:concat (system:cwd) "/"))))
          ($imports (str:join "" (map-atom (stage.modules) $module (str:join "" ("!(import! &self port/" $module ")\n")))))
          ($_ (fs:write $library (str:concat $imports (stage.library (fs:read-text $library) $out))))
          ($_ (fs:write (path:join $out "boot.metta") "!(import! &self lib_omega)\n!(omega)\n"))
          ($missing (stage.missing))
          ($sites (collapse (match &self (OmegaCallSite $f $l py-call $fn $r) $fn)))
          ($open (filter-atom $sites $site (is-member $site $missing))))
     (Staged $out (call-sites (- (size-atom $sites) (size-atom $open)) of (size-atom $sites)) (missing $missing))))

!(let ($upstream $out) (system:args) (println! (stage.stage $upstream $out)))
