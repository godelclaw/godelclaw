; What an answer says to do, and what it says besides.
;
; A model answers in text: commands, and often words around them. A command
; stands on its own: at the beginning of the answer or of a line, right after
; another command, or right after a tag such as </analysis>. A list inside a
; sentence is only mentioned, like the (2,1) or the (shell "...") of a train of
; thought, and stays among the words.
;
;   (answer:read "I am at (2,1).\n((shell \"ls\"))") =
;   (AnswerV1 "((shell \"ls\"))" "I am at (2,1).")
;
;   - A command begins with the name of a command. Only an answer made of
;     nothing but lists is taken as it stands, so that a wrong name is told.
;   - Parentheses around and between commands carry nothing: one too many or
;     too few does no harm. Those missing at the very end are added.
;   - A string that never ends spoils the answer. Its commands come back as
;     written, for the reader to refuse, and none of them runs.
;   - A model's own form of tool call is turned into ours first.
!(import! &self (library str))
!(import! &self (library re))
!(import! &self (library list))
!(import! &self ./src/command_arity.metta)
!(import! &self ./src/own_calls_cetta.metta)

; What steers the reading: quotes, backslashes, parentheses, line ends, tags
; and the end of a special token such as <|im|>.
!(bind! &answer-marks (new-state (re:compile "[\\\\\"()\\n]|<[^<>()\"\\\\\\n]+>|\\|>")))
!(bind! &answer-affect (new-state (re:compile "⋄⟨[^⟩]*⟩")))
!(bind! &answer-empty-tags (new-state (re:compile "<[^<>/]+>\\s*</[^<>]+>")))
!(bind! &answer-anything (new-state (re:compile "[\\p{L}\\p{N}]")))

(= (answer:commands (AnswerV1 $commands $words)) (answer:unquoted $commands))
; What the next turn should know: that the answer could not be read, or which
; of its words went nowhere. PARSED is what the reader made of the commands;
; where commands are CALLS, the words stand in the conversation as they were said.
(= (answer:notice $answer $parsed) (answer:notice $answer $parsed False))
(= (answer:notice (AnswerV1 $commands $words) $parsed $calls)
   (case $parsed
     (((Error $call $why) (str:concat "None of this ran, because it could not be read (a quote inside a text needs a backslash before it): " $commands))
      ($read (case $words
               (("" "")
                (UnreadableMetadataV1
                  (if $calls "Incomplete or misplaced turn metadata beside the calls."
                             "Incomplete or misplaced turn metadata. No commands ran."))
                ($other (if $calls (if (== $commands "()") "" "What you said beside your calls reached nobody.")
                            (str:concat "Words outside a command reach nobody; these did not arrive: " $words)))))))))
; History writes the commands as they are, without quotes around them: a symbol
; carries them, unless they hold a NUL.
(= (answer:unquoted $text) (case (str:string->symbol $text) (((Error $call $why) $text) ($symbol $symbol))))

(= (answer:read $raw)
   (case (answer:text $raw)
     ((AnswerNoTextV1 (AnswerV1 "()" ""))
      ($text
        (let $ours (own-calls:read $text)
          (case (re:find-all (get-state &answer-marks) $ours)
            (((re:matches $marks) (answer:of $ours $marks)))))))))

(= (answer:text $raw)
   (case (get-metatype $raw)
     ((Symbol (if (== (get-type $raw) Bool) AnswerNoTextV1 (answer:whole (str:symbol->string $raw))))
      (Grounded (if (== (get-type $raw) String) (answer:whole $raw) AnswerNoTextV1))
      ($other AnswerNoTextV1))))
(= (answer:whole $text)
   (case (str:codepoint-count $text) (((Error $call $why) AnswerNoTextV1) ($count $text))))

; Nothing but lists: as it stands. Otherwise: the commands among the words.
(= (answer:of $text $marks)
   (case (answer:outside $text $marks True 0 0 True () ())
     (((AnswerV1 $lists "") (AnswerV1 $lists ""))
      ($other (answer:outside $text $marks False 0 0 True () ())))))

; Among the words. ANY: a list need not begin with a command's name. SEEN: where
; the last mark ended. FROM: where the words not yet put away begin. FREE: a
; command may stand here, if only blanks have followed SEEN.
(= (answer:outside $text $marks $any $seen $from $free $words $commands)
   (case $marks
     ((LNil (answer:finished $text $from $words $commands))
      ((LCons (re:match $at $end $groups) $rest)
        (let* (($mark (str:byte-slice $text $at $end))
               ($open (and $free (answer:blank? $text $seen $at))))
          (case $mark
            (("(" (if (and $open (or $any (answer:command-name? (answer:head $text $end $rest))))
                    (answer:list-or-command $text $rest $any $at $end 0 (answer:put $text $from $at $words) $commands)
                    (answer:outside $text $rest $any $end $from False $words $commands)))
             (")" (if $open
                    (answer:outside $text $rest $any $end $end True (answer:put $text $from $at $words) $commands)
                    (answer:outside $text $rest $any $end $from False $words $commands)))
             ("\"" (answer:outside $text $rest $any $end $from False $words $commands))
             ("\\" (answer:outside $text $rest $any $end $from False $words $commands))
             ($line-end-or-tag (answer:outside $text $rest $any $end $from True $words $commands)))))))))

