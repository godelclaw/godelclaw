; A layout is a closed term. The host resolves its slots from one capture.
!(import! &self ../../src/iteration.metta)
!(import! &self ./context_rules.metta)
!(import! &self (library list))
!(import! &self (library str))

(= (context:layout $input)
   (if (not (is-ground $input)) (Error context:layout open-input)
     (let $p (context:program)
       (case (iteration:result (tcalc:outcomes-with $p "outcomes=turn"
               ((focus "Layout" (e. $input) (r. (@ (turn (@apply r unit))))))))
         ((Refused (Error context:layout no-rule))
          ($answer $answer))))))

(= (context:format $key $value) (format-args (context:phrase $key) ($value)))
(= (context:limit $key $count) (if (> $count 0) (context:format $key $count) ""))
(= (context:sections ("EndSections") $get) "")
(= (context:sections ("Add" ($key) $rest) $get)
   (str:concat ($get $key) (context:sections $rest $get)))

; An absent notice contributes no row. Splice preserves existing messages,
; including multipart input and the link from a result to its tool call.
(= (context:rows ("EndRows") $get) ())
(= (context:rows ($op ($key) $rest) $get)
   (let* (($value ($get $key))
          ($tail (context:rows $rest $get)))
     (case $op
       (("Splice" (list:append $value $tail))
        ("AsUser" (context:cons "user" $value $tail))
        ("AsSystem" (context:cons "system" $value $tail))))))
(= (context:cons $role $text $tail)
   (if (== $text "") $tail
     (cons-atom (JsonObject ((JsonPair "role" $role) (JsonPair "content" $text))) $tail)))

(= (context:begin $direction $errors $stamp)
   (let ("Notes" $rows) (context:layout ("BeginPrompt" $direction))
     (context:rows $rows (|-> ($key)
       (if (== $key "ChannelErrors") (str:join "\n" (unique-atom $errors))
         ($stamp (context:phrase $key)))))))
(= (context:hint $answer $content)
   (let ("HintText" ($key)) (context:layout ("Advice" $answer))
     (case $key
       (("NoCall" (context:format $key (if (== $content JsonNull) "None" (str:python-repr $content))))
        ($other (context:phrase $other))))))

(= (context:draft $base $hint (ToolNotes $errors $tool-count) $edit-count
                  (MemoryRows $rows $over) (SkillNotes $skills $skill-count))
   (let* ((("Recipe" $sections $notes $before $after)
             (context:layout ("Compose" (iteration:bit (> $over 0)))))
          ($temporary (context:rows $notes (|-> ($key)
            (case $key
              (("Base" $base)
               ("Hint" $hint)
               ("ToolErrors" $errors)
               ("ToolLimit" (context:limit $key $tool-count))
               ("TransformLimit" (context:limit $key $edit-count))
               ("MemoryLimit" (context:format $key $over))
               ("SkillLimit" (context:limit $key $skill-count))))))))
     (DraftV1 $sections (MemoryRows $rows $over) $skills $temporary $before $after)))

(= (context:memory "Contents" (MemoryRows $rows $over))
   (str:concat (context:format "Contents" (- 0 $over))
     (str:join "\n\n" (map-atom $rows $row (str:join "" ((index-atom $row 0) ":\n" (index-atom $row 1)))))))
(= (context:memory "Names" (MemoryRows $rows $_))
   (str:concat (context:phrase "Names") (str:join "\n" (map-atom $rows $row (index-atom $row 0)))))

(= (context:build (DraftV1 $sections $memory $skills $temporary $before $after)
                  $project $prompt $channels $descriptions $history)
   (let* (($system (context:sections $sections (|-> ($key)
             (case $key
               (("Project" $project)
                ("PromptFile" (context:format $key $prompt))
                ("Channels" (if (== $channels none) "" (context:format $key $channels)))
                ("Descriptions" (context:format $key $descriptions))
                ("Skills" (if (== $skills none) "" (str:concat "\n\n" $skills)))
                ($view (str:concat "\n\n" (context:memory $view $memory))))))))
          ($items (context:rows $before (|-> ($key)
            (case $key (("Header" $system) ("History" $history) ("Temporary" $temporary)))))))
     (PreparedV1 $system (JsonArray $items) $after)))
(= (context:finish $after $route (JsonArray $edited) $errors)
   (let $items (context:rows $after (|-> ($key)
           (case $key (("Routing" $route) ("Edited" $edited) ("EditErrors" $errors)))))
     (JsonArray $items)))

; A plugin runs once outside the search. Only the remaining spine and
; success bit enter Transform. Never send a request with an unconsumed edit.
(= (context:transform $refs $messages $tools $apply)
   (let* (($queue (foldl-atom $refs ("NoEdits") $tail $_ ("Plugin" $tail)))
          ($next (context:layout ("SelectEdit" $queue))))
     (context:walk $next $refs $messages $tools () $apply)))
(= (context:walk ("SubmitRequest") () $messages $tools $errors $apply)
   (ComponentRequestV1 $messages $tools (str:join "\n" (list:reverse $errors))))
(= (context:walk ("RunEdit" $rest) $refs $messages $tools $errors $apply)
   (if (== $refs ()) (Error context:walk missing-transform)
     (let* (($out ($apply (car-atom $refs) $messages $tools))
            ($ok (case $out (((ComponentTransformedV1 $_ $_) True) ($other False))))
            (("Applied" $choice $next) (context:layout ("AfterEdit" (iteration:bit $ok) $rest)))
            ($tail (cdr-atom $refs)))
       (case ($choice $out)
         (((("Install") (ComponentTransformedV1 $m $t))
           (context:walk $next $tail $m $t $errors $apply))
          ((("Keep") (EditFailureV1 $why))
           (context:walk $next $tail $messages $tools (cons-atom $why $errors) $apply))
          ($bad (Error context:walk invalid-disposition)))))))
