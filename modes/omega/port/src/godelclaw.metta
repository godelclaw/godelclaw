; Omega as an agent's mode: upstream's core on the agent's own channel, model, history,
; tools and turn boundary.  Staging with the profile godelclaw renames the core's own
; versions of the functions below to upstream.NAME, so these answer its calls, and calls
; the core's functions that share a name with the agent's omega.NAME.
!(import! &self ../../../runtime_host_cetta.metta)
!(import! &self ../../../tool_io_cetta.metta)
!(import! &self ../../native/history.metta)
!(import! &self ../../../../src/webread_cetta.metta)
!(import! &self ../../../../src/webbrowse_cetta.metta)
!(import! &self py.metta)
!(import! &self pyclass.metta)
!(import! &self omega.metta)
!(import! &self plugin.metta)
!(import! &self providers.metta)
!(import! &self channels.metta)
!(import! &self lib_llm_ext.metta)

(= (omega-host:project-root) (omega.root))
(= (omega-host:timestamp) (mode-history:stamp))

; ---------------------------------------------------------------- the plug-in
(= (godelclaw.loadOmegaPlugin)
   (let* (($_ (channels.registerCommChannel "godelclaw" (py.new! "GodelclawChannel")))
          ($_ (providers.registerLLMProvider "godelclaw" (lib_llm_ext.AIProvider "GodelclawProvider" "godelclaw" "" "" "")))
          ($_ (godelclaw.skills (godelclaw.added-skills))))
     None))
!(plugin.module! "godelclaw" "config/godelclaw.py" godelclaw.loadOmegaPlugin)

; ---------------------------------------------------------------- the channel
; A message is durable once queued.  Omega writes a newline in it as \n.
!(py.class! "GodelclawChannel" "CommChannel")
!(py.method! "GodelclawChannel" "receive" godelclaw.receive)
!(py.method! "GodelclawChannel" "send" godelclaw.send)
(= (godelclaw.receive $self) (let $text (mode-host:receive) (if (== (get-type $text) String) $text (turn:text $text))))
(= (godelclaw.send $self $message) (godelclaw.say $message (if (mode-host:standalone?) "terminal" "telegram")))
(= (godelclaw.say $message $destination)
   (mode-host:send (str:join "" (str:split "\r" (str:join "\n" (str:split "\\n" (py.str $message))))) $destination))

; ---------------------------------------------------------------- the model
; The agent's route chooses the model; its call is prepared, admitted, accounted and
; retried as every other call of the agent.
!(py.class! "GodelclawProvider" "AIProvider")
!(py.method! "GodelclawProvider" "start" providers.LLMProvider.pass)
!(py.method! "GodelclawProvider" "stop" providers.LLMProvider.pass)
!(py.method! "GodelclawProvider" "chat" godelclaw.chat)
(= (godelclaw.chat $self $request)
   (let $answer (collapse (catch (llm:run (llm:structured-plan (godelclaw.request $self $request) "coding"))))
     (case $answer
       ((((ProviderReplyV1 $reply))
         (let $response (lib_llm_ext.AIProvider.convert_response $self (godelclaw.completion (py.json-loads (preq:render $reply))))
           (if (py.raised? $response) (LLMResponse () (py.exc-text $response) False "")
             (lib_llm_ext._reply_or_limit_notice $request $response))))
        ($failure (LLMResponse () "native provider call failed; inspect its retained call receipt" False ""))))))
; The request as the agent's structured calls take it, the channel routes first.
(= (godelclaw.request $self (LLMRequest $messages $max_tokens $reasoning_mode $tools))
   (let* (($converted (map-atom $messages $message (py.invoke $self "convert_message" ($message))))
          ($routed (godelclaw.with-routes $converted (if (mode-host:standalone?) "" (mode-host:route-context))))
          ($functions (map-atom $tools $tool (godelclaw.tool $tool))))
     (JsonObject ((JsonPair "model" (model:current ""))
                  (JsonPair "messages" (JsonArray (map-atom $routed $one (py.json-data $one))))
                  (JsonPair "max_tokens" $max_tokens)
                  (JsonPair "reasoning" (JsonObject ((JsonPair "effort" (py.str $reasoning_mode)))))
                  (JsonPair "tools" (JsonArray $functions))
                  (JsonPair "tool_choice" "auto")))))
(= (godelclaw.tool (LLMTool $name $description $parameters))
   (mode-tool:schema $name $description (map-atom $parameters $parameter (providers.parameter-name $parameter))))
