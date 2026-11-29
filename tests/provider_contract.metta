; Shared by the provider contract checkers. Each checker audits the Lean model
; of a kernel's laws. The model's source may hold no proof escape, and every
; theorem's axioms must lie within propext, Classical.choice and Quot.sound.
; The checker reads the finite traces the model prints and replays them
; through the kernel's actual MeTTa definitions. Programs, model and compiler
; are pinned by SHA-256 before and after the replay, and the receipt states
; what was compared and its scope. Run from the repository root:
;   cetta --lang petta --profile extended --import-mode ancestor-walk \
;     tests/check_provider_NAME_contract.metta --lean LEAN --model MODEL [--output RECEIPT]
!(import! &self (library re))
!(import! &self (library str))
!(import! &self (library fs))
!(import! &self (library proc))
!(import! &self (library json))
!(import! &self (library path))
!(import! &self (library system))
!(import! &self (library crypto))
!(import! &self (library list))

; A failure removes the checker's work directory before it exits.
(= (pct:fail $why)
   (let* (($_ (pct:clean)) ($_ (system:write stderr (str:join "" ("contract check failed: " (repr $why) "\n"))))) (system:exit 1)))
(= (pct:member? $x $xs) (if (== $xs ()) False (if (== (car-atom $xs) $x) True (pct:member? $x (cdr-atom $xs)))))
(= (pct:contains? $text $part) (case (str:find $text $part) (((TextNotFound $missing) False) ($found True))))

;; ------------------------------------------------------------ the command line

(= (pct:arguments) (map-atom (system:args) $argument (if (== (get-type $argument) String) $argument (repr $argument))))
(= (pct:after $name $items)
   (if (== $items ()) none
     (if (== (car-atom $items) $name)
       (if (== (cdr-atom $items) ()) none (car-atom (cdr-atom $items)))
       (pct:after $name (cdr-atom $items)))))
(= (pct:option $name) (pct:after $name (pct:arguments)))
(= (pct:required $name) (let $value (pct:option $name) (if (== $value none) (pct:fail (missing-option $name)) $value)))
; The repository is the working directory, which must hold this file.
(= (pct:root)
   (let $root (system:getcwd)
     (if (fs:exists (path:join $root "tests/provider_contract.metta")) $root (pct:fail run-from-the-repository-root))))

;; ------------------------------------------------------------ pins

(= (pct:digest $path)
   (case (fs:sha256-file $path) (((fs:hashed-v1 $hex $info) $hex) ($unreadable (pct:fail (PctUnreadableV1 $path))))))
; (JsonPair name sha256) for each repository file NAME.
(= (pct:pins $root $names) (map-atom $names $name (let* (($path (path:join $root $name)) ($hex (pct:digest $path))) (JsonPair $name $hex))))
(= (pct:external $lean $model) ((JsonPair "lean" (pct:digest $lean)) (JsonPair "model" (pct:digest $model))))
; The pins taken before the replay must hold after it.
(= (pct:unchanged $root $names $lean $model $pins $external)
   (let* (($now (pct:pins $root $names)) ($outside (pct:external $lean $model)))
     (if (and (== $now $pins) (== $outside $external)) True (pct:fail program-model-or-compiler-changed-during-the-replay))))

;; ------------------------------------------------------------ the model

!(bind! &pct-escape (new-state (re:compile "\\b(sorry|axiom|unsafe|native_decide)\\b|#eval!")))
!(bind! &pct-theorem (new-state (re:compile "(?m)^theorem (\\w+)")))
!(bind! &pct-axioms (new-state (re:compile "depends on axioms: \\[([^\\]]*)\\]")))
!(bind! &pct-free (new-state (re:compile "does not depend on any axioms")))
; Group GROUP of every match FIND-ALL reported in TEXT.
(= (pct:groups $matches $text $group)
   (case $matches
     (((re:matches $list) (pct:group-list $list $text $group))
      ($none-found ()))))
(= (pct:group-list LNil $text $group) ())
(= (pct:group-list (LCons $match $rest) $text $group)
   (let* (($first (re:group-text $match $text $group)) ($others (pct:group-list $rest $text $group))) (cons-atom $first $others)))
(= (pct:allowed-axioms $entry)
   (let* (($parts (str:split "," $entry))
          ($names (map-atom $parts $part (str:trim $part)))
          ($given (filter-atom $names $name (not (== $name ""))))
          ($bad (filter-atom $given $axiom (not (pct:member? $axiom ("propext" "Classical.choice" "Quot.sound"))))))
     (if (== $bad ()) True (pct:fail (PctAxiomV1 $entry)))))
; The checker's private work directory: the compiler's input and the replay's
; stores. It is made once, and removed when the checker ends.
!(bind! &pct-work (new-state none))
(= (pct:work)
   (let $known (get-state &pct-work)
     (if (not (== $known none)) $known
       (let* (($base (system:getenv-or-default "TMPDIR" "/tmp"))
              ($pid (repr (system:pid))) ($nonce (crypto:random-hex 8))
              ($name (str:join "" ("native-provider-contract-" $pid "-" $nonce)))
              ($directory (path:join $base $name))
              ($made (fs:make-directories $directory 448))
              ($_ (change-state! &pct-work $directory)))
         $directory))))
