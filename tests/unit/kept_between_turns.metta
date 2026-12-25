; What a turn makes of the steps in view is kept for the next one: the steps as
; they are read, with their sizes (src/task_context_views.metta), the messages
; that tell them (src/conversation_view.metta), and what becomes of these in a
; request (src/provider_request_cetta.metta). It must be what would be made anew;
; and it must be used, or every turn pays for the whole conversation again and
; nothing but the bill says so.
!(import! &self ../native_test_support.metta)
!(import! &self ../../src/task_context_views.metta)
!(import! &self ../../src/pictures_cetta.metta)
!(import! &self (library json))

; ------------------------------------------------------- a made-up conversation
(= (kt:text $key $text) (JsonPair $key (JsonString $text)))
(= (kt:said $n)
   (JsonObject ((kt:text "id" (str:concat "task-input:" $n)) (kt:text "request" $n) (JsonPair "command" JsonNull)
                (kt:text "disposition" "input") (kt:text "result" (str:join "" ("[mail from claw; id=" $n "] look at " $n))))))
; Step AT of answer N; MORE stands with the first step of an answer.
(= (kt:step $n $at $line $result $more)
   (JsonObject (append ((kt:text "id" (str:join ":" ("o:w" $n (repr $at)))) (JsonPair "command" (JsonArray ((JsonString "shell") (JsonString $line))))
     (kt:text "call" (str:join "" ("(shell " (repr $line) ")"))) (kt:text "result" $result) (kt:text "disposition" "returned") (kt:text "at" "2026-12-18 14:00")) $more)))
(= (kt:rest $n)
   (JsonObject ((kt:text "id" (str:join "" ("o:w:" $n ":0"))) (JsonPair "command" (JsonArray ((JsonString "rest") (JsonNumber "600")))) (kt:text "call" "(rest 600)")
                (kt:text "result" "(RESTING budget-banked)") (kt:text "disposition" "returned"))))
(= (kt:moment $n) (str:join "" ("[now]\nMoment " $n ".")))
(= (kt:now $n) (kt:text "now" (kt:moment $n)))
; An answer of MODEL that is kept: calls that brought so many commands each, and
; the answer as its provider gave it.
(= (kt:kept $model $n $counts $aside)
   (let $calls (map-atom $counts $count (str:join "" ("call_" $n "_" (repr $count))))
     (json-parse (str:join "" ("{\"appraisal\": \"card " $n "\", \"model\": \"" $model "\", \"calls\": [" (str:join ", " (map-atom $calls $id (repr $id)))
       "], \"commands\": [" (str:join ", " (map-atom $counts $count (repr $count))) "], \"message\": {\"role\": \"assistant\", " (kt:given $model $n $calls) "}, \"aside\": [" $aside "]}")))))
(= (kt:given $model $n $calls)
   (if (str:starts-with $model "claude-")
     (kt:native "native_content" "anthropic" (cons-atom (str:join "" ("{\"type\": \"thinking\", \"thinking\": \"\", \"signature\": \"sealed " $n "\"}"))
       (map-atom $calls $id (str:join "" ("{\"type\": \"tool_use\", \"id\": \"" $id "\", \"name\": \"command\", \"input\": {}}")))))
     (if (is-alpha-member (car-atom (str:split ":" $model)) ("chatgpt" "kimi"))
       (kt:native "native_items" "responses" (cons-atom (str:join "" ("{\"type\": \"reasoning\", \"id\": \"rs_" $n "\", \"summary\": [], \"encrypted_content\": \"sealed\"}"))
         (map-atom $calls $id (str:join "" ("{\"type\": \"function_call\", \"call_id\": \"" $id "\", \"name\": \"command\", \"arguments\": \"{}\"}")))))
       (str:join "" ("\"content\": \"answer " $n "\", \"reasoning_content\": \"thought " $n "\", \"tool_calls\": ["
         (str:join ", " (map-atom $calls $id (str:join "" ("{\"id\": \"" $id "\", \"type\": \"function\", \"function\": {\"name\": \"command\", \"arguments\": \"{}\"}}")))) "]")))))
(= (kt:native $field $protocol $items)
   (let $version (llm:v1:version $protocol)
     (str:join "" ("\"" $field "\": {\"protocol\": \"" $protocol "\", \"protocol_version\": \"" $version "\", \"value\": [" (str:join ", " $items) "]}"))))
