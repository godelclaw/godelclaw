; Port of upstream Omega's providers/lib_llm_ext.py (88c84bee21): what every LLM
; provider shares.  The notice for an answer cut at the output limit, and the client
; of OpenAI's chat and responses APIs: it converts requests and answers, tries a
; transient failure again, and says once when the provider timed out.
!(import! &self (library str))
!(import! &self (library list))
!(import! &self (library io))
!(import! &self (library system))
!(import! &self py.metta)
!(import! &self pyclass.metta)
!(import! &self logging.metta)
!(import! &self config.metta)
!(import! &self openai.metta)
!(import! &self providers.metta)
!(import! &self embedding_models.metta)

(= (lib_llm_ext.NO_HUMAN_MESSAGE_MARKER) "NO NEW USER INPUT")
(= (lib_llm_ext.LLM_OUTPUT_LIMIT_MARKER) "LLM_MAX_OUTPUT_TOKENS_REACHED")
(= (lib_llm_ext.LLM_EMPTY_RESPONSE_MESSAGE)
   "The agent didn't return an answer: reasoning exceeded the token limit for this response before it could produce one.\n\nIf you are not an administrator: ask the Omega administrator to lower the reasoning level or raise the response token budget - or try breaking your request into smaller, simpler steps.\n\nIf you are the Omega administrator: check whether the model supports a lower reasoning level and set it via 'reasoningMode' (e.g. high → medium → low). Alternatively, raise 'maxOutputToken' - reasoning and the final answer draw from the same token limit, so higher reasoning levels need a higher token limit.")

; _limit_notice_pending: a user waits for an answer.
!(bind! &limit-notice-pending (new-state False))

(= (lib_llm_ext._sends_to_user $response) (lib_llm_ext.any-send (providers.response-calls $response)))
(= (lib_llm_ext.any-send $calls)
   (if (== $calls ()) False
     (let $call (car-atom $calls)
       (if (if (== (providers.call-name $call) "send")
               (if (providers.call-is-error $call) False
                 (== (py.type-name (py.dict-get (providers.call-arguments $call) "content" None)) "str"))
               False)
           True (lib_llm_ext.any-send (cdr-atom $calls))))))

; An answer cut at the output limit while a user waits carries the marker, once.
(= (lib_llm_ext._reply_or_limit_notice $request $response)
   (let* (($asked (lib_llm_ext.last-user (providers.request-messages $request) ""))
          ($_ (if (if (== (py.strip $asked) "") False (not (py.contains $asked (lib_llm_ext.NO_HUMAN_MESSAGE_MARKER))))
                  (change-state! &limit-notice-pending True) None)))
     (if (providers.response-is-error $response) $response
       (if (!= (providers.response-calls $response) ())
           (let $_ (if (lib_llm_ext._sends_to_user $response) (change-state! &limit-notice-pending False) None) $response)
           (if (if (py.truthy (providers.response-limit-reached $response)) (get-state &limit-notice-pending) False)
               (let $_ (change-state! &limit-notice-pending False)
                 (providers.response-with-notice $response (lib_llm_ext.LLM_OUTPUT_LIMIT_MARKER)))
               $response)))))
(= (lib_llm_ext.last-user $messages $found)
   (if (== $messages ()) $found
     (let $message (car-atom $messages)
       (lib_llm_ext.last-user (cdr-atom $messages)
         (if (== (providers.message-role $message) "user") (providers.message-content $message) $found)))))

(= (lib_llm_ext.llmLimitNotice $response)
   (if (== (providers.response-notice $response) (lib_llm_ext.LLM_OUTPUT_LIMIT_MARKER))
       (lib_llm_ext.LLM_EMPTY_RESPONSE_MESSAGE) ""))

; The host's memory embeds the texts itself: there is no model to load.
(= (lib_llm_ext.initLocalEmbedding) None)
(= (lib_llm_ext.useLocalEmbedding $text) (embedding_models.embed $text))

(= (lib_llm_ext.log $level $message) (let $_ (logging.emit "lib_llm_ext" $level $message) None))
(= (lib_llm_ext.GATEWAY_TIMEOUT_STATUSES) (408 504 524))
(= (lib_llm_ext.CHAT_REQUEST_TIMEOUT_SECONDS) 600)
(= (lib_llm_ext.TRANSIENT_STATUSES) (409 429))
(= (lib_llm_ext.CHAT_ATTEMPTS) 3)
(= (lib_llm_ext.CHAT_RETRY_BUDGET_SECONDS) 60)
(= (lib_llm_ext.CHAT_RETRY_BACKOFF_SECONDS) 0.5)

