; Port of upstream Omega's src/providers.py (88c84bee21): the request, message,
; tool-call and response records the LLM loop passes around, the tool list
; built from the skills, the validation of a provider's answer and its
; rendering as the S-expression the loop parses into commands.
;
; Records (Python objects whose identity no caller observes):
;   (LLMTool name description (LLMToolParameter ...))
;   (LLMToolCall name id error arguments tool), arguments a (Dict ((key value) ...))
;   (LLMMessage role content), (LLMToolCallResponseMessage role content callid),
;   (LLMToolCallMessage role content calls)
;   (LLMRequest messages max-tokens reasoning-mode tools)
;   (LLMResponse calls error output-limit-reached limit-notice)
!(import! &self (library str))
!(import! &self py.metta)
!(import! &self pyclass.metta)
!(import! &self logging.metta)

(= (providers.logger-name) "providers")
(= (providers.log $level $message) (let $_ (logging.emit (providers.logger-name) $level $message) None))
!(py.record! LLMTool providers.repr)
!(py.record! LLMToolParameter providers.repr)
!(py.record! LLMToolCall providers.repr)
!(py.record! LLMMessage providers.repr)
!(py.record! LLMToolCallResponseMessage providers.repr)
!(py.record! LLMToolCallMessage providers.repr)
!(py.record! LLMRequest providers.repr)
!(py.record! LLMResponse providers.repr)

; ---------------------------------------------------------------- the registry
; LLMProvider: start and stop do nothing, chat must be overridden.
!(py.method! "LLMProvider" "start" providers.LLMProvider.pass)
!(py.method! "LLMProvider" "stop" providers.LLMProvider.pass)
!(py.method! "LLMProvider" "chat" py.abstract)
(= (providers.LLMProvider.pass $self) None)
; _llmProviderRegistry and _llmprovider.
!(bind! &llm-providers (new-state (LLMProviders (Dict ()) None)))
(= (providers.registerLLMProvider $id $provider)
   (let* (($_ (providers.log 20 (str:concat "registerLLMProvider: registering LLM provider " (py.str $id))))
          ((LLMProviders $registry $current) (get-state &llm-providers))
          ($_ (change-state! &llm-providers (LLMProviders (py.dict-put $registry $id $provider) $current))))
     None))
(= (providers.llmProviderStart $name)
   (let* (((LLMProviders $registry $current) (get-state &llm-providers))
          ($provider (py.dict-get $registry $name None))
          ($_ (change-state! &llm-providers (LLMProviders $registry $provider))))
     (if (== $provider None)
         (let* (($error (str:join "" ("llmProviderStart: LLM provider plugin " (py.str $name) " is not registered")))
                ($_ (providers.log 40 $error)))
           (py.raise "RuntimeError" $error))
         (let $started (py.invoke $provider "start" ()) (if (py.raised? $started) $started None)))))
; Any failure of the provider is logged and answered with an empty response.
(= (providers.llmProviderChat $request)
   (let* (((LLMProviders $registry $provider) (get-state &llm-providers))
          ($response (catch (py.invoke $provider "chat" ($request)))))
     (if (py.raised? $response)
         (let $_ (logging.exception (providers.logger-name) "Exception while getting LLM response" $response) (providers.LLMResponse))
         (providers._validate_response $request $response))))

; ---------------------------------------------------------------- records
(= (providers.LLMTool) (LLMTool None None ()))
(= (providers.LLMToolCall) (LLMToolCall None None None (Dict ()) None))
(= (providers.LLMResponse) (LLMResponse () None False ""))

(= (providers.tool-name (LLMTool $name $description $parameters)) $name)
(= (providers.tool-parameters (LLMTool $name $description $parameters)) $parameters)
(= (providers.parameter-name (LLMToolParameter $name)) $name)

