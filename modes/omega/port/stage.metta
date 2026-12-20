; Stages an upstream Omega tree to run on the port: the tree as authored, except
; that Omega's MeTTa calls the port's functions where it called Python.
;
;   cetta --lang petta --profile extended --import-mode ancestor-walk \
;     modes/omega/port/stage.metta UPSTREAM_TREE STAGED_TREE [godelclaw]
;
; The staged tree uses the port's modules where they are.  With godelclaw, Omega runs as
; an agent's mode (src/godelclaw.metta), and STAGED_TREE is modes/omega/staged.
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
; Python calls, Prolog goals, repr (PeTTa's swrite), and the places where CeTTa differs from
; PeTTa: argv answers for a known index only, a head pattern named like a function that a
; later file defines (the skill metta) becomes a call to it, a function is called from its
; own space, so a plug-in is loaded into this one and a workflow's functions are lent to it
; until the workflow is unloaded (workflow.load), and the second part of a raised error is
; the word raise, so a pair that starts with it is quoted.
(= (stage.rewrites)
   (("(py-call (" "(py.returned (call.") ("(translatePredicate (" "(prolog.goal (") ("(prolog.goal (sleep " "(prolog.goal (prolog.sleep ") ("(argv " "(prolog.argv ")
    ; The port already supplies these predicates. Keep CeTTa's importer
    ; from replacing them with host operations of the same name.
    ("(import_prolog_function " "(omega.import_prolog_function ")
    ("(import_prolog_functions_from_file " "(omega.import_prolog_functions_from_file ")
    ("(repr " "(swrite ")
    ("(loadPlugin (metta $name $location))" "(loadPlugin (cons metta (cons $name (cons $location ()))))")
    ("(let $space (atom-concat & (atom-concat plugin- $name)) ())" "(let $space &self ())")
    ("(append (get-state &error) (($msg $cmd)))" "(append (get-state &error) ((quote ($msg $cmd))))")
    ("(import! &workflow_skills $path)" "(workflow.load $path)")
    ("(remove-all-atoms &workflow_skills)" "(progn (workflow.unload) (remove-all-atoms &workflow_skills))")))
(= (stage.rewrite $text)
   (str:join "\n" (map-atom (str:split "\n" (stage.rewrite-all (stage.joined-calls $text) (stage.rewrites))) $line (stage.declaration $line))))
; A function that upstream names on the line after py-call comes onto its line.
(= (stage.joined-calls $text)
   (let $parts (str:split "(py-call (" $text)
     (str:join "(py-call (" (cons-atom (car-atom $parts) (map-atom (cdr-atom $parts) $part (str:trim-chars " \n\t" left $part))))))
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
     (if (== (fs:exists (str:join "" ("modes/omega/port/src/" $module ".metta"))) True)
         (str:join "" ("!(import! &self " (stage.modules-from $out) $module ")"))
         "")))
; The port's modules from the staged tree's root: beside it in the repository, or by path.
(= (stage.modules-from $out)
   (if (str:starts-with $out "/") (str:concat (system:cwd) "/modes/omega/port/src/") "../port/src/"))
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
(= (stage.calls $out)
   (str:join "" ("; Generated by stage.metta.\n!(import! &self (library system))\n!(import! &self (library str))\n"
                 "!(import! &self " (if (str:starts-with $out "/") "" "../") (stage.modules-from $out) "bridge)\n"
                 "(= (port.missing $name) (let $_ (system:write stderr (str:join \"\" (\"MISSING \" $name \"\\n\")))\n"
                 "   (if (== (system:getenv-or-default \"OMEGA_PORT_MISSING\" \"raise\") \"continue\") None\n"
                 "     (raise (PyExc \"NotImplementedError\" $name)))))\n"
                 (str:join "" (map-atom (stage.called) $function (stage.call $function))))))