; ---------------------------------------------------------------- log lines
; The whole request or answer, whose text is made only for a logger that takes it.
(= (lib_llm_ext._log_raw $kind $self $raw)
   (if (<= (logging.effective-level "lib_llm_ext") 10)
       (lib_llm_ext.log 10 (str:join "" ("[" $kind "] " (lib_llm_ext.source $self) " raw=" (py.repr $raw))))
       None))
(= (lib_llm_ext.source $self)
   (str:join "" ("provider=" (py.str (py.attr $self _name)) " model=" (py.str (py.attr $self _model_name)))))
; [LLM_USAGE]: what an answer cost, NAME=VALUE for each pair.
(= (lib_llm_ext.log-usage $self $pairs)
   (lib_llm_ext.log 20 (str:join "" ("[LLM_USAGE] " (lib_llm_ext.source $self) " "
                                     (str:join "" (map-atom $pairs $pair (let ($name $value) $pair (str:join "" ($name "=" (py.str $value) " ")))))))))
(= (lib_llm_ext._log_chat_completion $self $response)
   (let $choice (lib_llm_ext.first-choice $response)
     (if (py.raised? $choice) $choice
       (let $usage (openai.field $response "usage")
         (lib_llm_ext.log-usage $self
           (("finish_reason" (openai.field $choice "finish_reason"))
            ("prompt_tokens" (openai.field $usage "prompt_tokens"))
            ("cached_tokens" (openai.field (openai.field $usage "prompt_tokens_details") "cached_tokens"))
            ("completion_tokens" (openai.field $usage "completion_tokens"))
            ("reasoning_tokens" (openai.field (openai.field $usage "completion_tokens_details") "reasoning_tokens"))))))))
(= (lib_llm_ext._log_responses_completion $self $response)
   (let $usage (openai.field $response "usage")
     (lib_llm_ext.log-usage $self
       (("status" (openai.field $response "status"))
        ("incomplete_reason" (openai.field (openai.field $response "incomplete_details") "reason"))
        ("input_tokens" (openai.field $usage "input_tokens"))
        ("cached_tokens" (openai.field (openai.field $usage "input_tokens_details") "cached_tokens"))
        ("output_tokens" (openai.field $usage "output_tokens"))
        ("reasoning_tokens" (openai.field (openai.field $usage "output_tokens_details") "reasoning_tokens"))))))
; response.choices[0].
(= (lib_llm_ext.first-choice $response)
   (let $choices (openai.attr $response "choices")
     (if (py.raised? $choices) $choices
       (if (== $choices None) (py.raise "TypeError" "'NoneType' object is not subscriptable")
         (if (== $choices ()) (py.raise "IndexError" "list index out of range") (car-atom $choices))))))

; ---------------------------------------------------------------- failures
; The request ran out of time: the client's own timeout, or a gateway's status for one.
(= (lib_llm_ext._is_timeout_error $error)
   (if (== (py.exc-class $error) "APITimeoutError") True
     (py.in (py.exc-attribute $error status_code None) (lib_llm_ext.GATEWAY_TIMEOUT_STATUSES))))
; Another attempt may get past it; a timeout already spent the whole limit.
(= (lib_llm_ext._is_transient_error $error)
   (if (lib_llm_ext._is_timeout_error $error) False
     (if (== (py.exc-class $error) "APIConnectionError") True
       (let $status (py.exc-attribute $error status_code None)
         (if (== $status None) False
           (if (py.in $status (lib_llm_ext.TRANSIENT_STATUSES)) True (>= $status 500)))))))
; Seconds to the next attempt: the provider's Retry-After, or a short growing wait.
(= (lib_llm_ext._retry_delay $error $attempt)
   (let* (($value (py.exc-attribute $error retry-after None))
          ($seconds (if (== $value None) None (py.float $value))))
     (if (== (get-metatype $seconds) Grounded) (if (> $seconds 0.0) $seconds 0.0)
       (* (lib_llm_ext.CHAT_RETRY_BACKOFF_SECONDS) (pow-math 2 (- $attempt 1))))))
; _retrying(call, provider), the call a function and its arguments: the one place that
; decides what gets another attempt, and none once the minute is spent.
(= (lib_llm_ext._retrying $function $arguments $provider)
   (lib_llm_ext.attempt $function $arguments $provider 1 (system:monotonic-ns)))