(= (providers.call-name (LLMToolCall $name $id $error $arguments $tool)) $name)
(= (providers.call-id (LLMToolCall $name $id $error $arguments $tool)) $id)
(= (providers.call-error (LLMToolCall $name $id $error $arguments $tool)) $error)
(= (providers.call-arguments (LLMToolCall $name $id $error $arguments $tool)) $arguments)
(= (providers.call-tool (LLMToolCall $name $id $error $arguments $tool)) $tool)
(= (providers.call-with-error (LLMToolCall $name $id $error $arguments $tool) $new-error)
   (LLMToolCall $name $id $new-error $arguments $tool))
(= (providers.call-with-tool (LLMToolCall $name $id $error $arguments $tool) $new-tool)
   (LLMToolCall $name $id $error $arguments $new-tool))
; is_error(): bool(self.error).
(= (providers.call-is-error $call) (py.truthy (providers.call-error $call)))

(= (providers.response-calls (LLMResponse $calls $error $limit $notice)) $calls)
(= (providers.response-error (LLMResponse $calls $error $limit $notice)) $error)
(= (providers.response-limit-reached (LLMResponse $calls $error $limit $notice)) $limit)
(= (providers.response-is-error $response) (py.truthy (providers.response-error $response)))
(= (providers.response-notice (LLMResponse $calls $error $limit $notice)) $notice)
(= (providers.response-with-notice (LLMResponse $calls $error $limit $notice) $new-notice)
   (LLMResponse $calls $error $limit $new-notice))
(= (providers.request-messages (LLMRequest $messages $max-tokens $reasoning-mode $tools)) $messages)
; A message of any class starts with its role and content.
(= (providers.message-role $message) (car-atom (cdr-atom $message)))
(= (providers.message-content $message) (car-atom (cdr-atom (cdr-atom $message))))
(= (providers.response-with-error (LLMResponse $calls $error $limit $notice) $new-error)
   (LLMResponse $calls $new-error $limit $notice))
(= (providers.response-with-calls (LLMResponse $calls $error $limit $notice) $new-calls)
   (LLMResponse $new-calls $error $limit $notice))

(= (providers.request-tools (LLMRequest $messages $max-tokens $reasoning-mode $tools)) $tools)

; ---------------------------------------------------------------- dicts
; A dict as Python keeps it: (Dict ((key value) ...)) in insertion order.
(= (providers.dict-get (Dict $pairs) $key $default) (providers.pairs-get $pairs $key $default))
(= (providers.pairs-get $pairs $key $default)
   (if (== $pairs ()) $default
     (let ($k $v) (car-atom $pairs)
       (if (== $k $key) $v (providers.pairs-get (cdr-atom $pairs) $key $default)))))
(= (providers.dict-has? (Dict $pairs) $key)
   (providers.pairs-has? $pairs $key))
(= (providers.pairs-has? $pairs $key)
   (if (== $pairs ()) False
     (if (== (car-atom (car-atom $pairs)) $key) True (providers.pairs-has? (cdr-atom $pairs) $key))))
(= (providers.dict-values (Dict $pairs)) (map-atom $pairs $pair (car-atom (cdr-atom $pair))))

; ---------------------------------------------------------------- tools
; getTools(skills): one tool per (name description parameters) skill, in order.
(= (providers.getTools $skills)
   (map-atom $skills $skill
     (let ($name $description $parameters) $skill
       (LLMTool $name $description (map-atom $parameters $parameter (LLMToolParameter $parameter))))))

; tool_by_name is a dict built from the list: a name given twice is the
; later tool.
(= (providers.request-tool $request $name)
   (providers.last-tool-named (providers.request-tools $request) $name None))
(= (providers.last-tool-named $tools $name $found)
   (if (== $tools ()) $found
     (let $tool (car-atom $tools)
       (providers.last-tool-named (cdr-atom $tools) $name
         (if (== (providers.tool-name $tool) $name) $tool $found)))))