; A parenthesis that counts has opened at AT, inside LISTS lists of commands.
(= (answer:list-or-command $text $marks $any $at $end $lists $words $commands)
   (if (answer:list-next? $text $end $marks)
     (answer:inside $text $marks $any $end (+ $lists 1) $words $commands)
     (case (answer:command-end $text $marks 1)
       (((AnswerEndV1 $close $rest)
          ; An empty list asks for nothing.
          (let $all (if (answer:blank? $text $end (- $close 1)) $commands (cons-atom (str:byte-slice $text $at $close) $commands))
            (if (== $lists 0)
              (answer:outside $text $rest $any $close $close True $words $all)
              (answer:inside $text $rest $any $close $lists $words $all))))
        ((AnswerShortV1 $missing)
          (let $command (str:join "" (cons-atom (str:byte-slice $text $at (str:byte-length $text)) (answer:closers $missing)))
            (answer:finished $text (str:byte-length $text) $words (cons-atom $command $commands))))
        (AnswerOpenV1
          (let $command (str:byte-slice $text $at (str:byte-length $text))
            (AnswerV1 (str:concat "(" (str:join " " (reverse (cons-atom $command $commands)))) "")))))))

; Inside LISTS open lists of commands, where every list is one.
(= (answer:inside $text $marks $any $from $lists $words $commands)
   (case $marks
     ((LNil (answer:finished $text $from $words $commands))
      ((LCons (re:match $at $end $groups) $rest)
        (let $mark (str:byte-slice $text $at $end)
          (case $mark
            (("(" (answer:list-or-command $text $rest $any $at $end $lists (answer:put $text $from $at $words) $commands))
             (")" (if (== $lists 1)
                    (answer:outside $text $rest $any $end $end True (answer:put $text $from $at $words) $commands)
                    (answer:inside $text $rest $any $end (- $lists 1) (answer:put $text $from $at $words) $commands)))
             ("\"" (case (answer:string-end $text $rest -1)
                     ((AnswerOpenV1 (AnswerV1 (str:concat "(" (str:join " " (reverse (cons-atom (str:byte-slice $text $at (str:byte-length $text)) $commands)))) ""))
                      ((AnswerEndV1 $close $after) (answer:inside $text $after $any $from $lists $words $commands)))))
             ($other (answer:inside $text $rest $any $from $lists $words $commands)))))))))

; Where the command ends that has DEPTH parentheses open.
(= (answer:command-end $text $marks $depth)
   (case $marks
     ((LNil (AnswerShortV1 $depth))
      ((LCons (re:match $at $end $groups) $rest)
        (let $mark (str:byte-slice $text $at $end)
          (case $mark
            (("(" (answer:command-end $text $rest (+ $depth 1)))
             (")" (if (== $depth 1) (AnswerEndV1 $end $rest) (answer:command-end $text $rest (- $depth 1))))
             ("\"" (case (answer:string-end $text $rest -1)
                     ((AnswerOpenV1 AnswerOpenV1)
                      ((AnswerEndV1 $close $after) (answer:command-end $text $after $depth)))))
             ($other (answer:command-end $text $rest $depth)))))))))

; Where the string ends that has begun; a backslash takes the next character with it.
(= (answer:string-end $text $marks $skip)
   (case $marks
     ((LNil AnswerOpenV1)
      ((LCons (re:match $at $end $groups) $rest)
        (if (== $at $skip) (answer:string-end $text $rest -1)
          (let $mark (str:byte-slice $text $at $end)
            (case $mark
              (("\"" (AnswerEndV1 $end $rest))
               ("\\" (answer:string-end $text $rest $end))
               ($other (answer:string-end $text $rest -1))))))))))

; Whether another parenthesis comes first inside the one that ended at END.
(= (answer:list-next? $text $end $marks)
   (case $marks
     (((LCons (re:match $at $after $groups) $rest)
        (if (answer:blank? $text $end $at)
          (let $mark (str:byte-slice $text $at $after)
            (case $mark (("(" True) ("\n" (answer:list-next? $text $after $rest)) ($other False))))
          False))
      (LNil False))))

; The first word after any parentheses, line ends and blanks; "" if a string comes first.
(= (answer:head $text $end $marks)
   (case $marks
     ((LNil (answer:first-word (str:byte-slice $text $end (str:byte-length $text))))
      ((LCons (re:match $at $after $groups) $rest)
        (let $word (answer:first-word (str:byte-slice $text $end $at))
          (if (!= $word "") $word
            (let $mark (str:byte-slice $text $at $after)
              (if (or (== $mark "(") (== $mark "\n")) (answer:head $text $after $rest) ""))))))))
(= (answer:first-word $text)
   (let $words (str:split-whitespace $text) (if (== $words ()) "" (car-atom $words))))

; In the table of commands (src/command_arity.metta), or added by a module.
(= (answer:command-name? $name)
   (if (arity:known? $name) True
     (!= () (collapse (once (match &self (CommandSpec 1 $module $name $least $most $usage $about $settings) $module))))))

(= (answer:blank? $text $from $to) (or (== $from $to) (== (str:trim (str:byte-slice $text $from $to)) "")))
(= (answer:put $text $from $to $words)
   (if (answer:blank? $text $from $to) $words (cons-atom (str:byte-slice $text $from $to) $words)))
(= (answer:closers $count) (if (== $count 0) () (cons-atom ")" (answer:closers (- $count 1)))))

(= (answer:finished $text $from $words $commands)
   (let $all (answer:put $text $from (str:byte-length $text) $words)
     (AnswerV1 (str:join "" ("(" (str:join " " (reverse $commands)) ")"))
               (answer:words (str:join "\n" (reverse $all))))))
; The line that shows a mood, and tags with nothing left in them, are not words.
(= (answer:words $text)
   (let* (($moodless (re:replace-literal (get-state &answer-affect) $text ""))
          ($plain (str:trim (re:replace-literal (get-state &answer-empty-tags) $moodless ""))))
     (if (re:is-match (get-state &answer-anything) $plain) $plain "")))