(= (lib_llm_ext.attempt $function $arguments $provider $attempt $started)
   (let $answer (py.call $function $arguments)
     (if (if (py.raised? $answer) (if (== $attempt (lib_llm_ext.CHAT_ATTEMPTS)) False (lib_llm_ext._is_transient_error $answer)) False)
         (let* (($delay (lib_llm_ext._retry_delay $answer $attempt))
                ($spent (/ (- (system:monotonic-ns) $started) 1000000000.0)))
           (if (>= (+ $spent $delay) (lib_llm_ext.CHAT_RETRY_BUDGET_SECONDS))
               (let $_ (lib_llm_ext.log 30 (str:join "" ("[" $provider ".chat]: retry budget spent, giving up: " (py.exc-text $answer)))) $answer)
               (let* (($_ (lib_llm_ext.log 30 (str:join "" ("[" $provider ".chat]: transient failure, retrying in "
                                                             (str:format-fixed $delay 1) "s: " (py.exc-text $answer)))))
                      ($_ (lib_llm_ext.sleep $delay))
                      ($next (+ $attempt 1)))
                 (lib_llm_ext.attempt $function $arguments $provider $next $started))))
         $answer)))
(= (lib_llm_ext.sleep $seconds) (let $_ (io:sleep (py.int (* 1000 $seconds))) None))

; A timed-out turn ends with a message to the user.  `send` drops a message equal to the
; last, so each notice carries the time to the millisecond and a rising count.
!(bind! &timeout-notices (new-state 0))
(= (lib_llm_ext._llm_timeout_command)
   (let* (($count (+ (get-state &timeout-notices) 1))
          ($_ (change-state! &timeout-notices $count))
          ($now (logging.now-ns))
          ($ms (str:concat "00" (py.str (py.floordiv (% $now 1000000000) 1000000))))
          ($length (str:char-length $ms))
          ($stamp (str:join "." ((system:format-time "%H:%M:%S" (py.floordiv $now 1000000000) local)
                                 (str:char-slice $ms (- $length 3) $length)))))
     (LLMToolCall "send" (str:concat "call_" (system:uuid4-hex)) None (Dict (("content" (lib_llm_ext.LLM_TIMEOUT_MESSAGE $stamp $count)))) None)))
(= (lib_llm_ext.LLM_TIMEOUT_MESSAGE $time $count)
   (str:join "" ("LLM request timed out at " $time ". Please try again later.\n\nIf you are the Omega administrator: the provider did not answer within the "
                 (py.str (lib_llm_ext.CHAT_REQUEST_TIMEOUT_SECONDS)) " s request timeout, and a timed-out request is not retried. This is timeout notice "
                 (py.str $count) " since the agent started. The failed request is in the agent log; check the provider status. The limit is enforced by the client and by the provider's route in the proxy, so allowing longer answers means raising both.")))

; ---------------------------------------------------------------- helpers of the providers
; request.messages[0].content.
(= (lib_llm_ext.system-message $messages)
   (if (== $messages ()) (py.raise "IndexError" "list index out of range") (providers.message-content (car-atom $messages))))
; A key for requests that share the start of a system prompt, the part before the history.
(= (lib_llm_ext._stable_cache_key $provider $model $sysmsg)
   (let $stable (py.strip (car-atom (str:split " HISTORY: " $sysmsg)))
     (str:join ":" ((str:python-lower $provider) $model (str:byte-slice (py.sha256-hex $stable) 0 24)))))

; ---------------------------------------------------------------- AIProvider
; An object with the attributes _name, _var_name, _model_name, _base_url, _client and
; _timeout_notice_sent; the class of a provider overrides what it converts otherwise.
!(py.class! "AIProvider" "AbstractAIProvider")
!(py.method! "AIProvider" "is_available" lib_llm_ext.AIProvider.is_available)
!(py.method! "AIProvider" "convert_message" lib_llm_ext.AIProvider.convert_message)
!(py.method! "AIProvider" "convert_tool_call" lib_llm_ext.AIProvider.convert_tool_call)
!(py.method! "AIProvider" "convert_tool" lib_llm_ext.AIProvider.convert_tool)
!(py.method! "AIProvider" "convert_request" lib_llm_ext.AIProvider.convert_request)
!(py.method! "AIProvider" "convert_response" lib_llm_ext.AIProvider.convert_response)
!(py.method! "AIProvider" "chat" lib_llm_ext.AIProvider.chat)
!(py.method! "AIProvider" "stop" lib_llm_ext.AIProvider.stop)
(= (lib_llm_ext.AIProvider $class $name $var_name $model_name $base_url)
   (let* (($self (py.new! $class))
          ($_ (py.set! $self _name $name)) ($_ (py.set! $self _var_name $var_name))
          ($_ (py.set! $self _model_name $model_name)) ($_ (py.set! $self _base_url $base_url))
          ($_ (py.set! $self _client None)) ($_ (py.set! $self _timeout_notice_sent False)))
     $self))

