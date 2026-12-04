; Port status of providers/mockprovider.py (modes/omega/port/src/mockprovider.metta).

(OmegaPoint "providers/mockprovider.py" "MockProviderImpl.chat" the-last-question
  "The answer set for the last user message counts, without the time the loop writes before it; when several messages came as one, the last of them that has an answer."
  (Test "tests/unit/omega_port_mock.metta" answers-by-message))

(PortStatus "providers/mockprovider.py" "MockProvider.__init__" (Dropped "it only calls the class above it"))
(PortStatus "providers/mockprovider.py" "MockProvider.start" (Ported "mockprovider.MockProvider.start"))
(PortStatus "providers/mockprovider.py" "MockProvider.stop" (Ported "mockprovider.MockProvider.stop"))
(PortStatus "providers/mockprovider.py" "MockProvider.chat" (Ported "mockprovider.MockProvider.chat"))
(PortStatus "providers/mockprovider.py" "loadOmegaPlugin" (Ported "mockprovider.loadOmegaPlugin"))
(PortStatus "providers/mockprovider.py" "MockProviderImpl.__init__" (Dropped "its fields are the process of the test's model and an environment variable"))
(PortStatus "providers/mockprovider.py" "MockProviderImpl._llm_mock" (Ported "mockprovider._llm_mock"))
(PortStatus "providers/mockprovider.py" "MockProviderImpl.is_available" (Ported "mockprovider.is_available"))
(PortStatus "providers/mockprovider.py" "MockProviderImpl.chat" (Ported "mockprovider.LlmMockAgent.chat"))
(PortStatus "providers/mockprovider.py" "MockProviderImpl.stop" (Bound "the process ends with the program"))
