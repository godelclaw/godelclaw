; Port of upstream Omega's providers/asione.py (88c84bee21): ASI:One, with a share of
; the answer's tokens kept for reasoning.
!(import! &self (library str))
!(import! &self py.metta)
!(import! &self pyclass.metta)
!(import! &self config.metta)
!(import! &self plugin.metta)
!(import! &self providers.metta)
!(import! &self lib_llm_ext.metta)

; Tokens for reasoning at each effort, as a share of max_tokens.
(= (asione.REASONING_EFFORT_RATIO)
   (Dict (("none" 0.0) ("minimal" 0.10) ("low" 0.20) ("medium" 0.50) ("high" 0.80) ("xhigh" 0.95) ("max" 0.95))))
(= (asione._reasoning_budget $max_tokens $effort)
   (py.int (* $max_tokens (py.dict-get (asione.REASONING_EFFORT_RATIO) (str:python-lower (py.str $effort)) 0.0))))

!(py.class! "ASIOneProvider" "LLMProvider")
!(py.method! "ASIOneProvider" "start" asione.start)
!(py.method! "ASIOneProvider" "stop" lib_llm_ext.delegate-stop)
!(py.method! "ASIOneProvider" "chat" lib_llm_ext.delegate-chat)
(= (asione.start $self)
   (let* (($default (config.config_get_by_key "asione_model" "asi1-ultra")) ($model (config.config_get_by_key "model" $default)))
     (py.set! $self delegate (lib_llm_ext.AIProvider "ASIOneProviderImpl" "ASIOne" "ASIONE_API_KEY" $model "https://api.asi1.ai/v1"))))
(= (asione.loadOmegaPlugin) (providers.registerLLMProvider "ASIOne" (py.new! "ASIOneProvider")))
!(plugin.module! "asione" "providers/asione.py" asione.loadOmegaPlugin)

!(py.class! "ASIOneProviderImpl" "AIProvider")
!(py.method! "ASIOneProviderImpl" "convert_request" asione.convert_request)
(= (asione.convert_request $self $request)
   (let* (((LLMRequest $messages $max_tokens $reasoning_mode $tools) $request)
          ($result (lib_llm_ext.AIProvider.convert_request $self $request))
          ($thinking_budget (asione._reasoning_budget $max_tokens $reasoning_mode))
          ($enabled (> $thinking_budget 0)))
     (py.dict-put $result "extra_body" (Dict (("enable_thinking" $enabled) ("thinking_budget" $thinking_budget))))))