; A human message starts a turn, which is told of a timeout again; a follow-up cycle,
; whose text holds the marker, does not.
(= (lib_llm_ext.AIProvider._start_of_turn $self $request)
   (let $asked (lib_llm_ext.last-user (providers.request-messages $request) None)
     (if (if (== $asked None) True (py.contains $asked (lib_llm_ext.NO_HUMAN_MESSAGE_MARKER))) None
       (py.set! $self _timeout_notice_sent False))))
; The notice for a timed-out request, once per run of timeouts.
(= (lib_llm_ext.AIProvider._timeout_reply $self)
   (if (py.attr $self _timeout_notice_sent)
       (let $_ (lib_llm_ext.log 30 (str:join "" ("[" (py.attr $self _name) ".chat]: timed out again, the user was already told")))
         (LLMResponse () "Timeout out more than once" False ""))
       (let* (($_ (py.set! $self _timeout_notice_sent True)) ($call (lib_llm_ext._llm_timeout_command))) (LLMResponse ($call) None False ""))))

; The client, made on first use: through the proxy when GATEWAY_URL is set, else the
; provider's own API with the key of its environment variable, else None.
(= (lib_llm_ext.AIProvider._ensure_client $self)
   (if (== (py.attr $self _client) None)
       (let $client (lib_llm_ext.AIProvider._create_client $self) (py.set! $self _client $client))
       None))
(= (lib_llm_ext.AIProvider._create_client $self)
   (let $proxy_url (config.config_get_by_key "GATEWAY_URL")
     (if (py.truthy $proxy_url)
         (let* (($base_url (str:join "" ((str:trim-chars "/" right $proxy_url) "/" (str:python-lower (py.attr $self _name)) "/")))
                ($_ (lib_llm_ext.log 20 (str:concat "[AIProvider._create_client]: Connecting via proxy: " $base_url))))
           (OpenAI None $base_url (lib_llm_ext.CHAT_REQUEST_TIMEOUT_SECONDS)))
         (let $variable (py.attr $self _var_name)
           (if (py.in-environ $variable) (OpenAI $variable (py.attr $self _base_url) (lib_llm_ext.CHAT_REQUEST_TIMEOUT_SECONDS)) None)))))
(= (lib_llm_ext.AIProvider.is_available $self)
   (if (py.truthy (config.config_get_by_key "GATEWAY_URL")) True (!= (system:getenv-or-default (py.attr $self _var_name) "") "")))

(= (lib_llm_ext.AIProvider.convert_message $self $message)
   (let $pairs (("role" (providers.message-role $message)) ("content" (providers.message-content $message)))
     (case $message
       (((LLMToolCallResponseMessage $role $content $callid) (Dict (list:append $pairs (("tool_call_id" $callid)))))
        ((LLMToolCallMessage $role2 $content2 $calls)
         (let $converted (map-atom $calls $call (py.invoke $self "convert_tool_call" ($call))) (Dict (list:append $pairs (("tool_calls" $converted))))))
        ($plain (Dict $pairs))))))
(= (lib_llm_ext.AIProvider.convert_tool_call $self $call)
   (let $arguments (py.json-dumps-ascii (providers.call-arguments $call))
     (Dict (("type" "function") ("id" (providers.call-id $call))
            ("function" (Dict (("name" (providers.call-name $call)) ("arguments" $arguments))))))))
(= (lib_llm_ext.AIProvider.convert_tool $self (LLMTool $name $description $parameters))
   (let $schema (lib_llm_ext.parameters $parameters)
     (Dict (("type" "function")
            ("function" (Dict (("name" $name) ("description" $description) ("strict" True) ("parameters" $schema))))))))
; The JSON schema of a tool's parameters, all of them text and required.
(= (lib_llm_ext.parameters $parameters)
   (let* (($names (map-atom $parameters $parameter (providers.parameter-name $parameter)))
          ($properties (map-atom $names $name ($name (Dict (("type" "string")))))))
     (Dict (("type" "object") ("properties" (Dict $properties)) ("required" $names) ("additionalProperties" False)))))
(= (lib_llm_ext.AIProvider.convert_request $self (LLMRequest $messages $max_tokens $reasoning_mode $tools))
   (let* (($converted (map-atom $messages $message (py.invoke $self "convert_message" ($message))))
          ($functions (map-atom $tools $tool (py.invoke $self "convert_tool" ($tool)))))
     (Dict (("model" (py.attr $self _model_name)) ("messages" $converted) ("max_tokens" $max_tokens) ("tools" $functions) ("tool_choice" "required")))))