(= (pct:clean)
   (let $known (get-state &pct-work)
     (if (== $known none) True
       (let* (($path (system:getenv-or-default "PATH" "/usr/bin:/bin")) ($env (("PATH" $path)))
              ($_ (proc:run ("rm" "-rf" "--" $known) "/" $env 30000 4096)))
         (change-state! &pct-work none)))))
; Stores for the replay, under the work directory.
(= (pct:stores) (let* (($work (pct:work)) ($stores (path:join $work "stores")) ($_ (fs:make-directories $stores 448))) $stores))
(= (pct:lean-run $lean $arguments $directory)
   (let* (($path (system:getenv-or-default "PATH" "/usr/bin:/bin"))
          ($home (system:getenv-or-default "HOME" "/"))
          ($env (("PATH" $path) ("HOME" $home) ("LEAN_NUM_THREADS" "1")))
          ($argv (cons-atom $lean $arguments)))
     (proc:run $argv $directory $env 120000 16777216)))
(= (pct:lean-version $lean)
   (let* (($directory (system:getcwd)) ($ran (pct:lean-run $lean ("--version") $directory)))
     (case $ran (((proc:exited 0 $out $err) (str:trim $out)) ($failed (pct:fail (PctLeanVersionV1 $failed)))))))
; The model compiled with an axiom audit of each theorem in NAMESPACE:
; (PctModelV1 output declarations).
(= (pct:audit-model $lean $model $namespace $file-name)
   (let* (($source (fs:read-text $model))
          ($names (pct:groups (re:find-all (get-state &pct-theorem) $source) $source 1))
          ($_ (if (== $names ()) (pct:fail no-declarations-to-audit) True)))
     (pct:audit-names $lean $source $namespace $file-name $names ())))
; The same for exactly the declarations NAMES, compiled with FLAGS (for
; example "-DwarningAsError=true").
(= (pct:audit-declarations $lean $model $namespace $file-name $names $flags)
   (let $source (fs:read-text $model) (pct:audit-names $lean $source $namespace $file-name $names $flags)))
(= (pct:occurrences $text $part) (- (size-atom (str:split $part $text)) 1))
(= (pct:audit-names $lean $source $namespace $file-name $names $flags)
   (let* (($escape (re:find (get-state &pct-escape) $source))
          ($_ (if (== $escape re:no-match) True (pct:fail model-contains-an-unaudited-proof-escape)))
          ($lines (map-atom $names $name (str:join "" ("#print axioms " $namespace "." $name))))
          ($audits (str:join "\n" $lines))
          ($directory (pct:work))
          ($path (path:join $directory $file-name))
          ($text (str:join "" ($source "\n" $audits "\n")))
          ($_ (fs:write $path $text))
          ($arguments (list:append (cons-atom "-j1" $flags) ($path)))
          ($ran (pct:lean-run $lean $arguments $directory)))
     (case $ran
       (((proc:exited 0 $out $err)
         (let* (($_ (if (or (pct:contains? $out "warning:") (pct:contains? $out "error:")) (pct:fail (PctLeanV1 $out)) True))
                ($_ (map-atom $names $name (pct:audited-once $out $namespace $name)))
                ($axioms (pct:groups (re:find-all (get-state &pct-axioms) $out) $out 1))
                ($free (pct:groups (re:find-all (get-state &pct-free) $out) $out 0))
                ($audited (+ (size-atom $axioms) (size-atom $free)))
                ($_ (if (== $audited (size-atom $names)) True (pct:fail (PctIncompleteAuditV1 $audited (size-atom $names)))))
                ($_ (map-atom $axioms $entry (pct:allowed-axioms $entry))))
           (PctModelV1 $out (size-atom $names))))
        ($failed (pct:fail (PctLeanV1 $failed)))))))
; Each declaration's audit appears exactly once.
(= (pct:audited-once $out $namespace $name)
   (let* (($head (str:join "" ("'" $namespace "." $name "' "))) ($count (pct:occurrences $out $head)))
     (if (== $count 1) True (pct:fail (PctDeclarationAuditV1 $name $count)))))
; The one line of OUTPUT beginning with PREFIX.
(= (pct:line $out $prefix)
   (let $lines (filter-atom (str:split "\n" $out) $line (str:starts-with $line $prefix))
     (if (== (size-atom $lines) 1) (car-atom $lines) (pct:fail (PctTraceV1 $prefix (size-atom $lines))))))
; Its words after PREFIX.
(= (pct:trace $out $prefix)
   (let* (($line (pct:line $out $prefix)) ($size (str:byte-length $line)) ($start (str:byte-length $prefix))
          ($rest (str:byte-slice $line $start $size)))
     (str:split-whitespace $rest)))

; Every line of OUTPUT beginning with PREFIX, in order.
(= (pct:lines $out $prefix) (filter-atom (str:split "\n" $out) $line (str:starts-with $line $prefix)))

;; ------------------------------------------------------------ the receipt

(= (pct:strings $items) (JsonArray $items))
; The receipt, printed and, with --output, written; the work directory goes.
(= (pct:receipt $object)
   (let* (($text (json:stringify-python-with $object ((indent 2))))
          ($output (pct:option "--output"))
          ($_ (if (== $output none) True (fs:write $output (str:concat $text "\n"))))
          ($_ (pct:clean)))
     (system:write stdout (str:concat $text "\n"))))
