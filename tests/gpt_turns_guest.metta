; A guest of tests/unit/gpt_tool_turns.metta: turns of the real loop on the
; world's state. GPT_TURNS names them, "3=openai:gpt-5.5 4=kimi:k3.1-pro": in
; turn 3 that model is asked, and answer-3.body is what it says. A second guest
; on the same world is the agent started again.
!(import! &self (library lib_import))
!(import! &self ./lib_mettaclaw)
!(import! &self (library fs))
!(import! &self (library str))
!(import! &self (library system))

(= (gg:setting $name) (system:getenv-or-default $name ""))
(= (gg:path $name) (str:concat (gg:setting "NATIVE_TEST_WORLD") $name))
; The ChatGPT route's sign-in is the engine's own: here the account's session
; names a fixture credential, and the world's peer plays the route.
!(if (== (gg:setting "GPT_SESSION") "") ()
   (let* (($_ (collapse (match &self (= (chatgpt:session) $body) (remove-atom &self (= (chatgpt:session) $body))))))
     (add-atom &self (= (chatgpt:session) (llm:v1:parse (gg:setting "GPT_SESSION"))))))

(= (gg:turns $state $turns)
   (if (== $turns ()) $state
     (let* ((($number $model) (str:split "=" (car-atom $turns)))
            ($answer (fs:read-text (gg:path (str:join "" ("answer-" $number ".body")))))
            ($_ (fs:write (gg:path "response.body") $answer)) ($_ (model:persist $model))
            ($next (process-step $state (turnProcess (process-periphery $state)))) ($_ (cut)))
       (gg:turns $next (cdr-atom $turns)))))

!(fs:write (gg:path "pid") (repr (system:pid)))
!(initMemory)
!(configure commchannel telegram)
!(let* (($_ (loop-mode:set "godelclaw")) ($end (gg:turns (initLoop) (str:split " " (gg:setting "GPT_TURNS")))))
   (println! GPT_TURNS_DONE))
