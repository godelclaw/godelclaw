; Argument kinds of the agent's commands, checked by the dispatcher before a
; command runs (src/command_dispatch_hooks.metta) and by the check dry run.
; The arity table declares each command's arguments by position,
;   (CommandArgumentsV1 "name" ((ArgV1 "argument" KIND [description]) ...)),
; and a component declares its own commands the same way beside their
; CommandSpec. A kind is the set of values the command's own reader accepts,
; so a value the command can use is never refused; a literal it cannot use is
; refused with one message naming the command, the argument and the value.
; An expression argument is computed when the command runs and a variable has
; no value yet: neither is judged here, and nothing here evaluates an argument.
!(import! &self (library str))
!(import! &self (library re))
!(import! &self ./src/effect_receipt_values_cetta.metta)
!(import! &self ./src/command_arity.metta)

; strtoll's whole number, with the C locale's spaces on either side, as the
; file natives read a count (fs_byte_limit).
!(bind! &cargs-whole (new-state CargsUnloadedV1))
(= (cargs:whole-pattern)
   (let $cached (get-state &cargs-whole)
     (if (!= $cached CargsUnloadedV1) $cached
       (let $compiled (re:compile "^[ \\t\\n\\x{0b}\\f\\r]*[+-]?[0-9]+[ \\t\\n\\x{0b}\\f\\r]*$")
         (progn (change-state! &cargs-whole $compiled) $compiled)))))

(= (cargs:number? $value)
   (if (== (get-metatype $value) Grounded) (== (get-type $value) Number) False))
(= (cargs:deferred? $value)
   (let $meta (get-metatype $value)
     (if (== $meta Expression) True (== $meta Variable))))
; The text the implementations make of a value: format-args, as
; turn:argument-number and claw-text:decode-safe build it.
(= (cargs:spelling $value) (format-args "{}" (cons-atom $value ())))

; Each kind mirrors one reader:
;   text            anything but a literal number (native and str: text)
;   list            a parenthesized list (hierarchy children and sources)
;   number          a number (arithmetic on the value itself)
;   quoted-number   a number, or quoted text str:string->number reads
;                   (shell-io:number)
;   count           a number, or text the file natives read as a whole
;                   number (fs_byte_limit)
;   spelled-number  anything whose spelling str:string->number reads
;                   (turn:argument-number)
;   python-int      what rest's int() reads (erv:int after erv:cross)
;   parsed-number   a number, or quoted text the reader parses as a number
;                   (am:number)
;   (OrLiteralV1 literal kind)  that literal, or the kind
;   any             not checked
(= (cargs:accepts? $kind $value)
   (if (cargs:deferred? $value) True
     (case $kind
       ((any True)
        (text (not (cargs:number? $value)))
        (list False)
        (number (cargs:number? $value))
        (quoted-number
          (if (cargs:number? $value) True
            (if (== (get-type $value) String)
              (cargs:number? (catch (str:string->number $value))) False)))
        (count
          (if (cargs:number? $value) True
            (if (or (== (get-type $value) String) (== (get-metatype $value) Symbol))
              (re:is-match (cargs:whole-pattern) (cargs:spelling $value)) False)))
        (spelled-number
          (let $spelled (cargs:spelling $value)
            (cargs:number? (catch (str:string->number $spelled)))))
        (python-int
          (let $crossed (erv:cross $value)
            (cargs:number? (catch (erv:int $crossed)))))
        (parsed-number
          (if (cargs:number? $value) True
            (if (== (get-type $value) String)
              (cargs:number? (catch (parse $value))) False)))
        ((OrLiteralV1 $literal $inner)
          (if (== $value $literal) True (cargs:accepts? $inner $value)))
        ($unknown True)))))

(= (cargs:kind-description $kind)
   (case $kind
     ((text "text in quotes")
      (list "a list in parentheses, like (\"id\")")
      (count "a whole number")
      (python-int "a whole number")
      ((OrLiteralV1 $literal $inner)
        (let* (($wanted (cargs:kind-description $inner)) ($shown (repr $literal)))
          (str:join "" ($wanted " or " $shown))))
      ($numeric "a number"))))
(= (cargs:numeric? $kind)
   (case $kind
     ((any False) (text False) (list False)
      ((OrLiteralV1 $literal $inner) (cargs:numeric? $inner))
      ($numeric True))))

(= (cargs:spec-name $spec)
   (case $spec
     (((ArgV1 $name1 $kind1) $name1)
      ((ArgV1 $name2 $kind2 $wanted2) $name2)
      ($other "argument"))))
(= (cargs:spec-kind $spec)
   (case $spec
     (((ArgV1 $name3 $kind3) $kind3)
      ((ArgV1 $name4 $kind4 $wanted4) $kind4)
      ($other any))))
(= (cargs:spec-description $spec)
   (case $spec
     (((ArgV1 $name5 $kind5) (cargs:kind-description $kind5))
      ((ArgV1 $name6 $kind6 $wanted6) $wanted6)
      ($other "another value"))))

; A quoted number given where the reader takes only a bare one, or a bare
; word after bare-word text: unquoted text split into several arguments.
(= (cargs:hint $kind $value $bare)
   (if (cargs:numeric? $kind)
     (if (== (get-type $value) String)
       (let $trimmed (str:trim $value)
         (if (cargs:number? (catch (str:string->number $trimmed)))
           " (write the number without quotes)" ""))
       (if (if $bare (== (get-metatype $value) Symbol) False)
         " (if it belongs to the text before it, quote the whole text as one string)" ""))
     ""))
