(= (llmProviderStart $provider)
   (py.returned (call.providers.llmProviderStart $provider)))

(= (llmProviderChat $request)
     (py.returned (call.providers.llmProviderChat $request)))

;Notice text for the user if the provider reply is the output limit marker, otherwise ""
(= (llmLimitNotice $response)
   (py.returned (call.lib_llm_ext.llmLimitNotice $response)))
(= (llmRequestMessage role $role content $content)
   (py.returned (call.providers.llmRequestMessage $role $content)))

(= (llmToolCallResponseMessage role $role callid $callid content $content)
   (py.returned (call.providers.llmToolCallResponseMessage $role $callid $content)))

(= (llmToolCallMessage role $role calls $calls content $content)
   (py.returned (call.providers.llmToolCallMessage $role $calls $content)))

(= (llmRequest $prompt $episodes $max_tokens $reasoning_mode $tools)
   (py.returned (call.providers.llmRequest $prompt $episodes $max_tokens $reasoning_mode $tools)))

(= (llmResponseIsEmpty $response)
   (py.returned (call.providers.llmResponseIsEmpty $response)))

(= (llmResponseCalls $response)
   (py.returned (call.providers.llmResponseCalls $response)))

(= (llmToolCallGetName $call)
   (py.returned (call.providers.llmToolCallGetName $call)))

(= (llmToolCallGetId $call)
   (py.returned (call.providers.llmToolCallGetId $call)))

(= (llmToolCallGetArguments $call)
   (py-str ((py.returned (call.providers.llmToolCallGetArguments $call)))))

(= (llmToolCallIsError $call)
   (py.returned (call.providers.llmToolCallIsError $call)))

(= (llmToolCallGetError $call)
   (py.returned (call.providers.llmToolCallGetError $call)))

(= (llmResponseToSExpr $call)
   (py.returned (call.providers.llmResponseToSExpr $call)))

; sread returns the validated tool name as a string. Convert it to a single
; dispatch symbol without parsing it again. Failed calls stay data.
(= (toolCallCommand $call)
   (if (== (car-atom $call) Error)
       $call
       (let $name (car-atom $call)
         (progn (prolog.goal (atom_string $symbol $name))
                (cons-atom $symbol (cdr-atom $call))))))