; ---------------------------------------------------------------- messages and requests
(= (providers.llmRequestMessage $role $content) (LLMMessage $role $content))
(= (providers.llmToolCallResponseMessage $role $callid $content) (LLMToolCallResponseMessage $role $content $callid))
(= (providers.llmToolCallMessage $role $calls $content) (LLMToolCallMessage $role $content $calls))
; llmRequest: the prompt, then the episodes; every setting given.
(= (providers.llmRequest $prompt $episodes $max-tokens $reasoning-mode $tools)
   (LLMRequest (cons-atom $prompt $episodes) $max-tokens $reasoning-mode $tools))

(= (providers.llmResponseIsEmpty $response) (== (providers.response-calls $response) ()))
(= (providers.llmResponseCalls $response) (providers.response-calls $response))
(= (providers.llmResponseIsError $response) (providers.response-is-error $response))
(= (providers.llmResponseGetError $response) (providers.response-error $response))
(= (providers.llmToolCallGetName $call) (providers.call-name $call))
(= (providers.llmToolCallGetId $call) (providers.call-id $call))
(= (providers.llmToolCallGetArguments $call) (providers.call-arguments $call))
(= (providers.llmToolCallIsError $call) (providers.call-is-error $call))
(= (providers.llmToolCallGetError $call) (providers.call-error $call))

; ---------------------------------------------------------------- validation
; _validate_response: an answer without calls, error or reached output limit
; becomes the error "List of tool calls is empty".  Otherwise each call not
; already failed must name a tool of the request and carry every parameter of
; that tool as a string; the first failure is the call's error.
(= (providers._validate_response $request $response)
   (if (if (== (providers.response-calls $response) ())
           (if (providers.response-is-error $response) False (not (py.truthy (providers.response-limit-reached $response))))
           False)
       (providers.response-with-error $response "List of tool calls is empty")
       (providers.response-with-calls $response
         (map-atom (providers.response-calls $response) $call (providers.checked-call $request $call)))))
(= (providers.checked-call $request $call)
   (if (providers.call-is-error $call) $call
     (let $tool (providers.request-tool $request (providers.call-name $call))
       (if (== $tool None)
           (providers.call-with-error $call (str:concat "Unknown tool: " (py.repr (providers.call-name $call))))
           (let $with-tool (providers.call-with-tool $call $tool)
             (providers.checked-parameters $with-tool (providers.tool-parameters $tool)))))))
(= (providers.checked-parameters $call $parameters)
   (if (== $parameters ()) $call
     (let* (($parameter (providers.parameter-name (car-atom $parameters)))
            ($arguments (providers.call-arguments $call))
            ($where (str:join "" ("tool: " (py.repr (providers.call-name $call)) ", parameter: " (py.repr $parameter)))))
       (if (not (providers.dict-has? $arguments $parameter))
           (providers.call-with-error $call (str:concat "Call tool parameter is not set: " $where))
           (if (== (py.type-name (providers.dict-get $arguments $parameter None)) "str")
               (providers.checked-parameters $call (cdr-atom $parameters))
               (providers.call-with-error $call (str:concat "Call tool parameter is not a string: " $where)))))))

; ---------------------------------------------------------------- the S-expression
; _metta_string: str() of the value in double quotes, with '"' and '\' escaped
; and nothing else (a newline stays a newline).
(= (providers._metta_string $value)
   (let* (($text (py.str $value))
          ($slashes (str:join "\\\\" (str:split "\\" $text))))
     (str:join "" ("\"" (str:join "\\\"" (str:split "\"" $slashes)) "\""))))

