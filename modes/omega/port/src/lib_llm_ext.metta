; Port of upstream Omega's providers/lib_llm_ext.py (88c84bee21): what every LLM
; provider shares.  Here the notice for an answer cut at the output limit; the
; client of the chat and responses APIs is still to come.
!(import! &self (library str))
!(import! &self py.metta)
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