(= (cargs:bare-text? $kind $value)
   (if (== $kind text) (== (get-metatype $value) Symbol) False))
(= (cargs:shown $value)
   (let $text (repr $value)
     (if (> (str:char-length $text) 60) (str:concat (str:char-slice $text 0 60) "…") $text)))
(= (cargs:problem-text $command $spec $value $bare)
   (let* (($name (cargs:spec-name $spec))
          ($wanted (cargs:spec-description $spec))
          ($shown (cargs:shown $value))
          ($hint (cargs:hint (cargs:spec-kind $spec) $value $bare)))
     (str:join "" ($command ": the " $name " must be " $wanted "; got " $shown $hint))))

; The first argument its kind refuses, in order, or "". $bare: an earlier
; text argument was a bare word.
(= (cargs:first-problem $command $specs $values $bare)
   (if (== $specs ()) ""
     (if (== $values ()) ""
       (let* (($spec (car-atom $specs)) ($value (car-atom $values)) ($kind (cargs:spec-kind $spec)))
         (if (cargs:accepts? $kind $value)
           (let $seen (if $bare True (cargs:bare-text? $kind $value))
             (cargs:first-problem $command (cdr-atom $specs) (cdr-atom $values) $seen))
           (cargs:problem-text $command $spec $value $bare))))))

; A command's name, as api:argument-error spells it: a symbol, or a loaded
; command head, which is grounded; text, numbers and truth values name none.
(= (cargs:head-name? $head)
   (let $meta (get-metatype $head)
     (if (== $meta Symbol) True
       (if (== $meta Grounded)
         (let $type (get-type $head)
           (if (== $type String) False (if (== $type Number) False (!= $type Bool))))
         False))))

; (CargsProblemV1 name text) for a declared command with a refused argument,
; CargsAcceptedV1 otherwise. A command declared twice is not judged.
(: cargs:problem (-> Atom %Undefined%))
(= (cargs:problem $command)
   (if (!= (get-metatype $command) Expression) CargsAcceptedV1
     (if (== (size-atom $command) 0) CargsAcceptedV1
       (let $head (car-atom $command)
         (if (not (cargs:head-name? $head)) CargsAcceptedV1
           (let $name (repr $head)
             (case (unique-atom (collapse (match &self (CommandArgumentsV1 $name $found) $found)))
               ((($declared)
                 (let $text (cargs:first-problem $name $declared (cdr-atom $command) False)
                   (if (== $text "") CargsAcceptedV1 (CargsProblemV1 $name $text))))
                ($undeclared CargsAcceptedV1)))))))))

; Only a bare separator after a quoted command or task is in question.
; The reader keeps the comma attached to a following quote as a symbol.
; Never split a payload or turn a rejected call into an executable one.
(: cargs:separator-hint (-> Atom %Undefined%))
(= (cargs:separator-hint $command)
   (if (!= (get-metatype $command) Expression) ""
     (if (< (size-atom $command) 3) ""
       (let* (($first (index-atom $command 1)) ($second (index-atom $command 2)))
         (if (and (== (get-metatype $first) Grounded) (== (get-metatype $second) Symbol))
           (if (!= (get-type $first) String) ""
             (let* (($word (repr $second)) ($n (size-atom $command))
                    ($comma (and (> $n 3) (== $word ","))))
               (case (repr (car-atom $command))
                 (("shell" (if (or (and $comma (== $n 4)) (and (== $n 3) (cargs:comma-number? $word)))
                              "shell: omit the comma before the timeout. Example: (shell \"pwd\" 45)" ""))
                  ("work" (if (or $comma (str:starts-with $word ",\"")) "work: omit the comma before the directory. Example: (work \"task\" \"/tmp\")" ""))
                  ($other "")))))
           "")))))

; ",90": the reader keeps a comma together with the number written after it.
(= (cargs:comma-number? $word)
   (if (not (str:starts-with $word ",")) False
     (case (catch (str:string->number (str:char-slice $word 1 (str:char-length $word))))
       (((Error $where $why) False) ($value (== (get-type $value) Number))))))

; The dispatcher's refusal, or "" when every argument is accepted.
(: cargs:error (-> Atom %Undefined%))
(= (cargs:error $command)
   (case (cargs:problem $command)
     (((CargsProblemV1 $name $text)
       (str:join "" ("COMMAND_ERROR: " $text ". The command was not run; see (help \"" $name "\")")))
      ($accepted ""))))

; The check dry run: a call that passes the arity check but whose arguments
; the dispatcher would refuse says so instead of OK.
(: cargs:verdict (-> Atom %Undefined% %Undefined%))
(= (cargs:verdict $command $verdict)
   (let $hint (cargs:separator-hint $command)
     (if (!= $hint "") (str:join "" ("ARGUMENT: " $hint ". The command was not run."))
          (if (== (get-type $verdict) String)
            (if (str:starts-with $verdict "OK: ")
              (case (cargs:problem $command)
                (((CargsProblemV1 $name $text)
                  (str:join "" ("ARGUMENT: " $text " — the loop refuses this call without running it")))
                 ($accepted $verdict)))
              $verdict)
            $verdict))))