(= (kt:waited $model $n) (str:join "" ("{\"model\": \"" $model "\", \"now\": \"[now]\\nWaited " $n ".\", \"message\": {\"role\": \"assistant\", \"content\": \"aside " $n "\"}}")))
(= (kt:long) (str:join "" (list:repeat 60 "a long result ")))
(= (kt:longer) (str:join "" (list:repeat 60 (kt:long))))
; Kinds of turns: a message and an answer of which nothing was kept, another
; model's answer, two of MODEL's own, the second after one that waited, and
; rests. One result is too long to be shown whole, and some are a picture.
(= (kt:turn $model $n)
   (let $k (repr $n)
     (case (% $n 6)
       ((0 ((kt:said $k) (kt:step $k 0 (str:concat "ls " $k) (kt:long) ((kt:now $k))) (kt:step $k 1 "wc a" "1" ())))
        (1 (let $kept (kt:kept "other:model" $k (1) "") ((kt:step $k 0 "make" (if (== $n 7) (kt:longer) (str:concat "made " $k)) ((kt:now $k) (JsonPair "answer" $kept))))))
        (2 (let $kept (kt:kept $model $k (2 1) "") ((kt:step $k 0 "date" "Friday" ((kt:now $k) (JsonPair "answer" $kept))) (kt:step $k 1 "pwd" "" ()) (kt:step $k 2 "see" (str:join "" ("[picture 0123456789abcde" (repr (% $n 10)) " (png, 2 KB) from " $k ".png]")) ()))))
        (3 (let* (($aside (kt:waited $model $k)) ($kept (kt:kept $model $k (1) $aside))) ((kt:step $k 0 "true" "" ((kt:now $k) (JsonPair "answer" $kept))))))
        ($quiet ((kt:rest $k)))))))
(= (kt:turns $model $n $rows) (if (== $n 0) $rows (let $these (kt:turn $model (- $n 1)) (kt:turns $model (- $n 1) (append $these $rows)))))
(= (kt:items $rows) (let (RenderedStepsV1 $items $carried) (task:items-carried (new-space) $rows) $items))
(= (kt:models) ("syn:large:text" "chatgpt:gpt-6.3-astra" "deepseek:deepseek-flash" "claude-opus-5-5"))
(= (kt:all? $list) (foldl-atom $list True $so-far $one (and $so-far $one)))
(= (kt:upto $n $out) (if (== $n 0) $out (kt:upto (- $n 1) (cons-atom $n $out))))

; --------------------------------------------------- the steps as they are read
(= (kt:window $rows $ratio) (task:window-and-chunks-cached $rows 0 0 100000000 $ratio))
(= (kt:same-window? $rows $ratio)
   (let* (((WinReadyV1 $start $n $complete $tokens $unchanged $items $recent $carried) (kt:window $rows $ratio))
          ($shown (task:shown-all $rows)) ((RenderedStepsV1 $anew $ids) (task:items-carried (new-space) $shown)))
     (and (and (== $tokens (task:sum-tokens $shown $ratio 0)) (== $complete (* 8 (math:floor (/ (size-atom $rows) 8)))))
     (and (== $unchanged (== $shown $rows))
          (and (== (append $items $recent) $anew) (== $carried $ids))))))
; The window grows step by step, and the ratio is another one every time.
(= (kt:grown-windows $model)
   (let* (($_ (tools:begin $model)) ($rows (kt:turns $model 18 ())))
     (kt:all? (map-atom (kt:upto (size-atom $rows) ()) $n (kt:same-window? (list:take $n $rows) (+ 2 (/ $n 7)))))))
!(nt:require a-window-that-grew-is-the-window-made-at-once (nt:equal (map-atom (kt:models) $model (kt:grown-windows $model)) (True True True True)))
; What is kept, with another first step in its place.
(= (kt:mark-steps)
   (let (TaskPrefixCacheV1 $form $steps $items $sizes $unchanged $carried) (get-state &task-prefix-cache)
     (change-state! &task-prefix-cache (TaskPrefixCacheV1 $form $steps (cons-atom (Heard "KEPT") (cdr-atom $items)) $sizes $unchanged $carried))))