(= (lib_llm_ext.AIProvider.convert_response $self $raw)
   (let* (($choice (lib_llm_ext.first-choice $raw))
          ($message (if (py.raised? $choice) $choice (openai.attr $choice "message")))
          ($calls (if (py.raised? $message) $message (openai.attr $message "tool_calls"))))
     (if (py.raised? $calls) $calls
       (if (py.truthy $calls)
           (lib_llm_ext.response (py.map lib_llm_ext.function-call $calls))
           (let $_ (lib_llm_ext.log 30 "LLM returned an empty response")
             (LLMResponse () None (== (openai.field $choice "finish_reason") "length") ""))))))
(= (lib_llm_ext.function-call $call)
   (let $function (openai.attr $call "function")
     (if (py.raised? $function) $function
       (let $name (openai.attr $function "name")
         (if (py.raised? $name) $name
           (lib_llm_ext.tool-call $name (openai.field $call "id") (openai.field $function "arguments")))))))
; The response of the calls, or the exception that converting one raised.
(= (lib_llm_ext.response $calls) (if (py.raised? $calls) $calls (LLMResponse $calls None False "")))
; A call with its arguments decoded, or with the failure of its own it carries.
(= (lib_llm_ext.tool-call $name $id $text)
   (let $arguments (py.json-loads $text)
     (if (py.raised? $arguments)
         (if (== (py.exc-class $arguments) "JSONDecodeError")
             (let $error (str:concat "Invalid tool arguments from model: " (py.exc-text $arguments)) (LLMToolCall $name $id $error (Dict ()) None))
             $arguments)
         (if (== (py.type-name $arguments) "dict") (LLMToolCall $name $id None $arguments None)
           (LLMToolCall $name $id "Tool arguments must be a JSON object" (Dict ()) None)))))

(= (lib_llm_ext.AIProvider.chat $self $request)
   (lib_llm_ext.exchange $self $request "chat/completions" lib_llm_ext.chat-answered "lib_llm_ext" "[AIProvider.chat]: "))
(= (lib_llm_ext.chat-answered $self $response)
   (let $_ (py.set! $self _timeout_notice_sent False) (lib_llm_ext._log_chat_completion $self $response)))
; What the chat and the responses API's providers do alike: the request sent, its answer
; converted, a failure logged under LOGGER and answered.
(= (lib_llm_ext.exchange $self $request $path $answered $logger $where)
   (let* (($_ (lib_llm_ext.AIProvider._start_of_turn $self $request)) ($_ (lib_llm_ext.AIProvider._ensure_client $self)))
     (if (== (py.attr $self _client) None)
         (py.raise "RuntimeError" (str:join "" ((py.attr $self _name) " not configured (set " (py.attr $self _var_name) ")")))
         (let $response (lib_llm_ext.converse $self $request $path $answered)
           (if (py.raised? $response)
               (let* (($error (str:concat "Exception while communicating with LLM: " (py.exc-text $response)))
                      ($_ (logging.exception $logger (str:concat $where $error) $response)))
                 (if (lib_llm_ext._is_timeout_error $response) (lib_llm_ext.AIProvider._timeout_reply $self) (LLMResponse () $error False "")))
               $response)))))
(= (lib_llm_ext.converse $self $request $path $answered)
   (let $raw_request (py.invoke $self "convert_request" ($request))
     (if (py.raised? $raw_request) $raw_request
       (let* (($_ (lib_llm_ext._log_raw "LLM_RAW_REQUEST" $self $raw_request))
              ($client (py.attr $self _client))
              ($raw_response (lib_llm_ext._retrying openai.create ($client $path $raw_request) (py.attr $self _name))))
         (if (py.raised? $raw_response) $raw_response
           (let* (($_ (lib_llm_ext._log_raw "LLM_RAW_RESPONSE" $self $raw_response))
                  ($noted (py.call $answered ($self $raw_response)))
                  ($response (if (py.raised? $noted) $noted (py.invoke $self "convert_response" ($raw_response)))))
             (if (py.raised? $response) $response (lib_llm_ext._reply_or_limit_notice $request $response))))))))
(= (lib_llm_ext.AIProvider.stop $self)
   (if (== (py.attr $self _client) None) (py.raise "AttributeError" "'NoneType' object has no attribute 'close'")
     (py.set! $self _client None)))

; ---------------------------------------------------------------- a provider plug-in
; An LLMProvider that start gives the AIProvider its calls go to.
(= (lib_llm_ext.delegate-stop $self) (py.invoke (py.attr $self delegate) "stop" ()))
(= (lib_llm_ext.delegate-chat $self $request) (py.invoke (py.attr $self delegate) "chat" ($request)))