; ---------------------------------------------------------------- as an agent's mode
; What the core does through the agent instead: (file text new-text occurrences).  Another
; count than that is an upstream this list was not made for.
(= (stage.host-edits)
   (("src/loop.metta" "(sleep (sleepInterval))" "(godelclaw.boundary (sleepInterval))" 1)
    ("src/loop.metta" "(last_chars $result (maxFeedback))" "(last_chars (godelclaw.noted $result) (maxFeedback))" 1)
    ("src/loop.metta" "(collapse (eval $s))" "(collapse (let $own-call (godelclaw.command $s) (eval $own-call)))" 1)
    ("src/memory.metta" "(= (getHistory)" "(= (upstream.getHistory)" 1)
    ("src/memory.metta" "(= (remember $str)" "(= (upstream.remember $str)" 1)
    ("src/memory.metta" "(= (query $str)" "(= (upstream.query $str)" 1)
    ("src/memory.metta" "(= (episodes $time)" "(= (upstream.episodes $time)" 1)
    ("src/memory.metta" "(appendToHistory ((" "(appendToHistory $response ((" 4)
    ("src/skills.metta" "(= (websearch $msg)" "(= (upstream.websearch $msg)" 1)
    ("src/log.metta" "(= (log $type $module $msg)" "(= (upstream.log $type $module $msg)" 1)
    ("config/logging.conf" "\nlevel=INFO\n" "\nlevel=WARNING\n" 1)
    ("config/config.yaml" "\ncommchannel: irc\n" "\ncommchannel: godelclaw\n" 1)
    ("config/config.yaml" "showStartupVersion: true" "showStartupVersion: false" 1)
    ("config/config.yaml" "securityPolicyPath: \"./repos/Omega/profile/policy.yaml\"" "securityPolicyPath: \"\"" 1)))
(= (stage.apply-edits $edits $out)
   (if (== $edits ()) ok
     (let* ((($file $old $new $count) (car-atom $edits))
            ($path (path:join $out $file)) ($parts (str:split $old (fs:read-text $path)))
            ($_ (if (== (- (size-atom $parts) 1) $count) ok (raise (StageEditMismatch $file $old))))
            ($_ (fs:write $path (str:join $new $parts))) ($rest (cdr-atom $edits)))
       (stage.apply-edits $rest $out))))
; Functions that the agent's own code defines too, with their argument counts.
(= (stage.shared-names)
   (("append-file" 2) ("atomic_list_concat" 1) ("atomic_list_concat" 2) ("configure" 2) ("exists-file" 1) ("get_time" 0) ("get_time_as_string" 0)
    ("last_chars" 2) ("newline" 0) ("read-file" 1) ("sleep" 1) ("string-replace" 3) ("string-safe" 1) ("string_concat" 2) ("string_length" 1)
    ("swrite" 1) ("take" 2) ("write-file" 2)))
(= (stage.renamed $text $names)
   (if (== $names ()) $text
     (let* (($name (car-atom (car-atom $names))) ($rest (cdr-atom $names))
            ($called (stage.replace $text (str:join "" ("(" $name " ")) (str:join "" ("(omega." $name " "))))
            ($alone (stage.replace $called (str:join "" ("(" $name ")")) (str:join "" ("(omega." $name ")")))))
       (stage.renamed $alone $rest))))
(= (stage.rename-files $paths)
   (if (== $paths ()) ok
     (let* (($path (car-atom $paths)) ($rest (cdr-atom $paths))
            ($_ (if (fs:exists $path) (fs:write $path (stage.renamed (fs:read-text $path) (stage.shared-names))) ok)))
       (stage.rename-files $rest))))
; On its own, Omega has every function under upstream's name as well.
(= (stage.aliases)
   (str:join "" (list:append (map-atom (stage.shared-names) $entry (let ($name $count) $entry (stage.alias $name (str:concat "omega." $name) $count)))
                             ((stage.alias "shell" "prolog.shell" 1)))))