(= (kt:kept-step? $window) (let (WinReadyV1 $start $n $complete $tokens $unchanged $items $recent $carried) $window (== (car-atom $items) (Heard "KEPT"))))
; ROWS after others were in view, whose kept steps are marked: whether one of
; those is taken, and whether the window is the one made anew.
(= (kt:window-after $model $before $next $rows)
   (let* (($_ (tools:begin $model)) ($_w (kt:window $before 2.5)) ($kept (get-state &task-prefix-cache)) ($_m (kt:mark-steps)) ($_n (tools:begin $next))
          ($taken (kt:kept-step? (kt:window $rows 3.5))) ($_k (if $taken (change-state! &task-prefix-cache $kept) True)))
     ($taken (kt:same-window? $rows 4.5))))
!(let* (($m "chatgpt:gpt-6.3-astra") ($rows (kt:turns $m 12 ())) ($some (list:take 17 $rows))
        ($changed (append (list:take 3 $rows) (cons-atom (kt:said "another") (list:drop 4 $rows)))) ($late (append (list:take 16 $rows) (cons-atom (kt:said "another") (list:drop 17 $rows)))))
   (nt:require the-steps-kept-serve-the-same-beginning-whatever-a-token-is-in-bytes
     (nt:equal ((kt:window-after $m $some $m $some) (kt:window-after $m $some $m $rows) (kt:window-after $m $some $m $late) (kt:window-after $m $some $m $changed)
                (kt:window-after $m $rows $m (list:take 9 $rows)) (kt:window-after $m $rows $m (list:drop 8 $rows)) (kt:window-after $m $some "syn:large:text" $rows))
               ((True True) (True True) (True True) (False True) (False True) (False True) (False True)))))
; The sizes are for one model, whose answers another part of the steps are.
(= (kt:measured-after $rows $model $next)
   (let* (($_ (tools:begin $model)) ($_w (kt:window $rows 2.5)) ($_n (tools:begin $next))) (kt:same-window? $rows 2.5)))
!(nt:require sizes-are-kept-for-the-form-they-were-taken-in
   (let $rows (kt:turns "chatgpt:gpt-6.3-astra" 12 ())
     (nt:equal (map-atom (kt:models) $model (kt:all? (map-atom (kt:models) $next (kt:measured-after $rows $model $next)))) (True True True True))))

; ------------------------------------------------- the messages that tell them
(= (kt:nothing-kept) (change-state! &turns-made (MadeV1 () () () ())))
(= (kt:told $earlier $items) (let* (($messages (turns:conversation $earlier $items)) ($tellings (get-state &turns-tellings))) (ToldV1 $messages $tellings)))
; Whether ITEMS are told, with what is kept, as they would be with nothing kept.
(= (kt:told-the-same? $earlier $items)
   (let* (($told (kt:told $earlier $items)) ($kept (get-state &turns-made)) ($_n (kt:nothing-kept)) ($anew (kt:told $earlier $items)) ($_k (change-state! &turns-made $kept)))
     (== $told $anew)))
(= (kt:grown-conversation $model)
   (let* (($_ (tools:begin $model)) ($_n (kt:nothing-kept)) ($rows (kt:turns $model 18 ()))
          ($same (kt:all? (map-atom (kt:upto (size-atom $rows) ()) $n (kt:told-the-same? "" (kt:items (list:take $n $rows))))))
          ((MadeV1 $form $known $messages $told) (get-state &turns-made)))
     ($same (- (size-atom (kt:items $rows)) (size-atom $known)))))
; Of the last answer, which may still grow, nothing is kept.
!(nt:require a-conversation-that-grew-is-told-as-at-once
   (nt:equal (map-atom (kt:models) $model (kt:grown-conversation $model)) ((True 1) (True 1) (True 1) (True 1))))
; The oldest of the kept messages, replaced by another.
(= (kt:mark-messages)
   (let (MadeV1 $form $known $messages $told) (get-state &turns-made)
     (let $marked (append (list:take (- (size-atom $messages) 1) $messages) ((request:message "user" "KEPT"))) (change-state! &turns-made (MadeV1 $form $known $marked $told)))))
