; A model has its own way of calling tools, learned long before it met these
; commands, and may answer in it:
;   <|DSML| calls>
;   <|DSML| invoke name="shell">
;   <|DSML| parameter name="command" string="true">ls -la</|DSML| parameter>
;   </|DSML| invoke>
;   </|DSML| calls>
; Such an answer says plainly which commands it wants, so it is read as them:
; ((shell "ls -la")). The tags' prefix differs from model to model. Arguments
; keep their order; one marked string="false" is a number or a truth value. An
; argument may also stand in the call's own tag: invoke name="read-file" path="a".
; An answer that begins with a parenthesis is already in our own form, whatever
; its texts contain.
!(import! &self (library re))
!(import! &self (library str))
!(import! &self (library json))
!(import! &self (library list))
!(import! &self ./src/command_arity.metta)

!(bind! &own-call (new-state (re:compile
   "(?s)<[^<>]{0,16}invoke name=\"([^\"<>]+)\"([^<>]*)(?:>|(?=<))(.*?)(?=<[^<>/]{0,16}invoke name=\"|\\z)")))
!(bind! &own-attribute (new-state (re:compile "(?:([A-Za-z_][A-Za-z0-9_-]*)=)?\"([^\"]*)\"|(?:^|\\s)(-?[0-9]+)(?=\\s|/|$)")))
!(bind! &own-argument (new-state (re:compile
   "(?s)<[^<>/]{0,16}parameter name=\"[^\"<>]+\"([^<>]*)>(.*?)</[^<>]{0,16}parameter>")))
; What stands directly inside a call, with no parameter around it.
!(bind! &own-bare (new-state (re:compile "(?s)\\A(.*?)</[^<>]{0,16}(?:parameter|invoke)>")))
!(bind! &own-opening (new-state (re:compile "(?s)(?:<[^<>/]{0,16}calls>\\s*)?<[^<>/]{0,16}invoke name=\"")))

(= (own-calls:read $answer)
   (if (!= (get-type $answer) String) $answer
     (if (str:starts-with (str:trim $answer) "(") $answer
       (case (re:find (get-state &own-opening) $answer)
         (((re:match $start $end $groups)
            (let (re:matches $found) (re:find-all (get-state &own-call) $answer)
              (str:join "" ((str:byte-slice $answer 0 $start) "\n("
                            (str:join " " (own-calls:commands $found $answer)) ")"))))
          ($none $answer))))))
(= (own-calls:commands $found $answer)
   (case $found
     ((LNil ())
      ((LCons $match $others)
        (let* (($name (own-calls:name (re:group-text $match $answer 1))) ($tag (str:trim (re:group-text $match $answer 2)))
               ($here (own-calls:attributes (re:find-all (get-state &own-attribute) $tag) $tag))
               ($inside (if (str:ends-with $tag "/") () (own-calls:arguments (re:group-text $match $answer 3))))
               ($rest (own-calls:commands $others $answer))
               ($command (str:join "" ("(" (str:join " " (cons-atom $name (append $here $inside))) ")"))))
          (cons-atom $command $rest))))))
; The arguments in the call's own tag; string="true" only describes the one inside.
(= (own-calls:attributes $found $tag)
   (case $found
     (((re:matches $matches) (own-calls:attributes $matches $tag))
      (LNil ())
      ((LCons $match $others)
        (let* (($rest (own-calls:attributes $others $tag)) ($number (re:group-text $match $tag 3)) ($key (re:group-text $match $tag 1)))
          (if (own-calls:some? $number) (cons-atom $number $rest)
            (if (== $key "string") $rest (cons-atom (repr (re:group-text $match $tag 2)) $rest))))))))
(= (own-calls:some? $text) (and (== (get-type $text) String) (!= $text "")))
; The command's name; a model may write its dashes as underscores.
(= (own-calls:name $written)
   (let $dashed (str:join "-" (str:split "_" $written))
     (case (arity:bounds $written)
       (((ArityBoundsV1 $lo $hi) $written)
        ($unknown (case (arity:bounds $dashed) (((ArityBoundsV1 $lo2 $hi2) $dashed) ($other $written))))))))
(= (own-calls:arguments $body)
   (let (re:matches $found) (re:find-all (get-state &own-argument) $body)
     (if (!= $found LNil) (own-calls:values $found $body)
       (case (re:find (get-state &own-bare) $body)
         (((re:match $start $end $groups)
            (let $text (re:group-text (re:match $start $end $groups) $body 1)
              (if (== (str:trim $text) "") () ((repr $text)))))
          ($none ()))))))
(= (own-calls:values $found $body)
   (case $found
     ((LNil ())
      ((LCons $match $others)
        (let* (($value (own-calls:value (re:group-text $match $body 1) (re:group-text $match $body 2)))
               ($rest (own-calls:values $others $body)))
          (cons-atom $value $rest))))))
(= (own-calls:value $marks $text)
   (case (str:find $marks "string=\"false\"")
     (((TextNotFound $missing) (repr $text))
      ($at (case (catch (json-parse (str:trim $text)))
             (((JsonNumber $digits) $digits) ((JsonBool $truth) (repr $truth)) ($other (repr $text))))))))