; llmToolCallToSExpr: ("id" ("name" "arg" ...)), the arguments in the tool's
; parameter order; a failed call keeps every argument, a non-text one as
; json.dumps(ensure_ascii=False) writes it, inside (Error command "error").
(= (providers.llmToolCallToSExpr $call)
   (let* (($error? (providers.call-is-error $call))
          ($arguments (if $error?
                          (map-atom (providers.dict-values (providers.call-arguments $call)) $argument
                            (if (== (py.type-name $argument) "str") $argument (py.json-dumps $argument)))
                          (providers.tool-arguments $call (providers.tool-parameters (providers.call-tool $call)))))
          ($fields (cons-atom (providers._metta_string (providers.call-name $call))
                              (map-atom $arguments $argument (providers._metta_string $argument))))
          ($command (str:join "" ("(" (str:join " " $fields) ")")))
          ($full (if $error?
                     (str:join "" ("(Error " $command " " (providers._metta_string (providers.call-error $call)) ")"))
                     $command)))
     (str:join "" ("(" (providers._metta_string (providers.call-id $call)) " " $full ")"))))
(= (providers.tool-arguments $call $parameters)
   (let $arguments (providers.call-arguments $call)
     (collapse (let $parameter (superpose $parameters)
                 (let $name (providers.parameter-name $parameter)
                   (if (providers.dict-has? $arguments $name) (providers.dict-get $arguments $name None) (empty)))))))

; llmResponseToSExpr: (Error () "error") for a failed answer, else every call's
; S-expression, side by side, in one list.
(= (providers.llmResponseToSExpr $response)
   (if (providers.response-is-error $response)
       (let* (($text (py.str (providers.response-error $response)))
              ($slashes (str:join "\\\\" (str:split "\\" $text))))
         (str:join "" ("(Error () \"" (str:join "\\\"" (str:split "\"" $slashes)) "\")")))
       (str:join "" ("(" (str:join "" (map-atom (providers.response-calls $response) $call (providers.llmToolCallToSExpr $call))) ")"))))

; ---------------------------------------------------------------- reprs
; Each class's __repr__, which the loop logs through py-str.
(= (providers.repr (LLMToolParameter $name)) (str:join "" ("LLMToolParameter[name=" (py.repr $name) "]")))
(= (providers.repr (LLMTool $name $description $parameters))
   (str:join "" ("LLMTool[name=" (py.repr $name) ", description=" (py.repr $description)
                 ", parameters=" (providers.repr-list $parameters) "]")))
(= (providers.repr (LLMToolCall $name $id $error $arguments $tool))
   (str:join "" ("LLMToolCall[id=" (py.repr $id) ",name=" (py.repr $name) ",arguments=" (providers.repr-dict $arguments)
                 ",error=" (py.repr $error) "]")))
(= (providers.repr (LLMMessage $role $content))
   (str:join "" ("LLMMessage[role=" (py.repr $role) ",content=" (py.repr $content) "]")))
(= (providers.repr (LLMToolCallResponseMessage $role $content $callid))
   (str:join "" ("LLMToolCallResponseMessage[role=" (py.repr $role) ",content=" (py.repr $content)
                 ",callid=" (py.repr $callid) "]")))
(= (providers.repr (LLMToolCallMessage $role $content $calls))
   (str:join "" ("LLMToolCallMessage[role=" (py.repr $role) ",content=" (py.repr $content)
                 ",calls=" (providers.repr-list $calls) "]")))
(= (providers.repr (LLMRequest $messages $max-tokens $reasoning-mode $tools))
   (str:join "" ("LLMRequest[messages=" (providers.repr-list $messages) ", max_tokens=" (py.repr $max-tokens)
                 ", reasoning_mode=" (py.repr $reasoning-mode) ", tools=" (providers.repr-list $tools) "]")))
(= (providers.repr (LLMResponse $calls $error $limit $notice))
   (str:join "" ("LLMResponse[calls=" (providers.repr-list $calls) ",error=" (py.repr $error) "]")))
(= (providers.repr-list $items)
   (str:join "" ("[" (str:join ", " (map-atom $items $item (providers.repr $item))) "]")))
(= (providers.repr-dict (Dict $pairs))
   (str:join "" ("{" (str:join ", " (map-atom $pairs $pair
                                      (let ($k $v) $pair (str:join "" ((py.repr $k) ": " (py.repr $v))))))
                 "}")))