(= (kt:kept-message? $messages) (is-alpha-member (request:message "user" "KEPT") $messages))
; ITEMS told after others were, whose messages are marked: whether one of those
; is taken, and whether they are told as they would be anew.
(= (kt:after $model $earlier $items $next-model $next-earlier $next-items)
   (let* (($_ (tools:begin $model)) ($_n (kt:nothing-kept)) ($_f (kt:told $earlier $items)) ($kept (get-state &turns-made)) ($_m (kt:mark-messages)) ($_b (tools:begin $next-model))
          ($taken (kt:kept-message? (turns:conversation $next-earlier $next-items))) ($_k (change-state! &turns-made $kept)))
     ($taken (kt:told-the-same? $next-earlier $next-items))))
!(let* (($m "chatgpt:gpt-6.3-astra") ($rows (kt:turns $m 12 ())) ($all (kt:items $rows)) ($n (size-atom $all)) ($some (list:take (- $n 4) $all))
        ($other (append (list:take 3 $all) (cons-atom (Heard "another word") (list:drop 4 $all)))))
   (nt:require what-is-kept-is-taken-for-the-same-beginning-only
     (nt:equal ((kt:after $m "" $some $m "" $some) (kt:after $m "" $some $m "" $all) (kt:after $m "" $some $m "" $other) (kt:after $m "" $some $m "[earlier]\nA summary." $all)
                (kt:after $m "" $all $m "" (list:take 6 $all)) (kt:after $m "" $some "kimi:k3.1-pro" "" $all) (kt:after $m "" $some "syn:large:text" "" $all) (kt:after "claude-opus-5-5" "" $some "claude-opus-5-5" "" $all))
               ((True True) (True True) (False True) (False True) (False True) (False True) (False True) (True True)))))

; ------------------------------------------------- the request they go out in
; How things stand closes a request, and is told again with the step it brought.
(= (kt:base $n) (let $now (kt:moment (repr $n)) (RoleContext (coding-message-list (coding-message system "Who you are.") (coding-message-list (coding-message user $now) coding-messages-empty)) "" "" () "" "")))
(= (kt:prompt $earlier $rows $n) (let $turns (turns:conversation $earlier (kt:items $rows)) (request:render (request:converse (kt:base $n) $turns))))
; What goes to a provider for PROMPT, and what is noted of it.
(= (kt:sent $protocol $prompt)
   (let* (((PreparedProviderCommandV1 $request $encoding $cache $profile) (preq:prepare-command $protocol "a-model" 1000 "high" $prompt (json-parse (tools:list-text)) "5m"))
          ((llm:v1:ok (llm:v1:wire $path $body)) (preq:encode $protocol $encoding $request)))
     (SentV1 $profile (pictures:shown $body $protocol))))
(= (kt:known) ((get-state &preq-scanned) (get-state &preq-items) (get-state &pictures-named)))
(= (kt:know ($scanned $items $named)) (let* (($_ (change-state! &preq-scanned $scanned)) ($_i (change-state! &preq-items $items))) (change-state! &pictures-named $named)))
(= (kt:know-nothing) (kt:know ((GrownV1 () ()) (GrownV1 () ()) (GrownV1 () ()))))
(= (kt:sent-the-same? $protocol $prompt)
   (let* (($sent (kt:sent $protocol $prompt)) ($known (kt:known)) ($_n (kt:know-nothing)) ($anew (kt:sent $protocol $prompt)) ($_k (kt:know $known))) (== $sent $anew)))
(= (kt:grown-request ($model $protocol))
   (let* (($_ (tools:begin $model)) ($_n (kt:know-nothing)) ($rows (kt:turns $model 14 ())))
     (kt:all? (map-atom (kt:upto (size-atom $rows) ()) $n (kt:sent-the-same? $protocol (kt:prompt "" (list:take $n $rows) $n))))))
!(nt:require a-request-that-grew-is-the-request-made-at-once
   (nt:equal (map-atom (("chatgpt:gpt-6.3-astra" "responses") ("kimi:k3.1-pro" "responses") ("deepseek:deepseek-flash" "chat-completions") ("syn:large:text" "chat-completions") ("claude-opus-5-5" "anthropic")) $case (kt:grown-request $case))
             (True True True True True)))