(= (stage.alias $name $own $count)
   (let $arguments (str:join "" (map-atom (stage.variables $count) $v (str:concat " " $v)))
     (str:join "" ("(= (" $name $arguments ") (" $own $arguments "))\n"))))
(= (stage.as-mode $out)
   (let* (($_ (stage.apply-edits (stage.host-edits) $out))
          ($_ (fs:write (path:join $out "config/plugins.yaml") (stage.mode-plugins))))
     (stage.run! (list:append ("rm" "-rf") (map-atom ("memory" "plugins" "profile/policy.yaml" "run.metta" "README.md") $file (path:join $out $file))))))
(= (stage.mode-plugins)
   (str:join "" ("# Generated by stage.metta: the agent's channel and model, then Omega's own providers.\n"
                 (stage.mode-plugin "godelclaw" "config")
                 (str:join "" (map-atom ("openaiapi" "openrouter" "asione" "omega_openai") $name (stage.mode-plugin $name "providers"))))))
(= (stage.mode-plugin $name $folder)
   (str:join "" ("- {name: " $name ", loader: python, location: \"{REPO}/" $folder "\"}\n")))

(= (stage.modules) ("prolog" "bridge" "lib_llm" "utils" "logger" "helper" "fileio" "config" "plugin" "providers"
                      "lib_llm_ext" "channels" "policy" "embedding_models" "delivery_queue" "websearch" "rag" "lib_chromadb" "openclaw"
                      "auth" "omega_openai" "openrouter" "asione" "openaiapi"))
; The channels of an Omega on its own; an agent's is the agent's.
(= (stage.channels) ("irc" "telegram" "slack" "mattermost" "wschat" "mockchannel" "mockprovider"))
(= (stage.stage $upstream $out $profile)
   (let* (($_ (fs:make-directories (path:dirname $out) 493))
          ($_ (stage.run! ("cp" "-r" $upstream $out)))
          ($_ (stage.run! ("rm" "-rf" (path:join $out ".git") (path:join $out "tests") (path:join $out "Autotests"))))
          ((fs:glob-matches $paths) (fs:glob (path:join $out "**/*.metta") True False))
          ($_ (stage.rewrite-files $paths))
          ($mode (== $profile "godelclaw"))
          ($_ (if $mode (stage.as-mode $out) ok))
          ($_ (stage.rename-files $paths))
          ($_ (fs:make-directories (path:join $out "port") 493))
          ($_ (fs:write (path:join $out "port/calls.metta") (str:concat (stage.calls $out) (if $mode "" (stage.aliases)))))
          ($modules (list:append (stage.modules) (if $mode ("godelclaw") (cons-atom "workflow" (stage.channels)))))
          ($from (stage.modules-from $out))
          ($imports (str:join "" (map-atom $modules $module (str:join "" ("!(import! &self " $from $module ")\n")))))
          ($library (path:join $out "lib_omega.metta"))
          ($_ (fs:write $library (str:join "" ($imports "!(import! &self port/calls)\n" (stage.library (fs:read-text $library) $out)))))
          ($_ (if $mode ok (fs:write (path:join $out "boot.metta") "!(import! &self lib_omega)\n!(omega)\n")))
          ; what runs in a process of its own, where its module looks for it
          ($_ (if $mode ok (map-atom ("knowledge" "channel" "proxy") $program
                             (fs:write (path:join $out (str:join "" ("port/" $program ".metta"))) (str:join "" ("!(import! &self " $from $program ")\n"))))))
          ($missing (stage.missing))
          ($sites (collapse (match &self (OmegaCallSite $f $l py-call $fn $r) $fn)))
          ($open (filter-atom $sites $site (is-alpha-member $site $missing))))
     (Staged $out (call-sites (- (size-atom $sites) (size-atom $open)) of (size-atom $sites)) (missing $missing))))

!(case (system:args)
   ((($upstream $out) (println! (stage.stage $upstream $out "")))
    (($upstream2 $out2 $profile) (println! (stage.stage $upstream2 $out2 (str:concat $profile ""))))))