(= (godelclaw.with-routes $messages $routes)
   (if (or (== $routes "") (== $messages ())) $messages
     (let* (($first (car-atom $messages))
            ($text (str:join "" ($routes "\n\n" (py.str (py.dict-get $first "content" ""))))))
       (cons-atom (py.dict-put $first "content" $text) (cdr-atom $messages)))))
; The reply in the shape of a chat completion; a call's arguments may come decoded.
(= (godelclaw.completion $reply)
   (let* (($message (py.dict-get $reply "message" None))
          ($calls (openai.field $message "tool_calls"))
          ($texts (if (py.truthy $calls) (map-atom $calls $call (godelclaw.as-text $call)) ()))
          ($finish (openai.field $reply "finish")))
     (Dict (("choices" ((Dict (("message" (Dict (("tool_calls" $texts)))) ("finish_reason" $finish)))))))))
(= (godelclaw.as-text $call)
   (let* (($function (py.dict-get $call "function" (Dict ()))) ($arguments (py.dict-get $function "arguments" "{}")))
     (if (py.str-like $arguments) $call
       (py.dict-put $call "function" (py.dict-put $function "arguments" (py.json-dumps $arguments))))))

; ---------------------------------------------------------------- history
; The agent's one history, shared with its other loops: appended durably, each record with
; its calls' results, and read up to what the other loops have settled.
(= (getHistory)
   (let $_ (omega-host:await-history)
     (if (<= (maxHistory) 0) "" (omega-host:history-view (omega-host:history-path) (maxHistory)))))
(= (appendToHistory $commands $addition) (omega-host:append-history (omega-host:with-results (omega.swrite $addition) $commands)))
(= (godelclaw.noted $result) (let $_ (omega-host:note-result $result) $result))
(= (episodes $time) (omega-host:episodes $time (maxEpisodeRecallLines)))
; A terminal launch keeps a text store of its own; an agent has its semantic memory.
(= (remember $text) (if (mode-host:standalone?) (omega-host:remember $text) (upstream.remember $text)))
(= (query $text) (if (mode-host:standalone?) (omega-host:query $text) (upstream.query $text)))

; ---------------------------------------------------------------- the turn boundary
(= (godelclaw.boundary $seconds)
   (let* (($_ (health:settle)) ($_ (mode-host:record "boundary" ()))) (mode-host:sleep $seconds)))

; Log messages hold the conversation, so only warnings and errors are written, and no other
; message's text is made.
(: log (-> Atom Atom Atom %Undefined%))
(= (log $type $module $message)
   (if (or (== $type WARNING) (== $type ERROR)) (let $text (eval $message) (upstream.log $type $module $text)) ()))

; ---------------------------------------------------------------- tools
; A call of the model names Omega's own file tools as the history and the model know them.
(= (godelclaw.command $call)
   (let $name (str:symbol->string (car-atom $call))
     (if (is-alpha-member $name ("read-file" "write-file" "append-file"))
         (let $own (str:string->symbol (str:concat "omega." $name)) (cons-atom $own (cdr-atom $call)))
         $call)))
(= (shell $command) (mode-tool:shell $command))
(= (websearch $queries) (search:lines $queries))
(= (read-url $url) (web:read $url ""))
(= (find-in-url $url $phrase) (web:read $url $phrase))
(= (browse $action $target $text) (browse:command $action $target $text))
(= (send-channel $destination $message) (godelclaw.say $message $destination))
(= (godelclaw.added-skills)
   (("websearch" "Search the web. Several queries, one per line (up to six), are searched together and merged; results are tagged Q1, Q2, ..." ("queries"))
    ("read-url" "Read a web page as text (its JavaScript runs)." ("url"))
    ("find-in-url" "Read a web page and return only the passages around a phrase; a phrase of the form @N instead reads on from character N of a long page." ("url" "phrase"))
    ("browse" "Browse like a person. action: open (target = URL), click or press (target = element ref like @e3, or a key like Enter), fill (target = ref, text = what to type), back, scroll (target = down or up), text or snapshot (target empty, or @N to read on from character N), close. Unused fields are empty strings." ("action" "target" "text"))
    ("send-channel" "Send to an explicit known channel." ("channel" "content"))))
; The names are text: a list that starts with a function's name is a call of it.
(= (godelclaw.skills $skills)
   (if (== $skills ()) ()
     (let* ((($name $description $arguments) (car-atom $skills))
            ($function (str:string->symbol $name)) ($parameters (map-atom $arguments $argument (str:string->symbol $argument)))
            ($_ (add-skill $function $description $parameters))
            ($rest (cdr-atom $skills)))
       (godelclaw.skills $rest))))
