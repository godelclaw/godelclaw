; Algorithmic points and port status of providers/openaiapi.py (modes/omega/port/src/openaiapi.metta).

(OmegaPoint "providers/openaiapi.py" "OpenAIAPIPreconfigured.model" the-first-model-stays
  "The model setting is looked up with each provider's default, and the first answer is kept: a provider started later gets the model of the one before it unless the setting is given."
  (Test "tests/unit/omega_port_llm.metta" plug-ins-register-as-upstream))

(PortStatus "providers/openaiapi.py" "_flag_is_on" (Ported "openaiapi._flag_is_on"))
(PortStatus "providers/openaiapi.py" "OpenAIAPIProviderImpl.convert_request" (Ported "openaiapi.convert_request"))
(PortStatus "providers/openaiapi.py" "OpenAIAPI.__init__" (Ported "openaiapi.OpenAIAPI"))
(PortStatus "providers/openaiapi.py" "OpenAIAPI.api_token_var" (Ported "openaiapi.api_token_var"))
(PortStatus "providers/openaiapi.py" "OpenAIAPI.model" (Ported "openaiapi.model"))
(PortStatus "providers/openaiapi.py" "OpenAIAPI.base_url" (Ported "openaiapi.base_url"))
(PortStatus "providers/openaiapi.py" "OpenAIAPI.start" (Ported "openaiapi.start"))
(PortStatus "providers/openaiapi.py" "OpenAIAPI.stop" (Ported "lib_llm_ext.delegate-stop"))
(PortStatus "providers/openaiapi.py" "OpenAIAPI.chat" (Ported "lib_llm_ext.delegate-chat"))
(PortStatus "providers/openaiapi.py" "OpenAIAPIPreconfigured.__init__" (Ported "openaiapi.OpenAIAPI"))
(PortStatus "providers/openaiapi.py" "OpenAIAPIPreconfigured.api_token_var" (Ported "openaiapi.api_token_var"))
(PortStatus "providers/openaiapi.py" "OpenAIAPIPreconfigured.model" (Ported "openaiapi.model"))
(PortStatus "providers/openaiapi.py" "OpenAIAPIPreconfigured.base_url" (Ported "openaiapi.base_url"))
(PortStatus "providers/openaiapi.py" "loadOmegaPlugin" (Ported "openaiapi.loadOmegaPlugin"))