; What was made of the last request, with marks in it: the oldest entry of its
; profile, its oldest item and its oldest picture.
(= (kt:mark-request)
   (let* (((GrownV1 $observed (RoleObservationScanV1 $trusted $all $stable $total)) (get-state &preq-scanned))
          ((GrownV1 $encoded (ItemsV1 $items)) (get-state &preq-items)) ((GrownV1 $looked $names) (get-state &pictures-named)) ($mark (JsonString "KEPT")))
     (kt:know ((GrownV1 $observed (RoleObservationScanV1 $trusted (cons-atom $mark (cdr-atom $all)) $stable $total)) (GrownV1 $encoded (ItemsV1 (cons-atom $mark (cdr-atom $items)))) (GrownV1 (cons-atom $mark (cdr-atom $looked)) (cons-atom "KEPT" (cdr-atom $names)))))))
; PROMPT after ANOTHER was sent: whether its profile, its items and its pictures
; take what was made of that one, and whether it is what it would be anew.
(= (kt:request-after $another $prompt)
   (let* (($_n (kt:know-nothing)) ($_s (kt:sent "responses" $another)) ($known (kt:known)) ($_m (kt:mark-request))
          ((SentV1 $profile $body) (kt:sent "responses" $prompt)) ($noted (json-stringify $profile)) ($sent (json-stringify $body))
          ((GrownV1 $looked $names) (get-state &pictures-named)) ($_k (kt:know $known)))
     (((nt:contains $noted "KEPT") (nt:contains $sent "KEPT") (is-alpha-member "KEPT" $names)) (kt:sent-the-same? "responses" $prompt))))
!(let* (($m "chatgpt:gpt-6.3-astra") ($_ (tools:begin $m)) ($sent (kt:prompt "" (kt:turns $m 8 ()) 8)) ($grown (kt:prompt "" (kt:turns $m 10 ()) 10))
        ($opened (kt:prompt "[earlier]\nA summary." (kt:turns $m 10 ()) 10)))
   (nt:require what-is-kept-of-a-request-serves-one-that-begins-with-it
     (nt:equal ((kt:request-after $sent $sent) (kt:request-after $sent $grown) (kt:request-after $sent $opened) (kt:request-after $grown $sent))
               (((True True True) True) ((True True True) True) ((False False False) True) ((False False False) True)))))
; A message that no provider takes is refused as it always was, wherever it
; stands, and is forgotten with it. And where the system's words are drawn
; together, a message is no longer an item of its own.
(= (kt:asked $messages $policy)
   (JsonObject ((kt:text "model" "a-model") (JsonPair "max_tokens" (JsonNumber "9")) (JsonPair "messages" (JsonArray $messages)) (kt:text "role_policy" $policy))))
(= (kt:message $role $content) (JsonObject ((kt:text "role" $role) (kt:text "content" $content))))
(= (kt:encoded $messages $policy)
   (let* (($request (kt:asked $messages $policy)) ($encoded (preq:encode "responses" "messages" $request)))
     ((case $encoded (((llm:v1:error $why) $why) ($taken taken))) (== $encoded (preq:encode-all "responses" "messages" $request)))))
!(let* (($good ((kt:message "system" "You.") (kt:message "user" "Hello.") (kt:message "assistant" "Yes."))) ($bad (append $good ((kt:message "robot" "Beep."))))
        ($more (append $bad $good)) ($other (append $good $good)) ($_ (kt:know-nothing)))
   (nt:require what-no-provider-takes-is-refused-as-it-always-was
     (nt:equal ((kt:encoded $good "preserve") (kt:encoded $bad "preserve") (kt:encoded $more "preserve") (kt:encoded $other "preserve") (kt:encoded $good "merge-system-developer"))
               ((taken True) (unsupported-message-role True) (unsupported-message-role True) (taken True) (taken True)))))
; Whatever the messages are and wherever they are parted.
!(let $messages ((kt:message "system" "You.") (kt:message "user" "Hello.") (kt:message "developer" "Čtyři.") (kt:message "assistant" "Yes."))
   (nt:require two-parts-give-what-the-whole-gives
     (kt:all? (map-atom (0 1 2 3 4) $n
       (let* (($first (list:take $n $messages)) ($next (list:drop $n $messages)))
         (and (== (preq:scans (preq:role-observation-scan $first) (preq:role-observation-scan $next)) (preq:role-observation-scan $messages))
              (== (preq:more-items (preq:items-of $first) (preq:items-of $next)) (preq:items-of $messages))))))))
!(let* (($_ (tools:begin "syn:large:text")) ($_ (nt:all-ran 9))) (println! UNIT_KEPT_BETWEEN_TURNS_OK))
